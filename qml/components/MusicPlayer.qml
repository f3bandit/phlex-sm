// Background music: a queue of tracks from your server, played while you keep browsing.
// One player for the whole app; video playback pauses it.
import QtQuick

Item {
    id: root
    width: 1; height: 1
    property var queue: []
    property int index: -1
    property bool shuffle: false
    property string repeat: "off"       // off, all, one
    readonly property var current: index >= 0 && index < queue.length ? queue[index] : null
    readonly property bool active: current !== null
    readonly property bool playing: active && !mpv.paused
    readonly property double position: mpv.position
    readonly property double duration: mpv.duration > 0 ? mpv.duration : (current ? (current.duration || 0) / 1000 : 0)
    property var order: []              // play order when shuffling

    function playItems(tracks, start) {
        queue = Api.tag(tracks.slice(), "");
        order = queue.map((t, i) => i);
        if (shuffle) shuffleOrder(start || 0);
        playIndex(start || 0);
    }
    function addToQueue(tracks) {
        if (!active) { playItems(tracks, 0); return; }
        queue = queue.concat(tracks);
        order = order.concat(tracks.map((t, i) => queue.length - tracks.length + i));
        Nav.toast(qsTr("Added to the queue"));
    }
    function shuffleOrder(first) {
        var rest = queue.map((t, i) => i).filter(i => i !== first);
        for (var i = rest.length - 1; i > 0; i--) { var j = Math.floor(Math.random() * (i + 1)); var t = rest[i]; rest[i] = rest[j]; rest[j] = t; }
        order = [first].concat(rest);
    }
    function setShuffle(on) {
        shuffle = on;
        if (on) shuffleOrder(index); else order = queue.map((t, i) => i);
    }
    function playIndex(i) {
        if (i < 0 || i >= queue.length) return;
        report("stopped");
        index = i;
        var t = queue[i];
        var part = t.Media && t.Media[0] && t.Media[0].Part ? t.Media[0].Part[0] : null;
        if (!part) {        // tracks from a list may come without their file: fetch it
            Api.get("", "/library/metadata/" + t.ratingKey, {}, function (d) {
                var m = Api.items(d)[0];
                if (!m || !m.Media) return;
                var q = root.queue.slice(); q[i] = m; root.queue = q;
                if (root.index === i) mpv.load(plex.mediaUrl(m.Media[0].Part[0].key), 0, plex.playbackHeaders());
            });
            return;
        }
        mpv.load(plex.mediaUrl(part.key), 0, plex.playbackHeaders());
    }
    function step(d) {
        var at = order.indexOf(index);
        var n = at + d;
        if (n >= order.length) { if (repeat === "all") n = 0; else { stop(); return; } }
        if (n < 0) n = 0;
        playIndex(order[n]);
    }
    function next() { step(1); }
    function previous() { if (position > 4) mpv.seek(0); else step(-1); }
    function toggle() { if (active) mpv.paused = !mpv.paused; }
    function pause() { if (active) mpv.paused = true; }
    function seekBy(s) { mpv.seekBy(s); }
    function stop() { report("stopped"); mpv.stop(); index = -1; queue = []; order = []; }

    function report(state) {
        if (!current || !current.ratingKey || duration <= 0) return;
        plex.timeline(current, state, position * 1000, duration * 1000);
    }
    Timer { interval: 10000; repeat: true; running: root.playing; onTriggered: root.report("playing") }

    MpvItem {
        id: mpv
        anchors.fill: parent
        visible: false
        Component.onCompleted: setMpvProperty("vid", "no")
        onEndOfFile: (reason) => {
            if (reason !== "eof" || !root.active) return;
            if (root.repeat === "one") { mpv.seek(0); mpv.paused = false; return; }
            root.next();
        }
        onPausedChanged: if (root.active) root.report(mpv.paused ? "paused" : "playing")
    }
}
