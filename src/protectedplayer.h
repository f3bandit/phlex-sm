// Plays titles protected with Widevine DRM through the bundled helper (castLabs' Electron with Google's Widevine
// module and Shaka Player), since mpv can't decrypt them. The helper reports back on its standard output.
#pragma once

#include <QObject>
#include <QProcess>
#include <QVariantMap>

class ProtectedPlayer : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    explicit ProtectedPlayer(QObject *parent = nullptr);
    bool running() const { return m_proc && m_proc->state() != QProcess::NotRunning; }
    bool available() const;
    Q_INVOKABLE bool start(const QVariantMap &job);
    Q_INVOKABLE void stop();
signals:
    void runningChanged();
    void status(const QString &text);
    void position(double ms, const QString &state);
    void error(const QString &text);
    void finished(double ms, bool ended);
private:
    QString helperDir() const;
    QProcess *m_proc = nullptr;
    QByteArray m_buffer;
    double m_lastMs = 0;
    bool m_ended = false;
};
