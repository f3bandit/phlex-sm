// What's playing: big cover, track, a progress bar and the queue.
// A play/pause, LB/RB previous/next, Left/Right seek 10 s, X shuffle, Y repeat; Down to the queue, where A jumps.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    readonly property var t: music.current || ({})

    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: plex.imageUrl(root.t.grandparentArt || root.t.art || "", 1920, 1080)
        opacity: status === Image.Ready ? 0.22 : 0
    }

    Item {
        id: controls
        focus: true
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; leftMargin: Theme.margin }
        width: parent.width * 0.5
        Keys.onReturnPressed: music.toggle()
        Keys.onPressed: (e) => {
            switch (e.key) {
            case Qt.Key_PageUp: music.previous(); break;
            case Qt.Key_PageDown: music.next(); break;
            case Qt.Key_Left: music.seekBy(-10); break;
            case Qt.Key_Right: music.seekBy(10); break;
            case Qt.Key_X: music.setShuffle(!music.shuffle); break;
            case Qt.Key_Y: music.repeat = music.repeat === "off" ? "all" : music.repeat === "all" ? "one" : "off"; break;
            case Qt.Key_Down: queue.forceActiveFocus(); break;
            default: return;
            }
            e.accepted = true;
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.px(26)
            Rectangle {
                width: Theme.px(480); height: width; radius: Theme.radius; color: Theme.panel; clip: true
                border.width: controls.activeFocus ? Theme.focusWidth : 0; border.color: Theme.accent
                Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; source: plex.imageUrl(root.t.parentThumb || root.t.thumb || "", 600, 600) }
            }
            Column {
                spacing: Theme.px(6)
                Text { width: Theme.px(760); elide: Text.ElideRight; text: root.t.title || qsTr("Nothing playing"); font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.Bold; color: Theme.text }
                Text { width: Theme.px(760); elide: Text.ElideRight; text: [root.t.originalTitle || root.t.grandparentTitle, root.t.parentTitle].filter(x => x).join("  ·  ")
                       font.family: Theme.font; font.pixelSize: Theme.sizeBody; color: Theme.dim }
            }
            Item {
                width: Theme.px(760); height: Theme.px(30)
                Rectangle {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: Theme.px(6); radius: 3; color: Qt.rgba(1, 1, 1, 0.18)
                    Rectangle { width: music.duration > 0 ? parent.width * music.position / music.duration : 0; height: parent.height; radius: 3; color: Theme.accent }
                }
            }
            Row {
                spacing: Theme.px(14)
                Text { text: P.clock(music.position) + " / " + P.clock(music.duration); font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim; width: Theme.px(220) }
                Icon { name: music.playing ? "pause" : "play_arrow"; size: Theme.px(40); color: Theme.accent }
                Icon { name: "shuffle"; size: Theme.px(32); color: music.shuffle ? Theme.accent : Theme.faint }
                Text { text: music.repeat === "one" ? "↻1" : "↻"; font.pixelSize: Theme.sizeBody; color: music.repeat === "off" ? Theme.faint : Theme.accent }
            }
            Row {
                spacing: Theme.px(26)
                ButtonHint { button: "a"; label: music.playing ? qsTr("Pause") : qsTr("Play") }
                ButtonHint { button: "lb"; label: qsTr("Previous / next") }
                ButtonHint { button: "x"; label: qsTr("Shuffle") }
                ButtonHint { button: "y"; label: qsTr("Repeat") }
            }
        }
    }

    Text {
        id: qTitle
        anchors { left: queue.left; bottom: queue.top; bottomMargin: Theme.px(14) }
        text: qsTr("Up next")
        font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.DemiBold; color: Theme.dim
    }
    ListView {
        id: queue
        anchors { right: parent.right; rightMargin: Theme.margin; top: parent.top; topMargin: Theme.px(150); bottom: parent.bottom; bottomMargin: Theme.px(60) }
        width: parent.width * 0.4
        clip: true
        model: music.order.map(i => music.queue[i])
        currentIndex: Math.max(0, music.order.indexOf(music.index))
        keyNavigationEnabled: true
        highlightMoveDuration: Theme.anim
        Keys.onReturnPressed: music.playIndex(music.order[currentIndex])
        Keys.onLeftPressed: controls.forceActiveFocus()
        Keys.onUpPressed: (e) => { if (currentIndex === 0) controls.forceActiveFocus(); else decrementCurrentIndex(); }
        delegate: TrackRow {
            required property var modelData
            required property int index
            width: queue.width
            track: modelData
            number: index + 1
            showArtist: true
            focused: ListView.isCurrentItem && queue.activeFocus
            nowPlaying: music.order[index] === music.index
        }
    }
}
