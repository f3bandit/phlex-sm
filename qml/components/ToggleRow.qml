// A setting that's on or off; A flips it.
import QtQuick

FocusScope {
    id: root
    property string label
    property string detail
    property bool checked
    signal toggled()
    height: Theme.px(detail ? 104 : 84)
    Keys.onReturnPressed: root.toggled()

    Rectangle {
        anchors.fill: parent; radius: Theme.radius
        color: root.activeFocus ? Theme.panelHi : Theme.panel
        border.width: root.activeFocus ? Theme.focusWidth : 1
        border.color: root.activeFocus ? Theme.accent : Theme.line
    }
    Column {
        anchors { left: parent.left; leftMargin: Theme.px(28); right: sw.left; rightMargin: Theme.px(20); verticalCenter: parent.verticalCenter }
        spacing: Theme.px(4)
        Text { text: root.label; font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium; color: Theme.text }
        Text { visible: root.detail !== ""; width: parent.width; elide: Text.ElideRight; text: root.detail; font.family: Theme.font; font.pixelSize: Theme.sizeTiny; color: Theme.dim }
    }
    Rectangle {
        id: sw
        anchors { right: parent.right; rightMargin: Theme.px(28); verticalCenter: parent.verticalCenter }
        width: Theme.px(84); height: Theme.px(44); radius: height / 2
        color: root.checked ? Theme.accent : Theme.line
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Rectangle {
            width: Theme.px(34); height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: root.checked ? parent.width - width - Theme.px(5) : Theme.px(5)
            Behavior on x { NumberAnimation { duration: Theme.animFast } }
            color: root.checked ? Theme.onAccent : Theme.dim
        }
    }
    MouseArea { anchors.fill: parent; onClicked: { root.forceActiveFocus(); root.toggled() } }
}
