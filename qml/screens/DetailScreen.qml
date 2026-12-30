// One movie, show, season or episode: backdrop, poster, what it's about, play buttons, then seasons or episodes,
// extras, cast and related titles. Works for your server's items and for Plex's services (Movies & Shows, Discover).
// A Discover title shows where it can be played: your own server first, then Plex's free Movies & Shows.
// Start opens the More menu (watchlist, versions, media info, go to show/season, refresh, trailer...).
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property string ratingKey
    property var preview: ({})          // what the previous page already knew, shown while the rest loads
    property string src: preview && preview._src ? preview._src : ""
    property var meta: preview
    property var children: []           // seasons of a show, episodes of a season
    property var onDeck: null           // a show's next episode to watch
    property var cast: []
    property var extras: []
    property var related: []
    property var localCopy: null        // a Discover title found on your server
    property var freeCopy: null         // a Discover title free on Movies & Shows
    property bool onWatchlist: false
    property int version: 0             // which of several files (Media) to play

    readonly property bool isShow: meta.type === "show"
    readonly property bool isSeason: meta.type === "season"
    readonly property bool isDiscover: src === "discover"
    readonly property var playable: isDiscover ? (localCopy || freeCopy) : meta
    readonly property var playTarget: isDiscover ? playable : isShow ? onDeck : (isSeason ? nextInSeason() : meta)
    // a free title protected with DRM: only a browser can play it
    readonly property bool protectedTitle: !!playTarget && P.isProtected(playTarget) && !(isDiscover && localCopy)
    // the id Plex's online services use for this title (the end of its plex:// guid)
    readonly property string discoverKey: (meta.guid || "").indexOf("plex://") === 0 ? meta.guid.split("/").pop() : (isDiscover ? (meta.ratingKey || "") : "")

    function playLabel() {
        var t = playTarget;
        if (!t) return qsTr("Play");
        if (protectedTitle && !protectedPlayer.available) return qsTr("Play in Firefox");
        if (isDiscover) return localCopy ? qsTr("Play from %1").arg(plex.serverName) : qsTr("Play free on Plex");
        var ep = (isShow || isSeason) ? P.episodeCode(t) : "";
        if (t.viewOffset) return ep ? qsTr("Resume %1 from %2").arg(ep).arg(P.clock(t.viewOffset / 1000))
                                    : qsTr("Resume from %1").arg(P.clock(t.viewOffset / 1000));
        return ep ? qsTr("Play %1").arg(ep) : qsTr("Play");
    }
    function nextInSeason() {
        for (var i = 0; i < children.length; i++) if (!P.watched(children[i])) return children[i];
        return children.length ? children[0] : null;
    }
    function playWith(item, fromStart) {
        if (!item) return;
        if (P.isProtected(item) && !(isDiscover && item === localCopy) && !protectedPlayer.available) {
            if (plex.openInBrowser(P.webUrl(item))) Nav.toast(qsTr("Opening in Firefox; sign in to Plex there the first time"));
            else Nav.toast(qsTr("Couldn't open a browser"));
            return;
        }
        var it = Object.assign({}, item);
        if (version > 0) it._mediaIndex = version;
        Nav.play(it, fromStart);
    }

    function load() {
        var params = { includeOnDeck: 1, includeExtras: 1, includeRelated: 0, includeMarkers: 1, includeChapters: 1 };
        Api.get(src, "/library/metadata/" + ratingKey, params, function (data, err) {
            if (err) { Nav.toast(qsTr("Couldn't load: %1").arg(err)); return; }
            var m = Api.items(data, root.src)[0];
            if (!m) return;
            root.meta = m;
            root.onDeck = m.OnDeck && m.OnDeck.Metadata ? Api.tag([m.OnDeck.Metadata], root.src)[0] : null;
            root.cast = (m.Role || []).slice(0, 24);
            root.extras = Api.tag(m.Extras && m.Extras.Metadata ? m.Extras.Metadata : [], root.src);
            if (m.type === "show" || m.type === "season")
                Api.get(root.src, "/library/metadata/" + ratingKey + "/children", {}, function (d) { root.children = Api.items(d, root.src); });
            root.loadRelated();
            root.loadWatchlistState();
            if (root.isDiscover) root.findCopies();
        });
    }
    function loadRelated() {
        var path = src ? "/library/metadata/" + ratingKey + "/related" : "/hubs/metadata/" + ratingKey + "/related";
        Api.get(src, path, { count: 20 }, function (d) {
            var c = Api.container(d);
            var hubs = (c.Hub || []).filter(h => (h.key || "").indexOf("/extras") < 0 && h.title !== "Extras");
            var got = [];
            var finish = function () { root.related = Api.tag(got.slice(0, 40), root.src); };
            if (!hubs.length) { got = c.Metadata || []; finish(); return; }
            hubs.forEach(function (h) {
                if ((h.Metadata || []).length) { got = got.concat(h.Metadata); finish(); return; }
                if (h.key) Api.get(root.src, h.key, { count: 20 }, function (hd) { got = got.concat(Api.container(hd).Metadata || []); finish(); });
            });
        });
    }
    function loadWatchlistState() {
        if (!discoverKey) return;
        Api.get("discover", "/library/metadata/" + discoverKey + "/userState", {}, function (d) {
            var us = Api.container(d).UserState;
            var s = Array.isArray(us) ? us[0] : us;
            root.onWatchlist = !!(s && s.watchlistedAt);
        });
    }
    function findCopies() {
        if (meta.guid && plex.serverReady)
            Api.get("", "/library/all", { guid: meta.guid }, function (d) { var m = Api.items(d)[0]; if (m) root.localCopy = m; });
        Api.get("vod", "/library/metadata/" + discoverKey, {}, function (d, e) {
            var m = e ? null : Api.items(d, "vod")[0];
            if (m && (m.Media || []).length) root.freeCopy = m;
        });
    }
    function toggleWatchlist() {
        if (!discoverKey) return;
        var add = !onWatchlist;
        Api.send("PUT", "discover", add ? "/actions/addToWatchlist" : "/actions/removeFromWatchlist", { ratingKey: discoverKey }, function (d, e) {
            if (e) { Nav.toast(qsTr("Couldn't update your watchlist: %1").arg(e)); return; }
            root.onWatchlist = add;
            Nav.toast(add ? qsTr("Added to your watchlist") : qsTr("Removed from your watchlist"));
        });
    }
    Component.onCompleted: load()
    // after playing or marking something the page is fetched again; the cursor stays on the episode or poster it was on
    Connections { target: Nav; function onWatchStateChanged() { root.saveFocus(); root.load() } }

    property var keepFocus: null
    function saveFocus() {
        keepFocus = null;
        for (var i = 0; i < episodes.count; i++) {
            var e = episodes.itemAt(i);
            if (e && e.activeFocus) { keepFocus = { zone: "episode", key: e.item.ratingKey, index: i }; break; }
        }
        for (var j = 0; !keepFocus && j < lower.count; j++) {
            var r = lower.itemAt(j);
            if (r && r.activeFocus) {
                var it = (r.items || [])[r.currentIndex];
                keepFocus = { zone: "row", title: r.title, index: j, item: r.currentIndex, key: it ? (it.ratingKey || it.id || it.tag) : "" };
            }
        }
        if (keepFocus) keepTimer.restart();
    }
    function restoreFocus() {
        var k = keepFocus;
        if (!k) return;
        if (k.zone === "episode") {
            var n = root.children.findIndex(c => c.ratingKey === k.key);
            if (n < 0) n = Math.min(k.index, episodes.count - 1);
            var e = episodes.itemAt(n);
            if (e && !e.activeFocus) e.forceActiveFocus();
            return;
        }
        for (var j = 0; j < lower.count; j++) {
            var r = lower.itemAt(j);
            if (!r || r.title !== k.title) continue;
            var items = r.items || [];
            var at = items.findIndex(i => (i.ratingKey || i.id || i.tag) === k.key);
            if (at < 0) at = Math.min(k.item, items.length - 1);
            if (at >= 0 && r.currentIndex !== at) r.currentIndex = at;
            if (!r.activeFocus) r.forceActiveFocus();
            return;
        }
    }
    // the rows come back one by one (cast, extras, seasons, related), so the cursor is put back as each arrives
    Timer { id: keepTimer; interval: 3000; onTriggered: root.keepFocus = null }
    onChildrenChanged: if (keepFocus) Qt.callLater(restoreFocus)
    onCastChanged: if (keepFocus) Qt.callLater(restoreFocus)
    onExtrasChanged: if (keepFocus) Qt.callLater(restoreFocus)
    onRelatedChanged: if (keepFocus) Qt.callLater(restoreFocus)

    function markWatched() {
        var w = !P.watched(meta);
        if (src) {
            Api.send("PUT", src === "discover" ? "discover" : src, w ? "/actions/scrobble" : "/actions/unscrobble", { ratingKey: meta.ratingKey }, function (d, err) {
                if (err) { Nav.toast(qsTr("Couldn't mark it: %1").arg(err)); return; }
                Nav.toast(w ? qsTr("Marked as watched") : qsTr("Marked as unwatched"));
                root.load();
            });
            return;
        }
        plex.setWatched(meta.ratingKey, w, function (d, err) {
            if (err) { Nav.toast(qsTr("Couldn't mark it: %1").arg(err)); return; }
            Nav.toast(w ? qsTr("Marked as watched") : qsTr("Marked as unwatched"));
            Nav.watchStateChanged();
        });
    }
    function trailer() {
        var t = extras.find(e => e.subtype === "trailer" || e.extraType === 1) || extras[0];
        if (t) Nav.play(t, true);
        else if (meta.primaryExtraKey) Api.get(src, meta.primaryExtraKey, {}, function (d) { var x = Api.items(d, root.src)[0]; if (x) Nav.play(x, true); });
    }
    function mediaInfo() {
        var md = (meta.Media || [])[version] || {};
        var part = (md.Part || [])[0] || {};
        var lines = [];
        lines.push({ label: qsTr("File"), detail: part.file ? part.file.split("/").pop() : (md.protocol || "-") });
        lines.push({ label: qsTr("Container"), detail: (md.container || part.container || "-") + (part.size ? "   " + (part.size / 1073741824).toFixed(2) + " GB" : "") });
        lines.push({ label: qsTr("Video"), detail: [md.videoResolution ? md.videoResolution + (isNaN(md.videoResolution) ? "" : "p") : "", (md.videoCodec || "").toUpperCase(), md.videoFrameRate || "", md.bitrate ? md.bitrate + " kbps" : ""].filter(x => x).join("   ") || "-" });
        (part.Stream || []).filter(s => s.streamType === 2).forEach(s => lines.push({ label: qsTr("Audio"), detail: s.displayTitle || s.codec }));
        (part.Stream || []).filter(s => s.streamType === 3).forEach(s => lines.push({ label: qsTr("Subtitles"), detail: s.displayTitle || s.codec }));
        Nav.choose(qsTr("Media info"), lines.map(l => Object.assign(l, { value: null })), function () {});
    }
    function chooseVersion() {
        var media = meta.Media || [];
        Nav.choose(qsTr("Version"), media.map((md, i) => ({
            label: [md.videoResolution ? (isNaN(md.videoResolution) ? md.videoResolution : md.videoResolution + "p") : "", (md.videoCodec || "").toUpperCase(), (md.audioCodec || "").toUpperCase()].filter(x => x).join(" · "),
            detail: md.Part && md.Part[0] && md.Part[0].file ? md.Part[0].file.split("/").pop() : (md.bitrate ? md.bitrate + " kbps" : ""),
            value: i, checked: i === root.version })), function (i) { root.version = i; });
    }
    function moreMenu() {
        var o = [];
        o.push({ label: P.watched(meta) ? qsTr("Mark unwatched") : qsTr("Mark watched"), value: "watched" });
        if (discoverKey) o.push({ label: onWatchlist ? qsTr("Remove from watchlist") : qsTr("Add to watchlist"), value: "watchlist" });
        if (extras.length || meta.primaryExtraKey) o.push({ label: qsTr("Play trailer"), value: "trailer" });
        if ((meta.Media || []).length > 1) o.push({ label: qsTr("Choose version"), value: "version" });
        if ((meta.Media || []).length) o.push({ label: qsTr("Media info"), value: "info" });
        if (meta.type === "episode" && meta.grandparentRatingKey) o.push({ label: qsTr("Go to show"), value: "show" });
        if (meta.type === "episode" && meta.parentRatingKey) o.push({ label: qsTr("Go to season"), value: "season" });
        if (meta.type === "season" && meta.parentRatingKey) o.push({ label: qsTr("Go to show"), value: "parent" });
        if (!src) o.push({ label: qsTr("Refresh metadata"), value: "refresh" });
        if (!src && meta.Collection && meta.Collection.length) o.push({ label: qsTr("Collections: %1").arg(meta.Collection.map(c => c.tag).join(", ")), value: "collection" });
        Nav.choose(meta.title || "", o, function (v) {
            switch (v) {
            case "watched": root.markWatched(); break;
            case "watchlist": root.toggleWatchlist(); break;
            case "trailer": root.trailer(); break;
            case "version": Qt.callLater(root.chooseVersion); break;
            case "info": Qt.callLater(root.mediaInfo); break;
            case "show": Nav.open({ type: "show", ratingKey: meta.grandparentRatingKey, title: meta.grandparentTitle, _src: root.src }); break;
            case "season": Nav.open({ type: "season", ratingKey: meta.parentRatingKey, title: meta.parentTitle, _src: root.src }); break;
            case "parent": Nav.open({ type: "show", ratingKey: meta.parentRatingKey, title: meta.parentTitle, _src: root.src }); break;
            case "refresh": Api.send("PUT", "", "/library/metadata/" + meta.ratingKey + "/refresh", {}, function () { Nav.toast(qsTr("Refreshing metadata")); }); break;
            case "collection": {
                var c = meta.Collection[0];
                Nav.openList("/library/sections/" + meta.librarySectionID + "/all?collection=" + c.id, c.tag, "");
                break;
            }
            }
        });
    }
    Keys.onMenuPressed: moreMenu()

    // ---- backdrop

    Image {
        id: backdrop
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        source: plex.imageUrl(root.meta.art || root.meta.grandparentArt || root.meta.parentArt || "", 1920, 1080)
        opacity: status === Image.Ready ? 0.35 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.bg }
            GradientStop { position: 0.7; color: Qt.rgba(0.055, 0.055, 0.063, 0.55) }
            GradientStop { position: 1.0; color: Qt.rgba(0.055, 0.055, 0.063, 0.2) }
        }
    }

    Flickable {
        id: page
        anchors.fill: parent
        contentHeight: body.height + Theme.px(80)
        interactive: false
        Behavior on contentY { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        function reveal(item) {
            var p = item.mapToItem(body, 0, 0);
            var target = Math.max(0, Math.min(p.y - Theme.px(120), contentHeight - height));
            if (p.y < contentY + Theme.px(80) || p.y + item.height > contentY + height - Theme.px(40)) contentY = target;
        }

        Column {
            id: body
            width: parent.width
            spacing: Theme.px(48)
            topPadding: Theme.px(96)

            Row {
                x: Theme.margin
                spacing: Theme.px(56)

                Rectangle {
                    width: Theme.px(root.meta.type === "episode" ? 520 : 340)
                    height: root.meta.type === "episode" ? width * 9 / 16 : width * 1.5
                    radius: Theme.radius
                    color: Theme.panel
                    clip: true
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        source: plex.imageUrl(root.meta.type === "episode" ? (root.meta.thumb || "") : (root.meta.thumb || root.meta.parentThumb || ""),
                                              parent.width * 1.2, parent.height * 1.2)
                    }
                }

                Column {
                    width: root.width - Theme.margin * 2 - Theme.px(root.meta.type === "episode" ? 520 : 340) - Theme.px(56)
                    spacing: Theme.px(18)

                    Text {
                        visible: root.meta.type === "episode" || root.isSeason
                        text: root.meta.type === "episode" ? (root.meta.grandparentTitle || "") : (root.meta.parentTitle || "")
                        font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.DemiBold
                        color: Theme.dim
                    }
                    Text {
                        width: parent.width
                        text: root.meta.title || ""
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold
                        color: Theme.text
                    }
                    Text {
                        width: parent.width
                        text: [P.episodeCode(root.meta), root.meta.year || "", root.meta.contentRating || "",
                               P.duration(root.meta.duration),
                               root.isShow && root.meta.childCount ? root.meta.childCount + qsTr(" seasons") : "",
                               root.meta.audienceRating ? "★ " + Number(root.meta.audienceRating).toFixed(1) : "",
                               root.meta.studio || ""]
                              .filter(x => x !== "" && x !== undefined).join("   ·   ")
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium
                        color: Theme.accent
                    }
                    Text {
                        width: parent.width
                        visible: (root.meta.Genre || []).length > 0 || (root.meta.Director || []).length > 0
                        text: [(root.meta.Genre || []).map(g => g.tag).join(", "),
                               (root.meta.Director || []).length ? qsTr("Directed by %1").arg(root.meta.Director.map(d => d.tag).join(", ")) : ""]
                              .filter(x => x).join("   ·   ")
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: Theme.sizeSmall
                        color: Theme.dim
                    }
                    Text {
                        width: parent.width
                        visible: !!root.meta.tagline
                        text: root.meta.tagline || ""
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.italic: true
                        color: Theme.dim
                    }
                    Text {
                        width: parent.width
                        text: root.meta.summary || ""
                        wrapMode: Text.WordWrap
                        maximumLineCount: 5
                        elide: Text.ElideRight
                        lineHeight: 1.25
                        font.family: Theme.font; font.pixelSize: Theme.sizeBody
                        color: Theme.text
                    }
                    Text {
                        visible: root.isShow && root.onDeck !== null
                        text: root.onDeck ? qsTr("Up next: ") + P.episodeCode(root.onDeck) + "  " + root.onDeck.title : ""
                        font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Medium
                        color: Theme.dim
                    }
                    Text {
                        visible: root.protectedTitle
                        width: parent.width; wrapMode: Text.WordWrap
                        text: protectedPlayer.available ? qsTr("Protected with DRM by the studio: plays in the protected player (Widevine)")
                                                        : qsTr("Protected with DRM by the studio: it plays in a browser (Firefox), not in %1.").arg(appName)
                        font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Medium
                        color: Theme.dim
                    }
                    Text {
                        visible: root.isDiscover
                        text: root.localCopy ? qsTr("On your server %1").arg(plex.serverName)
                             : root.freeCopy ? qsTr("Free to watch on Plex Movies & Shows")
                             : qsTr("Not on your server or free on Plex")
                        font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Medium
                        color: root.playable ? Theme.accent : Theme.dim
                    }

                    Row {
                        id: buttons
                        topPadding: Theme.px(12)
                        spacing: Theme.px(18)
                        FocusButton {
                            id: playBtn
                            focus: visible
                            primary: true
                            visible: root.playTarget !== null && root.playTarget !== undefined
                            icon: "play_arrow"
                            text: root.playLabel()
                            onClicked: root.playWith(root.playTarget, false)
                            onActiveFocusChanged: if (activeFocus) page.contentY = 0
                        }
                        FocusButton {
                            id: fromStartBtn
                            visible: !root.isDiscover && !!root.playTarget && root.playTarget.viewOffset > 0
                            icon: "restart_alt"
                            text: qsTr("From the start")
                            onClicked: root.playWith(root.playTarget, true)
                            onActiveFocusChanged: if (activeFocus) page.contentY = 0
                        }
                        FocusButton {
                            id: trailerBtn
                            visible: root.extras.length > 0 || !!root.meta.primaryExtraKey
                            icon: "movie"
                            text: qsTr("Trailer")
                            onClicked: root.trailer()
                            onActiveFocusChanged: if (activeFocus) page.contentY = 0
                        }
                        FocusButton {
                            id: watchedBtn
                            focus: !playBtn.visible
                            visible: !root.isDiscover
                            icon: P.watched(root.meta) ? "visibility_off" : "done_all"
                            text: P.watched(root.meta) ? qsTr("Unwatched") : qsTr("Watched")
                            onClicked: root.markWatched()
                            onActiveFocusChanged: if (activeFocus) page.contentY = 0
                        }
                        FocusButton {
                            id: watchlistBtn
                            focus: !playBtn.visible && !watchedBtn.visible
                            visible: root.discoverKey !== ""
                            icon: root.onWatchlist ? "check" : "playlist_play"
                            text: root.onWatchlist ? qsTr("On watchlist") : qsTr("Watchlist")
                            onClicked: root.toggleWatchlist()
                            onActiveFocusChanged: if (activeFocus) page.contentY = 0
                        }
                        FocusButton {
                            id: moreBtn
                            icon: "more_horiz"
                            text: qsTr("More")
                            onClicked: root.moreMenu()
                            onActiveFocusChanged: if (activeFocus) page.contentY = 0
                        }
                        // left/right walks the visible buttons
                        function visibleButtons() { return [playBtn, fromStartBtn, trailerBtn, watchedBtn, watchlistBtn, moreBtn].filter(b => b.visible); }
                        function step(d) {
                            var b = visibleButtons();
                            var i = b.findIndex(x => x.activeFocus);
                            if (i + d < 0) { Nav.focusRail(); return; }
                            if (i + d < b.length) b[i + d].forceActiveFocus();
                        }
                        Keys.onLeftPressed: step(-1)
                        Keys.onRightPressed: step(1)
                        Keys.onDownPressed: {
                            if (lower.count > 0) lower.itemAt(0).forceActiveFocus();
                            else if (root.isSeason && episodes.count > 0) episodes.itemAt(0).forceActiveFocus();
                        }
                    }
                }
            }

            // a season's episodes, as a list
            Column {
                visible: root.isSeason
                width: parent.width
                spacing: Theme.px(14)
                Text {
                    x: Theme.margin
                    text: qsTr("Episodes")
                    font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.DemiBold
                    color: Theme.dim
                }
                Repeater {
                    id: episodes
                    model: root.isSeason ? root.children : []
                    EpisodeRow {
                        required property var modelData
                        required property int index
                        x: Theme.margin
                        width: root.width - Theme.margin * 2
                        item: modelData
                        onActivated: Nav.play(modelData, false)
                        onActiveFocusChanged: if (activeFocus) page.reveal(this)
                        Keys.onUpPressed: { if (index === 0) playBtn.visible ? playBtn.forceActiveFocus() : moreBtn.forceActiveFocus(); else episodes.itemAt(index - 1).forceActiveFocus(); }
                        Keys.onDownPressed: {
                            if (index < episodes.count - 1) episodes.itemAt(index + 1).forceActiveFocus();
                            else if (lower.count > 0) lower.itemAt(0).forceActiveFocus();
                        }
                        Keys.onLeftPressed: Nav.focusRail()
                        Keys.onPressed: (e) => {
                            if (e.key === Qt.Key_X) {           // X: watched / unwatched
                                var w = !P.watched(modelData);
                                plex.setWatched(modelData.ratingKey, w, function (d, err) { if (err) Nav.toast(qsTr("Couldn't mark it: %1").arg(err)); else Nav.watchStateChanged(); });
                                e.accepted = true;
                            } else if (e.key === Qt.Key_Menu) { Nav.open(modelData); e.accepted = true; }
                        }
                    }
                }
            }

            // seasons, extras, cast, related
            Column {
                id: lowerCol
                width: parent.width
                spacing: Theme.px(48)
                Repeater {
                    id: lower
                    model: {
                        var rows = [];
                        if (root.isShow && root.children.length) rows.push({ title: qsTr("Seasons"), items: root.children });
                        if (root.extras.length) rows.push({ title: qsTr("Trailers & extras"), items: root.extras, wide: true, extras: true });
                        if (!root.isSeason && root.cast.length)
                            rows.push({ title: qsTr("Cast & crew"), people: true,
                                        items: root.cast.map(r => ({ title: r.tag, year: r.role, thumb: r.thumb, type: "person", id: r.id, tag: r.tag, _src: root.src })) });
                        if (root.related.length) rows.push({ title: qsTr("More like this"), items: root.related });
                        return rows;
                    }
                    MediaRow {
                        required property var modelData
                        required property int index
                        title: modelData.title
                        items: modelData.items
                        wide: !!modelData.wide
                        square: !!modelData.people
                        onActivated: (item) => {
                            if (modelData.extras) Nav.play(item, true);
                            else if (modelData.people) Nav.openPerson(item, root.src, root.meta.librarySectionID || "");
                            else Nav.open(item);
                        }
                        onLeftEdge: Nav.focusRail()
                        onActiveFocusChanged: if (activeFocus) page.reveal(this)
                        Keys.onUpPressed: {
                            if (index > 0) lower.itemAt(index - 1).forceActiveFocus();
                            else if (root.isSeason && episodes.count > 0) episodes.itemAt(episodes.count - 1).forceActiveFocus();
                            else (playBtn.visible ? playBtn : moreBtn).forceActiveFocus();
                        }
                        Keys.onDownPressed: { if (index < lower.count - 1) lower.itemAt(index + 1).forceActiveFocus(); }
                    }
                }
            }
        }
    }

    Row {
        anchors { right: parent.right; bottom: parent.bottom; margins: Theme.px(36) }
        spacing: Theme.px(28)
        ButtonHint { button: "a"; label: qsTr("Select") }
        ButtonHint { visible: root.isSeason; button: "x"; label: qsTr("Watched") }
        ButtonHint { button: "start"; label: qsTr("More") }
        ButtonHint { button: "b"; label: qsTr("Back") }
    }
}
