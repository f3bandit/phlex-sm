// A page of rows (hubs) with the focused item shown large at the top. Home uses your server's /hubs; the same page
// shows a library's Recommended tab, Discover, Movies & Shows and Live TV's What's On (rows from Plex's services
// arrive empty and are filled one by one).
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property string src: ""                // "" your server, or "vod" / "epg" / "discover"
    property string path: "/hubs"
    property var params: ({ count: 20, includeEmpty: 0 })
    property string emptyText: qsTr("Nothing here yet: add some media to your Plex server")
    property var hubs: []
    property var focusedItem: null
    property bool loading: true
    property int generation: 0

    // titles protected with DRM can't play here: hidden if Settings says so
    function keep(items) { return Prefs.menu.hideProtected ? (items || []).filter(i => !P.isProtected(i)) : (items || []); }
    Connections { target: Prefs.menu; function onHideProtectedChanged() { root.load() } }

    // every row's place (which poster is selected), by the row's identity and the title's, so rebuilding the
    // rows (a refresh after playing, a row arriving late) never moves the cursor
    function hubKey(h) { return h ? (h.hubIdentifier || h.key || h.title || "") : ""; }
    function itemKey(i) { return i ? (i.ratingKey || i.key || i.title || "") : ""; }
    function saveRows() {
        var st = { current: hubKey(root.hubs[rows.currentIndex]), rows: {} };
        for (var i = 0; i < root.hubs.length; i++) {
            var d = rows.itemAtIndex(i);
            if (d) st.rows[hubKey(root.hubs[i])] = { index: d.currentIndex, key: itemKey((d.items || [])[d.currentIndex]) };
        }
        return st;
    }
    function setHubs(list, st) {
        root.hubs = list;
        if (!st) return;
        var at = list.findIndex(h => hubKey(h) === st.current);
        if (at >= 0) rows.currentIndex = at;
        Qt.callLater(function () {
            for (var i = 0; i < root.hubs.length; i++) {
                var d = rows.itemAtIndex(i);
                var s = st.rows[hubKey(root.hubs[i])];
                if (!d || !s) continue;
                var items = d.items || [];
                var n = items.findIndex(x => itemKey(x) === s.key);
                if (n < 0) n = Math.min(s.index, items.length - 1);
                if (n >= 0) d.currentIndex = n;
            }
            var cur = rows.itemAtIndex(rows.currentIndex);
            if (cur && cur.activeFocus) root.focusedItem = cur.items[cur.currentIndex];
        });
    }

    function load() {
        var st = root.hubs.length ? saveRows() : null;
        var gen = ++generation;
        loading = true;
        Api.get(src, path, params, function (data, err) {
            if (gen !== root.generation) return;
            loading = false;
            if (err) { Nav.toast(qsTr("Couldn't load this page: %1").arg(err)); return; }
            var all = (Api.container(data).Hub || []).filter(h => h.type !== "directory" || (h.Metadata || []).length > 0);
            all.forEach(h => { h.Metadata = root.keep(Api.tag(h.Metadata, root.src)); });
            root.setHubs(all.filter(h => (h.Metadata || []).length > 0), st);
            if (root.hubs.length && !root.focusedItem) root.focusedItem = root.hubs[0].Metadata[0];
            // rows that came without their items (Plex's services): fetch each and add it when it arrives
            all.filter(h => !(h.Metadata || []).length && h.key).forEach(function (h, order) {
                Api.get(root.src, h.key, { count: 20 }, function (d, e) {
                    if (gen !== root.generation || e) return;
                    var c = Api.container(d);
                    var items = root.keep(Api.tag(c.Metadata || (c.Hub && c.Hub[0] ? c.Hub[0].Metadata : []) || [], root.src));
                    if (!items.length) return;
                    h.Metadata = items;
                    // keep the service's row order
                    var list = root.hubs.slice();
                    var at = 0;
                    var idx = all.indexOf(h);
                    while (at < list.length && all.indexOf(list[at]) < idx) at++;
                    list.splice(at, 0, h);
                    root.setHubs(list, root.saveRows());
                    if (!root.focusedItem) root.focusedItem = items[0];
                });
            });
        });
    }
    Component.onCompleted: load()
    onPathChanged: if (generation) load()
    // after playing or marking something, progress and watched marks are fetched again
    Connections { target: Nav; function onWatchStateChanged() { if (!root.src || root.src === "vod") root.load() } }

    Hero {
        id: hero
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: parent.height * 0.48
        item: root.focusedItem
    }

    ListView {
        id: rows
        anchors { left: parent.left; right: parent.right; top: hero.bottom; bottom: parent.bottom }
        model: root.hubs
        focus: true
        clip: true
        spacing: Theme.px(36)
        highlightMoveDuration: Theme.anim
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: Theme.px(8)
        preferredHighlightEnd: Theme.px(8) + Theme.px(420)
        cacheBuffer: Theme.px(2000)
        delegate: MediaRow {
            required property var modelData
            required property int index
            width: rows.width
            title: modelData.title
            items: modelData.Metadata
            wide: modelData.type === "episode" || modelData.type === "clip" || modelData.style === "hero"
                  || (modelData.hubIdentifier || "").indexOf("continue") >= 0 || modelData.context === "hub.home.continue"
                  || root.src === "epg"
            square: modelData.type === "album" || modelData.type === "artist"
            focus: ListView.isCurrentItem
            onActivated: (item) => Nav.open(item)
            onLeftEdge: Nav.focusRail()
            onActiveFocusChanged: if (activeFocus) root.focusedItem = items[currentIndex]
            onCurrentIndexChanged: if (activeFocus) root.focusedItem = items[currentIndex]
            // Start: the whole row as a page
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Menu && modelData.key) {
                    Nav.openList(modelData.key, modelData.title, root.src);
                    e.accepted = true;
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !root.loading && root.hubs.length === 0
        text: root.emptyText
        font.family: Theme.font; font.pixelSize: Theme.sizeHeading
        color: Theme.dim
    }
}
