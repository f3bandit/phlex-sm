// Keeps Steam's screensaver (and the screen blanking) away while a video plays, through the
// org.freedesktop.ScreenSaver inhibit call that Steam answers in Game Mode (and desktops answer in Desktop Mode).
#pragma once

#include <QObject>
#include <QTimer>

class ScreenSaverInhibitor : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool inhibited READ inhibited WRITE setInhibited NOTIFY inhibitedChanged)
public:
    explicit ScreenSaverInhibitor(QObject *parent = nullptr);
    ~ScreenSaverInhibitor() override;
    bool inhibited() const { return m_inhibited; }
    void setInhibited(bool on);
signals:
    void inhibitedChanged();
private:
    void inhibit();
    void release();
    bool m_inhibited = false;
    uint m_cookie = 0;
    QTimer m_poke;          // also reports activity now and then, for anything that ignores the inhibit
};
