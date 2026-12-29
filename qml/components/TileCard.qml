// A card with just a name and an icon: a genre, a folder.
import QtQuick

FocusScope {
    id: root
    property string text
    property string icon: "folder"
    signal activated()
    Keys.onReturnPressed: root.activated()

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: root.activeFocus ? Theme.panelHi : Theme.panel
        border.width: root.activeFocus ? Theme.focusWidth : 1
        border.color: root.activeFocus ? Theme.accent : Theme.line
        scale: root.activeFocus ? 1.04 : 1
        Behavior on scale { NumberAnimation { duration: Theme.animFast } }
        Row {
            anchors { left: parent.left; leftMargin: Theme.px(24); right: parent.right; rightMargin: Theme.px(20); verticalCenter: parent.verticalCenter }
            spacing: Theme.px(16)
            Icon { name: root.icon; size: Theme.px(36); color: root.activeFocus ? Theme.accent : Theme.dim; anchors.verticalCenter: parent.verticalCenter }
            Text {
                width: parent.width - Theme.px(56)
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold
                color: Theme.text
            }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: { root.forceActiveFocus(); root.activated() } }
}
