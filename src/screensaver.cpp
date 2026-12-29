#include "screensaver.h"
#include "appinfo.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>

namespace {
const char *kService = "org.freedesktop.ScreenSaver";
const char *kPath = "/org/freedesktop/ScreenSaver";
const char *kInterface = "org.freedesktop.ScreenSaver";
}

ScreenSaverInhibitor::ScreenSaverInhibitor(QObject *parent) : QObject(parent) {
    m_poke.setInterval(50000);
    connect(&m_poke, &QTimer::timeout, this, [] {
        QDBusInterface ss(kService, kPath, kInterface, QDBusConnection::sessionBus());
        if (ss.isValid()) ss.asyncCall(QStringLiteral("SimulateUserActivity"));
    });
}

ScreenSaverInhibitor::~ScreenSaverInhibitor() { release(); }

void ScreenSaverInhibitor::setInhibited(bool on) {
    if (on == m_inhibited) return;
    m_inhibited = on;
    if (on) inhibit(); else release();
    emit inhibitedChanged();
}

void ScreenSaverInhibitor::inhibit() {
    QDBusInterface ss(kService, kPath, kInterface, QDBusConnection::sessionBus());
    if (ss.isValid()) {
        QDBusReply<uint> r = ss.call(QStringLiteral("Inhibit"), QString::fromLatin1(AppInfo::name), QStringLiteral("Playing video"));
        if (r.isValid()) m_cookie = r.value();
        else qWarning("screensaver: inhibit failed: %s", qPrintable(r.error().message()));
    } else {
        qWarning("screensaver: no org.freedesktop.ScreenSaver on the session bus");
    }
    m_poke.start();
}

void ScreenSaverInhibitor::release() {
    m_poke.stop();
    if (!m_cookie) return;
    QDBusInterface ss(kService, kPath, kInterface, QDBusConnection::sessionBus());
    if (ss.isValid()) ss.call(QStringLiteral("UnInhibit"), m_cookie);
    m_cookie = 0;
}
