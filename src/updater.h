// Keeps Phlex-SM up to date from its GitHub releases: finds a newer release, downloads its AppImage,
// checks it against the SHA-256 GitHub lists for it, puts it in place of the running AppImage and restarts.
#pragma once

#include <QCryptographicHash>
#include <QFile>
#include <QObject>
#include <QPointer>

class QNetworkAccessManager;
class QNetworkReply;

class Updater : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)              // idle, checking, available, uptodate, downloading, ready, error
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY changed)
    Q_PROPERTY(QString notes READ notes NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)  // 0..1 while downloading
    Q_PROPERTY(bool canInstall READ canInstall CONSTANT)              // running from an AppImage it can replace
    Q_PROPERTY(QString currentVersion READ currentVersion CONSTANT)

public:
    explicit Updater(QNetworkAccessManager *nam, QObject *parent = nullptr);

    QString state() const { return m_state; }
    QString latestVersion() const { return m_latest; }
    QString notes() const { return m_notes; }
    QString error() const { return m_error; }
    double progress() const { return m_progress; }
    bool canInstall() const;
    QString currentVersion() const;

    Q_INVOKABLE void check();
    Q_INVOKABLE void download();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void restart();      // runs the new AppImage in this process's place

signals:
    void changed();
    void progressChanged();
    void updateAvailable(const QString &version);

private:
    void setState(const QString &state, const QString &error = {});
    void finishDownload();
    QString appImagePath() const;

    QNetworkAccessManager *m_nam;
    QString m_state = QStringLiteral("idle");
    QString m_latest, m_notes, m_error;
    QString m_assetUrl, m_sha256;
    qint64 m_assetSize = 0;
    double m_progress = 0;
    QPointer<QNetworkReply> m_reply;
    QFile m_part;
    QCryptographicHash m_hash{QCryptographicHash::Sha256};
};
