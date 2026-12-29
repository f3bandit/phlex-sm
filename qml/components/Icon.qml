// One Material Symbols icon, by name (see Icons.js).
import QtQuick
import "Icons.js" as Icons

Text {
    property string name
    property real size: Theme.px(32)
    text: Icons.glyph(name)
    font.family: Theme.iconFont
    renderType: Text.NativeRendering    // rasterized by FreeType at the exact size: solid, smooth edges
    font.pixelSize: size
    color: Theme.text
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
