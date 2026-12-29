// One track in a list: number (or a playing mark), title, artist, length.
import QtQuick
import "Plex.js" as P

Rectangle {
    id: root
    property var track: ({})
    property int number: 0
    property bool focused: false
    property bool nowPlaying: false
    property bool showArtist: false
    height: Theme.px(72)
    radius: Theme.radius - 4
    color: focused ? Theme.accent : "transparent"

    Item {
        id: num
        width: Theme.px(64); height: parent.height
        Text {
            anchors.centerIn: parent
            visible: !root.nowPlaying
            text: root.number
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: root.focused ? Theme.onAccent : Theme.faint
        }
        Icon { anchors.centerIn: parent; visible: root.nowPlaying; name: "volume_up"; size: Theme.px(28); color: root.focused ? Theme.onAccent : Theme.accent }
    }
    Column {
        anchors { left: num.right; right: len.left; rightMargin: Theme.px(20); verticalCenter: parent.verticalCenter }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: root.track.title || ""
            font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium
            color: root.focused ? Theme.onAccent : root.nowPlaying ? Theme.accent : Theme.text
        }
        Text {
            visible: root.showArtist || (!!root.track.originalTitle && root.track.originalTitle !== root.track.grandparentTitle)
            width: parent.width; elide: Text.ElideRight
            text: root.track.originalTitle || root.track.grandparentTitle || ""
            font.family: Theme.font; font.pixelSize: Theme.sizeTiny; color: root.focused ? Theme.onAccent : Theme.dim
        }
    }
    Text {
        id: len
        anchors { right: parent.right; rightMargin: Theme.px(20); verticalCenter: parent.verticalCenter }
        text: P.clock((root.track.duration || 0) / 1000)
        font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: root.focused ? Theme.onAccent : Theme.dim
    }
}
