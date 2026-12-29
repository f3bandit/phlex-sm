// Talking to Plex: plex.tv (sign-in with a link code, the account's servers) and the chosen Plex Media Server
// (libraries, metadata, playback reporting). Everything is asynchronous; QML passes a callback.
#pragma once

#include <QJSValue>
#include <QJSEngine>
#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QUrlQuery>
#include <QVariant>

class PlexApi : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool signedIn READ signedIn NOTIFY signedInChanged)
    Q_PROPERTY(QString linkCode READ linkCode NOTIFY linkCodeChanged)
    Q_PROPERTY(QString userName READ userName NOTIFY userChanged)
    Q_PROPERTY(QString userThumb READ userThumb NOTIFY userChanged)
    Q_PROPERTY(QVariantList servers READ servers NOTIFY serversChanged)
    Q_PROPERTY(QString serverName READ serverName NOTIFY serverChanged)
    Q_PROPERTY(QString serverId READ serverId NOTIFY serverChanged)
    Q_PROPERTY(bool serverReady READ serverReady NOTIFY serverChanged)
    Q_PROPERTY(bool serverLocal READ serverLocal NOTIFY serverChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(QString clientId READ clientId CONSTANT)
    Q_PROPERTY(QVariantList homeUsers READ homeUsers NOTIFY homeUsersChanged)
    Q_PROPERTY(bool choosingUser READ choosingUser NOTIFY homeUsersChanged)
    Q_PROPERTY(QString userUuid READ userUuid NOTIFY userChanged)
    Q_PROPERTY(bool askUserAtStart READ askUserAtStart WRITE setAskUserAtStart NOTIFY askUserAtStartChanged)

public:
    explicit PlexApi(QNetworkAccessManager *nam, QObject *parent = nullptr);

    bool signedIn() const { return !m_accountToken.isEmpty(); }
    QString linkCode() const { return m_linkCode; }
    QString userName() const { return m_userName; }
    QString userThumb() const { return m_userThumb; }
    QVariantList servers() const { return m_servers; }
    QString serverName() const { return m_serverName; }
    QString serverId() const { return m_serverId; }
    bool serverReady() const { return !m_baseUrl.isEmpty(); }
    bool serverLocal() const { return m_serverLocal; }
    QString status() const { return m_status; }
    QString clientId() const { return m_clientId; }
    QVariantList homeUsers() const { return m_homeUsers; }
    bool choosingUser() const { return m_choosingUser; }
    QString userUuid() const { return m_userUuid; }
    bool askUserAtStart() const;
    void setAskUserAtStart(bool on);

    // sign-in
    void setEngine(QJSEngine *e) { m_engine = e; }

    Q_INVOKABLE void startLink();               // shows a code for plex.tv/link and waits for it
    Q_INVOKABLE void cancelLink();
    Q_INVOKABLE void signOut();
    Q_INVOKABLE void refreshServers();
    // Plex Home: who's watching
    Q_INVOKABLE void loadHomeUsers();
    Q_INVOKABLE void chooseUser();                              // show the picker again
    Q_INVOKABLE void switchUser(const QString &uuid, const QString &pin);
    Q_INVOKABLE void chooseServer(const QString &machineId);

    // the server
    Q_INVOKABLE void get(const QString &path, const QVariantMap &params, const QJSValue &callback);
    Q_INVOKABLE void send(const QString &verb, const QString &path, const QVariantMap &params, const QJSValue &callback);
    Q_INVOKABLE QString imageUrl(const QString &path, int width, int height) const;
    Q_INVOKABLE QString mediaUrl(const QString &path) const;            // a part, a subtitle stream...
    Q_INVOKABLE QVariantMap playbackHeaders() const;
    Q_INVOKABLE QString newSessionId() const;
    // the server converts a title to HLS at a bitrate; callback(url, error)
    Q_INVOKABLE void startTranscode(const QString &ratingKey, int mediaIndex, double offsetSeconds, int maxKbps,
                                    const QString &resolution, const QString &session, const QJSValue &callback);
    Q_INVOKABLE void stopTranscode(const QString &session);
    Q_INVOKABLE void timeline(const QVariantMap &item, const QString &state, double timeMs, double durationMs);
    Q_INVOKABLE void setWatched(const QString &ratingKey, bool watched, const QJSValue &callback);
    // Plex's own online services, as the signed-in user: "discover" (Discover, watchlist), "vod" (Movies & Shows),
    // "epg" (Live TV). Same callback style as get().
    Q_INVOKABLE void providerGet(const QString &provider, const QString &path, const QVariantMap &params, const QJSValue &callback);
    Q_INVOKABLE void providerSend(const QString &verb, const QString &provider, const QString &path, const QVariantMap &params,
                                  const QJSValue &callback);
    Q_INVOKABLE QString providerMediaUrl(const QString &provider, const QString &path) const;
    Q_INVOKABLE QVariantMap providerPlaybackHeaders() const;
    // Reads an HLS master playlist and picks one quality level, as HLS players do:
    // callback({ video, audio: [{url, lang, name, default}], subtitles: [{url, lang, name}] }, error)
    // opens a page in Firefox (full screen), for titles protected with DRM that only a browser can play
    Q_INVOKABLE bool openInBrowser(const QString &url);
    Q_INVOKABLE void resolveHls(const QString &url, int maxHeight, const QJSValue &callback);
    Q_INVOKABLE void selectStreams(const QString &partId, const QVariant &audioId, const QVariant &subtitleId);

signals:
    void signedInChanged();
    void linkCodeChanged();
    void userChanged();
    void serversChanged();
    void serverChanged();
    void statusChanged();
    void linkExpired();
    void homeUsersChanged();
    void askUserAtStartChanged();
    void switchFailed(const QString &message);

private:
    QJSEngine *m_engine = nullptr;
    QNetworkRequest plexTvRequest(const QString &path) const;
    QNetworkRequest accountRequest(const QString &path) const;   // as the account owner, for Plex Home
    void startAs(const QString &token);
    void clearServer();
    QUrlQuery transcodeQuery(const QString &ratingKey, int mediaIndex, double offsetSeconds, int maxKbps,
                             const QString &resolution, const QString &session) const;
    QString providerBase(const QString &provider) const;
    QNetworkRequest providerRequest(const QString &provider, const QString &path, const QVariantMap &params) const;
    QNetworkRequest serverRequest(const QString &path, const QVariantMap &params) const;
    void addClientHeaders(QNetworkRequest &r) const;
    void pollPin();
    void loadUser();
    void tryConnections(const QVariantMap &server);
    void setStatus(const QString &s);
    void deliver(QNetworkReply *reply, QJSValue callback);

    QNetworkAccessManager *m_nam;
    QString m_clientId, m_accountToken, m_userToken, m_userName, m_userThumb, m_userUuid;
    QVariantList m_homeUsers;
    bool m_choosingUser = false;
    QString m_linkCode;
    qint64 m_pinId = 0;
    QTimer m_pinTimer;
    QVariantList m_servers;
    QString m_serverId, m_serverName, m_baseUrl, m_serverToken;
    bool m_serverLocal = false;
    QString m_status;
    int m_connectGeneration = 0;
};
