// A controller button drawn as a small glyph (A, B, X, Y, Start...), for on-screen hints.
import QtQuick

Row {
    id: root
    property string button: "a"         // a, b, x, y, start, lb, rb, lt, rt
    property string label: ""
    spacing: Theme.px(10)

    readonly property var colors: ({ a: "#5cb85c", b: "#e5534b", x: "#4a90d9", y: "#e8b93b" })

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        readonly property bool round: ["a", "b", "x", "y"].indexOf(root.button) >= 0
        width: round ? Theme.px(34) : glyph.implicitWidth + Theme.px(16)
        height: Theme.px(34)
        radius: round ? width / 2 : Theme.px(8)
        color: round ? Qt.rgba(0, 0, 0, 0.35) : Theme.panelHi
        border.width: Theme.px(2)
        border.color: round ? root.colors[root.button] : Theme.line
        Text {
            id: glyph
            anchors.centerIn: parent
            text: root.button === "start" ? "☰" : root.button.toUpperCase()
            font.family: Theme.font; font.pixelSize: Theme.sizeTiny; font.weight: Font.Bold
            color: parent.round ? root.colors[root.button] : Theme.text
        }
    }
    Text {
        visible: root.label !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        font.family: Theme.font; font.pixelSize: Theme.sizeSmall
        color: Theme.dim
    }
}
