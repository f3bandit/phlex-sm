#include "gamepad.h"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QWindow>
#include <SDL.h>

namespace {
constexpr int kStickThreshold = 16000;   // of 32767
constexpr qint64 kRepeatDelay = 380;     // ms before a held direction repeats
constexpr qint64 kRepeatEvery = 85;

int keyForButton(int button) {
    switch (button) {
    case SDL_CONTROLLER_BUTTON_A: return Qt::Key_Return;
    case SDL_CONTROLLER_BUTTON_B: return Qt::Key_Escape;
    case SDL_CONTROLLER_BUTTON_X: return Qt::Key_X;           // context actions (mark watched, ...)
    case SDL_CONTROLLER_BUTTON_Y: return Qt::Key_Y;           // search
    case SDL_CONTROLLER_BUTTON_START: return Qt::Key_Menu;    // menu / player options
    case SDL_CONTROLLER_BUTTON_BACK: return Qt::Key_Info;
    case SDL_CONTROLLER_BUTTON_LEFTSHOULDER: return Qt::Key_PageUp;
    case SDL_CONTROLLER_BUTTON_RIGHTSHOULDER: return Qt::Key_PageDown;
    case SDL_CONTROLLER_BUTTON_DPAD_UP: return Qt::Key_Up;
    case SDL_CONTROLLER_BUTTON_DPAD_DOWN: return Qt::Key_Down;
    case SDL_CONTROLLER_BUTTON_DPAD_LEFT: return Qt::Key_Left;
    case SDL_CONTROLLER_BUTTON_DPAD_RIGHT: return Qt::Key_Right;
    default: return 0;
    }
}

bool isDirection(int key) {
    return key == Qt::Key_Up || key == Qt::Key_Down || key == Qt::Key_Left || key == Qt::Key_Right ||
           key == Qt::Key_PageUp || key == Qt::Key_PageDown;
}
} // namespace

Gamepad::Gamepad(QObject *parent) : QObject(parent) {
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    if (SDL_Init(SDL_INIT_GAMECONTROLLER) != 0) {
        qWarning("gamepad: SDL could not start: %s", SDL_GetError());
        return;
    }
    openFirst();
    connect(&m_timer, &QTimer::timeout, this, &Gamepad::poll);
    m_timer.start(8);
}

Gamepad::~Gamepad() {
    if (m_controller) SDL_GameControllerClose(static_cast<SDL_GameController *>(m_controller));
    SDL_QuitSubSystem(SDL_INIT_GAMECONTROLLER);
}

void Gamepad::openFirst() {
    for (int i = 0; i < SDL_NumJoysticks(); ++i) {
        if (!SDL_IsGameController(i)) continue;
        if (auto *c = SDL_GameControllerOpen(i)) {
            m_controller = c;
            m_name = QString::fromUtf8(SDL_GameControllerName(c));
            emit connectedChanged();
            return;
        }
    }
}

void Gamepad::setSuspended(bool on) {
    if (on == m_suspended) return;
    m_suspended = on;
    m_held.clear();               // nothing held carries over to (or back from) the other window
    emit suspendedChanged();
}

void Gamepad::press(int key, bool down, bool autoRepeat) {
    if (m_suspended) return;
    QWindow *w = QGuiApplication::focusWindow();
    if (!w) {
        const auto all = QGuiApplication::topLevelWindows();
        if (!all.isEmpty()) w = all.first();
    }
    if (!w) return;
    QKeyEvent ev(down ? QEvent::KeyPress : QEvent::KeyRelease, key, Qt::NoModifier, QString(), autoRepeat);
    QGuiApplication::sendEvent(w, &ev);
    if (down) emit activity();
}

void Gamepad::stickDirection(int key, bool held) {
    const bool was = m_held.contains(key) && m_held[key].since.isValid() && m_held[key].nextRepeat >= 0;
    if (held && !was) {
        Held h;
        h.since.start();
        h.nextRepeat = kRepeatDelay;
        m_held[key] = h;
        press(key, true);
    } else if (!held && was) {
        m_held.remove(key);
        press(key, false);
    }
}

void Gamepad::poll() {
    SDL_Event e;
    while (SDL_PollEvent(&e)) {
        switch (e.type) {
        case SDL_CONTROLLERDEVICEADDED:
            if (!m_controller) openFirst();
            break;
        case SDL_CONTROLLERDEVICEREMOVED:
            if (m_controller && e.cdevice.which ==
                    SDL_JoystickInstanceID(SDL_GameControllerGetJoystick(static_cast<SDL_GameController *>(m_controller)))) {
                SDL_GameControllerClose(static_cast<SDL_GameController *>(m_controller));
                m_controller = nullptr;
                m_held.clear();
                emit connectedChanged();
                openFirst();
            }
            break;
        case SDL_CONTROLLERBUTTONDOWN:
        case SDL_CONTROLLERBUTTONUP: {
            const int key = keyForButton(e.cbutton.button);
            if (!key) break;
            const bool down = e.type == SDL_CONTROLLERBUTTONDOWN;
            if (isDirection(key)) stickDirection(key, down);
            else press(key, down);
            break;
        }
        case SDL_CONTROLLERAXISMOTION:
            if (e.caxis.axis == SDL_CONTROLLER_AXIS_LEFTX) {
                stickDirection(Qt::Key_Left, e.caxis.value < -kStickThreshold);
                stickDirection(Qt::Key_Right, e.caxis.value > kStickThreshold);
            } else if (e.caxis.axis == SDL_CONTROLLER_AXIS_LEFTY) {
                stickDirection(Qt::Key_Up, e.caxis.value < -kStickThreshold);
                stickDirection(Qt::Key_Down, e.caxis.value > kStickThreshold);
            } else if (e.caxis.axis == SDL_CONTROLLER_AXIS_TRIGGERLEFT || e.caxis.axis == SDL_CONTROLLER_AXIS_TRIGGERRIGHT) {
                const int key = e.caxis.axis == SDL_CONTROLLER_AXIS_TRIGGERLEFT ? Qt::Key_BracketLeft : Qt::Key_BracketRight;
                stickDirection(key, e.caxis.value > 20000);
            }
            break;
        default:
            break;
        }
    }
    // held directions repeat
    for (auto it = m_held.begin(); it != m_held.end(); ++it) {
        if (it->since.elapsed() >= it->nextRepeat) {
            it->nextRepeat += kRepeatEvery;
            press(it.key(), true, true);
        }
    }
}
