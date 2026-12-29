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

    function load() {
        var keepRow = rows.currentIndex;
        var gen = ++generation;
        loading = true;
        Api.get(src, path, params, function (data, err) {
            if (gen !== root.generation) return;
            loading = false;
            if (err) { Nav.toast(qsTr("Couldn't load this page: %1").arg(err)); return; }
            var all = (Api.container(data).Hub || []).filter(h => h.type !== "directory" || (h.Metadata || []).length > 0);
            all.forEach(h => { h.Metadata = root.keep(Api.tag(h.Metadata, root.src)); });
            root.hubs = all.filter(h => (h.Metadata || []).length > 0);
            if (root.hubs.length && !root.focusedItem) root.focusedItem = root.hubs[0].Metadata[0];
            if (keepRow > 0) rows.currentIndex = Math.min(keepRow, root.hubs.length - 1);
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
                    var cur = rows.currentIndex;
                    root.hubs = list;
                    if (cur >= at && list.length > 1) rows.currentIndex = cur + 1;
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
