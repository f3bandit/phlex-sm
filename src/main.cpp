// A Plex client made for the Steam Machine: the TV and a controller first.
#include "appinfo.h"
#include "gamepad.h"
#include "imagecache.h"
#include "plexapi.h"
#include "screensaver.h"
#include "protectedplayer.h"
#include "updater.h"

#include <QFontDatabase>
#include <QGuiApplication>
#include <QNetworkAccessManager>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QDirIterator>

int main(int argc, char *argv[]) {
    // mpv draws with OpenGL into the scene, so Qt Quick has to run on OpenGL too.
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
    QGuiApplication::setOrganizationName(QString::fromLatin1(AppInfo::org));
    QGuiApplication::setApplicationName(QString::fromLatin1(AppInfo::name));
    QGuiApplication::setApplicationVersion(QStringLiteral(APP_VERSION));
    QGuiApplication::setDesktopFileName(QString::fromLatin1(AppInfo::appId));
    QGuiApplication app(argc, argv);
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    QDirIterator fonts(QStringLiteral(":/qt/qml/Player/assets/fonts"), {QStringLiteral("*.ttf"), QStringLiteral("*.otf")});
    while (fonts.hasNext()) QFontDatabase::addApplicationFont(fonts.next());

    QNetworkAccessManager nam;
    PlexApi plex(&nam);
    Gamepad gamepad;
    ImageCacheFactory imageCache;

    // made before the engine so they outlive it: QML still refers to them while it shuts down
    ScreenSaverInhibitor screensaver;
    ProtectedPlayer protectedPlayer;
    Updater updater(&nam);

    QQmlApplicationEngine engine;
    engine.setNetworkAccessManagerFactory(&imageCache);
    engine.rootContext()->setContextProperty(QStringLiteral("updater"), &updater);
    engine.rootContext()->setContextProperty(QStringLiteral("protectedPlayer"), &protectedPlayer);
    engine.rootContext()->setContextProperty(QStringLiteral("screensaver"), &screensaver);
    plex.setEngine(&engine);
    engine.rootContext()->setContextProperty(QStringLiteral("plex"), &plex);
    engine.rootContext()->setContextProperty(QStringLiteral("gamepad"), &gamepad);
    engine.rootContext()->setContextProperty(QStringLiteral("appName"), QString::fromLatin1(AppInfo::name));
    engine.rootContext()->setContextProperty(QStringLiteral("appVersion"), QStringLiteral(APP_VERSION));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); },
                     Qt::QueuedConnection);
    engine.loadFromModule("Player", "Main");
    return app.exec();
}
