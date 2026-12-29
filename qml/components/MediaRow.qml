// A titled row of posters that scrolls sideways with the d-pad, keeping the focused poster near the left.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property string title
    property var items: []
    property bool wide: false
    property bool square: false
    property alias currentIndex: list.currentIndex
    signal activated(var item)
    signal leftEdge()

    width: parent ? parent.width : 0
    height: heading.height + Theme.px(16) + list.height

    Text {
        id: heading
        x: Theme.margin
        text: root.title
        font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.DemiBold
        color: root.activeFocus ? Theme.text : Theme.dim
    }

    ListView {
        id: list
        anchors { top: heading.bottom; topMargin: Theme.px(16); left: parent.left; right: parent.right }
        height: (root.wide ? Theme.px(380) * 9 / 16 : (root.square ? Theme.px(240) : Theme.px(220) * 1.5)) + Theme.px(100)
        orientation: ListView.Horizontal
        spacing: Theme.gap
        focus: true
        clip: false
        model: root.items
        leftMargin: Theme.margin
        rightMargin: Theme.margin
        highlightMoveDuration: Theme.anim
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: Theme.margin
        preferredHighlightEnd: width - Theme.margin - Theme.px(root.wide ? 380 : 220)
        cacheBuffer: Theme.px(1200)
        boundsBehavior: Flickable.StopAtBounds

        Keys.onLeftPressed: (event) => {
            if (currentIndex === 0) { root.leftEdge(); event.accepted = true; }
            else event.accepted = false;
        }

        delegate: PosterCard {
            required property var modelData
            required property int index
            item: modelData
            wide: root.wide
            square: root.square
            cardWidth: Theme.px(root.wide ? 380 : (root.square ? 240 : 220))
            focus: ListView.isCurrentItem
            onActivated: { list.currentIndex = index; root.activated(modelData) }
        }
    }
}
