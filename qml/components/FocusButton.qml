// A pill button for the controller: accent fill when focused, A (Return) presses it.
import QtQuick

FocusScope {
    id: root
    property string text
    property string icon
    property bool primary: false
    property bool compact: false
    signal clicked()

    implicitWidth: row.implicitWidth + Theme.px(compact ? 32 : 48)
    implicitHeight: Theme.px(compact ? 56 : 68)
    activeFocusOnTab: true

    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.activeFocus ? Theme.accent : (root.primary ? Theme.panelHi : Theme.panel)
        border.color: root.activeFocus ? Theme.accent : Theme.line
        border.width: Theme.px(2)
        scale: root.activeFocus ? 1.04 : 1.0
        Behavior on scale { NumberAnimation { duration: Theme.animFast } }
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.px(12)
        Icon {
            visible: root.icon !== ""
            name: root.icon
            size: Theme.px(root.compact ? 28 : 34)
            color: root.activeFocus ? Theme.onAccent : Theme.text
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            visible: root.text !== ""
            text: root.text
            font.family: Theme.font
            font.pixelSize: root.compact ? Theme.sizeSmall : Theme.sizeBody
            font.weight: Font.DemiBold
            color: root.activeFocus ? Theme.onAccent : Theme.text
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    MouseArea { anchors.fill: parent; onClicked: { root.forceActiveFocus(); root.clicked() } }
}
