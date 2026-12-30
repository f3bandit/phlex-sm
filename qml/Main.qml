// The window: Phosphor background, the menu on the left, pages on a stack, and the player on top when playing.
import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtCore
import "Plex.js" as P

ApplicationWindow {
    id: win
    readonly property var menuPrefs: Prefs.menu
    width: 1920
    height: 1080
    visible: true
    visibility: Qt.application.arguments.indexOf("--windowed") >= 0 ? Window.Windowed : Window.FullScreen
    title: appName
    color: Theme.bg

    Component.onCompleted: Theme.scale = Qt.binding(() => Math.min(win.height / 1080, win.width / 1920))

    property bool playing: player.active

    HexBackground { anchors.fill: parent }

    // ---- navigation


    readonly property var navEntries: {
        var e = [ { id: "home", icon: "home", label: qsTr("Home") }, { id: "search", icon: "search", label: qsTr("Search") } ];
        if (menuPrefs.showDiscover) e.push({ id: "discover", icon: "star", label: qsTr("Discover") });
        if (menuPrefs.showWatchlist) e.push({ id: "watchlist", icon: "playlist_play", label: qsTr("Watchlist") });
        if (menuPrefs.showMoviesAndShows) e.push({ id: "vod", icon: "video_library", label: qsTr("Movies & Shows") });
        if (menuPrefs.showLiveTv) e.push({ id: "livetv", icon: "live_tv", label: qsTr("Live TV") });
        for (var i = 0; i < libraries.length; i++) {
            var l = libraries[i];
            e.push({ id: "lib:" + l.key, icon: l.type === "show" ? "tv" : l.type === "artist" ? "music_note" : l.type === "photo" ? "photo_library" : "movie", label: l.title, library: l });
        }
        if (music.active) e.push({ id: "nowplaying", icon: "music_note", label: music.current ? music.current.title : qsTr("Now playing") });
        if (plex.homeUsers.length > 1) e.push({ id: "user", icon: "switch_account", label: plex.userName || qsTr("Switch user") });
        e.push({ id: "settings", icon: "settings", label: qsTr("Settings") });
        return e;
    }
    property var libraries: []
    property string section: "home"

    function loadLibraries() {
        plex.get("/library/sections", {}, function (data, err) {
            if (err) return;
            win.libraries = P.items(data).filter(l => ["movie", "show", "artist", "photo"].indexOf(l.type) >= 0);
        });
    }
    Connections {
        target: plex
        function onServerChanged() {
            if (plex.serverReady) { win.loadLibraries(); win.goSection(menuPrefs.startPage || "home"); }
        }
        function onSignedInChanged() { if (!plex.signedIn) { win.libraries = []; stack.clear(); } }
    }

    function goSection(id) {
        if (id === "user") { plex.chooseUser(); return; }
        section = id;
        if (id === "home") stack.replace(null, homePage);
        else if (id === "search") stack.replace(null, searchPage);
        else if (id === "settings") stack.replace(null, settingsPage);
        else if (id === "discover") stack.replace(null, homePage, { src: "discover", path: "/hubs/sections/home", emptyText: qsTr("Nothing to discover right now") });
        else if (id === "watchlist") stack.replace(null, libraryPage, { src: "discover", listKey: "/library/sections/watchlist/all", listTitle: qsTr("Watchlist") });
        else if (id === "vod") stack.replace(null, homePage, { src: "vod", path: "/hubs/sections/movies", emptyText: qsTr("Plex's free movies and shows aren't available right now") });
        else if (id === "livetv") stack.replace(null, liveTvPage);
        else if (id === "nowplaying") stack.replace(null, nowPlayingPage);
        else if (id.indexOf("lib:") === 0) {
            var entry = navEntries.find(e => e.id === id);
            if (!entry) { section = "home"; stack.replace(null, homePage); }
            else stack.replace(null, libraryPage, { library: entry.library });
        }
        focusContent();
    }

    // open whatever was picked: a details page, or straight into playback
    function open(item) {
        if (!item) return;
        var src = item._src || "";
        // Live TV: a programme or a channel tunes in
        if (src === "epg") {
            var md = (item.Media || [])[0] || {};
            var chanId = md.channelIdentifier || (item.type === "channel" ? item.id : "");
            if (chanId) {
                music.pause();
                player.start({ _src: "epg", _live: true, type: "channel", _partKey: "/library/parts/" + chanId + ".m3u8",
                               title: md.channelTitle || item.grandparentTitle || item.title, programme: item,
                               thumb: md.channelThumb || item.thumb, art: item.art }, false);
                return;
            }
        }
        switch (item.type) {
        case "movie": case "episode": case "show": case "season":
            stack.push(detailPage, { ratingKey: item.ratingKey, preview: item, src: src });
            break;
        case "clip": case "trailer":
            win.play(item, true);
            break;
        case "collection": case "playlist":
            if (item.playlistType === "audio" || item.playlistType === "photo") stack.push(libraryPage, { listKey: item.key, listTitle: item.title, src: src });
            else stack.push(libraryPage, { listKey: item.key, listTitle: item.title, src: src });
            break;
        case "artist":
            stack.push(artistPage, { item: item });
            break;
        case "album":
            stack.push(albumPage, { item: item });
            break;
        case "track":
            music.playItems([item], 0);
            break;
        case "photo":
            stack.push(photoPage, { item: item });
            break;
        case "photoalbum":
            stack.push(libraryPage, { listKey: item.key, listTitle: item.title, src: src });
            break;
        case "person":
            stack.push(personPage, { person: item });
            break;
        default:
            if (item.key) stack.push(libraryPage, { listKey: item.key, listTitle: item.title || "", src: src });
        }
    }

    function play(item, fromStart) { music.pause(); player.start(item, fromStart); }

    function back() {
        if (sheet.shown) { sheet.close(); return; }
        if (stack.depth > 1) { stack.pop(); focusContent(); return; }
        if (!rail.activeFocus) rail.forceActiveFocus();
    }

    function focusContent() {
        Qt.callLater(function () { if (stack.currentItem) stack.currentItem.forceActiveFocus(); });
    }

    // ---- layout

    FocusScope {
        id: shell
        anchors.fill: parent
        visible: plex.signedIn && !plex.choosingUser && plex.serverReady && !win.playing
        focus: visible
        // B (Escape) goes back wherever nothing on the page used it
        Keys.onEscapePressed: win.back()

        StackView {
            id: stack
            anchors { fill: parent; leftMargin: rail.collapsedWidth }
            focus: true
            pushEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.anim } }
            pushExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.animFast } }
            popEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.anim } }
            popExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.animFast } }
            replaceEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.anim } }
            replaceExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.animFast } }
        }

        NavRail {
            id: rail
            entries: win.navEntries
            currentId: win.section
            onChosen: (id) => win.goSection(id)
            onRightEdge: win.focusContent()
        }
    }

    // sign-in and server choice, before anything else
    SignInScreen {
        anchors.fill: parent
        visible: !plex.signedIn
        focus: visible
        onVisibleChanged: if (visible) forceActiveFocus()
    }
    UserScreen {
        anchors.fill: parent
        visible: plex.signedIn && plex.choosingUser && !win.playing
    }
    ServerScreen {
        anchors.fill: parent
        visible: plex.signedIn && !plex.choosingUser && !plex.serverReady
        onVisibleChanged: if (visible) forceActiveFocus()
    }

    PlayerScreen {
        id: player
        anchors.fill: parent
        onFinished: { win.focusContent(); }
    }

    // ---- updates from the GitHub releases
    property bool updateChecked: false
    property bool updateUserAsked: false         // show download errors only once the user chose to update
    property string updatePending: ""            // "update" or "restart": waits until nothing is playing
    function promptUpdate() {
        if (win.playing || protectedPlayer.running) { win.updatePending = "update"; return; }
        win.updatePending = "";
        sheet.open(qsTr("Phlex-SM %1 is available").arg(updater.latestVersion),
                   [{ label: qsTr("Update now"), detail: qsTr("Downloads it, checks it and installs it (you're on %1)").arg(appVersion), value: "update" },
                    { label: qsTr("Later"), detail: qsTr("Settings > Check for updates installs it any time"), value: "later" }],
                   function (v) { if (v === "update") { win.updateUserAsked = true; updater.download(); } });
    }
    function promptRestart() {
        if (win.playing || protectedPlayer.running) { win.updatePending = "restart"; return; }
        win.updatePending = "";
        sheet.open(qsTr("Phlex-SM %1 is installed").arg(updater.latestVersion),
                   [{ label: qsTr("Restart now"), detail: qsTr("Opens the new version"), value: "restart" },
                    { label: qsTr("Later"), detail: qsTr("The new version opens next time you start Phlex-SM"), value: "later" }],
                   function (v) { if (v === "restart") { music.stop(); updater.restart(); } });
    }
    onPlayingChanged: if (!playing && updatePending !== "") Qt.callLater(updatePending === "update" ? promptUpdate : promptRestart)
    Timer {
        interval: 8000
        running: plex.signedIn && Prefs.updates.autoCheck && !win.updateChecked
        onTriggered: { win.updateChecked = true; updater.check(); }
    }
    Connections {
        target: updater
        function onUpdateAvailable(version) { win.promptUpdate() }
        function onChanged() {
            if (updater.state === "ready") win.promptRestart();
            else if (updater.state === "error" && win.updateUserAsked) { win.updateUserAsked = false; toast.show(updater.error); }
        }
    }
    Connections {
        target: protectedPlayer
        function onRunningChanged() { if (!protectedPlayer.running && win.updatePending !== "") Qt.callLater(win.updatePending === "update" ? win.promptUpdate : win.promptRestart) }
    }
    // download progress, bottom right, while the update comes in
    Rectangle {
        visible: updater.state === "downloading"
        anchors { right: parent.right; bottom: parent.bottom; margins: Theme.px(40) }
        width: Theme.px(420); height: Theme.px(84); radius: Theme.radius
        color: Theme.panelHi; border.color: Theme.line; border.width: 1
        z: 150
        Column {
            anchors { fill: parent; margins: Theme.px(18) }
            spacing: Theme.px(10)
            Text {
                text: qsTr("Downloading Phlex-SM %1   %2%").arg(updater.latestVersion).arg(Math.round(updater.progress * 100))
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.Medium; color: Theme.text
            }
            Rectangle {
                width: parent.width; height: Theme.px(6); radius: height / 2; color: Theme.line
                Rectangle { width: parent.width * updater.progress; height: parent.height; radius: parent.radius; color: Theme.accent }
            }
        }
    }

    MusicPlayer { id: music }
    ChoiceSheet { id: sheet }
    Toast { id: toast }

    Component { id: homePage; HomeScreen {} }
    Component { id: searchPage; SearchScreen {} }
    Component { id: settingsPage; SettingsScreen {} }
    Component { id: libraryPage; LibraryScreen {} }
    Component { id: detailPage; DetailScreen {} }
    Component { id: liveTvPage; LiveTvScreen {} }
    Component { id: personPage; PersonScreen {} }
    Component { id: artistPage; ArtistScreen {} }
    Component { id: albumPage; AlbumScreen {} }
    Component { id: photoPage; PhotoScreen {} }
    Component { id: nowPlayingPage; NowPlayingScreen {} }
    Component { id: controllerPage; ControllerScreen {} }

    // the protected player runs in its own window and reads the controller itself: none of its presses reach the app
    Binding { target: gamepad; property: "suspended"; value: protectedPlayer.running }
    // when it closes, progress and ticks are fetched again
    Connections {
        target: protectedPlayer
        function onError(text) { toast.show(qsTr("Protected player: %1").arg(text)) }
        function onFinished(ms, ended) { Nav.watchStateChanged(); win.focusContent(); }
    }

    Connections {
        target: Nav
        function onOpen(item) { win.open(item) }
        function onPlay(item, fromStart) { win.play(item, fromStart) }
        function onGoSection(id) { win.goSection(id) }
        function onBack() { win.back() }
        function onToast(message) { toast.show(message) }
        function onChoose(title, options, onChoose) { sheet.open(title, options, onChoose) }
        function onFocusRail() { rail.forceActiveFocus() }
        function onOpenList(key, title, src) { stack.push(libraryPage, { listKey: key, listTitle: title, src: src || "" }) }
        function onPromptUpdate() { win.promptUpdate() }
        function onOpenController() { stack.push(controllerPage); win.focusContent(); }
        function onPromptRestart() { win.promptRestart() }
        function onOpenPerson(person, src, sectionId) { stack.push(personPage, { person: person, sectionId: sectionId }) }
    }
}
