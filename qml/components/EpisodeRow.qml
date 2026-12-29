// One episode in a season's list: thumbnail, number and title, length, and the start of its summary.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property var item: ({})
    signal activated()
    height: Theme.px(190)
    Keys.onReturnPressed: root.activated()

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: root.activeFocus ? Theme.panelHi : Qt.rgba(0.09, 0.09, 0.106, 0.6)
        border.width: root.activeFocus ? Theme.focusWidth : 1
        border.color: root.activeFocus ? Theme.accent : Theme.line
    }
    Rectangle {
        id: thumb
        x: Theme.px(16); anchors.verticalCenter: parent.verticalCenter
        width: Theme.px(280); height: width * 9 / 16
        radius: Theme.radius - 4
        color: Theme.panel
        clip: true
        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            source: plex.imageUrl(root.item.thumb || "", 400, 225)
        }
        Rectangle {
            visible: P.progress(root.item) > 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(8) }
            height: Theme.px(5); radius: height / 2; color: Qt.rgba(0, 0, 0, 0.6)
            Rectangle { width: parent.width * P.progress(root.item); height: parent.height; radius: parent.radius; color: Theme.accent }
        }
        Rectangle {
            visible: P.watched(root.item)
            anchors { top: parent.top; right: parent.right; margins: Theme.px(8) }
            width: Theme.px(32); height: width; radius: width / 2; color: Qt.rgba(0, 0, 0, 0.6)
            Icon { anchors.centerIn: parent; name: "check"; size: Theme.px(22); color: Theme.accent }
        }
    }
    Column {
        anchors { left: thumb.right; leftMargin: Theme.px(28); right: parent.right; rightMargin: Theme.px(28); verticalCenter: parent.verticalCenter }
        spacing: Theme.px(8)
        Text {
            width: parent.width; elide: Text.ElideRight
            text: (root.item.index !== undefined ? root.item.index + ".  " : "") + (root.item.title || "")
            font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold
            color: Theme.text
        }
        Text {
            text: [P.duration(root.item.duration), root.item.originallyAvailableAt || ""].filter(x => x).join("   ·   ")
            font.family: Theme.font; font.pixelSize: Theme.sizeTiny; color: Theme.accent
        }
        Text {
            width: parent.width
            text: root.item.summary || ""
            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
        }
    }
    MouseArea { anchors.fill: parent; onClicked: { root.forceActiveFocus(); root.activated() } }
}
