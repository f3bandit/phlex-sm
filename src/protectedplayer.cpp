#include "protectedplayer.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QUuid>

ProtectedPlayer::ProtectedPlayer(QObject *parent) : QObject(parent) {}

QString ProtectedPlayer::helperDir() const {
    // PHLEX_DRM_PLAYER (development only) points at an unpacked helper; otherwise it ships next to the app
    if (qEnvironmentVariableIsSet("PHLEX_DRM_PLAYER")) return qEnvironmentVariable("PHLEX_DRM_PLAYER");
    return QDir(QCoreApplication::applicationDirPath()).absoluteFilePath(QStringLiteral("../lib/phlex-sm/drm-player"));
}

bool ProtectedPlayer::available() const { return QFile::exists(helperDir() + QStringLiteral("/electron")); }

bool ProtectedPlayer::start(const QVariantMap &job) {
    if (running()) return false;
    if (!available()) { emit error(tr("The protected player isn't installed")); return false; }

    // the job (with the sign-in) goes in a private file the helper deletes as soon as it has read it
    QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (dir.isEmpty()) dir = QDir::tempPath();
    const QString path = dir + QStringLiteral("/phlex-sm-job-") + QUuid::createUuid().toString(QUuid::WithoutBraces) + QStringLiteral(".json");
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly)) { emit error(tr("Couldn't start the protected player")); return false; }
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    f.write(QJsonDocument::fromVariant(job).toJson(QJsonDocument::Compact));
    f.close();

    m_proc = new QProcess(this);
    m_buffer.clear();
    m_lastMs = job.value(QStringLiteral("start")).toDouble() * 1000;
    m_ended = false;
    m_proc->setProcessChannelMode(QProcess::SeparateChannels);
    m_proc->setStandardErrorFile(QProcess::nullDevice());
    connect(m_proc, &QProcess::readyReadStandardOutput, this, [this] {
        m_buffer += m_proc->readAllStandardOutput();
        int nl;
        while ((nl = m_buffer.indexOf('\n')) >= 0) {
            const QString line = QString::fromUtf8(m_buffer.left(nl)).trimmed();
            m_buffer.remove(0, nl + 1);
            if (line.startsWith(QLatin1String("POSITION "))) {
                const QStringList p = line.split(QLatin1Char(' '));
                m_lastMs = p.value(1).toDouble();
                emit position(m_lastMs, p.value(2));
            } else if (line.startsWith(QLatin1String("STATUS "))) {
                emit status(line.mid(7));
            } else if (line.startsWith(QLatin1String("ERROR "))) {
                emit error(line.mid(6));
            } else if (line == QLatin1String("ENDED")) {
                m_ended = true;
            }
        }
    });
    connect(m_proc, &QProcess::finished, this, [this, path] {
        QFile::remove(path);            // in case the helper never got to it
        emit finished(m_lastMs, m_ended);
        m_proc->deleteLater();
        m_proc = nullptr;
        emit runningChanged();
    });
    // the helper couldn't even start: tidy up as if it had ended, so nothing waits on it
    connect(m_proc, &QProcess::errorOccurred, this, [this, path](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart || !m_proc) return;
        QFile::remove(path);
        emit error(tr("Couldn't start the protected player (%1)").arg(m_proc->errorString()));
        emit finished(m_lastMs, false);
        m_proc->deleteLater();
        m_proc = nullptr;
        emit runningChanged();
    });
    const QString dirPath = helperDir();
    // --no-sandbox: Chromium's sandbox helper needs to be installed setuid root, which an AppImage can't do
    m_proc->start(dirPath + QStringLiteral("/electron"),
                  {QStringLiteral("--no-sandbox"), QStringLiteral("--ozone-platform=x11"), dirPath + QStringLiteral("/resources/app"),
                   QStringLiteral("--job=") + path});
    emit runningChanged();
    return true;
}

void ProtectedPlayer::stop() {
    if (running()) m_proc->terminate();
}
