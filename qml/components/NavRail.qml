// The menu on the left: icons only until it has focus, then it widens with labels over the page.
// Only focus opens it (never the pointer), so it can't get stuck open.
import QtQuick

FocusScope {
    id: root
    property var entries: []          // [{ id, icon, label }]
    property string currentId: "home"
    property bool expanded: activeFocus
    signal chosen(string id)
    signal rightEdge()

    readonly property int collapsedWidth: Theme.px(104)
    readonly property int expandedWidth: Theme.px(360)
    width: collapsedWidth
    height: parent ? parent.height : 0
    z: 10

    Rectangle {
        id: panel
        width: root.expanded ? root.expandedWidth : root.collapsedWidth
        height: parent.height
        color: root.expanded ? Qt.rgba(0.09, 0.09, 0.106, 0.97) : Qt.rgba(0.055, 0.055, 0.063, 0.55)
        Behavior on width { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }

        ListView {
            id: list
            anchors { fill: parent; topMargin: Theme.px(120); bottomMargin: Theme.px(40) }
            model: root.entries
            focus: true
            spacing: Theme.px(8)
            interactive: false
            keyNavigationEnabled: true
            keyNavigationWraps: false
            currentIndex: Math.max(0, root.entries.findIndex(e => e.id === root.currentId))
            Keys.onRightPressed: root.rightEdge()
            Keys.onReturnPressed: root.chosen(root.entries[currentIndex].id)

            delegate: Item {
                required property var modelData
                required property int index
                width: list.width
                height: Theme.px(72)
                readonly property bool focused: ListView.isCurrentItem && root.activeFocus
                readonly property bool selected: modelData.id === root.currentId

                Rectangle {
                    anchors { fill: parent; leftMargin: Theme.px(16); rightMargin: Theme.px(16) }
                    radius: height / 2
                    color: parent.focused ? Theme.accent : (parent.selected ? Theme.panelHi : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }
                Icon {
                    id: ic
                    x: (root.collapsedWidth - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    name: modelData.icon
                    size: Theme.px(36)
                    color: parent.focused ? Theme.onAccent : (parent.selected ? Theme.accent : Theme.dim)
                }
                Text {
                    anchors { left: ic.right; leftMargin: Theme.px(22); verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: Theme.px(32) }
                    text: modelData.label
                    elide: Text.ElideRight
                    opacity: root.expanded ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold
                    color: parent.focused ? Theme.onAccent : Theme.text
                }
                MouseArea { anchors.fill: parent; onClicked: { list.currentIndex = index; root.chosen(modelData.id) } }
            }
        }
    }
}
