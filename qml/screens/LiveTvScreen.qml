// Live TV from Plex: What's On (rows of what's airing now) and the Guide (every channel with its programmes on a
// timeline, filtered by Plex's channel categories). A on a programme or channel tunes in; Start on a channel shows
// its schedule.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property string tab: "guide"
    property var categories: []         // [{ title, key }] from the Live TV service's own channel filters
    property int categoryIndex: 0
    property var channels: []
    property bool loading: false
    property var programmes: ({})       // gridKey -> [programme]
    property double now: Date.now() / 1000
    // the guide shows from the last half hour onwards
    readonly property double windowStart: Math.floor(now / 1800) * 1800
    readonly property real pxPerSecond: Theme.px(560) / 3600

    Timer { interval: 30000; running: root.visible; repeat: true; onTriggered: root.now = Date.now() / 1000 }
    // a new day: every channel's programmes are fetched again (the rows ask for theirs as they show)
    readonly property string today: { var d = new Date(now * 1000); return d.getFullYear() + "-" + P.pad2(d.getMonth() + 1) + "-" + P.pad2(d.getDate()); }
    onTodayChanged: programmes = ({})

    function loadCategories() {
        Api.get("epg", "/", {}, function (d) {
            var p = d && d.MediaProvider ? d.MediaProvider : {};
            var grid = (p.Feature || []).find(f => f.type === "grid") || {};
            var cats = [];
            (grid.PromotedGridChannelFilter || []).forEach(f => cats.push({ title: f.title, key: f.key }));
            cats.push({ title: qsTr("All channels"), key: "/lineups/plex/channels" });
            (grid.GridChannelFilter || []).forEach(f => cats.push({ title: f.title, key: f.key }));
            root.categories = cats;
            root.loadChannels();
        });
    }
    function loadChannels() {
        var c = categories[categoryIndex];
        if (!c) return;
        loading = true;
        channels = [];
        Api.get("epg", c.key, {}, function (d, err) {
            loading = false;
            if (err) { Nav.toast(qsTr("Couldn't load channels: %1").arg(err)); return; }
            root.channels = (Api.container(d).Channel || []).filter(ch => !ch.hidden);
            guide.currentIndex = 0;
        });
    }
    // a channel's programmes for today (and tomorrow once the evening runs past midnight), fetched when its row shows
    function loadProgrammes(ch) {
        if (!ch || programmes[ch.gridKey] !== undefined) return;
        var p = Object.assign({}, programmes);
        p[ch.gridKey] = [];
        programmes = p;
        var day = function (offset) {
            var d = new Date((now + offset * 86400) * 1000);
            return d.getFullYear() + "-" + P.pad2(d.getMonth() + 1) + "-" + P.pad2(d.getDate());
        };
        var got = [];
        var done = 0;
        [0, 1].forEach(function (off) {
            Api.get("epg", "/grid", { channelGridKey: ch.gridKey, date: day(off) }, function (d) {
                got = got.concat(Api.items(d, "epg"));
                if (++done < 2) return;
                var list = [];
                got.forEach(function (m) {
                    var md = (m.Media || [])[0] || {};
                    if (md.endsAt && md.endsAt > root.windowStart) list.push(Object.assign({}, m, { _begins: md.beginsAt, _ends: md.endsAt }));
                });
                list.sort((a, b) => a._begins - b._begins);
                var q = Object.assign({}, root.programmes);
                q[ch.gridKey] = list;
                root.programmes = q;
            });
        });
    }
    function current(ch) {
        var list = programmes[ch.gridKey] || [];
        return list.find(m => m._begins <= now && m._ends > now) || null;
    }
    function tune(ch, programme) {
        var part = ch.Media && ch.Media[0] && ch.Media[0].Part ? ch.Media[0].Part[0].key : "";
        Nav.play({ _src: "epg", _live: true, _channel: ch, _partKey: part, type: "channel",
                   title: ch.title, thumb: ch.thumb, art: ch.art, programme: programme || current(ch) }, false);
    }
    function schedule(ch) {
        var list = (programmes[ch.gridKey] || []).filter(m => m._ends > now).slice(0, 40);
        Nav.choose(ch.title, list.map(m => ({
            label: Qt.formatTime(new Date(m._begins * 1000), "h:mm AP") + "   " + (m.grandparentTitle || m.title),
            detail: m.grandparentTitle ? m.title : (m.summary || ""), value: m, checked: m._begins <= now && m._ends > now })),
            function (m) { if (m._begins <= root.now) root.tune(ch, m); else Nav.toast(qsTr("That starts at %1").arg(Qt.formatTime(new Date(m._begins * 1000), "h:mm AP"))); });
    }
    Component.onCompleted: loadCategories()

    // ---- tabs

    Row {
        id: tabs
        x: Theme.margin; y: Theme.px(44)
        spacing: Theme.px(10)
        z: 5
        Text {
            text: qsTr("Live TV")
            font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.Bold
            color: Theme.text
            rightPadding: Theme.px(30)
        }
        Repeater {
            id: tabRepeater
            model: [{ id: "whatson", label: qsTr("What's On") }, { id: "guide", label: qsTr("Guide") }]
            Rectangle {
                required property var modelData
                required property int index
                readonly property bool focused: tabsFocus.activeFocus && tabsFocus.index === index
                readonly property bool selected: root.tab === modelData.id
                anchors.verticalCenter: parent.verticalCenter
                width: tl.implicitWidth + Theme.px(40); height: Theme.px(56); radius: height / 2
                color: focused ? Theme.accent : selected ? Theme.panelHi : "transparent"
                border.color: selected && !focused ? Theme.accent : "transparent"; border.width: Theme.px(2)
                Text {
                    id: tl
                    anchors.centerIn: parent
                    text: modelData.label
                    font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.DemiBold
                    color: parent.focused ? Theme.onAccent : parent.selected ? Theme.text : Theme.dim
                }
                MouseArea { anchors.fill: parent; onClicked: root.tab = modelData.id }
            }
        }
    }
    FocusScope {
        id: tabsFocus
        property int index: root.tab === "guide" ? 1 : 0
        Keys.onLeftPressed: { if (index === 0) Nav.focusRail(); else index--; }
        Keys.onRightPressed: if (index < 1) index++
        Keys.onReturnPressed: root.tab = index === 0 ? "whatson" : "guide"
        Keys.onDownPressed: root.focusContent()
    }
    function focusContent() { if (tab === "guide") cats.forceActiveFocus(); else if (whatsOn.item) whatsOn.item.forceActiveFocus(); }
    onTabChanged: Qt.callLater(focusContent)

    // ---- What's On

    Loader {
        id: whatsOn
        anchors.fill: parent
        active: root.tab === "whatson"
        sourceComponent: HomeScreen {
            focus: true
            src: "epg"
            path: "/hubs/sections/home"
            emptyText: qsTr("Nothing on right now")
            Keys.onUpPressed: tabsFocus.forceActiveFocus()
        }
    }

    // ---- Guide

    Item {
        anchors.fill: parent
        visible: root.tab === "guide"

        // categories
        ListView {
            id: cats
            anchors { left: parent.left; leftMargin: Theme.margin; right: parent.right; top: parent.top; topMargin: Theme.px(130) }
            height: Theme.px(52)
            orientation: ListView.Horizontal
            spacing: Theme.px(10)
            clip: true
            focus: root.tab === "guide"
            model: root.categories
            currentIndex: root.categoryIndex
            highlightMoveDuration: Theme.anim
            preferredHighlightBegin: Theme.px(200); preferredHighlightEnd: width - Theme.px(300)
            highlightRangeMode: ListView.ApplyRange
            Keys.onReturnPressed: { root.categoryIndex = currentIndex; root.loadChannels(); }
            Keys.onDownPressed: guide.forceActiveFocus()
            Keys.onUpPressed: tabsFocus.forceActiveFocus()
            Keys.onLeftPressed: (e) => { if (currentIndex === 0) Nav.focusRail(); else decrementCurrentIndex(); }
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool focused: ListView.isCurrentItem && cats.activeFocus
                readonly property bool selected: index === root.categoryIndex
                width: cl.implicitWidth + Theme.px(36); height: cats.height; radius: height / 2
                color: focused ? Theme.accent : selected ? Theme.panelHi : Theme.panel
                border.color: selected && !focused ? Theme.accent : Theme.line; border.width: selected ? Theme.px(2) : 1
                Text {
                    id: cl
                    anchors.centerIn: parent
                    text: modelData.title
                    font.family: Theme.font; font.pixelSize: Theme.sizeTiny; font.weight: Font.DemiBold
                    color: parent.focused ? Theme.onAccent : parent.selected ? Theme.text : Theme.dim
                }
            }
        }

        // time ruler
        readonly property real channelColumn: Theme.px(300)
        Item {
            id: ruler
            anchors { left: parent.left; leftMargin: Theme.margin + parent.channelColumn; right: parent.right; top: cats.bottom; topMargin: Theme.px(22) }
            height: Theme.px(36)
            clip: true
            Repeater {
                model: 10
                Text {
                    required property int index
                    x: index * 1800 * root.pxPerSecond
                    text: Qt.formatTime(new Date((root.windowStart + index * 1800) * 1000), "h:mm AP")
                    font.family: Theme.font; font.pixelSize: Theme.sizeTiny; font.weight: Font.Medium
                    color: Theme.dim
                }
            }
        }

        ListView {
            id: guide
            anchors { left: parent.left; right: parent.right; top: ruler.bottom; bottom: parent.bottom; leftMargin: Theme.margin; topMargin: Theme.px(6) }
            clip: true
            model: root.channels
            spacing: Theme.px(8)
            cacheBuffer: Theme.px(800)
            highlightMoveDuration: Theme.anim
            preferredHighlightBegin: Theme.px(10); preferredHighlightEnd: height - Theme.px(130)
            highlightRangeMode: ListView.ApplyRange
            keyNavigationEnabled: true
            Keys.onReturnPressed: root.tune(root.channels[currentIndex])
            Keys.onMenuPressed: root.schedule(root.channels[currentIndex])
            Keys.onLeftPressed: Nav.focusRail()
            Keys.onUpPressed: (e) => { if (currentIndex === 0) cats.forceActiveFocus(); else decrementCurrentIndex(); }
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool focused: ListView.isCurrentItem && guide.activeFocus
                readonly property var list: root.programmes[modelData.gridKey] || []
                readonly property bool needsGuide: root.programmes[modelData.gridKey] === undefined
                onNeedsGuideChanged: if (needsGuide) root.loadProgrammes(modelData)
                width: guide.width - Theme.margin
                height: Theme.px(104)
                Component.onCompleted: root.loadProgrammes(modelData)

                Rectangle {
                    id: chan
                    width: Theme.px(288); height: parent.height
                    radius: Theme.radius
                    color: row.focused ? Theme.panelHi : Theme.panel
                    border.width: row.focused ? Theme.focusWidth : 1
                    border.color: row.focused ? Theme.accent : Theme.line
                    Image {
                        id: logo
                        anchors { left: parent.left; leftMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
                        width: Theme.px(96); height: Theme.px(64)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        source: plex.imageUrl(modelData.thumb || "", 192, 128)
                    }
                    Column {
                        anchors { left: logo.right; leftMargin: Theme.px(14); right: parent.right; rightMargin: Theme.px(12); verticalCenter: parent.verticalCenter }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: modelData.title
                            font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.DemiBold; color: Theme.text
                        }
                        Text {
                            text: modelData.vcn ? qsTr("Ch %1").arg(modelData.vcn) : ""
                            font.family: Theme.font; font.pixelSize: Theme.sizeTiny; color: Theme.faint
                        }
                    }
                }
                Item {
                    anchors { left: chan.right; leftMargin: Theme.px(12); right: parent.right; top: parent.top; bottom: parent.bottom }
                    clip: true
                    Repeater {
                        model: row.list
                        Rectangle {
                            required property var modelData
                            readonly property bool onNow: modelData._begins <= root.now && modelData._ends > root.now
                            x: Math.max(0, (modelData._begins - root.windowStart) * root.pxPerSecond)
                            width: Math.max(Theme.px(8), (modelData._ends - Math.max(modelData._begins, root.windowStart)) * root.pxPerSecond - Theme.px(6))
                            height: parent.height
                            radius: Theme.radius - 4
                            color: onNow ? (row.focused ? Theme.accent : Theme.panelHi) : Theme.panel
                            border.color: Theme.line
                            Column {
                                anchors { left: parent.left; leftMargin: Theme.px(16); right: parent.right; rightMargin: Theme.px(10); verticalCenter: parent.verticalCenter }
                                spacing: Theme.px(4)
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: modelData.grandparentTitle || modelData.title
                                    font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.DemiBold
                                    color: parent.parent.onNow && row.focused ? Theme.onAccent : Theme.text
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: Qt.formatTime(new Date(modelData._begins * 1000), "h:mm") + " – " + Qt.formatTime(new Date(modelData._ends * 1000), "h:mm AP")
                                          + (modelData.grandparentTitle && modelData.title ? "   " + modelData.title : "")
                                    font.family: Theme.font; font.pixelSize: Theme.sizeTiny
                                    color: parent.parent.onNow && row.focused ? Theme.onAccent : Theme.dim
                                }
                            }
                        }
                    }
                    // the now line
                    Rectangle {
                        x: (root.now - root.windowStart) * root.pxPerSecond
                        width: Theme.px(3); height: parent.height; color: Theme.accent; opacity: 0.8
                    }
                }
            }
        }
        Text {
            anchors.centerIn: guide
            visible: root.loading || root.channels.length === 0
            text: root.loading ? qsTr("Loading channels…") : qsTr("No channels here")
            font.family: Theme.font; font.pixelSize: Theme.sizeHeading; color: Theme.dim
        }
        Row {
            anchors { right: parent.right; rightMargin: Theme.margin; bottom: parent.bottom; bottomMargin: Theme.px(24) }
            spacing: Theme.px(28)
            visible: guide.activeFocus
            ButtonHint { button: "a"; label: qsTr("Watch") }
            ButtonHint { button: "start"; label: qsTr("Schedule") }
        }
    }
}
