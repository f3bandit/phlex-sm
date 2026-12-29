// Search with the on-screen keyboard: results appear as you type, grouped by kind (movies, shows, episodes...).
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property var results: []
    property bool searching: false
    Keys.onLeftPressed: Nav.focusRail()

    Timer {
        id: debounce
        interval: 450
        onTriggered: {
            var q = keyboard.text.trim();
            if (q.length < 2) { root.results = []; return; }
            root.searching = true;
            var server = [], online = [];
            var show = function () {
                if (keyboard.text.trim() !== q) return;
                root.results = server.concat(online);
            };
            Api.get("", "/hubs/search", { query: q, limit: 20, includeCollections: 1 }, function (data, err) {
                root.searching = false;
                if (err) return;
                server = (Api.container(data).Hub || []).filter(h => (h.Metadata || []).length > 0
                    && ["movie", "show", "episode", "season", "collection", "artist", "album", "track"].indexOf(h.type) >= 0);
                show();
            });
            // Plex's own catalogue: free to watch on Plex, and everything else (for the watchlist)
            Api.get("discover", "/library/search", { query: q, limit: 20, searchTypes: "movies,tv", searchProviders: "discover,plexAVOD",
                                                    includeMetadata: 1, filterPeople: 1 }, function (data, err) {
                if (err) return;
                online = (Api.container(data).SearchResults || []).map(function (g) {
                    var src = g.id === "plex" ? "vod" : "discover";
                    var items = (g.SearchResult || []).map(r => r.Metadata).filter(m => m && m.ratingKey);
                    return { title: g.id === "plex" ? qsTr("Free on Plex") : qsTr("On Plex Discover"), type: "movie", Metadata: Api.tag(items, src) };
                }).filter(h => h.Metadata.length);
                show();
            });
        }
    }

    Column {
        id: left
        x: Theme.margin; y: Theme.px(64)
        spacing: Theme.px(32)
        Text {
            text: qsTr("Search")
            font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.Bold
            color: Theme.text
        }
        Rectangle {
            width: keyboard.width; height: Theme.px(84)
            radius: Theme.radius
            color: Theme.panel
            border.color: keyboard.activeFocus ? Theme.accent : Theme.line
            border.width: Theme.px(2)
            Row {
                anchors { left: parent.left; leftMargin: Theme.px(22); verticalCenter: parent.verticalCenter }
                spacing: Theme.px(16)
                Icon { name: "search"; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: keyboard.text !== "" ? keyboard.text : qsTr("Movies, shows, people…")
                    font.family: Theme.font; font.pixelSize: Theme.sizeBody
                    color: keyboard.text !== "" ? Theme.text : Theme.faint
                }
                Rectangle {   // caret
                    width: Theme.px(3); height: Theme.px(36); color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                    visible: keyboard.activeFocus
                    SequentialAnimation on opacity { loops: Animation.Infinite; NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } }
                }
            }
        }
        OnScreenKeyboard {
            id: keyboard
            focus: true
            onTextChanged: debounce.restart()
            onRightEdge: if (results.count > 0) results.itemAt(0).forceActiveFocus()
        }
        Row {
            spacing: Theme.px(28)
            ButtonHint { button: "x"; label: qsTr("Delete") }
            ButtonHint { button: "y"; label: qsTr("Space") }
        }
    }

    Flickable {
        id: resultsPane
        anchors { left: left.right; leftMargin: Theme.px(24); right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: Theme.px(64) }
        contentHeight: resultsCol.height
        clip: true
        interactive: false
        Behavior on contentY { NumberAnimation { duration: Theme.anim } }
        Column {
            id: resultsCol
            width: parent.width
            spacing: Theme.px(36)
            Repeater {
                id: results
                model: root.results
                MediaRow {
                    required property var modelData
                    required property int index
                    width: resultsCol.width
                    title: modelData.title
                    items: modelData.Metadata
                    wide: modelData.type === "episode"
                    square: modelData.type === "artist" || modelData.type === "album"
                    onActivated: (item) => Nav.open(item)
                    onLeftEdge: keyboard.forceActiveFocus()
                    onActiveFocusChanged: if (activeFocus) resultsPane.contentY = Math.max(0, y - Theme.px(10))
                    Keys.onUpPressed: if (index > 0) results.itemAt(index - 1).forceActiveFocus()
                    Keys.onDownPressed: if (index < results.count - 1) results.itemAt(index + 1).forceActiveFocus()
                }
            }
        }
        Text {
            visible: root.results.length === 0
            anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.px(120) }
            text: root.searching ? qsTr("Searching…") : (keyboard.text.trim().length >= 2 ? qsTr("Nothing found") : "")
            font.family: Theme.font; font.pixelSize: Theme.sizeHeading
            color: Theme.dim
        }
    }
}
