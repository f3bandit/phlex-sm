#include "mpvitem.h"

#include <QQuickOpenGLUtils>

#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickWindow>
#include <clocale>
#include <stdexcept>

namespace {

// QVariant <-> mpv_node, for commands and properties.
struct NodeBuilder {
    mpv_node node{};
    explicit NodeBuilder(const QVariant &v) { set(&node, v); }
    ~NodeBuilder() { free(&node); }

    static void set(mpv_node *dst, const QVariant &v) {
        switch (v.typeId()) {
        case QMetaType::Bool:
            dst->format = MPV_FORMAT_FLAG;
            dst->u.flag = v.toBool();
            break;
        case QMetaType::Int:
        case QMetaType::LongLong:
        case QMetaType::UInt:
            dst->format = MPV_FORMAT_INT64;
            dst->u.int64 = v.toLongLong();
            break;
        case QMetaType::Double:
            dst->format = MPV_FORMAT_DOUBLE;
            dst->u.double_ = v.toDouble();
            break;
        case QMetaType::QVariantList:
        case QMetaType::QStringList: {
            const QVariantList list = v.toList();
            auto *l = new mpv_node_list{};
            l->num = int(list.size());
            l->values = new mpv_node[list.size()]{};
            for (int i = 0; i < list.size(); ++i) set(&l->values[i], list[i]);
            dst->format = MPV_FORMAT_NODE_ARRAY;
            dst->u.list = l;
            break;
        }
        case QMetaType::QVariantMap: {
            const QVariantMap map = v.toMap();
            auto *l = new mpv_node_list{};
            l->num = int(map.size());
            l->values = new mpv_node[map.size()]{};
            l->keys = new char *[map.size()];
            int i = 0;
            for (auto it = map.begin(); it != map.end(); ++it, ++i) {
                l->keys[i] = qstrdup(it.key().toUtf8().constData());
                set(&l->values[i], it.value());
            }
            dst->format = MPV_FORMAT_NODE_MAP;
            dst->u.list = l;
            break;
        }
        default:
            dst->format = MPV_FORMAT_STRING;
            dst->u.string = qstrdup(v.toString().toUtf8().constData());
        }
    }
    static void free(mpv_node *n) {
        switch (n->format) {
        case MPV_FORMAT_STRING:
            delete[] n->u.string;
            break;
        case MPV_FORMAT_NODE_ARRAY:
        case MPV_FORMAT_NODE_MAP: {
            mpv_node_list *l = n->u.list;
            for (int i = 0; i < l->num; ++i) {
                free(&l->values[i]);
                if (l->keys) delete[] l->keys[i];
            }
            delete[] l->values;
            delete[] l->keys;
            delete l;
            break;
        }
        default:
            break;
        }
        n->format = MPV_FORMAT_NONE;
    }
};

QVariant fromNode(const mpv_node *n) {
    switch (n->format) {
    case MPV_FORMAT_STRING: return QString::fromUtf8(n->u.string);
    case MPV_FORMAT_FLAG: return bool(n->u.flag);
    case MPV_FORMAT_INT64: return qlonglong(n->u.int64);
    case MPV_FORMAT_DOUBLE: return n->u.double_;
    case MPV_FORMAT_NODE_ARRAY: {
        QVariantList list;
        for (int i = 0; i < n->u.list->num; ++i) list.append(fromNode(&n->u.list->values[i]));
        return list;
    }
    case MPV_FORMAT_NODE_MAP: {
        QVariantMap map;
        for (int i = 0; i < n->u.list->num; ++i)
            map.insert(QString::fromUtf8(n->u.list->keys[i]), fromNode(&n->u.list->values[i]));
        return map;
    }
    default: return {};
    }
}

void *getProcAddress(void *, const char *name) {
    QOpenGLContext *ctx = QOpenGLContext::currentContext();
    return ctx ? reinterpret_cast<void *>(ctx->getProcAddress(QByteArray(name))) : nullptr;
}

void onMpvWakeup(void *ctx) {
    QMetaObject::invokeMethod(static_cast<MpvItem *>(ctx), "onMpvEvents", Qt::QueuedConnection);
}

void onRenderUpdate(void *ctx) {
    emit static_cast<MpvItem *>(ctx)->requestUpdate();
}

class MpvRenderer : public QQuickFramebufferObject::Renderer {
public:
    explicit MpvRenderer(MpvItem *item) : m_item(item) {}
    ~MpvRenderer() override {
        if (m_item->renderContext()) mpv_render_context_free(m_item->renderContext());
        m_item->renderContext() = nullptr;
    }

    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override {
        if (!m_item->renderContext()) {
            mpv_opengl_init_params gl{getProcAddress, nullptr};
            mpv_render_param params[] = {
                {MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL)},
                {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &gl},
                {MPV_RENDER_PARAM_INVALID, nullptr}};
            if (mpv_render_context_create(&m_item->renderContext(), m_item->handle(), params) < 0)
                qWarning("mpv: could not create the OpenGL render context");
            else
                mpv_render_context_set_update_callback(m_item->renderContext(), onRenderUpdate, m_item);
        }
        return QQuickFramebufferObject::Renderer::createFramebufferObject(size);
    }

    void render() override {
        if (!m_item->renderContext()) return;
        QOpenGLFramebufferObject *fbo = framebufferObject();
        mpv_opengl_fbo mfbo{int(fbo->handle()), fbo->width(), fbo->height(), 0};
        int flip = 0;
        mpv_render_param params[] = {
            {MPV_RENDER_PARAM_OPENGL_FBO, &mfbo},
            {MPV_RENDER_PARAM_FLIP_Y, &flip},
            {MPV_RENDER_PARAM_INVALID, nullptr}};
        mpv_render_context_render(m_item->renderContext(), params);
        QQuickOpenGLUtils::resetOpenGLState();   // mpv leaves GL state that the scene graph does not expect
    }

private:
    MpvItem *m_item;
};

} // namespace

MpvItem::MpvItem(QQuickItem *parent) : QQuickFramebufferObject(parent) {
    std::setlocale(LC_NUMERIC, "C");   // mpv needs it
    m_mpv = mpv_create();
    if (!m_mpv) throw std::runtime_error("could not create mpv");

    mpv_set_option_string(m_mpv, "vo", "libmpv");
    mpv_set_option_string(m_mpv, "hwdec", "auto-safe");       // VA-API on the Steam Machine's AMD GPU
    mpv_set_option_string(m_mpv, "keep-open", "yes");
    mpv_set_option_string(m_mpv, "idle", "yes");
    mpv_set_option_string(m_mpv, "input-default-bindings", "no");
    mpv_set_option_string(m_mpv, "osc", "no");
    mpv_set_option_string(m_mpv, "cache", "yes");
    mpv_set_option_string(m_mpv, "demuxer-max-bytes", "150MiB");
    mpv_set_option_string(m_mpv, "sub-font-size", "46");
    mpv_set_option_string(m_mpv, "sub-border-size", "2.5");
    mpv_set_option_string(m_mpv, "audio-client-name", "Phlex-SM");
    // PLAYER_MPV_LOG=v (or debug...) prints mpv's log, for troubleshooting playback
    const QByteArray log = qgetenv("PLAYER_MPV_LOG");
    mpv_set_option_string(m_mpv, "terminal", log.isEmpty() ? "no" : "yes");
    mpv_set_option_string(m_mpv, "msg-level", log.isEmpty() ? "all=warn" : ("all=" + log).constData());

    if (mpv_initialize(m_mpv) < 0) throw std::runtime_error("could not initialize mpv");

    mpv_observe_property(m_mpv, 0, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "paused-for-cache", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "track-list", MPV_FORMAT_NODE);
    mpv_observe_property(m_mpv, 0, "volume", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "eof-reached", MPV_FORMAT_FLAG);   // keep-open holds the last frame, so the end is seen here
    mpv_set_wakeup_callback(m_mpv, onMpvWakeup, this);

    connect(this, &MpvItem::requestUpdate, this, &MpvItem::doUpdate, Qt::QueuedConnection);
}

MpvItem::~MpvItem() {
    // The render context is freed by the renderer on the scene graph thread; then the core can go.
    if (m_mpv) mpv_terminate_destroy(m_mpv);
}

QQuickFramebufferObject::Renderer *MpvItem::createRenderer() const {
    window()->setPersistentGraphics(true);
    window()->setPersistentSceneGraph(true);
    return new MpvRenderer(const_cast<MpvItem *>(this));
}

void MpvItem::doUpdate() { update(); }

void MpvItem::onMpvEvents() {
    while (m_mpv) {
        mpv_event *ev = mpv_wait_event(m_mpv, 0);
        if (ev->event_id == MPV_EVENT_NONE) break;
        handleEvent(ev);
    }
}

void MpvItem::handleEvent(mpv_event *ev) {
    switch (ev->event_id) {
    case MPV_EVENT_PROPERTY_CHANGE: {
        auto *p = static_cast<mpv_event_property *>(ev->data);
        const QByteArray name(p->name);
        if (name == "time-pos") {
            m_position = p->format == MPV_FORMAT_DOUBLE ? *static_cast<double *>(p->data) : 0;
            emit positionChanged();
        } else if (name == "duration") {
            m_duration = p->format == MPV_FORMAT_DOUBLE ? *static_cast<double *>(p->data) : 0;
            emit durationChanged();
        } else if (name == "pause" && p->format == MPV_FORMAT_FLAG) {
            m_paused = *static_cast<int *>(p->data);
            emit pausedChanged();
        } else if (name == "eof-reached" && p->format == MPV_FORMAT_FLAG) {
            if (*static_cast<int *>(p->data)) emit endOfFile(QStringLiteral("eof"));
        } else if (name == "paused-for-cache" && p->format == MPV_FORMAT_FLAG) {
            m_buffering = *static_cast<int *>(p->data);
            emit bufferingChanged();
        } else if (name == "track-list") {
            readTracks();
        } else if (name == "volume" && p->format == MPV_FORMAT_DOUBLE) {
            m_volume = *static_cast<double *>(p->data);
            emit volumeChanged();
        }
        break;
    }
    case MPV_EVENT_FILE_LOADED:
        emit fileLoaded();
        break;
    case MPV_EVENT_END_FILE: {
        auto *e = static_cast<mpv_event_end_file *>(ev->data);
        if (e->reason == MPV_END_FILE_REASON_ERROR) {
            emit playbackError(QString::fromUtf8(mpv_error_string(e->error)));
            emit endOfFile(QStringLiteral("error"));
        } else if (e->reason == MPV_END_FILE_REASON_EOF) {
            emit endOfFile(QStringLiteral("eof"));
        } else if (e->reason == MPV_END_FILE_REASON_STOP || e->reason == MPV_END_FILE_REASON_QUIT) {
            emit endOfFile(QStringLiteral("stop"));
        }
        break;
    }
    default:
        break;
    }
}

void MpvItem::readTracks() {
    m_tracks = getProperty(QStringLiteral("track-list")).toList();
    emit tracksChanged();
}

void MpvItem::setPaused(bool p) { setMpvProperty(QStringLiteral("pause"), p); }

void MpvItem::setVolume(double v) { setMpvProperty(QStringLiteral("volume"), qBound(0.0, v, 130.0)); }

void MpvItem::load(const QString &url, double startSeconds, const QVariantMap &headers) {
    QStringList h;
    for (auto it = headers.begin(); it != headers.end(); ++it) h << it.key() + QStringLiteral(": ") + it.value().toString();
    setMpvProperty(QStringLiteral("http-header-fields"), h);
    // the start point is set as an option rather than passed to loadfile, whose argument list differs between mpv versions
    setMpvProperty(QStringLiteral("start"), startSeconds > 0 ? QString::number(startSeconds, 'f', 3) : QStringLiteral("none"));
    command({QStringLiteral("loadfile"), url, QStringLiteral("replace")});
    setPaused(false);
}

void MpvItem::stop() { command({QStringLiteral("stop")}); }

void MpvItem::seek(double seconds) {
    command({QStringLiteral("seek"), seconds, QStringLiteral("absolute+keyframes")});
}

void MpvItem::seekBy(double seconds) {
    command({QStringLiteral("seek"), seconds, QStringLiteral("relative+keyframes")});
}

void MpvItem::setTrack(const QString &type, const QVariant &id) { setMpvProperty(type, id); }

void MpvItem::addSubtitle(const QString &url, const QString &title, const QString &lang) {
    command({QStringLiteral("sub-add"), url, QStringLiteral("select"), title, lang});
}

void MpvItem::command(const QVariantList &args) {
    NodeBuilder n(args);
    mpv_node result{};
    if (mpv_command_node(m_mpv, &n.node, &result) >= 0) mpv_free_node_contents(&result);
}

QVariant MpvItem::getProperty(const QString &name) const {
    mpv_node node{};
    if (mpv_get_property(m_mpv, name.toUtf8().constData(), MPV_FORMAT_NODE, &node) < 0) return {};
    QVariant v = fromNode(&node);
    mpv_free_node_contents(&node);
    return v;
}

void MpvItem::setMpvProperty(const QString &name, const QVariant &value) {
    NodeBuilder n(value);
    mpv_set_property(m_mpv, name.toUtf8().constData(), MPV_FORMAT_NODE, &n.node);
}
