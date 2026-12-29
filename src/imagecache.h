// Posters and backdrops are kept on disk, so going back to a page or reopening the app doesn't fetch them again.
#pragma once

#include <QQmlNetworkAccessManagerFactory>

class ImageCacheFactory : public QQmlNetworkAccessManagerFactory {
public:
    QNetworkAccessManager *create(QObject *parent) override;
};
