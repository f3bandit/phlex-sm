// A setting with a current value; A opens the choices.
import QtQuick

FocusScope {
    id: root
    property string label
    property string value
    property string icon: "chevron_right"
    signal clicked()
    height: Theme.px(84)
    Keys.onReturnPressed: root.clicked()

    Rectangle {
        anchors.fill: parent; radius: Theme.radius
        color: root.activeFocus ? Theme.panelHi : Theme.panel
        border.width: root.activeFocus ? Theme.focusWidth : 1
        border.color: root.activeFocus ? Theme.accent : Theme.line
    }
    Text {
        anchors { left: parent.left; leftMargin: Theme.px(28); verticalCenter: parent.verticalCenter }
        text: root.label; font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium; color: Theme.text
    }
    Row {
        anchors { right: parent.right; rightMargin: Theme.px(24); verticalCenter: parent.verticalCenter }
        spacing: Theme.px(12)
        Text { anchors.verticalCenter: parent.verticalCenter; text: root.value; font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim }
        Icon { anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: Theme.px(30); color: root.activeFocus ? Theme.accent : Theme.faint }
    }
    MouseArea { anchors.fill: parent; onClicked: { root.forceActiveFocus(); root.clicked() } }
}
