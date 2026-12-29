#include "imagecache.h"

#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QStandardPaths>

QNetworkAccessManager *ImageCacheFactory::create(QObject *parent) {
    auto *nam = new QNetworkAccessManager(parent);
    auto *cache = new QNetworkDiskCache(nam);
    cache->setCacheDirectory(QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/images"));
    cache->setMaximumCacheSize(qint64(512) * 1024 * 1024);
    nam->setCache(cache);
    return nam;
}
