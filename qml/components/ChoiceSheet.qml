// A list that slides in from the right to pick one thing: an audio track, subtitles, a sort order, a server...
// B closes it without choosing.
import QtQuick

FocusScope {
    id: root
    anchors.fill: parent
    visible: opacity > 0
    opacity: shown ? 1 : 0
    z: 100
    property bool shown: false
    property string title
    property var options: []           // [{ label, detail, checked, value }]
    property var onChoose: null
    property Item returnFocus: null
    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

    function open(title, options, onChoose) {
        root.returnFocus = root.Window.activeFocusItem;
        root.title = title;
        root.options = options;
        root.onChoose = onChoose;
        var sel = options.findIndex(o => o.checked);
        list.currentIndex = sel >= 0 ? sel : 0;
        root.shown = true;
        list.forceActiveFocus();
    }
    function chooseCurrent() {
        var o = root.options[list.currentIndex];
        var cb = root.onChoose;
        root.close();
        if (o && cb) cb(o.value, o);
    }
    function close() {
        root.shown = false;
        if (root.returnFocus) root.returnFocus.forceActiveFocus();
    }

    Keys.onEscapePressed: close()
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); MouseArea { anchors.fill: parent; onClicked: root.close() } }

    Rectangle {
        id: sheet
        width: Theme.px(640)
        height: parent.height
        anchors.right: parent.right
        color: Theme.panel
        Rectangle { width: 1; height: parent.height; color: Theme.line }
        transform: Translate { x: root.shown ? 0 : sheet.width; Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } } }

        Text {
            id: heading
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(48) }
            text: root.title
            font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.DemiBold
            color: Theme.text
            elide: Text.ElideRight
        }
        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: heading.bottom; bottom: parent.bottom; topMargin: Theme.px(32); bottomMargin: Theme.px(40) }
            model: root.options
            clip: true
            spacing: Theme.px(6)
            highlightMoveDuration: Theme.animFast
            Keys.onReturnPressed: root.chooseCurrent()
            delegate: Item {
                required property var modelData
                required property int index
                width: list.width
                height: Theme.px(modelData.detail ? 92 : 72)
                readonly property bool focused: ListView.isCurrentItem && list.activeFocus
                Rectangle {
                    anchors { fill: parent; leftMargin: Theme.px(24); rightMargin: Theme.px(24) }
                    radius: Theme.radius
                    color: parent.focused ? Theme.accent : "transparent"
                }
                Icon {
                    id: tick
                    x: Theme.px(44)
                    anchors.verticalCenter: parent.verticalCenter
                    name: modelData.checked ? "radio_button_checked" : "radio_button_unchecked"
                    size: Theme.px(30)
                    color: parent.focused ? Theme.onAccent : (modelData.checked ? Theme.accent : Theme.faint)
                }
                Column {
                    anchors { left: tick.right; leftMargin: Theme.px(20); right: parent.right; rightMargin: Theme.px(44); verticalCenter: parent.verticalCenter }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: modelData.label
                        font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.Medium
                        color: parent.parent.focused ? Theme.onAccent : Theme.text
                    }
                    Text {
                        visible: !!modelData.detail
                        width: parent.width; elide: Text.ElideRight
                        text: modelData.detail || ""
                        font.family: Theme.font; font.pixelSize: Theme.sizeTiny
                        color: parent.parent.focused ? Theme.onAccent : Theme.dim
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { list.currentIndex = index; root.chooseCurrent() }
                }
            }
        }
    }
}
