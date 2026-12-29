// The Phosphor look: charcoal panels, warm text and one accent colour (amber unless the user picks another).
// Sizes are for a 1080p TV and scale with the window, so text reads from the couch.
pragma Singleton
import QtQuick
import QtCore

QtObject {
    id: theme

    property Settings store: Settings {
        category: "look"
        property string accent: "#ffb347"
        property bool texture: true
    }

    // Phosphor's own accents, offered first in the colour picker
    readonly property var phosphorAccents: [
        { name: "Amber",  color: "#ffb347" },
        { name: "Red",    color: "#ff6b5e" },
        { name: "Green",  color: "#5cf08a" },
        { name: "Blue",   color: "#6cb6ff" },
        { name: "Purple", color: "#c792ff" }
    ]

    property color accent: store.accent
    function setAccent(c) { store.accent = String(c); }

    readonly property color bg: "#0e0e10"
    readonly property color panel: "#17171b"
    readonly property color panelHi: "#1f1f25"
    readonly property color line: "#2a2a31"
    readonly property color hover: "#222228"
    readonly property color text: "#ece8e1"
    readonly property color dim: "#8d8a85"
    readonly property color faint: "#5c5a57"
    readonly property color danger: "#ff6b5e"
    // text on top of the accent: dark on light accents, light on dark ones
    readonly property color onAccent: (accent.r * 0.299 + accent.g * 0.587 + accent.b * 0.114) > 0.55 ? "#0e0e10" : "#ffffff"

    property real scale: 1.0            // set by Main from the window height (1080 = 1.0)
    function px(v) { return Math.round(v * scale); }

    readonly property string font: "Inter"
    readonly property string iconFont: "Material Symbols Rounded Filled"
    readonly property int sizeHuge: px(56)
    readonly property int sizeTitle: px(40)
    readonly property int sizeHeading: px(30)
    readonly property int sizeBody: px(24)
    readonly property int sizeSmall: px(20)
    readonly property int sizeTiny: px(17)

    readonly property int radius: px(14)
    readonly property int gap: px(24)
    readonly property int margin: px(64)       // TV overscan-safe edge
    readonly property int focusWidth: px(4)
    readonly property int animFast: 120
    readonly property int anim: 200
}
