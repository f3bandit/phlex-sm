// Phosphor's hex texture behind everything: faint hexagon outlines tinted with the accent.
import QtQuick

Rectangle {
    id: root
    color: Theme.bg
    property real cell: Theme.px(46)

    Canvas {
        id: canvas
        anchors.fill: parent
        visible: Theme.store.texture
        renderStrategy: Canvas.Cooperative
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections { target: Theme; function onAccentChanged() { canvas.requestPaint() } }
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var a = Theme.accent;
            ctx.strokeStyle = Qt.rgba(a.r, a.g, a.b, 0.07);
            ctx.lineWidth = Math.max(1, Theme.px(1.4));
            var r = root.cell / 2, h = Math.sqrt(3) * r;
            for (var row = -1, y = 0; y < height + h; row++, y = row * h) {
                for (var col = -1, x = 0; x < width + 3 * r; col++, x = col * 3 * r) {
                    var cx = x + (row % 2 ? 1.5 * r : 0);
                    ctx.beginPath();
                    for (var i = 0; i < 6; i++) {
                        var ang = Math.PI / 3 * i;
                        var px = cx + r * Math.cos(ang), py = y + r * Math.sin(ang);
                        if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
                    }
                    ctx.closePath();
                    ctx.stroke();
                }
            }
        }
    }
    // darken toward the bottom so rows of posters stay the brightest thing
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.055, 0.055, 0.063, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0.055, 0.055, 0.063, 0.65) }
        }
    }
}
