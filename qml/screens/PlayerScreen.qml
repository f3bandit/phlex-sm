// Full-screen playback of your server's videos (played directly, or converted by the server at a chosen quality),
// Plex's free Movies & Shows, and Live TV channels.
// Controls: A pause (or skip intro/credits while that button shows), Left/Right seek 10 s (hold to go faster),
// LB/RB chapter back/forward, LT/RT 10 minutes, Up/Down volume, Y the playback menu, X the info bar, B stop.
// Progress goes back to Plex every 10 s.
import QtQuick
import QtCore
import "Plex.js" as P

FocusScope {
    id: root
    visible: active
    property bool active: false
    property var item: ({})             // full metadata of what's playing
    property var part: null             // Media[mediaIndex].Part[0]
    property int mediaIndex: 0
    property string src: ""
    property bool live: false
    property bool osd: true
    property bool ended: false
    property var nextUp: null           // the next episode, for the countdown
    property int countdown: 0
    property bool statsShown: false
    property int hlsGeneration: 0

    // quality: 0 = original (direct play); otherwise the server converts to this bitrate
    property int qualityKbps: 0
    property double base: 0             // where a converted stream starts in the title (s)
    property string session: ""
    readonly property bool transcoding: qualityKbps > 0
    readonly property double position: base + mpv.position
    readonly property double duration: transcoding || live ? (item.duration || 0) / 1000 : mpv.duration
    property var markers: []            // intro / credits
    readonly property var activeMarker: {
        var t = position * 1000;
        return markers.find(m => t >= m.startTimeOffset && t < m.endTimeOffset - 1500) || null;
    }
    signal finished()


    // no screensaver while a video is playing (paused lets it come back, like the Plex apps)
    Binding { target: screensaver; property: "inhibited"; value: (root.active && !mpv.paused && root.countdown === 0) || protectedPlayer.running }

    readonly property var playback: Prefs.playback
    readonly property var qualities: [
        { kbps: 0, label: qsTr("Original"), res: "" },
        { kbps: 20000, label: qsTr("20 Mbps 1080p"), res: "1920x1080" },
        { kbps: 12000, label: qsTr("12 Mbps 1080p"), res: "1920x1080" },
        { kbps: 8000, label: qsTr("8 Mbps 1080p"), res: "1920x1080" },
        { kbps: 4000, label: qsTr("4 Mbps 720p"), res: "1280x720" },
        { kbps: 3000, label: qsTr("3 Mbps 720p"), res: "1280x720" },
        { kbps: 2000, label: qsTr("2 Mbps 720p"), res: "1280x720" },
        { kbps: 1500, label: qsTr("1.5 Mbps 480p"), res: "720x480" },
        { kbps: 720, label: qsTr("720 kbps"), res: "576x320" }
    ]

    function applyPlayerOptions() {
        mpv.setMpvProperty("sub-font-size", playback.subtitleSize);
        mpv.setMpvProperty("sub-color", playback.subtitleColor);
        mpv.setMpvProperty("sub-back-color", playback.subtitleBackground ? "#C0000000" : "#00000000");
        mpv.setMpvProperty("sub-border-style", playback.subtitleBackground ? "background-box" : "outline-and-shadow");
        mpv.setMpvProperty("sub-pos", playback.subtitlePosition);
        mpv.setMpvProperty("hwdec", playback.hardwareDecoding ? "auto-safe" : "no");
        mpv.setMpvProperty("audio-spdif", playback.passthrough ? "ac3,eac3,dts,dts-hd,truehd" : "");
        mpv.setMpvProperty("af", playback.nightMode ? "lavfi=[dynaudnorm=f=250:g=15]" : "");
        mpv.setMpvProperty("speed", 1.0);
        mpv.setMpvProperty("audio-delay", 0);
        mpv.setMpvProperty("sub-delay", 0);
    }

    function start(it, fromStart) {
        if (!it) return;
        if (session) { plex.stopTranscode(session); session = ""; }
        nextUp = null; countdown = 0; ended = false; statsShown = false; markers = [];
        src = it._src || "";
        live = !!it._live;
        mediaIndex = it._mediaIndex || 0;
        applyPlayerOptions();
        if (live) {
            item = it;
            part = null;
            qualityKbps = 0; base = 0;
            active = true;
            forceActiveFocus();
            mpv.setMpvProperty("audio-files", []);
            mpv.setMpvProperty("sub-files", []);
            mpv.load(Api.mediaUrl("epg", it._partKey), 0, Api.headers("epg"));
            showOsd();
            return;
        }
        if (!it.ratingKey) return;
        Api.get(src, "/library/metadata/" + it.ratingKey, { includeMarkers: 1, includeChapters: 1 }, function (data, err) {
            var m = Api.items(data, root.src)[0];
            if (err || !m || !m.Media || !m.Media.length) { Nav.toast(qsTr("Can't play this: %1").arg(err || qsTr("nothing to play"))); return; }
            if (P.isProtected(m)) {       // DRM: never to mpv (it can only show the scrambled picture)
                root.playProtected(m, fromStart ? 0 : (m.viewOffset || 0) / 1000);
                return;
            }
            root.item = m;
            if (root.mediaIndex >= m.Media.length) root.mediaIndex = 0;
            // Plex's services offer HLS and DASH; mpv plays the HLS one
            if (root.src) {
                var hls = m.Media.findIndex(x => x.protocol === "hls");
                if (hls >= 0) root.mediaIndex = hls;
            }
            root.part = m.Media[root.mediaIndex].Part[0];
            root.markers = (m.Marker || []).filter(x => x.type === "intro" || x.type === "credits");
            root.active = true;
            root.forceActiveFocus();
            var offset = fromStart ? 0 : (m.viewOffset || 0) / 1000;
            root.qualityKbps = root.src ? 0 : (plex.serverLocal ? playback.localQuality : playback.remoteQuality);
            root.openAt(offset);
            root.showOsd();
            root.findNext();
        });
    }
    // (re)open the stream at a point: directly, or as a stream the server converts
    function openAt(seconds) {
        if (!transcoding) {
            base = 0;
            if (src && part.key.indexOf(".m3u8") > 0) {
                // Plex's service: one quality level with its own audio, like an HLS player (mpv would open them all)
                var gen = ++hlsGeneration;
                plex.resolveHls(Api.mediaUrl(src, part.key), 1080, function (r, err) {
                    if (gen !== root.hlsGeneration || !root.active) return;
                    if (err || !r) { mpv.load(Api.mediaUrl(src, part.key), seconds, Api.headers(src)); return; }
                    mpv.setMpvProperty("audio-files", (r.audio || []).map(a => a.url));
                    mpv.setMpvProperty("sub-files", (r.subtitles || []).map(t => t.url));
                    mpv.load(r.video, seconds, Api.headers(src));
                });
                return;
            }
            mpv.setMpvProperty("audio-files", []);
            mpv.setMpvProperty("sub-files", []);
            mpv.load(Api.mediaUrl(src, part.key), seconds, Api.headers(src));
            return;
        }
        if (session) plex.stopTranscode(session);
        session = plex.newSessionId();
        base = seconds;
        var q = qualities.find(x => x.kbps === qualityKbps) || qualities[1];
        var s = session;
        plex.startTranscode(item.ratingKey, mediaIndex, seconds, qualityKbps, q.res, s, function (url, err) {
            if (s !== root.session || !root.active) return;
            if (err) {          // the server can't convert it: play the file as it is
                Nav.toast(qsTr("The server can't convert this (%1); playing the original").arg(err));
                root.qualityKbps = 0;
                root.openAt(seconds);
                return;
            }
            mpv.load(url, 0, plex.playbackHeaders());
        });
    }
    function seekTo(seconds) {
        // while the length isn't known yet only the start is a limit
        seconds = duration > 1 ? Math.max(0, Math.min(seconds, duration - 1)) : Math.max(0, seconds);
        if (transcoding && (seconds < base || seconds > base + mpv.duration + 30)) openAt(seconds);
        else mpv.seek(seconds - base);
    }

    // Widevine-protected titles play in the bundled protected player; it reports progress to Plex itself
    function playProtected(m, offset) {
        var dash = (m.Media || []).find(x => x.protocol === "dash" && x.Part && x.Part[0].license);
        if (!dash) { Nav.toast(qsTr("No playable stream for %1").arg(m.title)); return; }
        if (!protectedPlayer.available) {
            Nav.toast(qsTr("%1 is protected with DRM; opening it in Firefox").arg(m.title));
            plex.openInBrowser(P.webUrl(m));
            return;
        }
        if (root.active) root.stop();       // e.g. autoplay moved on to a protected episode
        var part = dash.Part[0];
        var ok = protectedPlayer.start({
            manifest: Api.mediaUrl(src, part.key),
            // X-Plex-DRM tells Plex's licence server which DRM the player speaks (Plex's own apps send it too)
            license: Api.mediaUrl(src, part.license) + "&X-Plex-DRM=widevine",
            headers: Api.headers(src),
            start: offset,
            duration: (m.duration || 0) / 1000,
            title: m.type === "episode" ? (m.grandparentTitle || m.title) : m.title,
            subtitle: m.type === "episode" ? P.episodeCode(m) + "   " + m.title : (m.year ? String(m.year) : ""),
            accent: String(Theme.accent), onAccent: String(Theme.onAccent),
            audioLanguage: (playback.preferredAudioLang || "").split("|")[0],
            subtitles: !!playback.preferredSubtitleLang,
            timeline: { url: Api.mediaUrl(src, "/timeline"), ratingKey: m.ratingKey, key: m.key, duration: m.duration || 0 }
        });
        if (ok) Nav.toast(qsTr("Starting the protected player…"));
    }

    function stop() {
        if (!active) return;
        report("stopped");
        mpv.stop();
        if (session) { plex.stopTranscode(session); session = ""; }
        active = false;
        countdown = 0;
        sleepTimer.stop();
        refreshLater.restart();
        finished();
    }
    // the pages fetch progress and ticks again once Plex has taken the "stopped" report sent just before
    Timer { id: refreshLater; interval: 800; onTriggered: Nav.watchStateChanged() }

    // ---- reporting progress to Plex
    function report(state) {
        if (live || !item.ratingKey || duration <= 0) return;
        if (src === "vod") {
            Api.get("vod", "/timeline", { ratingKey: item.ratingKey, key: item.key, state: state,
                                          time: Math.round(position * 1000), duration: Math.round(duration * 1000) }, function () {});
            return;
        }
        if (src) return;
        plex.timeline(item, state, position * 1000, duration * 1000);
    }
    Timer {
        interval: 10000; repeat: true
        running: root.active && !mpv.paused && !root.ended
        onTriggered: root.report("playing")
    }
    Connections {
        target: mpv
        function onPausedChanged() { if (root.active) root.report(mpv.paused ? "paused" : "playing"); }
    }

    // ---- next episode
    function findNext() {
        if (item.type !== "episode" || !item.parentRatingKey) return;
        Api.get(src, "/library/metadata/" + item.parentRatingKey + "/children", {}, function (d) {
            var eps = Api.items(d, root.src);
            for (var i = 0; i < eps.length; i++) {
                if (eps[i].ratingKey === item.ratingKey) {
                    if (i + 1 < eps.length) { root.nextUp = eps[i + 1]; return; }
                    break;
                }
            }
            if (!item.grandparentRatingKey) return;
            Api.get(root.src, "/library/metadata/" + item.grandparentRatingKey + "/children", {}, function (sd) {
                var seasons = Api.items(sd, root.src);
                for (var s = 0; s < seasons.length - 1; s++) {
                    if (seasons[s].ratingKey === item.parentRatingKey) {
                        Api.get(root.src, "/library/metadata/" + seasons[s + 1].ratingKey + "/children", {}, function (nd) {
                            var n = Api.items(nd, root.src);
                            if (n.length) root.nextUp = n[0];
                        });
                        return;
                    }
                }
            });
        });
    }
    Timer {
        id: countdownTimer
        interval: 1000; repeat: true
        running: root.countdown > 0
        onTriggered: {
            root.countdown--;
            if (root.countdown === 0 && root.nextUp) root.start(root.nextUp, true);
        }
    }

    // ---- intro and credits
    property var skippedMarker: null
    onActiveMarkerChanged: {
        if (!activeMarker || activeMarker === skippedMarker) return;
        if ((activeMarker.type === "intro" && playback.autoSkipIntro) || (activeMarker.type === "credits" && playback.autoSkipCredits && !nextUp))
            skipMarker();
        else if (activeMarker.type === "credits" && playback.autoSkipCredits && nextUp && playback.autoplayNext)
            { ended = true; report("stopped"); countdown = 10; }
    }
    function skipMarker() {
        if (!activeMarker) return;
        skippedMarker = activeMarker;
        seekTo(activeMarker.endTimeOffset / 1000);
    }

    // ---- sleep timer
    property int sleepMinutes: 0
    property bool sleepAtEnd: false
    Timer {
        id: sleepTimer
        repeat: false
        onTriggered: { mpv.paused = true; Nav.toast(qsTr("Sleep timer: paused")); root.sleepMinutes = 0; }
    }

    // ---- choosing streams: Plex's stream list is matched to mpv's tracks by the stream index in the file
    function plexStreams(type) { return (part && part.Stream) ? part.Stream.filter(s => s.streamType === type) : []; }
    function mpvTrackFor(stream, kind) {
        var t = mpv.tracks;
        for (var i = 0; i < t.length; i++)
            if (t[i].type === kind && !t[i].external && t[i]["ff-index"] === stream.index) return t[i];
        return null;
    }
    function langIs(lang, wanted) { return !!lang && wanted.split("|").some(w => lang.toLowerCase().indexOf(w) === 0); }
    function mpvTracks(kind) { return mpv.tracks.filter(t => t.type === kind); }
    function applyPlexSelection() {
        if (src || live || transcoding) {
            // Plex's services and converted streams: prefer the languages chosen in Settings
            if (playback.preferredAudioLang) { var a = mpvTracks("audio").find(t => langIs(t.lang, playback.preferredAudioLang)); if (a) mpv.setTrack("aid", a.id); }
            var s = playback.preferredSubtitleLang ? mpvTracks("sub").find(t => langIs(t.lang, playback.preferredSubtitleLang)) : null;
            mpv.setTrack("sid", s ? s.id : "no");
            return;
        }
        var subs = plexStreams(3), aud = plexStreams(2);
        var au = aud.find(s => s.selected);
        if (au) { var at = mpvTrackFor(au, "audio"); if (at) mpv.setTrack("aid", at.id); }
        var sub = subs.find(s => s.selected);
        if (!sub) { mpv.setTrack("sid", "no"); return; }
        if (sub.key) { mpv.addSubtitle(Api.mediaUrl(src, sub.key), sub.displayTitle || "", sub.languageCode || ""); return; }
        var st = mpvTrackFor(sub, "sub");
        if (st) mpv.setTrack("sid", st.id);
    }
    function chooseAudio() {
        var aud = plexStreams(2);
        if (src || live || transcoding || !aud.length) {
            var t = mpvTracks("audio");
            Nav.choose(qsTr("Audio"), t.map(x => ({ label: x.title || x.lang || qsTr("Track %1").arg(x.id), detail: [x.codec, x["demux-channel-count"] ? x["demux-channel-count"] + "ch" : ""].filter(y => y).join(" "), value: x.id, checked: x.selected })),
                function (id) { mpv.setTrack("aid", id); });
            return;
        }
        Nav.choose(qsTr("Audio"), aud.map(s => ({ label: s.displayTitle || s.language || qsTr("Track %1").arg(s.index),
                                                  detail: s.title || "", value: s, checked: !!s.selected })),
            function (s) {
                var t = mpvTrackFor(s, "audio");
                if (t) mpv.setTrack("aid", t.id);
                aud.forEach(x => x.selected = (x === s));
                plex.selectStreams(String(part.id), s.id, undefined);
            });
    }
    function chooseSubtitles() {
        var subs = plexStreams(3);
        if (src || live || transcoding || !subs.length) {
            var t = mpvTracks("sub");
            Nav.choose(qsTr("Subtitles"), [{ label: qsTr("Off"), value: "no", checked: !t.some(x => x.selected) }].concat(
                t.map(x => ({ label: x.title || x.lang || qsTr("Subtitle %1").arg(x.id), detail: x.codec || "", value: x.id, checked: x.selected }))),
                function (id) { mpv.setTrack("sid", id); });
            return;
        }
        var opts = [{ label: qsTr("Off"), value: null, checked: !subs.some(s => s.selected) }]
            .concat(subs.map(s => ({ label: s.displayTitle || s.language || qsTr("Subtitle %1").arg(s.id),
                                     detail: (s.title || "") + (s.key ? "  " + qsTr("(external)") : ""), value: s, checked: !!s.selected })));
        Nav.choose(qsTr("Subtitles"), opts, function (s) {
            subs.forEach(x => x.selected = (x === s));
            if (!s) { mpv.setTrack("sid", "no"); plex.selectStreams(String(part.id), undefined, null); return; }
            if (s.key) mpv.addSubtitle(Api.mediaUrl(src, s.key), s.displayTitle || "", s.languageCode || "");
            else { var t = mpvTrackFor(s, "sub"); if (t) mpv.setTrack("sid", t.id); }
            plex.selectStreams(String(part.id), undefined, s.id);
        });
    }
    function chooseQuality() {
        Nav.choose(qsTr("Quality"), qualities.map(q => ({ label: q.label, detail: q.kbps === 0 ? qsTr("Plays the file as it is") : qsTr("Converted by the server"),
                                                          value: q.kbps, checked: q.kbps === root.qualityKbps })),
            function (k) {
                if (k === root.qualityKbps) return;
                var at = root.position;
                root.qualityKbps = k;
                root.openAt(at);
            });
    }
    function chooseDelay(title, prop) {
        var cur = Number(mpv.getProperty(prop) || 0);
        var steps = [-2, -1, -0.5, -0.25, -0.1, -0.05, 0, 0.05, 0.1, 0.25, 0.5, 1, 2];
        Nav.choose(title, steps.map(s => ({ label: (s > 0 ? "+" : "") + Math.round(s * 1000) + " ms", value: s, checked: Math.abs(s - cur) < 0.001 })),
            function (s) { mpv.setMpvProperty(prop, s); });
    }
    function chooseSpeed() {
        var cur = Number(mpv.getProperty("speed") || 1);
        Nav.choose(qsTr("Speed"), [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].map(s => ({ label: s + "×", value: s, checked: Math.abs(s - cur) < 0.01 })),
            function (s) { mpv.setMpvProperty("speed", s); });
    }
    function chooseChapter() {
        var ch = item.Chapter || [];
        if (ch.length) {
            Nav.choose(qsTr("Chapters"), ch.map((c, i) => ({ label: c.tag || qsTr("Chapter %1").arg(i + 1), detail: P.clock(c.startTimeOffset / 1000),
                                                             value: c.startTimeOffset / 1000, checked: root.position * 1000 >= c.startTimeOffset && root.position * 1000 < c.endTimeOffset })),
                function (t) { root.seekTo(t); });
            return;
        }
        var list = mpv.getProperty("chapter-list") || [];
        if (!list.length) { Nav.toast(qsTr("No chapters")); return; }
        Nav.choose(qsTr("Chapters"), list.map((c, i) => ({ label: c.title || qsTr("Chapter %1").arg(i + 1), detail: P.clock(c.time), value: c.time })),
            function (t) { root.seekTo(t + root.base); });
    }
    function chooseZoom() {
        var cur = mpv.getProperty("keepaspect") === false ? "stretch" : Number(mpv.getProperty("panscan") || 0) > 0 ? "fill" : "fit";
        Nav.choose(qsTr("Zoom"), [{ label: qsTr("Fit"), value: "fit", checked: cur === "fit" }, { label: qsTr("Fill (crop)"), value: "fill", checked: cur === "fill" },
                                  { label: qsTr("Stretch"), value: "stretch", checked: cur === "stretch" }],
            function (v) { mpv.setMpvProperty("keepaspect", v !== "stretch"); mpv.setMpvProperty("panscan", v === "fill" ? 1.0 : 0.0); });
    }
    function chooseSleep() {
        Nav.choose(qsTr("Sleep timer"), [0, 15, 30, 45, 60, 90, 120].map(m => ({ label: m === 0 ? qsTr("Off") : qsTr("%1 minutes").arg(m), value: m, checked: root.sleepMinutes === m }))
                                         .concat([{ label: qsTr("At the end of this"), value: -1, checked: root.sleepAtEnd }]),
            function (m) {
                root.sleepAtEnd = m === -1;
                root.sleepMinutes = Math.max(0, m);
                sleepTimer.stop();
                if (m > 0) { sleepTimer.interval = m * 60000; sleepTimer.start(); Nav.toast(qsTr("Pausing in %1 minutes").arg(m)); }
            });
    }
    function menu() {
        var o = [
            { label: qsTr("Audio"), detail: (mpvTracks("audio").find(t => t.selected) || {}).title || (plexStreams(2).find(s => s.selected) || {}).displayTitle || "", value: "audio" },
            { label: qsTr("Subtitles"), detail: (mpvTracks("sub").find(t => t.selected) || { title: qsTr("Off") }).title || qsTr("On"), value: "subs" }
        ];
        if (!live && !src) o.push({ label: qsTr("Quality"), detail: (qualities.find(q => q.kbps === root.qualityKbps) || qualities[0]).label, value: "quality" });
        if (!live && (item.Media || []).length > 1 && !src) o.push({ label: qsTr("Version"), detail: "", value: "version" });
        if (!live) o.push({ label: qsTr("Speed"), detail: Number(mpv.getProperty("speed") || 1) + "×", value: "speed" });
        o.push({ label: qsTr("Audio delay"), detail: Math.round(Number(mpv.getProperty("audio-delay") || 0) * 1000) + " ms", value: "adelay" });
        o.push({ label: qsTr("Subtitle delay"), detail: Math.round(Number(mpv.getProperty("sub-delay") || 0) * 1000) + " ms", value: "sdelay" });
        if (!live) o.push({ label: qsTr("Chapters"), value: "chapters" });
        if (nextUp) o.push({ label: qsTr("Next episode"), detail: P.episodeCode(nextUp) + "  " + nextUp.title, value: "next" });
        o.push({ label: qsTr("Zoom"), value: "zoom" });
        o.push({ label: qsTr("Sleep timer"), detail: sleepAtEnd ? qsTr("End of this") : sleepMinutes ? qsTr("%1 min").arg(sleepMinutes) : qsTr("Off"), value: "sleep" });
        o.push({ label: qsTr("Night mode (even out loud and quiet)"), value: "night", checked: playback.nightMode });
        o.push({ label: qsTr("Playback info"), value: "stats", checked: statsShown });
        Nav.choose(qsTr("Playback"), o, function (v) {
            switch (v) {
            case "audio": Qt.callLater(chooseAudio); break;
            case "subs": Qt.callLater(chooseSubtitles); break;
            case "quality": Qt.callLater(chooseQuality); break;
            case "version": Qt.callLater(function () {
                Nav.choose(qsTr("Version"), item.Media.map((md, i) => ({ label: [md.videoResolution, (md.videoCodec || "").toUpperCase(), (md.audioCodec || "").toUpperCase()].filter(x => x).join(" · "), value: i, checked: i === root.mediaIndex })),
                    function (i) { var at = root.position; root.mediaIndex = i; root.part = item.Media[i].Part[0]; root.openAt(at); });
            }); break;
            case "speed": Qt.callLater(chooseSpeed); break;
            case "adelay": Qt.callLater(chooseDelay, qsTr("Audio delay"), "audio-delay"); break;
            case "sdelay": Qt.callLater(chooseDelay, qsTr("Subtitle delay"), "sub-delay"); break;
            case "chapters": Qt.callLater(chooseChapter); break;
            case "next": root.report("stopped"); root.start(root.nextUp, true); break;
            case "zoom": Qt.callLater(chooseZoom); break;
            case "sleep": Qt.callLater(chooseSleep); break;
            case "night": playback.nightMode = !playback.nightMode; mpv.setMpvProperty("af", playback.nightMode ? "lavfi=[dynaudnorm=f=250:g=15]" : ""); break;
            case "stats": root.statsShown = !root.statsShown; break;
            }
        });
    }

    // ---- the video
    Rectangle { anchors.fill: parent; color: "black" }
    MpvItem {
        id: mpv
        anchors.fill: parent
        onFileLoaded: root.applyPlexSelection()
        onEndOfFile: (reason) => {
            if (!root.active) return;
            if (reason === "eof") {
                if (root.live) { Nav.toast(qsTr("The channel stopped")); root.stop(); return; }
                root.ended = true;
                root.report("stopped");
                if (root.sleepAtEnd) { root.sleepAtEnd = false; root.stop(); return; }
                if (root.nextUp && playback.autoplayNext) { root.countdown = 10; root.osd = false; }
                else root.stop();
            } else if (reason === "error") {
                root.stop();
            }
        }
        onPlaybackError: (msg) => Nav.toast(qsTr("Playback failed: %1").arg(msg))
    }

    // ---- controls
    function showOsd() { osd = true; osdTimer.restart(); }
    Timer { id: osdTimer; interval: 4500; onTriggered: if (!mpv.paused) root.osd = false }
    Connections { target: gamepad; function onActivity() { if (root.active && root.countdown === 0) root.showOsd(); } }

    property int seekStreak: 0
    Timer { id: streakReset; interval: 700; onTriggered: root.seekStreak = 0 }
    function seekStep(dir, auto) {
        if (live) return;
        seekStreak = auto ? seekStreak + 1 : 0;
        streakReset.restart();
        var step = seekStreak > 20 ? 120 : seekStreak > 8 ? 60 : seekStreak > 3 ? 30 : 10;
        seekTo(position + dir * step);
        showOsd();
    }

    Keys.onPressed: (e) => {
        if (root.countdown > 0) {                 // any button during the countdown: A plays now, others cancel
            var now = e.key === Qt.Key_Return;
            root.countdown = 0;
            if (now && root.nextUp) root.start(root.nextUp, true);
            else if (root.ended) root.stop();
            e.accepted = true; return;
        }
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Space:
            if (root.activeMarker && root.activeMarker !== root.skippedMarker && !root.osd) root.skipMarker();
            else { mpv.paused = !mpv.paused; showOsd(); }
            break;
        case Qt.Key_Escape: case Qt.Key_Back: root.stop(); break;
        case Qt.Key_Left: seekStep(-1, e.isAutoRepeat); break;
        case Qt.Key_Right: seekStep(1, e.isAutoRepeat); break;
        case Qt.Key_PageUp: mpv.command(["add", "chapter", -1]); showOsd(); break;
        case Qt.Key_PageDown: mpv.command(["add", "chapter", 1]); showOsd(); break;
        case Qt.Key_BracketLeft: if (!live) seekTo(position - 600); showOsd(); break;
        case Qt.Key_BracketRight: if (!live) seekTo(position + 600); showOsd(); break;
        case Qt.Key_Up: mpv.volume = mpv.volume + 5; showOsd(); break;
        case Qt.Key_Down: mpv.volume = mpv.volume - 5; showOsd(); break;
        case Qt.Key_Y: case Qt.Key_Menu: menu(); break;
        case Qt.Key_X: case Qt.Key_Info: if (osd) { osd = false; osdTimer.stop(); } else showOsd(); break;
        default: return;
        }
        e.accepted = true;
    }

    // top bar: title
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.px(170)
        opacity: root.osd ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.8) }
            GradientStop { position: 1; color: "transparent" }
        }
        Row {
            x: Theme.margin; y: Theme.px(40)
            spacing: Theme.px(22)
            Image {
                visible: root.live
                width: Theme.px(110); height: Theme.px(70)
                fillMode: Image.PreserveAspectFit
                source: root.live ? plex.imageUrl(root.item.thumb || "", 220, 140) : ""
            }
            Column {
                spacing: Theme.px(6)
                Text {
                    text: root.live ? (root.item.programme ? (root.item.programme.grandparentTitle || root.item.programme.title) : root.item.title)
                         : root.item.type === "episode" ? (root.item.grandparentTitle || "") : (root.item.title || "")
                    font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.Bold; color: Theme.text
                }
                Text {
                    visible: text !== ""
                    text: root.live ? qsTr("Live on %1").arg(root.item.title || "")
                         : root.item.type === "episode" ? P.episodeCode(root.item) + "   " + (root.item.title || "") : ""
                    font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: root.live ? Theme.accent : Theme.dim
                }
            }
        }
        Text {
            anchors { right: parent.right; rightMargin: Theme.margin; top: parent.top; topMargin: Theme.px(48) }
            text: Qt.formatTime(clockTick.now, "h:mm AP")
            font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium; color: Theme.text
            Timer { id: clockTick; property date now: new Date(); interval: 15000; running: root.active; repeat: true; triggeredOnStart: true; onTriggered: now = new Date() }
        }
    }

    // bottom bar: position, button hints
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(230)
        opacity: root.osd ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.85) }
        }
        Item {
            id: bar
            anchors { left: parent.left; right: parent.right; bottom: hints.top; margins: Theme.margin; bottomMargin: Theme.px(26) }
            height: Theme.px(44)
            readonly property double liveBegins: root.live && root.item.programme && root.item.programme.Media ? root.item.programme.Media[0].beginsAt : 0
            readonly property double liveEnds: root.live && root.item.programme && root.item.programme.Media ? root.item.programme.Media[0].endsAt : 0
            readonly property real fraction: root.live ? (liveEnds > liveBegins ? Math.min(1, (clockTick.now.getTime() / 1000 - liveBegins) / (liveEnds - liveBegins)) : 0)
                                                       : (root.duration > 0 ? root.position / root.duration : 0)
            Text {
                id: posText
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: root.live ? (bar.liveBegins ? Qt.formatTime(new Date(bar.liveBegins * 1000), "h:mm") : qsTr("LIVE")) : P.clock(root.position)
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Medium; color: root.live ? Theme.accent : Theme.text
                font.features: { "tnum": 1 }
            }
            Text {
                id: durText
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: root.live ? (bar.liveEnds ? Qt.formatTime(new Date(bar.liveEnds * 1000), "h:mm AP") : "") : "-" + P.clock(root.duration - root.position)
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Medium; color: Theme.dim
                font.features: { "tnum": 1 }
            }
            Rectangle {
                id: track
                anchors { left: posText.right; right: durText.left; margins: Theme.px(24); verticalCenter: parent.verticalCenter }
                height: Theme.px(8); radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.18)
                // intro / credits on the bar
                Repeater {
                    model: root.live ? [] : root.markers
                    Rectangle {
                        required property var modelData
                        x: root.duration > 0 ? track.width * modelData.startTimeOffset / 1000 / root.duration : 0
                        width: root.duration > 0 ? track.width * (modelData.endTimeOffset - modelData.startTimeOffset) / 1000 / root.duration : 0
                        height: track.height; radius: track.radius; color: Qt.rgba(1, 1, 1, 0.35)
                    }
                }
                Rectangle {
                    width: parent.width * bar.fraction
                    height: parent.height; radius: parent.radius; color: Theme.accent
                }
                Rectangle {
                    visible: !root.live
                    x: parent.width * bar.fraction - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.px(22); height: width; radius: width / 2; color: Theme.accent
                }
            }
        }
        Row {
            id: hints
            anchors { left: parent.left; leftMargin: Theme.margin; bottom: parent.bottom; bottomMargin: Theme.px(36) }
            spacing: Theme.px(34)
            ButtonHint { button: "a"; label: mpv.paused ? qsTr("Play") : qsTr("Pause") }
            ButtonHint { button: "y"; label: qsTr("Playback menu") }
            ButtonHint { visible: !root.live; button: "lb"; label: qsTr("Chapters") }
            ButtonHint { button: "b"; label: qsTr("Stop") }
        }
        Row {
            anchors { right: parent.right; rightMargin: Theme.margin; bottom: parent.bottom; bottomMargin: Theme.px(40) }
            spacing: Theme.px(24)
            Text {
                visible: root.transcoding
                text: (root.qualities.find(q => q.kbps === root.qualityKbps) || {}).label || ""
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
            }
            Text {
                visible: root.sleepMinutes > 0 || root.sleepAtEnd
                text: qsTr("Sleep timer on")
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
            }
            Text {
                visible: mpv.volume !== 100
                text: qsTr("Volume %1%").arg(Math.round(mpv.volume))
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
            }
        }
    }

    // skip intro / credits
    Rectangle {
        visible: root.active && root.activeMarker !== null && root.activeMarker !== root.skippedMarker && root.countdown === 0
        anchors { right: parent.right; rightMargin: Theme.margin; bottom: parent.bottom; bottomMargin: root.osd ? Theme.px(250) : Theme.px(80) }
        width: skipRow.implicitWidth + Theme.px(48); height: Theme.px(72); radius: height / 2
        color: Theme.accent
        Row {
            id: skipRow
            anchors.centerIn: parent
            spacing: Theme.px(14)
            Icon { name: "skip_next"; size: Theme.px(34); color: Theme.onAccent; anchors.verticalCenter: parent.verticalCenter }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.activeMarker && root.activeMarker.type === "credits" ? qsTr("Skip credits") : qsTr("Skip intro")
                font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Bold; color: Theme.onAccent
            }
        }
    }

    // centre: pause / buffering
    Rectangle {
        anchors.centerIn: parent
        width: Theme.px(132); height: width; radius: width / 2
        color: Qt.rgba(0, 0, 0, 0.55)
        visible: root.active && (mpv.paused || mpv.buffering) && root.countdown === 0
        Icon {
            anchors.centerIn: parent
            name: mpv.buffering ? "hourglass_top" : "pause"
            size: Theme.px(72); color: Theme.accent
            RotationAnimation on rotation { running: mpv.buffering; from: 0; to: 360; duration: 1600; loops: Animation.Infinite }
        }
    }

    // playback info
    Rectangle {
        visible: root.active && root.statsShown
        anchors { left: parent.left; top: parent.top; leftMargin: Theme.margin; topMargin: Theme.px(190) }
        width: statsCol.implicitWidth + Theme.px(48); height: statsCol.implicitHeight + Theme.px(40)
        radius: Theme.radius; color: Qt.rgba(0, 0, 0, 0.75); border.color: Theme.line
        Timer { id: statsTick; interval: 1000; running: parent.visible; repeat: true; triggeredOnStart: true; onTriggered: statsCol.refresh() }
        Column {
            id: statsCol
            x: Theme.px(24); y: Theme.px(20)
            spacing: Theme.px(6)
            property var lines: []
            function refresh() {
                var g = (n) => mpv.getProperty(n);
                var vp = g("video-params") || {};
                var ap = g("audio-params") || {};
                lines = [
                    qsTr("Video: %1 %2×%3  %4 fps").arg(g("video-codec") || "-").arg(vp.w || "-").arg(vp.h || "-").arg(Number(g("estimated-vf-fps") || 0).toFixed(2)),
                    qsTr("Decoder: %1").arg(g("hwdec-current") || qsTr("software")),
                    qsTr("Audio: %1  %2 ch  %3 Hz").arg(g("audio-codec-name") || "-").arg(ap["channel-count"] || "-").arg(ap.samplerate || "-"),
                    qsTr("Bitrate: video %1 kbps, audio %2 kbps").arg(Math.round(Number(g("video-bitrate") || 0) / 1000)).arg(Math.round(Number(g("audio-bitrate") || 0) / 1000)),
                    qsTr("Dropped frames: %1").arg(g("frame-drop-count") || 0),
                    qsTr("Buffered: %1 s").arg(Number(g("demuxer-cache-duration") || 0).toFixed(1)),
                    qsTr("Stream: %1").arg(root.live ? qsTr("Live TV") : root.src === "vod" ? qsTr("Plex Movies & Shows") : root.transcoding ? qsTr("converted by the server") : qsTr("direct play"))
                ];
            }
            Repeater {
                model: statsCol.lines
                Text {
                    required property string modelData
                    text: modelData
                    font.family: Theme.font; font.pixelSize: Theme.sizeTiny; color: Theme.text
                    font.features: { "tnum": 1 }
                }
            }
        }
    }

    // up next
    Rectangle {
        visible: root.countdown > 0 && root.nextUp !== null
        anchors { right: parent.right; bottom: parent.bottom; margins: Theme.margin }
        width: Theme.px(560); height: upCol.height + Theme.px(48)
        radius: Theme.radius
        color: Qt.rgba(0.09, 0.09, 0.106, 0.92)
        border.color: Theme.accent; border.width: Theme.px(2)
        Column {
            id: upCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(24) }
            spacing: Theme.px(14)
            Text { text: qsTr("Up next in %1").arg(root.countdown); font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Bold; color: Theme.accent }
            Rectangle {
                width: parent.width; height: width * 9 / 16; radius: Theme.radius - 4; color: Theme.panel; clip: true
                Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true
                        source: root.nextUp ? plex.imageUrl(root.nextUp.thumb || "", 640, 360) : "" }
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                text: root.nextUp ? P.episodeCode(root.nextUp) + "   " + root.nextUp.title : ""
                font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold; color: Theme.text
            }
            Row {
                spacing: Theme.px(28)
                ButtonHint { button: "a"; label: qsTr("Play now") }
                ButtonHint { button: "b"; label: qsTr("Cancel") }
            }
        }
    }
}
