// Picking the accent colour with a controller: preset swatches, then hue, saturation and brightness bars moved
// with left/right. The colour applies as you move, so the whole app previews it.
import QtQuick

FocusScope {
    id: root
    property color value: Theme.accent
    signal picked(color c)
    signal upEdge()

    readonly property var presets: Theme.phosphorAccents.concat([
        { name: "Orange", color: "#ff8a3d" }, { name: "Gold", color: "#ffd54a" }, { name: "Lime", color: "#b6f05c" },
        { name: "Teal", color: "#3de0c8" }, { name: "Sky", color: "#4fc3f7" }, { name: "Pink", color: "#ff7ab6" },
        { name: "White", color: "#ece8e1" }
    ])
    property int row: 0        // 0 presets, 1 hue, 2 saturation, 3 brightness
    property int presetIndex: Math.max(0, presets.findIndex(p => Qt.colorEqual(p.color, value)))
    property real hue: Math.max(0, value.hsvHue)
    property real sat: value.hsvSaturation
    property real val: value.hsvValue

    function applyHsv() {
        root.value = Qt.hsva(hue, sat, Math.max(0.35, val), 1);
        root.picked(root.value);
    }
    function nudge(dir) {
        if (row === 0) {
            presetIndex = (presetIndex + dir + presets.length) % presets.length;
            root.value = presets[presetIndex].color;
            hue = Math.max(0, root.value.hsvHue); sat = root.value.hsvSaturation; val = root.value.hsvValue;
            root.picked(root.value);
        } else if (row === 1) { hue = (hue + dir * 0.0125 + 1) % 1; applyHsv(); }
        else if (row === 2) { sat = Math.min(1, Math.max(0, sat + dir * 0.04)); applyHsv(); }
        else { val = Math.min(1, Math.max(0.35, val + dir * 0.04)); applyHsv(); }
    }

    implicitWidth: Theme.px(980)
    implicitHeight: col.implicitHeight

    Keys.onLeftPressed: nudge(-1)
    Keys.onRightPressed: nudge(1)
    Keys.onUpPressed: { if (row > 0) row--; else root.upEdge(); }
    Keys.onDownPressed: (e) => { if (row < 3) row++; else e.accepted = false; }

    Column {
        id: col
        spacing: Theme.px(28)
        width: parent.width

        Row {
            spacing: Theme.px(14)
            Repeater {
                model: root.presets
                Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool focused: root.activeFocus && root.row === 0 && root.presetIndex === index
                    width: Theme.px(62); height: width; radius: width / 2
                    color: modelData.color
                    border.width: focused ? Theme.px(5) : (Qt.colorEqual(modelData.color, root.value) ? Theme.px(3) : 0)
                    border.color: focused ? Theme.text : Theme.bg
                    scale: focused ? 1.15 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                    MouseArea { anchors.fill: parent; onClicked: { root.row = 0; root.presetIndex = index; root.nudge(0) } }
                }
            }
        }

        Repeater {
            model: [ { label: "Hue", key: 1 }, { label: "Saturation", key: 2 }, { label: "Brightness", key: 3 } ]
            Item {
                id: bar
                required property var modelData
                readonly property bool focused: root.activeFocus && root.row === modelData.key
                readonly property real pos: modelData.key === 1 ? root.hue : modelData.key === 2 ? root.sat : (root.val - 0.35) / 0.65
                width: col.width; height: Theme.px(64)
                Text {
                    id: lab
                    width: Theme.px(190)
                    anchors.verticalCenter: parent.verticalCenter
                    text: bar.modelData.label
                    font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium
                    color: bar.focused ? Theme.text : Theme.dim
                }
                Rectangle {
                    id: track
                    anchors { left: lab.right; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: Theme.px(26); radius: height / 2
                    border.width: bar.focused ? Theme.px(3) : 1
                    border.color: bar.focused ? Theme.text : Theme.line
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0;  color: bar.modelData.key === 1 ? Qt.hsva(0, 1, 1, 1) : bar.modelData.key === 2 ? Qt.hsva(root.hue, 0, root.val, 1) : Qt.hsva(root.hue, root.sat, 0.35, 1) }
                        GradientStop { position: 0.17; color: bar.modelData.key === 1 ? Qt.hsva(0.17, 1, 1, 1) : Qt.hsva(root.hue, bar.modelData.key === 2 ? 0.17 : root.sat, bar.modelData.key === 2 ? root.val : 0.46, 1) }
                        GradientStop { position: 0.33; color: bar.modelData.key === 1 ? Qt.hsva(0.33, 1, 1, 1) : Qt.hsva(root.hue, bar.modelData.key === 2 ? 0.33 : root.sat, bar.modelData.key === 2 ? root.val : 0.57, 1) }
                        GradientStop { position: 0.5;  color: bar.modelData.key === 1 ? Qt.hsva(0.5, 1, 1, 1) : Qt.hsva(root.hue, bar.modelData.key === 2 ? 0.5 : root.sat, bar.modelData.key === 2 ? root.val : 0.67, 1) }
                        GradientStop { position: 0.67; color: bar.modelData.key === 1 ? Qt.hsva(0.67, 1, 1, 1) : Qt.hsva(root.hue, bar.modelData.key === 2 ? 0.67 : root.sat, bar.modelData.key === 2 ? root.val : 0.78, 1) }
                        GradientStop { position: 0.83; color: bar.modelData.key === 1 ? Qt.hsva(0.83, 1, 1, 1) : Qt.hsva(root.hue, bar.modelData.key === 2 ? 0.83 : root.sat, bar.modelData.key === 2 ? root.val : 0.89, 1) }
                        GradientStop { position: 1.0;  color: bar.modelData.key === 1 ? Qt.hsva(0.999, 1, 1, 1) : Qt.hsva(root.hue, bar.modelData.key === 2 ? 1 : root.sat, bar.modelData.key === 2 ? root.val : 1, 1) }
                    }
                    Rectangle {
                        width: Theme.px(bar.focused ? 40 : 32); height: width; radius: width / 2
                        x: bar.pos * (track.width - width)
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.value
                        border.width: Theme.px(4); border.color: Theme.text
                    }
                    MouseArea {
                        anchors.fill: parent
                        function setFrom(mx) {
                            var t = Math.max(0, Math.min(1, mx / width));
                            root.row = bar.modelData.key;
                            if (bar.modelData.key === 1) root.hue = Math.min(0.999, t);
                            else if (bar.modelData.key === 2) root.sat = t;
                            else root.val = 0.35 + t * 0.65;
                            root.applyHsv();
                        }
                        onPressed: (m) => setFrom(m.x)
                        onPositionChanged: (m) => setFrom(m.x)
                    }
                }
            }
        }
    }
}
