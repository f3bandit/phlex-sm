// The controller, read with SDL (what Steam Input hands a game in Game Mode), turned into key presses for the
// focused Qt Quick item: the d-pad and left stick move, A selects, B goes back, and so on.
#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QTimer>
#include <QHash>

class Gamepad : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString name READ name NOTIFY connectedChanged)
    // while another window has the controller (the protected player), presses aren't passed to the app
    Q_PROPERTY(bool suspended READ suspended WRITE setSuspended NOTIFY suspendedChanged)
public:
    explicit Gamepad(QObject *parent = nullptr);
    ~Gamepad() override;
    bool connected() const { return m_controller != nullptr; }
    QString name() const { return m_name; }
    bool suspended() const { return m_suspended; }
    void setSuspended(bool on);

signals:
    void connectedChanged();
    void suspendedChanged();
    void activity();          // any input: keeps the player's controls up, wakes the screen saver

private:
    void poll();
    void openFirst();
    void press(int key, bool down, bool autoRepeat = false);
    void stickDirection(int key, bool held);

    void *m_controller = nullptr;     // SDL_GameController*
    QString m_name;
    QTimer m_timer;
    struct Held { QElapsedTimer since; qint64 nextRepeat = 0; };
    QHash<int, Held> m_held;          // directional keys held, for repeat
    bool m_suspended = false;
};
