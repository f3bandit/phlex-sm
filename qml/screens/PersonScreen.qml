// An actor or crew member: photo, bio, what of theirs is on your server, and their credits from Plex.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property var person: ({})          // { title, thumb, id, tag, _src, key? }
    property string sectionId: ""
    property var info: ({})
    property var rows: []

    function plexId() {
        if (person._src && person.id) return person.id;
        var k = person.key || "";
        return k.indexOf("/library/people/") === 0 ? k.split("/").pop() : "";
    }
    function load() {
        var list = [];
        var add = function (title, items, src) {
            if (!items.length) return;
            list.push({ title: title, items: Api.tag(items, src) });
            root.rows = list.slice();
        };
        if (!person._src && sectionId && person.id)
            Api.get("", "/library/sections/" + sectionId + "/all", { actor: person.id }, function (d) { add(qsTr("On %1").arg(plex.serverName), Api.items(d), ""); });
        var pid = plexId();
        if (!pid) return;
        Api.get("discover", "/library/people/" + pid, {}, function (d) { var m = Api.items(d)[0]; if (m) root.info = m; });
        Api.get("discover", "/library/people/" + pid + "/credits", {}, function (d) {
            (Api.container(d).CreditGroup || []).forEach(function (g) {
                var seen = {};
                var items = (g.Credit || []).map(c => c.Metadata).filter(m => m && !seen[m.ratingKey] && (seen[m.ratingKey] = true));
                add(g.title, items, "discover");
            });
        });
    }
    Component.onCompleted: load()

    Row {
        id: head
        x: Theme.margin; y: Theme.px(72)
        spacing: Theme.px(44)
        Rectangle {
            width: Theme.px(220); height: width; radius: Theme.radius
            color: Theme.panel; clip: true
            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                source: plex.imageUrl(root.info.thumb || root.person.thumb || "", 300, 300)
            }
        }
        Column {
            width: root.width - Theme.margin * 2 - Theme.px(264)
            spacing: Theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: root.info.title || root.person.title || root.person.tag || ""
                font.family: Theme.font; font.pixelSize: Theme.sizeHuge; font.weight: Font.Bold; color: Theme.text
            }
            Text {
                text: [root.info.knownFor || "", root.info.bornAt ? qsTr("Born %1").arg(root.info.bornAt) : "", root.info.birthPlace || "",
                       root.info.diedAt ? qsTr("Died %1").arg(root.info.diedAt) : ""].filter(x => x).join("   ·   ")
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.accent
            }
            Text {
                width: parent.width
                text: root.info.summary || ""
                wrapMode: Text.WordWrap; maximumLineCount: 4; elide: Text.ElideRight
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
            }
        }
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; topMargin: Theme.px(44) }
        model: root.rows
        focus: true
        clip: true
        spacing: Theme.px(36)
        highlightMoveDuration: Theme.anim
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0; preferredHighlightEnd: Theme.px(420)
        delegate: MediaRow {
            required property var modelData
            width: list.width
            title: modelData.title
            items: modelData.items
            focus: ListView.isCurrentItem
            onActivated: (item) => Nav.open(item)
            onLeftEdge: Nav.focusRail()
        }
    }
    Text {
        anchors.centerIn: list
        visible: root.rows.length === 0
        text: qsTr("Nothing else found for this person")
        font.family: Theme.font; font.pixelSize: Theme.sizeHeading; color: Theme.dim
    }
}
