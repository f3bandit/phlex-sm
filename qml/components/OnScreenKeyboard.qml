// Typing with the controller: a letter grid, moved with the d-pad, A types, X deletes, Y adds a space.
import QtQuick

FocusScope {
    id: root
    property string text: ""
    signal accepted()
    signal upEdge()
    signal rightEdge()

    readonly property var rows: [
        "abcdefg".split(""),
        "hijklmn".split(""),
        "opqrstu".split(""),
        "vwxyz12".split(""),
        "3456789".split(""),
        ["0", "-", "'", "&", ":", ".", "!"],
        ["space", "back", "clear"]
    ]
    property int row: 0
    property int col: 0
    readonly property int keySize: Theme.px(76)

    width: keySize * 7 + Theme.px(8) * 6
    height: keySize * rows.length + Theme.px(8) * (rows.length - 1)

    function press(k) {
        if (k === "space") text += " ";
        else if (k === "back") text = text.slice(0, -1);
        else if (k === "clear") text = "";
        else text += k;
    }
    function keyAt(r, c) { return rows[r][Math.min(c, rows[r].length - 1)]; }

    Keys.onUpPressed: (e) => { if (row > 0) row--; else root.upEdge(); }
    Keys.onDownPressed: { if (row < rows.length - 1) row++; }
    Keys.onLeftPressed: (e) => { if (col > 0) col = Math.min(col, rows[row].length - 1) - 1; else e.accepted = false; }
    Keys.onRightPressed: { var n = rows[row].length; if (Math.min(col, n - 1) < n - 1) col = Math.min(col, n - 1) + 1; else root.rightEdge(); }
    Keys.onReturnPressed: press(keyAt(row, col))
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_X) { press("back"); e.accepted = true; }
        else if (e.key === Qt.Key_Y) { press("space"); e.accepted = true; }
        else if (e.key === Qt.Key_Menu) { root.accepted(); e.accepted = true; }
        else if (e.text && e.text.length === 1 && e.text.charCodeAt(0) >= 32) { text += e.text.toLowerCase(); e.accepted = true; }
        else if (e.key === Qt.Key_Backspace) { press("back"); e.accepted = true; }
    }

    Column {
        spacing: Theme.px(8)
        Repeater {
            model: root.rows.length
            Row {
                id: r
                required property int index
                spacing: Theme.px(8)
                Repeater {
                    model: root.rows[r.index]
                    Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool isWide: modelData.length > 1
                        readonly property bool focused: root.activeFocus && root.row === r.index && Math.min(root.col, root.rows[r.index].length - 1) === index
                        width: isWide ? (root.width - Theme.px(16)) / 3 : root.keySize
                        height: root.keySize
                        radius: Theme.px(12)
                        color: focused ? Theme.accent : Theme.panel
                        border.color: focused ? Theme.accent : Theme.line
                        Text {
                            anchors.centerIn: parent
                            visible: !parent.isWide
                            text: modelData.toUpperCase()
                            font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold
                            color: parent.focused ? Theme.onAccent : Theme.text
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: parent.isWide
                            name: modelData === "space" ? "space_bar" : modelData === "back" ? "backspace" : "close"
                            color: parent.focused ? Theme.onAccent : Theme.text
                        }
                        MouseArea { anchors.fill: parent; onClicked: { root.row = r.index; root.col = index; root.press(modelData) } }
                    }
                }
            }
        }
    }
}
