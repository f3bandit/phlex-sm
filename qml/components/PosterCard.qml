// A poster (or wide thumbnail) with its title, progress and watched state. Grows and lights up when focused.
import QtQuick
import QtQuick.Effects
import "Plex.js" as P

FocusScope {
    id: root
    property var item: ({})
    property bool wide: false              // 16:9 instead of 2:3
    property bool square: false            // albums, artists
    property real cardWidth: Theme.px(wide ? 380 : 220)
    signal activated()

    width: cardWidth
    height: art.height + Theme.px(86)

    Keys.onReturnPressed: root.activated()

    Rectangle {
        id: art
        width: parent.width
        height: root.square ? width : (root.wide ? width * 9 / 16 : width * 3 / 2)
        radius: Theme.radius
        color: Theme.panel
        border.width: root.activeFocus ? Theme.focusWidth : 1
        border.color: root.activeFocus ? Theme.accent : Theme.line
        scale: root.activeFocus ? 1.06 : 1.0
        z: root.activeFocus ? 2 : 0
        Behavior on scale { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

        Image {
            id: img
            anchors.fill: parent
            anchors.margins: root.activeFocus ? Theme.focusWidth : 1
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize.width: Math.round(root.cardWidth * 1.2)
            readonly property string path: root.wide ? P.widePath(root.item) : P.posterPath(root.item)
            // Plex's resizer (images.plex.tv) refuses some pictures: then load the original directly
            property bool direct: false
            onPathChanged: direct = false
            onStatusChanged: if (status === Image.Error && !direct && path.startsWith("http")) direct = true
            source: !path ? "" : direct ? path : plex.imageUrl(path, Math.round(root.cardWidth * 1.2), Math.round(art.height * 1.2))
            visible: false
        }
        Rectangle { id: mask; anchors.fill: img; radius: Theme.radius - 2; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: img
            source: img
            maskEnabled: true
            maskSource: mask
            visible: img.status === Image.Ready
        }
        // a person Plex has no photo of: their initials, as Plex's own apps show
        Rectangle {
            visible: root.item.type === "person" && img.status !== Image.Ready
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.62; height: width; radius: width / 2
            color: Theme.line
            Text {
                anchors.centerIn: parent
                text: (root.item.title || root.item.tag || "").split(/\s+/).filter(w => w.length).map(w => w[0]).slice(0, 2).join("").toUpperCase()
                font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: parent.width * 0.36
                color: Theme.dim
            }
        }
        Icon {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready && root.item.type !== "person"
            name: root.item.type === "episode" || root.item.type === "show" || root.item.type === "season" ? "tv"
                : root.item.type === "artist" || root.item.type === "album" || root.item.type === "track" ? "music_note" : "movie"
            size: Theme.px(56)
            color: Theme.faint
        }
        // watched tick / unwatched count
        Rectangle {
            visible: P.watched(root.item) || P.unwatchedCount(root.item) > 0
            anchors { top: parent.top; right: parent.right; margins: Theme.px(10) }
            height: Theme.px(36)
            width: Math.max(height, badge.implicitWidth + Theme.px(16))
            radius: height / 2
            color: P.watched(root.item) ? Qt.rgba(0, 0, 0, 0.6) : Theme.accent
            Text {
                id: badge
                anchors.centerIn: parent
                visible: !P.watched(root.item)
                text: P.unwatchedCount(root.item)
                font.family: Theme.font; font.pixelSize: Theme.sizeTiny; font.weight: Font.Bold
                color: Theme.onAccent
            }
            Icon { anchors.centerIn: parent; visible: P.watched(root.item); name: "check"; size: Theme.px(24); color: Theme.accent }
        }
        // protected with DRM: plays in a browser, not here
        Rectangle {
            visible: P.isProtected(root.item)
            anchors { top: parent.top; left: parent.left; margins: Theme.px(10) }
            width: Theme.px(36); height: width; radius: width / 2
            color: Qt.rgba(0, 0, 0, 0.65)
            Icon { anchors.centerIn: parent; name: "lock"; size: Theme.px(22); color: Theme.dim }
        }
        // resume progress
        Rectangle {
            visible: P.progress(root.item) > 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(10) }
            height: Theme.px(6); radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.6)
            Rectangle {
                width: parent.width * P.progress(root.item); height: parent.height; radius: parent.radius
                color: Theme.accent
            }
        }
    }

    Column {
        anchors { top: art.bottom; topMargin: Theme.px(14); left: parent.left; right: parent.right }
        spacing: Theme.px(4)
        Text {
            width: parent.width
            text: P.title(root.item)
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.DemiBold
            color: root.activeFocus ? Theme.text : Qt.darker(Theme.text, 1.15)
        }
        Text {
            width: parent.width
            text: P.subtitle(root.item)
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: Theme.sizeTiny
            color: Theme.dim
        }
    }

    MouseArea { anchors.fill: parent; onClicked: { root.forceActiveFocus(); root.activated() } }
}
