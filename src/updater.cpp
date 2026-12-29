#include "updater.h"
#include "appinfo.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QVersionNumber>

#include <unistd.h>
#include <cerrno>
#include <cstring>

namespace {
const char *kAsset = "Phlex-SM-x86_64.AppImage";

QUrl releasesUrl() {
    // PHLEX_UPDATE_URL (testing only) points at another "latest release" document
    const QByteArray over = qgetenv("PHLEX_UPDATE_URL");
    return QUrl(over.isEmpty() ? QStringLiteral("https://api.github.com/repos/%1/releases/latest").arg(QLatin1String(AppInfo::repo))
                               : QString::fromUtf8(over));
}

QNetworkRequest request(const QUrl &url, const char *accept) {
    QNetworkRequest r(url);
    r.setRawHeader("Accept", accept);
    r.setRawHeader("User-Agent", QByteArray(AppInfo::name) + "/" + APP_VERSION);
    r.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    r.setTransferTimeout(30000);
    return r;
}

QVersionNumber version(QString s) {
    if (s.startsWith(QLatin1Char('v')) || s.startsWith(QLatin1Char('V'))) s.remove(0, 1);
    return QVersionNumber::fromString(s);
}
}

Updater::Updater(QNetworkAccessManager *nam, QObject *parent) : QObject(parent), m_nam(nam) {}

QString Updater::currentVersion() const { return QStringLiteral(APP_VERSION); }

QString Updater::appImagePath() const { return QString::fromLocal8Bit(qgetenv("APPIMAGE")); }

bool Updater::canInstall() const {
    const QString path = appImagePath();
    if (path.isEmpty()) return false;
    const QFileInfo fi(path);
    return fi.isFile() && QFileInfo(fi.absolutePath()).isWritable();
}

void Updater::setState(const QString &state, const QString &error) {
    m_state = state;
    m_error = error;
    emit changed();
}

void Updater::check() {
    if (m_state == QLatin1String("checking") || m_state == QLatin1String("downloading")) return;
    setState(QStringLiteral("checking"));
    QNetworkReply *reply = m_nam->get(request(releasesUrl(), "application/vnd.github+json"));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            setState(QStringLiteral("error"), tr("Couldn't check for updates (%1)").arg(reply->errorString()));
            return;
        }
        const QJsonObject rel = QJsonDocument::fromJson(reply->readAll()).object();
        const QString tag = rel.value(QStringLiteral("tag_name")).toString();
        const QVersionNumber latest = version(tag);
        if (latest.isNull()) {
            setState(QStringLiteral("error"), tr("Couldn't read the latest release"));
            return;
        }
        m_latest = latest.toString();
        m_notes = rel.value(QStringLiteral("body")).toString();
        m_assetUrl.clear();
        m_sha256.clear();
        m_assetSize = 0;
        QString shaUrl;
        for (const QJsonValue &v : rel.value(QStringLiteral("assets")).toArray()) {
            const QJsonObject a = v.toObject();
            const QString name = a.value(QStringLiteral("name")).toString();
            if (name == QLatin1String(kAsset)) {
                m_assetUrl = a.value(QStringLiteral("browser_download_url")).toString();
                m_assetSize = a.value(QStringLiteral("size")).toInteger();
                const QString digest = a.value(QStringLiteral("digest")).toString();      // "sha256:<hex>"
                if (digest.startsWith(QLatin1String("sha256:"))) m_sha256 = digest.mid(7).toLower();
            } else if (name == QLatin1String(kAsset) + QLatin1String(".sha256")) {
                shaUrl = a.value(QStringLiteral("browser_download_url")).toString();
            }
        }
        if (latest <= version(currentVersion())) {
            setState(QStringLiteral("uptodate"));
            return;
        }
        if (m_assetUrl.isEmpty()) {
            setState(QStringLiteral("error"), tr("Version %1 has no AppImage to download").arg(m_latest));
            return;
        }
        if (!m_sha256.isEmpty() || shaUrl.isEmpty()) {
            setState(QStringLiteral("available"));
            emit updateAvailable(m_latest);
            return;
        }
        // no digest from GitHub: take it from the release's .sha256 file
        QNetworkReply *sr = m_nam->get(request(QUrl(shaUrl), "application/octet-stream"));
        connect(sr, &QNetworkReply::finished, this, [this, sr] {
            sr->deleteLater();
            const QString text = QString::fromLatin1(sr->readAll()).trimmed();
            m_sha256 = text.section(QLatin1Char(' '), 0, 0).toLower();
            setState(QStringLiteral("available"));
            emit updateAvailable(m_latest);
        });
    });
}

void Updater::download() {
    if (m_state != QLatin1String("available") && m_state != QLatin1String("error")) return;
    if (m_assetUrl.isEmpty()) return;
    if (!canInstall()) {
        setState(QStringLiteral("error"), tr("Updates install only when Phlex-SM runs from its AppImage"));
        return;
    }
    if (m_sha256.size() != 64) {
        setState(QStringLiteral("error"), tr("The release lists no SHA-256 for the AppImage, so it can't be checked"));
        return;
    }
    // the new AppImage is written next to the running one, so putting it in place is a rename on the same disk
    m_part.setFileName(appImagePath() + QStringLiteral(".download"));
    if (!m_part.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        setState(QStringLiteral("error"), tr("Couldn't write %1").arg(m_part.fileName()));
        return;
    }
    m_hash.reset();
    m_progress = 0;
    emit progressChanged();
    setState(QStringLiteral("downloading"));
    QNetworkRequest r = request(QUrl(m_assetUrl), "application/octet-stream");
    r.setTransferTimeout(60000);
    m_reply = m_nam->get(r);
    connect(m_reply, &QNetworkReply::readyRead, this, [this] {
        const QByteArray chunk = m_reply->readAll();
        m_hash.addData(chunk);
        m_part.write(chunk);
    });
    connect(m_reply, &QNetworkReply::downloadProgress, this, [this](qint64 got, qint64 total) {
        if (total <= 0) total = m_assetSize;
        m_progress = total > 0 ? double(got) / double(total) : 0;
        emit progressChanged();
    });
    connect(m_reply, &QNetworkReply::finished, this, &Updater::finishDownload);
}

void Updater::finishDownload() {
    QNetworkReply *reply = m_reply;
    if (!reply) return;
    reply->deleteLater();
    const QByteArray rest = reply->readAll();
    m_hash.addData(rest);
    m_part.write(rest);
    m_part.close();
    if (reply->error() != QNetworkReply::NoError) {
        m_part.remove();
        setState(reply->error() == QNetworkReply::OperationCanceledError ? QStringLiteral("available") : QStringLiteral("error"),
                 reply->error() == QNetworkReply::OperationCanceledError ? QString() : tr("Download failed (%1)").arg(reply->errorString()));
        return;
    }
    if (QString::fromLatin1(m_hash.result().toHex()) != m_sha256) {
        m_part.remove();
        setState(QStringLiteral("error"), tr("The download didn't match its SHA-256, so it wasn't installed"));
        return;
    }
    m_part.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner |
                          QFileDevice::ReadGroup | QFileDevice::ExeGroup | QFileDevice::ReadOther | QFileDevice::ExeOther);
    // rename() swaps the file in one step; the running copy keeps working until the restart
    if (::rename(QFile::encodeName(m_part.fileName()).constData(), QFile::encodeName(appImagePath()).constData()) != 0) {
        const QString why = QString::fromLocal8Bit(std::strerror(errno));
        m_part.remove();
        setState(QStringLiteral("error"), tr("Couldn't put the new version in place (%1)").arg(why));
        return;
    }
    m_progress = 1;
    emit progressChanged();
    setState(QStringLiteral("ready"));
}

void Updater::cancel() {
    if (m_reply) m_reply->abort();
}

void Updater::restart() {
    if (m_state != QLatin1String("ready")) return;
    const QByteArray path = QFile::encodeName(appImagePath());
    // the AppImage runtime sets these again for the new copy
    for (const char *var : {"APPDIR", "ARGV0", "OWD"}) qunsetenv(var);
    // same process, so Steam keeps tracking the app
    char *argv[] = {const_cast<char *>(path.constData()), nullptr};
    ::execv(path.constData(), argv);
    setState(QStringLiteral("error"), tr("Couldn't restart (%1). Close Phlex-SM and open it again.").arg(QString::fromLocal8Bit(std::strerror(errno))));
}
