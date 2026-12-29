// Who's watching: the Plex Home users on this account, with a PIN pad for protected ones.
import QtQuick
import QtQuick.Effects

FocusScope {
    id: root
    property var pinUser: null          // the user whose PIN is being typed
    property string pin: ""
    property string error: ""

    HexBackground { anchors.fill: parent }

    onVisibleChanged: if (visible) { pinUser = null; pin = ""; error = ""; users.forceActiveFocus(); }

    Connections {
        target: plex
        function onSwitchFailed(message) { root.error = message; root.pin = ""; }
    }

    function pick(u) {
        error = "";
        if (u.protected) { pinUser = u; pin = ""; pad.forceActiveFocus(); }
        else plex.switchUser(u.uuid, "");
    }
    function typed(d) {
        if (pin.length >= 4) return;
        pin += d;
        error = "";
        if (pin.length === 4) plex.switchUser(pinUser.uuid, pin);
    }

    Column {
        anchors.centerIn: parent
        spacing: Theme.px(56)
        visible: root.pinUser === null

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Who's watching?")
            font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold
            color: Theme.text
        }
        ListView {
            id: users
            anchors.horizontalCenter: parent.horizontalCenter
            orientation: ListView.Horizontal
            width: Math.min(contentWidth, root.width - Theme.margin * 2)
            height: Theme.px(300)
            spacing: Theme.px(48)
            model: plex.homeUsers
            focus: true
            currentIndex: Math.max(0, plex.homeUsers.findIndex(u => u.uuid === plex.userUuid))
            Keys.onReturnPressed: root.pick(plex.homeUsers[currentIndex])
            delegate: Item {
                required property var modelData
                required property int index
                readonly property bool focused: ListView.isCurrentItem && users.activeFocus
                width: Theme.px(220); height: users.height
                Rectangle {
                    id: ring
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Theme.px(200); height: width; radius: width / 2
                    color: Theme.panel
                    border.width: parent.focused ? Theme.px(6) : Theme.px(2)
                    border.color: parent.focused ? Theme.accent : Theme.line
                    scale: parent.focused ? 1.06 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                    Image {
                        id: avatar
                        anchors { fill: parent; margins: Theme.px(8) }
                        source: modelData.thumb || ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: false
                    }
                    Rectangle { id: mask; anchors.fill: avatar; radius: width / 2; visible: false; layer.enabled: true }
                    MultiEffect { anchors.fill: avatar; source: avatar; maskEnabled: true; maskSource: mask; visible: avatar.status === Image.Ready }
                    Icon { anchors.centerIn: parent; visible: avatar.status !== Image.Ready; name: "person"; size: Theme.px(96); color: Theme.dim }
                }
                Row {
                    anchors { top: ring.bottom; topMargin: Theme.px(22); horizontalCenter: parent.horizontalCenter }
                    spacing: Theme.px(8)
                    Icon { visible: !!modelData.protected; name: "lock"; size: Theme.px(24); color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: modelData.title || modelData.username || ""
                        font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold
                        color: parent.parent.focused ? Theme.text : Theme.dim
                    }
                }
                MouseArea { anchors.fill: parent; onClicked: { users.currentIndex = index; root.pick(modelData) } }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.error
            visible: root.error !== ""
            font.family: Theme.font; font.pixelSize: Theme.sizeBody; color: Theme.danger
        }
    }

    // ---- PIN pad
    Column {
        anchors.centerIn: parent
        spacing: Theme.px(36)
        visible: root.pinUser !== null

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.pinUser ? qsTr("PIN for %1").arg(root.pinUser.title) : ""
            font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.Bold
            color: Theme.text
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.px(26)
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    width: Theme.px(28); height: width; radius: width / 2
                    color: index < root.pin.length ? Theme.accent : "transparent"
                    border.width: Theme.px(3); border.color: index < root.pin.length ? Theme.accent : Theme.faint
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.error === "" ? " " : root.error
            font.family: Theme.font; font.pixelSize: Theme.sizeBody; color: Theme.danger
        }
        Grid {
            id: pad
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 3
            spacing: Theme.px(18)
            focus: true
            property int index: 0
            readonly property var keys: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "back", "0", "ok"]
            Keys.onLeftPressed: if (index % 3 > 0) index--
            Keys.onRightPressed: if (index % 3 < 2) index++
            Keys.onUpPressed: if (index > 2) index -= 3
            Keys.onDownPressed: if (index < 9) index += 3
            Keys.onReturnPressed: press(keys[index])
            Keys.onEscapePressed: { root.pinUser = null; root.error = ""; users.forceActiveFocus(); }
            Keys.onPressed: (e) => {
                if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) { root.typed(String(e.key - Qt.Key_0)); e.accepted = true; }
                else if (e.key === Qt.Key_X || e.key === Qt.Key_Backspace) { root.pin = root.pin.slice(0, -1); e.accepted = true; }
            }
            function press(k) {
                if (k === "back") root.pin = root.pin.slice(0, -1);
                else if (k === "ok") { if (root.pin.length === 4) plex.switchUser(root.pinUser.uuid, root.pin); }
                else root.typed(k);
            }
            Repeater {
                model: pad.keys
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool focused: pad.activeFocus && pad.index === index
                    width: Theme.px(120); height: Theme.px(96); radius: Theme.radius
                    color: focused ? Theme.accent : Theme.panel
                    border.color: Theme.line
                    Text {
                        anchors.centerIn: parent
                        visible: modelData.length === 1
                        text: modelData
                        font.family: Theme.font; font.pixelSize: Theme.sizeHeading; font.weight: Font.DemiBold
                        color: parent.focused ? Theme.onAccent : Theme.text
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: modelData.length > 1
                        name: modelData === "back" ? "backspace" : "check"
                        size: Theme.px(36)
                        color: parent.focused ? Theme.onAccent : Theme.text
                    }
                    MouseArea { anchors.fill: parent; onClicked: { pad.index = index; pad.press(modelData) } }
                }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.px(28)
            ButtonHint { button: "x"; label: qsTr("Delete") }
            ButtonHint { button: "b"; label: qsTr("Back") }
        }
    }
}
