// An album: cover, artist, year, and its tracks. A plays from the chosen track; Play and Shuffle play it all;
// Start on a track adds it to the queue.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property var item: ({})
    property var album: item
    property var tracks: []

    function load() {
        Api.get("", "/library/metadata/" + item.ratingKey, {}, function (d) { var m = Api.items(d)[0]; if (m) root.album = m; });
        Api.get("", "/library/metadata/" + item.ratingKey + "/children", {}, function (d) { root.tracks = Api.items(d); });
    }
    Component.onCompleted: load()

    Row {
        id: head
        x: Theme.margin; y: Theme.px(72)
        spacing: Theme.px(48)
        Rectangle {
            width: Theme.px(320); height: width; radius: Theme.radius; color: Theme.panel; clip: true
            Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; source: plex.imageUrl(root.album.thumb || "", 400, 400) }
        }
        Column {
            width: root.width - Theme.margin * 2 - Theme.px(368)
            spacing: Theme.px(14)
            Text { text: root.album.parentTitle || ""; font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.DemiBold; color: Theme.dim }
            Text { width: parent.width; text: root.album.title || ""; elide: Text.ElideRight; font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold; color: Theme.text }
            Text {
                text: [root.album.year || "", root.tracks.length ? qsTr("%1 tracks").arg(root.tracks.length) : "",
                       P.duration(root.tracks.reduce((a, t) => a + (t.duration || 0), 0)), (root.album.Genre || []).map(g => g.tag).join(", ")].filter(x => x).join("   ·   ")
                font.family: Theme.font; font.pixelSize: Theme.sizeBody; color: Theme.accent
            }
            Text { width: parent.width; text: root.album.summary || ""; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                   font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim }
            Row {
                id: buttons
                topPadding: Theme.px(10)
                spacing: Theme.px(18)
                FocusButton { id: playBtn; focus: true; primary: true; icon: "play_arrow"; text: qsTr("Play"); onClicked: { music.setShuffle(false); music.playItems(root.tracks, 0); }
                              KeyNavigation.right: shuffleBtn }
                FocusButton { id: shuffleBtn; icon: "shuffle"; text: qsTr("Shuffle"); onClicked: { music.setShuffle(true); music.playItems(root.tracks, Math.floor(Math.random() * root.tracks.length)); }
                              KeyNavigation.left: playBtn; KeyNavigation.right: queueBtn }
                FocusButton { id: queueBtn; icon: "playlist_play"; text: qsTr("Add to queue"); onClicked: music.addToQueue(root.tracks); KeyNavigation.left: shuffleBtn }
                Keys.onDownPressed: list.forceActiveFocus()
                Keys.onLeftPressed: Nav.focusRail()
            }
        }
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; topMargin: Theme.px(36); leftMargin: Theme.margin; rightMargin: Theme.margin }
        model: root.tracks
        clip: true
        spacing: Theme.px(4)
        keyNavigationEnabled: true
        highlightMoveDuration: Theme.anim
        Keys.onUpPressed: (e) => { if (currentIndex === 0) playBtn.forceActiveFocus(); else decrementCurrentIndex(); }
        Keys.onReturnPressed: music.playItems(root.tracks, currentIndex)
        Keys.onMenuPressed: music.addToQueue([root.tracks[currentIndex]])
        Keys.onLeftPressed: Nav.focusRail()
        delegate: TrackRow {
            required property var modelData
            required property int index
            width: list.width
            track: modelData
            number: modelData.index || index + 1
            focused: ListView.isCurrentItem && list.activeFocus
            nowPlaying: music.current && music.current.ratingKey === modelData.ratingKey
        }
    }
}
