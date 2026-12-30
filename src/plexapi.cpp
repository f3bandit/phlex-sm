#include "plexapi.h"
#include "appinfo.h"

#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QProcess>
#include <QStandardPaths>
#include <QSettings>
#include <QSysInfo>
#include <QUuid>
#include <QPointer>
#include <QTimer>
#include <functional>
#include <memory>

namespace {
// PLAYER_PLEX_TV points sign-in at a test server instead of plex.tv (for development only)
const QString kPlexTv = qEnvironmentVariableIsSet("PLAYER_PLEX_TV") ? qEnvironmentVariable("PLAYER_PLEX_TV")
                                                                    : QStringLiteral("https://plex.tv");

} // namespace

PlexApi::PlexApi(QNetworkAccessManager *nam, QObject *parent) : QObject(parent), m_nam(nam) {
    QSettings s;
    m_clientId = s.value(QStringLiteral("plex/clientId")).toString();
    if (m_clientId.isEmpty()) {
        m_clientId = QUuid::createUuid().toString(QUuid::WithoutBraces);
        s.setValue(QStringLiteral("plex/clientId"), m_clientId);
    }
    // plex/token is the signed-in account; plex/userToken is the Plex Home user last picked (may be the same person)
    m_accountToken = s.value(QStringLiteral("plex/token")).toString();
    m_userToken = m_accountToken;
    m_pinTimer.setInterval(2000);
    connect(&m_pinTimer, &QTimer::timeout, this, &PlexApi::pollPin);
    if (signedIn()) loadHomeUsers();
}

bool PlexApi::askUserAtStart() const { return QSettings().value(QStringLiteral("plex/askUser"), true).toBool(); }

void PlexApi::setAskUserAtStart(bool on) {
    QSettings().setValue(QStringLiteral("plex/askUser"), on);
    emit askUserAtStartChanged();
}

QNetworkRequest PlexApi::accountRequest(const QString &path) const {
    QNetworkRequest r(QUrl(kPlexTv + path));
    addClientHeaders(r);
    r.setRawHeader("X-Plex-Token", m_accountToken.toUtf8());
    return r;
}

// ---- Plex Home: the people on this account, each with their own watch history (and maybe a PIN)

void PlexApi::loadHomeUsers() {
    QNetworkReply *reply = m_nam->get(accountRequest(QStringLiteral("/api/v2/home/users")));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (code == 401) { signOut(); return; }
        if (reply->error() != QNetworkReply::NoError && code == 0) {      // no network yet (just woke up, say)
            setStatus(tr("Couldn't reach plex.tv: %1. Trying again…").arg(reply->errorString()));
            QTimer::singleShot(4000, this, [this] { if (signedIn()) loadHomeUsers(); });
            return;
        }
        setStatus(QString());
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonArray users = doc.isArray() ? doc.array() : doc.object().value(QStringLiteral("users")).toArray();
        m_homeUsers.clear();
        for (const QJsonValue &u : users) m_homeUsers.append(u.toObject().toVariantMap());
        QSettings s;
        const QString savedToken = s.value(QStringLiteral("plex/userToken")).toString();
        if (m_homeUsers.size() > 1 && (askUserAtStart() || savedToken.isEmpty())) {
            m_choosingUser = true;          // the picker shows; nothing loads until someone is picked
            emit homeUsersChanged();
            return;
        }
        m_choosingUser = false;
        emit homeUsersChanged();
        startAs(m_homeUsers.size() > 1 ? savedToken : m_accountToken);
    });
}

void PlexApi::chooseUser() {
    if (m_homeUsers.size() < 2) return;
    m_choosingUser = true;
    emit homeUsersChanged();
}

void PlexApi::switchUser(const QString &uuid, const QString &pin) {
    QString path = QStringLiteral("/api/v2/home/users/%1/switch").arg(uuid);
    if (!pin.isEmpty()) path += QStringLiteral("?pin=") + pin;
    QNetworkReply *reply = m_nam->post(accountRequest(path), QByteArray());
    connect(reply, &QNetworkReply::finished, this, [this, reply, uuid] {
        reply->deleteLater();
        const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        const QString token = o.value(QStringLiteral("authToken")).toString();
        if (token.isEmpty()) {
            emit switchFailed(code == 401 || code == 403 ? tr("Wrong PIN") : tr("Couldn't switch user: %1").arg(reply->errorString()));
            return;
        }
        QSettings s;
        s.setValue(QStringLiteral("plex/userToken"), token);
        s.setValue(QStringLiteral("plex/userUuid"), uuid);
        m_choosingUser = false;
        emit homeUsersChanged();
        startAs(token);
    });
}

void PlexApi::clearServer() {
    m_baseUrl.clear();
    m_serverToken.clear();
    ++m_connectGeneration;
    emit serverChanged();
}

void PlexApi::startAs(const QString &token) {
    clearServer();
    m_userToken = token.isEmpty() ? m_accountToken : token;
    loadUser();
    refreshServers();
}

void PlexApi::addClientHeaders(QNetworkRequest &r) const {
    r.setRawHeader("Accept", "application/json");
    r.setRawHeader("X-Plex-Product", AppInfo::name);
    r.setRawHeader("X-Plex-Version", APP_VERSION);
    r.setRawHeader("X-Plex-Client-Identifier", m_clientId.toUtf8());
    r.setRawHeader("X-Plex-Platform", "Linux");
    r.setRawHeader("X-Plex-Platform-Version", QSysInfo::kernelVersion().toUtf8());
    r.setRawHeader("X-Plex-Device", "Steam Machine");
    r.setRawHeader("X-Plex-Device-Name", QSysInfo::machineHostName().toUtf8());
    r.setRawHeader("X-Plex-Model", "SteamOS");
    r.setRawHeader("X-Plex-Provides", "player");
    r.setTransferTimeout(20000);
}

QNetworkRequest PlexApi::plexTvRequest(const QString &path) const {
    QNetworkRequest r(QUrl(kPlexTv + path));
    addClientHeaders(r);
    if (!m_userToken.isEmpty()) r.setRawHeader("X-Plex-Token", m_userToken.toUtf8());
    return r;
}

QNetworkRequest PlexApi::serverRequest(const QString &path, const QVariantMap &params) const {
    QUrl url(m_baseUrl + path);
    QUrlQuery q(url);
    for (auto it = params.begin(); it != params.end(); ++it) q.addQueryItem(it.key(), it.value().toString());
    url.setQuery(q);
    QNetworkRequest r(url);
    addClientHeaders(r);
    r.setRawHeader("X-Plex-Token", m_serverToken.toUtf8());
    return r;
}

void PlexApi::setStatus(const QString &s) {
    if (s == m_status) return;
    m_status = s;
    emit statusChanged();
}

// ---- sign-in: a short code the person types at plex.tv/link on their phone

void PlexApi::startLink() {
    QNetworkRequest r = plexTvRequest(QStringLiteral("/api/v2/pins?strong=false"));
    QNetworkReply *reply = m_nam->post(r, QByteArray());
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        if (reply->error() != QNetworkReply::NoError || o.value(QStringLiteral("code")).toString().isEmpty()) {
            setStatus(tr("Couldn't reach plex.tv: %1").arg(reply->errorString()));
            return;
        }
        m_pinId = o.value(QStringLiteral("id")).toInteger();
        m_linkCode = o.value(QStringLiteral("code")).toString();
        emit linkCodeChanged();
        setStatus(QString());
        m_pinTimer.start();
    });
}

void PlexApi::cancelLink() {
    m_pinTimer.stop();
    m_pinId = 0;
    m_linkCode.clear();
    emit linkCodeChanged();
}

void PlexApi::pollPin() {
    if (!m_pinId) return;
    QNetworkReply *reply = m_nam->get(plexTvRequest(QStringLiteral("/api/v2/pins/%1").arg(m_pinId)));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 404) {   // the code ran out
            m_pinTimer.stop();
            emit linkExpired();
            startLink();
            return;
        }
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        const QString token = o.value(QStringLiteral("authToken")).toString();
        if (token.isEmpty()) return;
        m_pinTimer.stop();
        m_accountToken = m_userToken = token;
        QSettings s;
        s.setValue(QStringLiteral("plex/token"), token);
        s.remove(QStringLiteral("plex/userToken"));
        s.remove(QStringLiteral("plex/userUuid"));
        m_linkCode.clear();
        emit linkCodeChanged();
        emit signedInChanged();
        loadHomeUsers();
    });
}

void PlexApi::loadUser() {
    QNetworkReply *reply = m_nam->get(plexTvRequest(QStringLiteral("/api/v2/user")));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 401) {  // token revoked
            if (m_userToken != m_accountToken) {        // a Home user's token went stale: pick again
                QSettings().remove(QStringLiteral("plex/userToken"));
                m_userToken = m_accountToken;
                loadHomeUsers();
                chooseUser();
            } else {
                signOut();
            }
            return;
        }
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        m_userUuid = o.value(QStringLiteral("uuid")).toString();
        m_userName = o.value(QStringLiteral("friendlyName")).toString();
        if (m_userName.isEmpty()) m_userName = o.value(QStringLiteral("username")).toString();
        m_userThumb = o.value(QStringLiteral("thumb")).toString();
        emit userChanged();
    });
}

void PlexApi::signOut() {
    QSettings s;
    s.remove(QStringLiteral("plex/token"));
    s.remove(QStringLiteral("plex/userToken"));
    s.remove(QStringLiteral("plex/userUuid"));
    s.remove(QStringLiteral("plex/server"));
    m_accountToken.clear();
    m_userToken.clear();
    m_userUuid.clear();
    m_homeUsers.clear();
    m_choosingUser = false;
    emit homeUsersChanged();
    m_userName.clear();
    m_servers.clear();
    m_serverId.clear();
    m_serverName.clear();
    m_baseUrl.clear();
    m_serverToken.clear();
    emit userChanged();
    emit serversChanged();
    emit serverChanged();
    emit signedInChanged();
}

// ---- the account's servers, and the fastest way to reach the chosen one

void PlexApi::refreshServers() {
    QNetworkReply *reply = m_nam->get(
        plexTvRequest(QStringLiteral("/api/v2/resources?includeHttps=1&includeRelay=1&includeIPv6=0")));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            setStatus(tr("Couldn't get your servers from plex.tv: %1").arg(reply->errorString()));
            return;
        }
        m_servers.clear();
        const QJsonArray all = QJsonDocument::fromJson(reply->readAll()).array();
        for (const QJsonValue &v : all) {
            const QJsonObject o = v.toObject();
            if (!o.value(QStringLiteral("provides")).toString().contains(QStringLiteral("server"))) continue;
            m_servers.append(o.toVariantMap());
        }
        emit serversChanged();
        const QString saved = QSettings().value(QStringLiteral("plex/server")).toString();
        if (!saved.isEmpty()) chooseServer(saved);
        else if (m_servers.size() == 1) chooseServer(m_servers.first().toMap().value(QStringLiteral("clientIdentifier")).toString());
    });
}

void PlexApi::chooseServer(const QString &machineId) {
    for (const QVariant &v : std::as_const(m_servers)) {
        const QVariantMap s = v.toMap();
        if (s.value(QStringLiteral("clientIdentifier")).toString() == machineId) {
            tryConnections(s);
            return;
        }
    }
}

void PlexApi::tryConnections(const QVariantMap &server) {
    // Every address the server publishes is tried at once; a local one wins over a remote one, a direct one over
    // Plex's relay. The first good answer in the best class is used.
    const int generation = ++m_connectGeneration;
    m_baseUrl.clear();
    m_serverId = server.value(QStringLiteral("clientIdentifier")).toString();
    m_serverName = server.value(QStringLiteral("name")).toString();
    m_serverToken = server.value(QStringLiteral("accessToken")).toString();
    if (m_serverToken.isEmpty()) m_serverToken = m_userToken;
    emit serverChanged();
    setStatus(tr("Connecting to %1…").arg(m_serverName));

    struct Attempt { QString uri; int rank; };
    QList<Attempt> attempts;
    for (const QVariant &c : server.value(QStringLiteral("connections")).toList()) {
        const QVariantMap m = c.toMap();
        const bool local = m.value(QStringLiteral("local")).toBool();
        const bool relay = m.value(QStringLiteral("relay")).toBool();
        attempts.append({m.value(QStringLiteral("uri")).toString(), relay ? 2 : (local ? 0 : 1)});
    }
    if (attempts.isEmpty()) {
        setStatus(tr("%1 has no addresses to connect to").arg(m_serverName));
        return;
    }
    auto best = std::make_shared<int>(99);
    auto pending = std::make_shared<int>(int(attempts.size()));
    // owned by this object (not by the replies), so it still fires after every reply is gone
    QPointer<QTimer> settleTimer = new QTimer(this);
    settleTimer->setSingleShot(true);
    auto bestCommit = std::make_shared<std::function<void()>>();
    // a remote or relayed answer waits briefly in case a better (local) one arrives
    for (const Attempt &a : attempts) {
        QNetworkRequest r(QUrl(a.uri + QStringLiteral("/identity")));
        addClientHeaders(r);
        r.setRawHeader("X-Plex-Token", m_serverToken.toUtf8());
        r.setTransferTimeout(6000);
        QNetworkReply *reply = m_nam->get(r);
        connect(reply, &QNetworkReply::finished, this, [=, this] {
            reply->deleteLater();
            --*pending;
            if (generation != m_connectGeneration) return;
            const bool ok = reply->error() == QNetworkReply::NoError;
            if (ok && a.rank < *best) {
                *best = a.rank;
                const QString uri = a.uri;
                const bool local = a.rank == 0;
                auto commit = [=, this] {
                    if (generation != m_connectGeneration || !m_baseUrl.isEmpty()) return;
                    m_baseUrl = uri;
                    m_serverLocal = local;
                    QSettings().setValue(QStringLiteral("plex/server"), m_serverId);
                    setStatus(QString());
                    emit serverChanged();
                };
                *bestCommit = commit;
                if (a.rank == 0) commit();
                else if (settleTimer) {
                    settleTimer->disconnect();
                    connect(settleTimer, &QTimer::timeout, this, commit);
                    settleTimer->start(1200);
                }
            }
            if (*pending == 0) {
                // every address has answered: nothing better can come, so use the best one now
                if (settleTimer) settleTimer->stop();
                if (*best == 99) setStatus(tr("Couldn't reach %1").arg(m_serverName));
                else if (*bestCommit) (*bestCommit)();
                if (settleTimer) settleTimer->deleteLater();
            }
        });
    }
}

// ---- requests to the server

void PlexApi::deliver(QNetworkReply *reply, QJSValue callback) {
    connect(reply, &QNetworkReply::finished, this, [this, reply, callback]() mutable {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        QString error;
        if (reply->error() != QNetworkReply::NoError) error = reply->errorString();
        if (!callback.isCallable()) return;
        QJSEngine *e = m_engine;
        if (!e) return;
        QJSValue data = QJSValue(QJSValue::NullValue);
        if (!body.isEmpty()) {
            const QJsonDocument doc = QJsonDocument::fromJson(body);
            // plain JS objects and arrays (not QVariant wrappers), so pages can add fields to what they get
            if (doc.isArray()) data = e->toScriptValue(doc.array());
            else if (doc.isObject()) data = e->toScriptValue(doc.object());
        }
        callback.call({data, error.isEmpty() ? QJSValue(QJSValue::NullValue) : QJSValue(error), QJSValue(code)});
    });
}

void PlexApi::get(const QString &path, const QVariantMap &params, const QJSValue &callback) {
    if (m_baseUrl.isEmpty()) return;
    deliver(m_nam->get(serverRequest(path, params)), callback);
}

void PlexApi::send(const QString &verb, const QString &path, const QVariantMap &params, const QJSValue &callback) {
    if (m_baseUrl.isEmpty()) return;
    deliver(m_nam->sendCustomRequest(serverRequest(path, params), verb.toUtf8()), callback);
}

QString PlexApi::imageUrl(const QString &path, int width, int height) const {
    if (path.isEmpty()) return {};
    if (path.startsWith(QLatin1String("http"))) {     // pictures from Plex's online services, resized by images.plex.tv
        if (qEnvironmentVariableIsSet("PLAYER_PROVIDER_BASE")) return path;
        QUrl url(QStringLiteral("https://images.plex.tv/photo"));
        QUrlQuery q;
        q.addQueryItem(QStringLiteral("width"), QString::number(width));
        q.addQueryItem(QStringLiteral("height"), QString::number(height));
        q.addQueryItem(QStringLiteral("minSize"), QStringLiteral("1"));
        q.addQueryItem(QStringLiteral("upscale"), QStringLiteral("1"));
        q.addQueryItem(QStringLiteral("url"), QString::fromUtf8(QUrl::toPercentEncoding(path)));
        url.setQuery(q);
        return url.toString(QUrl::FullyEncoded);
    }
    if (m_baseUrl.isEmpty()) return {};
    QUrl url(m_baseUrl + QStringLiteral("/photo/:/transcode"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("width"), QString::number(width));
    q.addQueryItem(QStringLiteral("height"), QString::number(height));
    q.addQueryItem(QStringLiteral("minSize"), QStringLiteral("1"));
    q.addQueryItem(QStringLiteral("upscale"), QStringLiteral("1"));
    q.addQueryItem(QStringLiteral("url"), QString::fromUtf8(QUrl::toPercentEncoding(path)));
    q.addQueryItem(QStringLiteral("X-Plex-Token"), m_serverToken);
    url.setQuery(q);
    return url.toString(QUrl::FullyEncoded);
}

// ---- Plex's online services

QString PlexApi::providerBase(const QString &provider) const {
    // PLAYER_PROVIDER_BASE (development only) points every service at a test server: <base>/<provider>
    if (qEnvironmentVariableIsSet("PLAYER_PROVIDER_BASE")) return qEnvironmentVariable("PLAYER_PROVIDER_BASE") + QLatin1Char('/') + provider;
    return QStringLiteral("https://%1.provider.plex.tv").arg(provider);
}

QNetworkRequest PlexApi::providerRequest(const QString &provider, const QString &path, const QVariantMap &params) const {
    QUrl url(path.startsWith(QLatin1String("http")) ? path : providerBase(provider) + path);
    QUrlQuery q(url);
    for (auto it = params.begin(); it != params.end(); ++it) q.addQueryItem(it.key(), it.value().toString());
    url.setQuery(q);
    QNetworkRequest r(url);
    addClientHeaders(r);
    r.setRawHeader("X-Plex-Token", m_userToken.toUtf8());
    return r;
}

void PlexApi::providerGet(const QString &provider, const QString &path, const QVariantMap &params, const QJSValue &callback) {
    if (m_userToken.isEmpty()) return;
    deliver(m_nam->get(providerRequest(provider, path, params)), callback);
}

void PlexApi::providerSend(const QString &verb, const QString &provider, const QString &path, const QVariantMap &params,
                           const QJSValue &callback) {
    if (m_userToken.isEmpty()) return;
    deliver(m_nam->sendCustomRequest(providerRequest(provider, path, params), verb.toUtf8()), callback);
}

QString PlexApi::providerMediaUrl(const QString &provider, const QString &path) const {
    QUrl url(path.startsWith(QLatin1String("http")) ? path : providerBase(provider) + path);
    QUrlQuery q(url);
    q.addQueryItem(QStringLiteral("X-Plex-Token"), m_userToken);
    q.addQueryItem(QStringLiteral("X-Plex-Client-Identifier"), m_clientId);
    url.setQuery(q);
    return url.toString(QUrl::FullyEncoded);
}

QVariantMap PlexApi::providerPlaybackHeaders() const {
    QVariantMap h = playbackHeaders();
    h.insert(QStringLiteral("X-Plex-Token"), m_userToken);
    return h;
}

namespace {
// KEY="value",KEY=value,... from an HLS tag
QMap<QString, QString> hlsAttributes(const QString &line) {
    QMap<QString, QString> a;
    const int colon = line.indexOf(QLatin1Char(':'));
    const QString s = line.mid(colon + 1);
    int i = 0;
    while (i < s.size()) {
        const int eq = s.indexOf(QLatin1Char('='), i);
        if (eq < 0) break;
        const QString key = s.mid(i, eq - i).trimmed();
        QString value;
        int next;
        if (eq + 1 < s.size() && s.at(eq + 1) == QLatin1Char('"')) {
            const int close = s.indexOf(QLatin1Char('"'), eq + 2);
            value = s.mid(eq + 2, close - eq - 2);
            next = s.indexOf(QLatin1Char(','), close);
        } else {
            next = s.indexOf(QLatin1Char(','), eq);
            value = s.mid(eq + 1, next < 0 ? -1 : next - eq - 1);
        }
        a.insert(key, value);
        if (next < 0) break;
        i = next + 1;
    }
    return a;
}
} // namespace

bool PlexApi::openInBrowser(const QString &url) {
    // Firefox from Flathub (SteamOS's usual browser), in kiosk mode so it fills the TV; otherwise the default browser
    if (!QStandardPaths::findExecutable(QStringLiteral("flatpak")).isEmpty()) {
        QProcess probe;
        probe.start(QStringLiteral("flatpak"), {QStringLiteral("info"), QStringLiteral("org.mozilla.firefox")});
        if (probe.waitForFinished(5000) && probe.exitCode() == 0)
            return QProcess::startDetached(QStringLiteral("flatpak"),
                                           {QStringLiteral("run"), QStringLiteral("org.mozilla.firefox"), QStringLiteral("--kiosk"), url});
    }
    return QProcess::startDetached(QStringLiteral("xdg-open"), {url});
}

void PlexApi::resolveHls(const QString &url, int maxHeight, const QJSValue &callback) {
    QNetworkRequest r{QUrl(url)};
    addClientHeaders(r);
    r.setRawHeader("X-Plex-Token", m_userToken.toUtf8());
    QNetworkReply *reply = m_nam->get(r);
    connect(reply, &QNetworkReply::finished, this, [this, reply, callback, maxHeight, url]() mutable {
        reply->deleteLater();
        if (!callback.isCallable() || !m_engine) return;
        const QUrl base = reply->url();
        const QString text = QString::fromUtf8(reply->readAll());
        if (reply->error() != QNetworkReply::NoError || !text.startsWith(QLatin1String("#EXTM3U"))) {
            callback.call({QJSValue(QJSValue::NullValue), QJSValue(reply->errorString())});
            return;
        }
        // a relative address in the playlist is relative to the playlist; on the same host it keeps the sign-in
        auto resolve = [&](const QString &u) {
            QUrl out = base.resolved(QUrl(u));
            if (out.host() == base.host() && !out.hasQuery() && base.hasQuery()) out.setQuery(base.query());
            return out.toString(QUrl::FullyEncoded);
        };
        struct Variant { qint64 bandwidth = 0; int height = 0; QString audioGroup; QString uri; };
        QList<Variant> variants;
        QVariantList audio, subs;
        QMap<QString, QVariantList> audioByGroup;
        const QStringList lines = text.split(QLatin1Char('\n'));
        for (int i = 0; i < lines.size(); ++i) {
            const QString line = lines[i].trimmed();
            if (line.startsWith(QLatin1String("#EXT-X-STREAM-INF"))) {
                const auto a = hlsAttributes(line);
                Variant v;
                v.bandwidth = a.value(QStringLiteral("BANDWIDTH")).toLongLong();
                v.height = a.value(QStringLiteral("RESOLUTION")).section(QLatin1Char('x'), 1).toInt();
                v.audioGroup = a.value(QStringLiteral("AUDIO"));
                for (int j = i + 1; j < lines.size(); ++j) {
                    const QString u = lines[j].trimmed();
                    if (!u.isEmpty() && !u.startsWith(QLatin1Char('#'))) { v.uri = resolve(u); i = j; break; }
                }
                if (!v.uri.isEmpty()) variants.append(v);
            } else if (line.startsWith(QLatin1String("#EXT-X-MEDIA"))) {
                const auto a = hlsAttributes(line);
                if (!a.contains(QStringLiteral("URI"))) continue;
                QVariantMap m{{QStringLiteral("url"), resolve(a.value(QStringLiteral("URI")))},
                              {QStringLiteral("lang"), a.value(QStringLiteral("LANGUAGE"))},
                              {QStringLiteral("name"), a.value(QStringLiteral("NAME"))},
                              {QStringLiteral("default"), a.value(QStringLiteral("DEFAULT")) == QLatin1String("YES")}};
                const QString type = a.value(QStringLiteral("TYPE"));
                if (type == QLatin1String("AUDIO")) audioByGroup[a.value(QStringLiteral("GROUP-ID"))].append(m);
                else if (type == QLatin1String("SUBTITLES")) {
                    // Plex's subtitle playlists carry the plain WebVTT file in url=; play that directly
                    const QUrl su(m.value(QStringLiteral("url")).toString());
                    const QString direct = QUrlQuery(su).queryItemValue(QStringLiteral("url"), QUrl::FullyDecoded);
                    if (!direct.isEmpty()) m.insert(QStringLiteral("url"), direct);
                    subs.append(m);
                }
            }
        }
        QVariantMap result;
        if (variants.isEmpty()) {           // not a master playlist: play it as it is
            result.insert(QStringLiteral("video"), url);
        } else {
            // the best quality that fits the screen (or the smallest, if none does)
            const Variant *best = nullptr;
            for (const Variant &v : variants)
                if ((maxHeight <= 0 || v.height <= maxHeight) && (!best || v.bandwidth > best->bandwidth)) best = &v;
            if (!best) for (const Variant &v : variants) if (!best || v.height < best->height) best = &v;
            result.insert(QStringLiteral("video"), best->uri);
            audio = audioByGroup.value(best->audioGroup);
            result.insert(QStringLiteral("height"), best->height);
        }
        result.insert(QStringLiteral("audio"), audio);
        result.insert(QStringLiteral("subtitles"), subs);
        callback.call({m_engine->toScriptValue(result), QJSValue(QJSValue::NullValue)});
    });
}

QString PlexApi::mediaUrl(const QString &path) const {
    if (path.isEmpty() || m_baseUrl.isEmpty()) return {};
    QUrl url(m_baseUrl + path);
    QUrlQuery q(url);
    q.addQueryItem(QStringLiteral("X-Plex-Token"), m_serverToken);
    url.setQuery(q);
    return url.toString(QUrl::FullyEncoded);
}

QVariantMap PlexApi::playbackHeaders() const {
    return {{QStringLiteral("X-Plex-Client-Identifier"), m_clientId},
            {QStringLiteral("X-Plex-Product"), QString::fromLatin1(AppInfo::name)},
            {QStringLiteral("X-Plex-Platform"), QStringLiteral("Linux")}};
}

QString PlexApi::newSessionId() const { return QUuid::createUuid().toString(QUuid::WithoutBraces); }

QUrlQuery PlexApi::transcodeQuery(const QString &ratingKey, int mediaIndex, double offsetSeconds, int maxKbps,
                                  const QString &resolution, const QString &session) const {
    // The server is told what this player takes (HLS, MPEG-TS, H.264, AAC/AC3/E-AC3, WebVTT) and the bitrate cap;
    // "Generic" is the client platform it accepts for clients it doesn't know.
    const QString extra =
        QStringLiteral("add-limitation(scope=videoCodec&scopeName=*&type=upperBound&name=video.bitrate&value=%1&replace=true)"
                       "+add-transcode-target(type=videoProfile&context=streaming&protocol=hls&container=mpegts&videoCodec=h264"
                       "&audioCodec=aac,ac3,eac3,mp3)"
                       "+add-transcode-target(type=subtitleProfile&context=streaming&protocol=hls&container=webvtt&subtitleCodec=webvtt)")
            .arg(maxKbps);
    QUrlQuery q;
    auto add = [&q](const QString &k, const QString &v) {
        q.addQueryItem(k, QString::fromUtf8(QUrl::toPercentEncoding(v)));
    };
    add(QStringLiteral("hasMDE"), QStringLiteral("1"));
    add(QStringLiteral("path"), QStringLiteral("/library/metadata/") + ratingKey);
    add(QStringLiteral("mediaIndex"), QString::number(mediaIndex));
    add(QStringLiteral("partIndex"), QStringLiteral("0"));
    add(QStringLiteral("protocol"), QStringLiteral("hls"));
    add(QStringLiteral("fastSeek"), QStringLiteral("1"));
    add(QStringLiteral("directPlay"), QStringLiteral("0"));
    add(QStringLiteral("directStream"), QStringLiteral("1"));
    add(QStringLiteral("directStreamAudio"), QStringLiteral("1"));
    add(QStringLiteral("subtitleSize"), QStringLiteral("100"));
    add(QStringLiteral("subtitles"), QStringLiteral("auto"));
    add(QStringLiteral("audioBoost"), QStringLiteral("100"));
    add(QStringLiteral("location"), m_serverLocal ? QStringLiteral("lan") : QStringLiteral("wan"));
    if (!resolution.isEmpty()) add(QStringLiteral("videoResolution"), resolution);
    add(QStringLiteral("videoQuality"), QStringLiteral("100"));
    add(QStringLiteral("offset"), QString::number(offsetSeconds, 'f', 0));
    add(QStringLiteral("session"), session);
    add(QStringLiteral("X-Plex-Session-Identifier"), session);
    add(QStringLiteral("X-Plex-Client-Identifier"), m_clientId);
    add(QStringLiteral("X-Plex-Product"), QString::fromLatin1(AppInfo::name));
    add(QStringLiteral("X-Plex-Platform"), QStringLiteral("Generic"));
    add(QStringLiteral("X-Plex-Client-Profile-Name"), QStringLiteral("Generic"));
    add(QStringLiteral("X-Plex-Client-Profile-Extra"), extra);
    add(QStringLiteral("X-Plex-Token"), m_serverToken);
    return q;
}

void PlexApi::startTranscode(const QString &ratingKey, int mediaIndex, double offsetSeconds, int maxKbps,
                             const QString &resolution, const QString &session, const QJSValue &callback) {
    // ask the server's decision first (as Plex's own apps do), then hand back the stream to play
    const QUrlQuery q = transcodeQuery(ratingKey, mediaIndex, offsetSeconds, maxKbps, resolution, session);
    QUrl decision(m_baseUrl + QStringLiteral("/video/:/transcode/universal/decision"));
    decision.setQuery(q);
    QUrl start(m_baseUrl + QStringLiteral("/video/:/transcode/universal/start.m3u8"));
    start.setQuery(q);
    QNetworkRequest r(decision);
    addClientHeaders(r);
    QNetworkReply *reply = m_nam->get(r);
    connect(reply, &QNetworkReply::finished, this, [this, reply, callback, start]() mutable {
        reply->deleteLater();
        const QJsonObject mc = QJsonDocument::fromJson(reply->readAll()).object().value(QStringLiteral("MediaContainer")).toObject();
        const int code = mc.value(QStringLiteral("generalDecisionCode")).toInt();
        QString error;
        if (reply->error() != QNetworkReply::NoError) error = reply->errorString();
        else if (code >= 2000) error = mc.value(QStringLiteral("generalDecisionText")).toString();
        if (!callback.isCallable() || !m_engine) return;
        callback.call({QJSValue(error.isEmpty() ? start.toString(QUrl::FullyEncoded) : QString()),
                       error.isEmpty() ? QJSValue(QJSValue::NullValue) : QJSValue(error)});
    });
}

void PlexApi::stopTranscode(const QString &session) {
    if (m_baseUrl.isEmpty() || session.isEmpty()) return;
    QNetworkReply *reply = m_nam->get(serverRequest(QStringLiteral("/video/:/transcode/universal/stop"), {{QStringLiteral("session"), session}}));
    connect(reply, &QNetworkReply::finished, reply, &QObject::deleteLater);
}

void PlexApi::timeline(const QVariantMap &item, const QString &state, double timeMs, double durationMs) {
    if (m_baseUrl.isEmpty()) return;
    QVariantMap p{{QStringLiteral("ratingKey"), item.value(QStringLiteral("ratingKey"))},
                  {QStringLiteral("key"), item.value(QStringLiteral("key"))},
                  {QStringLiteral("state"), state},
                  {QStringLiteral("time"), qint64(timeMs)},
                  {QStringLiteral("duration"), qint64(durationMs)},
                  {QStringLiteral("identifier"), QStringLiteral("com.plexapp.plugins.library")}};
    QNetworkReply *reply = m_nam->get(serverRequest(QStringLiteral("/:/timeline"), p));
    connect(reply, &QNetworkReply::finished, reply, &QObject::deleteLater);
}

void PlexApi::setWatched(const QString &ratingKey, bool watched, const QJSValue &callback) {
    send(QStringLiteral("GET"), watched ? QStringLiteral("/:/scrobble") : QStringLiteral("/:/unscrobble"),
         {{QStringLiteral("key"), ratingKey}, {QStringLiteral("identifier"), QStringLiteral("com.plexapp.plugins.library")}},
         callback);
}

void PlexApi::selectStreams(const QString &partId, const QVariant &audioId, const QVariant &subtitleId) {
    QVariantMap p{{QStringLiteral("allParts"), 1}};
    if (audioId.isValid() && !audioId.isNull()) p.insert(QStringLiteral("audioStreamID"), audioId);
    if (subtitleId.isValid()) p.insert(QStringLiteral("subtitleStreamID"), subtitleId.isNull() ? QVariant(0) : subtitleId);
    send(QStringLiteral("PUT"), QStringLiteral("/library/parts/") + partId, p, QJSValue());
}
