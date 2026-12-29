// An artist: photo, bio, their albums, and Play / Shuffle for everything by them.
import QtQuick

FocusScope {
    id: root
    property var item: ({})
    property var artist: item
    property var albums: []

    function load() {
        Api.get("", "/library/metadata/" + item.ratingKey, {}, function (d) { var m = Api.items(d)[0]; if (m) root.artist = m; });
        Api.get("", "/library/metadata/" + item.ratingKey + "/children", {}, function (d) { root.albums = Api.items(d); });
    }
    function allTracks(cb) { Api.get("", "/library/metadata/" + item.ratingKey + "/allLeaves", {}, function (d) { cb(Api.items(d)); }); }
    Component.onCompleted: load()

    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: plex.imageUrl(root.artist.art || "", 1920, 1080)
        opacity: status === Image.Ready ? 0.25 : 0
    }
    Row {
        id: head
        x: Theme.margin; y: Theme.px(72)
        spacing: Theme.px(48)
        Rectangle {
            width: Theme.px(260); height: width; radius: width / 2; color: Theme.panel; clip: true
            Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; source: plex.imageUrl(root.artist.thumb || "", 320, 320) }
        }
        Column {
            width: root.width - Theme.margin * 2 - Theme.px(308)
            spacing: Theme.px(14)
            anchors.verticalCenter: parent.verticalCenter
            Text { text: root.artist.title || ""; font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold; color: Theme.text }
            Text { text: [(root.artist.Genre || []).map(g => g.tag).join(", "), root.albums.length ? qsTr("%1 albums").arg(root.albums.length) : ""].filter(x => x).join("   ·   ")
                   font.family: Theme.font; font.pixelSize: Theme.sizeBody; color: Theme.accent }
            Text { width: parent.width; text: root.artist.summary || ""; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                   font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim }
            Row {
                topPadding: Theme.px(10)
                spacing: Theme.px(18)
                FocusButton { id: playBtn; focus: true; primary: true; icon: "play_arrow"; text: qsTr("Play all")
                              onClicked: root.allTracks(t => { music.setShuffle(false); music.playItems(t, 0); }); KeyNavigation.right: shuffleBtn }
                FocusButton { id: shuffleBtn; icon: "shuffle"; text: qsTr("Shuffle")
                              onClicked: root.allTracks(t => { music.setShuffle(true); music.playItems(t, Math.floor(Math.random() * t.length)); }); KeyNavigation.left: playBtn }
                Keys.onDownPressed: albumRow.forceActiveFocus()
                Keys.onLeftPressed: Nav.focusRail()
            }
        }
    }
    MediaRow {
        id: albumRow
        anchors { left: parent.left; right: parent.right; top: head.bottom; topMargin: Theme.px(56) }
        title: qsTr("Albums")
        items: root.albums
        square: true
        onActivated: (it) => Nav.open(it)
        onLeftEdge: Nav.focusRail()
        Keys.onUpPressed: playBtn.forceActiveFocus()
    }
}
