// The video player: mpv drawing into the Qt Quick scene through mpv's OpenGL render API.
#pragma once

#include <QQuickFramebufferObject>
#include <QVariant>
#include <mpv/client.h>
#include <mpv/render_gl.h>

class MpvItem : public QQuickFramebufferObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(bool buffering READ buffering NOTIFY bufferingChanged)
    Q_PROPERTY(QVariantList tracks READ tracks NOTIFY tracksChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)

public:
    explicit MpvItem(QQuickItem *parent = nullptr);
    ~MpvItem() override;

    Renderer *createRenderer() const override;

    double position() const { return m_position; }
    double duration() const { return m_duration; }
    bool paused() const { return m_paused; }
    bool buffering() const { return m_buffering; }
    QVariantList tracks() const { return m_tracks; }
    double volume() const { return m_volume; }
    void setPaused(bool p);
    void setVolume(double v);

    Q_INVOKABLE void load(const QString &url, double startSeconds, const QVariantMap &headers);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void seek(double seconds);           // absolute
    Q_INVOKABLE void seekBy(double seconds);         // relative
    Q_INVOKABLE void setTrack(const QString &type, const QVariant &id);   // "aid"/"sid", id or "no"
    Q_INVOKABLE void addSubtitle(const QString &url, const QString &title, const QString &lang);
    Q_INVOKABLE void command(const QVariantList &args);
    Q_INVOKABLE QVariant getProperty(const QString &name) const;
    Q_INVOKABLE void setMpvProperty(const QString &name, const QVariant &value);

    mpv_handle *handle() const { return m_mpv; }
    mpv_render_context *&renderContext() { return m_render; }

signals:
    void positionChanged();
    void durationChanged();
    void pausedChanged();
    void bufferingChanged();
    void tracksChanged();
    void volumeChanged();
    void fileLoaded();
    void endOfFile(const QString &reason);         // "eof", "stop", "error"
    void playbackError(const QString &message);
    void requestUpdate();

private slots:
    void onMpvEvents();
    void doUpdate();

private:
    void handleEvent(mpv_event *event);
    void readTracks();

    mpv_handle *m_mpv = nullptr;
    mpv_render_context *m_render = nullptr;
    double m_position = 0, m_duration = 0, m_volume = 100;
    bool m_paused = false, m_buffering = false;
    QVariantList m_tracks;
};
