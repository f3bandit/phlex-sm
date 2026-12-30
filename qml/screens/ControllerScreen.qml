// What each controller button does, on Steam's own drawing of the Steam Controller. The drawing is read from the
// Steam install on this machine (it isn't shipped with Phlex-SM); without it, the bundled generic diagram shows.
// Keep the labels in step with tools/controller-diagram.py.
import QtQuick
import QtCore

FocusScope {
    id: root

    // Steam's drawing: 456 x 320 units, placed in a 1920 x 1080 layout that scales with the screen
    readonly property real unit: 1.70 * Theme.scale
    // centred on this page (the menu takes the left edge of the screen)
    readonly property real ox: width / 2 - 456 * unit / 2
    readonly property real oy: Theme.px(300)
    readonly property string home: String(StandardPaths.writableLocation(StandardPaths.HomeLocation))
    readonly property var steamDrawings: [
        home + "/.local/share/Steam/steamui/images/controller/controller_config_controller_triton.svg",
        home + "/.steam/steam/steamui/images/controller/controller_config_controller_triton.svg"
    ]
    property int tried: 0
    readonly property bool steamDrawing: tried < steamDrawings.length

    // anchor on Steam's drawing (its units), side, label height (layout px), button, browsing, playing a video
    readonly property var labels: [
        { u: 134, v: 37, side: "left", y: 250, name: qsTr("View"), browse: "", play: qsTr("Show or hide the info bar"), route: "up" },
        { u: 70, v: 6, side: "left", y: 360, name: "LT", browse: "", play: qsTr("Back 10 minutes") },
        { u: 52, v: 30, side: "left", y: 470, name: "LB", browse: "", play: qsTr("Previous chapter") },
        { u: 60, v: 75, side: "left", y: 580, name: qsTr("D-pad"), browse: qsTr("Move"), play: qsTr("Seek (hold: faster) · volume") },
        { u: 131, v: 109, side: "left", y: 700, name: qsTr("Left stick"), browse: qsTr("Move"), play: qsTr("Seek ±10 s · volume") },
        { u: 227, v: 192, side: "left", y: 830, name: qsTr("Steam, ··· and trackpads"), browse: qsTr("Steam's own buttons"), play: qsTr("Set in Steam"), route: "down", steam: true },
        { u: 322, v: 43, side: "right", y: 200, name: qsTr("Start"), browse: qsTr("More options · sort and filter"), play: qsTr("Playback menu"), route: "up" },
        { u: 386, v: 6, side: "right", y: 305, name: "RT", browse: "", play: qsTr("Forward 10 minutes") },
        { u: 404, v: 30, side: "right", y: 410, name: "RB", browse: "", play: qsTr("Next chapter") },
        { u: 381, v: 49, side: "right", y: 515, name: "Y", browse: "", play: qsTr("Playback menu") },
        { u: 407, v: 76, side: "right", y: 620, name: "B", browse: qsTr("Back"), play: qsTr("Stop") },
        { u: 381, v: 102, side: "right", y: 725, name: "A", browse: qsTr("Select"), play: qsTr("Play / pause · skip intro") },
        { u: 341, v: 90, side: "right", y: 830, name: "X", browse: qsTr("Mark episode watched"), play: qsTr("Show or hide the info bar") }
    ]
    function ax(l) { return ox + l.u * unit; }
    function ay(l) { return oy + l.v * unit; }
    function lx(l) { return width / 2 + (l.side === "left" ? -1 : 1) * Theme.px(460); }
    function tag(t) { return "<b><font color=\"" + Theme.dim + "\">" + t + "</font></b>&nbsp;&nbsp;"; }

    Keys.onLeftPressed: Nav.focusRail()
    Rectangle { anchors.fill: parent; color: Theme.bg }

    // ---- Steam's drawing with the labels
    Item {
        anchors.fill: parent
        visible: root.steamDrawing

        Text {
            x: Theme.px(80); y: Theme.px(52)
            text: qsTr("Controller")
            font.family: Theme.font; font.pixelSize: Theme.px(56); font.weight: Font.Bold; color: Theme.text
        }
        Row {
            x: Theme.px(77); y: Theme.px(140)
            spacing: Theme.px(36)
            Row {
                spacing: Theme.px(12)
                Rectangle { width: Theme.px(18); height: width; radius: width / 2; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                Text { text: qsTr("Menus: while browsing"); font.family: Theme.font; font.pixelSize: Theme.px(26); font.weight: Font.DemiBold; color: Theme.accent }
            }
            Row {
                spacing: Theme.px(12)
                Rectangle { width: Theme.px(18); height: width; radius: width / 2; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
                Text { text: qsTr("Video: while a video plays"); font.family: Theme.font; font.pixelSize: Theme.px(26); font.weight: Font.DemiBold; color: Theme.text }
            }
        }

        Image {
            id: drawing
            x: root.ox; y: root.oy
            width: 456 * root.unit; height: 320 * root.unit
            sourceSize: Qt.size(width, height)
            opacity: 0.5
            // tries each place Steam keeps it; set here (not bound) so moving on to the next isn't a binding loop
            Component.onCompleted: source = root.steamDrawings[0]
            onStatusChanged: {
                if (status !== Image.Error) return;
                root.tried++;
                source = root.steamDrawing ? root.steamDrawings[root.tried] : "";
            }
        }

        // the leader lines, from each button to its label
        Canvas {
            id: lines
            anchors.fill: parent
            onPaint: {
                var c = getContext("2d");
                c.reset();
                c.lineWidth = Theme.px(2);
                c.strokeStyle = String(Theme.faint);
                c.fillStyle = String(Theme.accent);
                for (var i = 0; i < root.labels.length; i++) {
                    var l = root.labels[i], x = root.ax(l), y = root.ay(l), tx = root.lx(l), ty = Theme.px(l.y);
                    var tick = l.side === "left" ? -Theme.px(14) : Theme.px(14);
                    c.beginPath();
                    c.moveTo(x, y);
                    if (l.route) { c.lineTo(x, ty); c.lineTo(tx + tick, ty); }
                    else { c.lineTo(tx, ty); c.lineTo(tx + tick, ty); }
                    c.stroke();
                    c.beginPath();
                    c.arc(x, y, Theme.px(6), 0, Math.PI * 2);
                    c.fill();
                }
            }
            Connections { target: Theme; function onScaleChanged() { lines.requestPaint() } function onAccentChanged() { lines.requestPaint() } }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        Repeater {
            model: root.labels
            Column {
                id: label
                required property var modelData
                readonly property bool onLeft: modelData.side === "left"
                width: Math.max(t1.implicitWidth, t2.implicitWidth, t3.implicitWidth)
                x: onLeft ? root.lx(modelData) - Theme.px(20) - width : root.lx(modelData) + Theme.px(20)
                y: Theme.px(modelData.y) - Theme.px(52)
                spacing: Theme.px(2)
                Text {
                    id: t1
                    width: label.width; horizontalAlignment: label.onLeft ? Text.AlignRight : Text.AlignLeft
                    text: label.modelData.name
                    font.family: Theme.font; font.pixelSize: Theme.px(26); font.weight: Font.Bold; color: Theme.text
                }
                // each line says when it applies: "Menus:" while browsing, "Video:" while a video plays
                Text {
                    id: t2
                    width: label.width; horizontalAlignment: label.onLeft ? Text.AlignRight : Text.AlignLeft
                    textFormat: Text.StyledText
                    text: root.tag(qsTr("Menus:")) + (label.modelData.browse || qsTr("Not used"))
                    font.family: Theme.font; font.pixelSize: Theme.px(22); font.weight: Font.Medium
                    color: label.modelData.browse ? Theme.accent : Theme.faint
                }
                Text {
                    id: t3
                    width: label.width; horizontalAlignment: label.onLeft ? Text.AlignRight : Text.AlignLeft
                    textFormat: Text.StyledText
                    text: root.tag(qsTr("Video:")) + label.modelData.play
                    font.family: Theme.font; font.pixelSize: Theme.px(22); font.weight: Font.Medium
                    color: label.modelData.steam ? Theme.dim : Theme.text
                }
            }
        }
    }

    // ---- no Steam drawing on this machine: the generic diagram that comes with Phlex-SM
    Image {
        anchors.fill: parent
        visible: !root.steamDrawing
        fillMode: Image.PreserveAspectFit
        source: visible ? "assets/images/controller.png" : ""
    }

    Text {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.px(40) }
        visible: root.steamDrawing
        text: qsTr("B goes back everywhere · in the \"Up next\" countdown, A plays now and any other button cancels")
        font.family: Theme.font; font.pixelSize: Theme.px(22); color: Theme.dim
    }
}
