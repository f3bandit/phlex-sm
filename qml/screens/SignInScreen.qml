// Signing in without typing a password on the TV: a code to enter at plex.tv/link on a phone or computer.
import QtQuick

FocusScope {
    id: root
    onVisibleChanged: if (visible && plex.linkCode === "") plex.startLink()
    Component.onCompleted: if (visible && plex.linkCode === "") plex.startLink()

    HexBackground { anchors.fill: parent }

    Column {
        anchors.centerIn: parent
        spacing: Theme.px(36)
        width: Theme.px(1100)

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: appName
            font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold
            color: Theme.accent
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: qsTr("On your phone or computer, go to <b>plex.tv/link</b> and enter this code:")
            textFormat: Text.StyledText
            font.family: Theme.font; font.pixelSize: Theme.sizeHeading
            color: Theme.text
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: code.implicitWidth + Theme.px(120)
            height: Theme.px(170)
            radius: Theme.radius * 1.5
            color: Theme.panel
            border.color: Theme.accent
            border.width: Theme.px(3)
            Text {
                id: code
                anchors.centerIn: parent
                text: plex.linkCode !== "" ? plex.linkCode.split("").join(" ") : "· · · ·"
                font.family: Theme.font; font.pixelSize: Theme.px(96); font.weight: Font.Bold
                font.letterSpacing: Theme.px(8)
                color: Theme.text
            }
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: plex.status !== "" ? plex.status : qsTr("This page moves on by itself once the code is entered.")
            font.family: Theme.font; font.pixelSize: Theme.sizeBody
            color: plex.status !== "" ? Theme.danger : Theme.dim
        }
        FocusButton {
            anchors.horizontalCenter: parent.horizontalCenter
            focus: true
            icon: "refresh"
            text: qsTr("New code")
            onClicked: { plex.cancelLink(); plex.startLink(); }
        }
    }
}
