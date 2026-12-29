// Choosing which Plex server to watch from (skipped when the account has just one).
import QtQuick

FocusScope {
    id: root
    HexBackground { anchors.fill: parent }

    Column {
        anchors.centerIn: parent
        width: Theme.px(1000)
        spacing: Theme.px(28)

        Text {
            text: plex.userName ? qsTr("Hi %1, pick a server").arg(plex.userName) : qsTr("Pick a server")
            font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.DemiBold
            color: Theme.text
        }
        Text {
            visible: plex.status !== ""
            width: parent.width; wrapMode: Text.WordWrap
            text: plex.status
            font.family: Theme.font; font.pixelSize: Theme.sizeBody
            color: Theme.dim
        }
        ListView {
            id: list
            width: parent.width
            height: Math.min(contentHeight, Theme.px(600))
            model: plex.servers
            focus: true
            spacing: Theme.px(12)
            clip: true
            Keys.onReturnPressed: plex.chooseServer(plex.servers[currentIndex].clientIdentifier)
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool focused: ListView.isCurrentItem && list.activeFocus
                width: list.width; height: Theme.px(100)
                radius: Theme.radius
                color: focused ? Theme.accent : Theme.panel
                border.color: focused ? Theme.accent : Theme.line
                Icon {
                    id: ic
                    x: Theme.px(28); anchors.verticalCenter: parent.verticalCenter
                    name: "dns"; size: Theme.px(40)
                    color: parent.focused ? Theme.onAccent : Theme.accent
                }
                Column {
                    anchors { left: ic.right; leftMargin: Theme.px(24); verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: Theme.px(28) }
                    Text {
                        text: modelData.name
                        font.family: Theme.font; font.pixelSize: Theme.sizeBody; font.weight: Font.DemiBold
                        color: parent.parent.focused ? Theme.onAccent : Theme.text
                    }
                    Text {
                        text: (modelData.owned ? qsTr("Yours") : qsTr("Shared by %1").arg(modelData.sourceTitle || "a friend"))
                              + (modelData.presence ? "" : qsTr(" · offline"))
                        font.family: Theme.font; font.pixelSize: Theme.sizeTiny
                        color: parent.parent.focused ? Theme.onAccent : Theme.dim
                    }
                }
                MouseArea { anchors.fill: parent; onClicked: { list.currentIndex = index; plex.chooseServer(modelData.clientIdentifier) } }
            }
        }
        Row {
            spacing: Theme.px(20)
            FocusButton { id: refreshBtn; icon: "refresh"; text: qsTr("Refresh"); compact: true; onClicked: plex.refreshServers()
                KeyNavigation.up: list; KeyNavigation.right: outBtn }
            FocusButton { id: outBtn; icon: "logout"; text: qsTr("Sign out"); compact: true; onClicked: plex.signOut()
                KeyNavigation.up: list; KeyNavigation.left: refreshBtn }
        }
    }
    Component.onCompleted: list.KeyNavigation.down = refreshBtn
}
