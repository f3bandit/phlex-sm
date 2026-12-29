// The top of a page: the focused item's backdrop, title and a few lines about it.
import QtQuick
import "Plex.js" as P

Item {
    id: root
    property var item: null
    clip: true

    Image {
        id: backdrop
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: parent.width * 0.72
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        source: root.item ? plex.imageUrl(root.item.art || root.item.grandparentArt || root.item.thumb || "", 1600, 900) : ""
        opacity: status === Image.Ready ? 0.55 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }
    // fade the backdrop into the page on the left and bottom
    Rectangle {
        anchors.fill: backdrop
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.bg }
            GradientStop { position: 0.45; color: Qt.rgba(0.055, 0.055, 0.063, 0.35) }
            GradientStop { position: 1.0; color: Qt.rgba(0.055, 0.055, 0.063, 0.0) }
        }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.45
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.055, 0.055, 0.063, 0.0) }
            GradientStop { position: 1.0; color: Theme.bg }
        }
    }

    Column {
        anchors { left: parent.left; leftMargin: Theme.margin; bottom: parent.bottom; bottomMargin: Theme.px(32) }
        width: parent.width * 0.5
        spacing: Theme.px(14)
        Text {
            width: parent.width
            text: root.item ? P.title(root.item) : ""
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold
            color: Theme.text
        }
        Text {
            width: parent.width
            text: root.item ? [P.episodeCode(root.item), root.item.type === "episode" ? root.item.title : "",
                               root.item.year || "", root.item.contentRating || "", P.duration(root.item.duration)]
                              .filter(x => x !== "" && x !== undefined).join("   ·   ") : ""
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium
            color: Theme.accent
        }
        Text {
            width: parent.width
            text: root.item ? (root.item.summary || "") : ""
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall
            lineHeight: 1.2
            color: Theme.dim
        }
    }
}
