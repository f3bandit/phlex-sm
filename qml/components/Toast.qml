// A short message at the bottom of the screen that fades away.
import QtQuick

Rectangle {
    id: root
    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.px(64) }
    width: label.implicitWidth + Theme.px(64)
    height: Theme.px(72)
    radius: height / 2
    color: Theme.panelHi
    border.color: Theme.accent
    border.width: Theme.px(2)
    opacity: 0
    visible: opacity > 0
    z: 200
    function show(msg) { label.text = msg; opacity = 1; timer.restart(); }
    Behavior on opacity { NumberAnimation { duration: Theme.anim } }
    Text { id: label; anchors.centerIn: parent; font.family: Theme.font; font.pixelSize: Theme.sizeBody; color: Theme.text }
    Timer { id: timer; interval: 3500; onTriggered: root.opacity = 0 }
}
