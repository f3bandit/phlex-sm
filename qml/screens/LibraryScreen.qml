// A library, with tabs like the Plex apps: Recommended, Library (poster grid with Plex's own sort and filter lists),
// Collections, Categories, Playlists and Folders. With listKey it shows any list instead (a collection, a playlist,
// a genre, a row's "see all", a service's list) as a plain grid.
// Start (Menu) opens sort and filter on the Library tab.
import QtQuick
import "Plex.js" as P

FocusScope {
    id: root
    property var library: null          // a section from /library/sections
    property string listKey: ""         // or any list endpoint
    property string listTitle: ""
    property string src: ""             // "" your server, or a Plex service
    property string tab: library && listKey === "" && library.type !== "photo" ? "recommended" : "library"

    readonly property int typeNumber: !library ? 0 : library.type === "show" ? 2 : library.type === "artist" ? 8 : library.type === "photo" ? 13 : 1
    readonly property var tabs: {
        if (!library || listKey !== "") return [];
        var t = [];
        if (library.type !== "photo") t.push({ id: "recommended", label: qsTr("Recommended") });
        t.push({ id: "library", label: library.type === "artist" ? qsTr("Artists") : qsTr("Library") });
        if (library.type === "artist") t.push({ id: "albums", label: qsTr("Albums") });
        if (library.type !== "photo") t.push({ id: "collections", label: qsTr("Collections") });
        if (library.type !== "photo") t.push({ id: "categories", label: qsTr("Categories") });
        t.push({ id: "playlists", label: qsTr("Playlists") });
        t.push({ id: "folders", label: qsTr("Folders") });
        return t;
    }

    // ---- the grid's list

    property var allItems: []
    property int total: -1
    property bool loading: false
    property int generation: 0
    readonly property int pageSize: 60
    readonly property bool square: (library && library.type === "artist") || tab === "albums" || tab === "categories" || tab === "folders"
    readonly property bool tiles: tab === "categories" || tab === "folders"

    // sort and filter: from the server's own lists for this library
    property var sorts: []              // [{ key, title, defaultDirection, descKey }]
    property var filters: []            // [{ filter, filterType, key, title }]
    property string sort: ""            // e.g. "titleSort" or "addedAt:desc"
    property var activeFilters: ({})    // filter -> { value, title }

    readonly property string path: {
        if (listKey !== "") return listKey;
        if (!library) return "";
        var base = "/library/sections/" + library.key;
        switch (tab) {
        case "library": return base + "/all";
        case "albums": return base + "/all";
        case "collections": return base + "/collections";
        case "categories": return base + "/genre";
        case "playlists": return "/playlists";
        case "folders": return base + "/folder";
        }
        return "";
    }

    function params(start, size) {
        var p = { "X-Plex-Container-Start": start !== undefined ? start : allItems.length, "X-Plex-Container-Size": size || pageSize };
        if (listKey !== "" || !library) return p;
        if (tab === "library") {
            p.type = typeNumber;
            if (sort) p.sort = sort;
            for (var f in activeFilters) p[f] = activeFilters[f].value;
        } else if (tab === "albums") {
            p.type = 9;
            p.sort = "titleSort";
        } else if (tab === "categories") {
            p.type = typeNumber;
        } else if (tab === "playlists") {
            p.playlistType = library.type === "artist" ? "audio" : library.type === "photo" ? "photo" : "video";
            p.sectionID = library.key;
        }
        return p;
    }

    function reload() { generation++; allItems = []; total = -1; loading = false; loadMore(); }
    function loadMore() {
        if (tab === "recommended" || loading || path === "" || (total >= 0 && allItems.length >= total)) return;
        loading = true;
        var gen = generation;
        Api.get(src, path, params(), function (data, err) {
            if (gen !== root.generation) return;
            loading = false;
            if (err) { Nav.toast(qsTr("Couldn't load: %1").arg(err)); return; }
            var c = Api.container(data);
            var got = Api.items(data, root.src);
            if (root.tiles) got.forEach(g => g._tile = root.tab);
            root.total = c.totalSize !== undefined ? c.totalSize : (got.length < root.pageSize ? root.allItems.length + got.length : -1);
            root.allItems = root.allItems.concat(got);
            if (got.length === 0) root.total = root.allItems.length;
        });
    }
    function loadSortsAndFilters() {
        if (!library || listKey !== "" || src) return;
        var base = "/library/sections/" + library.key;
        Api.get(src, base + "/sorts", { type: typeNumber }, function (d) { root.sorts = Api.items(d); });
        Api.get(src, base + "/filters", { type: typeNumber }, function (d) { root.filters = Api.items(d); });
    }
    Component.onCompleted: { loadSortsAndFilters(); reload(); }
    onTabChanged: Qt.callLater(reload)       // after the bindings that depend on the tab have caught up
    Connections {
        target: Nav
        function onWatchStateChanged() { if (root.tab !== "recommended") root.refresh() }
    }
    // fetches again everything already shown (progress and watched marks) in one go and keeps the cursor on its title
    function refresh() {
        if (path === "" || allItems.length === 0) { reload(); return; }
        var keep = grid.currentIndex;
        var keepKey = (allItems[keep] || {}).ratingKey || "";
        var gen = ++generation;
        loading = true;
        Api.get(src, path, params(0, Math.max(allItems.length, pageSize)), function (data, err) {
            if (gen !== root.generation) return;
            loading = false;
            if (err) return;
            var c = Api.container(data);
            var got = Api.items(data, root.src);
            if (root.tiles) got.forEach(g => g._tile = root.tab);
            if (c.totalSize !== undefined) root.total = c.totalSize;
            root.allItems = got;
            var at = keepKey ? got.findIndex(i => i.ratingKey === keepKey) : -1;
            if (at < 0) at = Math.min(keep, got.length - 1);
            if (at >= 0) { grid.currentIndex = at; grid.positionViewAtIndex(at, GridView.Contain); }
        });
    }

    function activate(item) {
        if (item._tile === "categories") {
            Nav.openList("/library/sections/" + library.key + "/all?type=" + typeNumber + "&genre=" + item.key, item.title, src);
        } else if (item._tile === "folders") {
            if (item.ratingKey && item.type && item.type !== "folder") Nav.open(item);
            else Nav.openList(item.key.indexOf("/") === 0 ? item.key : "/library/sections/" + library.key + "/folder?parent=" + item.key, item.title, src);
        } else {
            Nav.open(item);
        }
    }

    // ---- sort and filter sheet

    Keys.onMenuPressed: openOptions()
    function sortTitle() {
        var key = sort.split(":")[0];
        var s = sorts.find(x => x.key === key);
        return s ? s.title + (sort.indexOf(":desc") > 0 ? " ↓" : " ↑") : qsTr("Default");
    }
    function openOptions() {
        if (tab !== "library" || listKey !== "") return;
        var opts = [{ label: qsTr("Sort by"), detail: sortTitle(), value: "sort" }];
        filters.forEach(function (f) {
            if (f.filterType === "boolean")
                opts.push({ label: f.title, value: "f:" + f.filter, checked: !!activeFilters[f.filter] });
            else
                opts.push({ label: f.title, detail: activeFilters[f.filter] ? activeFilters[f.filter].title : qsTr("Any"), value: "f:" + f.filter });
        });
        if (Object.keys(activeFilters).length) opts.push({ label: qsTr("Clear filters"), value: "clear" });
        Nav.choose(qsTr("Sort and filter"), opts, function (v) {
            if (v === "sort") Qt.callLater(chooseSort);
            else if (v === "clear") { root.activeFilters = {}; root.reload(); }
            else Qt.callLater(chooseFilter, filters.find(f => "f:" + f.filter === v));
        });
    }
    function chooseSort() {
        var key = sort.split(":")[0];
        var desc = sort.indexOf(":desc") > 0;
        var opts = [];
        sorts.forEach(function (s) {
            opts.push({ label: s.title, detail: qsTr("A–Z / oldest first"), value: s.key, checked: key === s.key && !desc });
            if (s.descKey) opts.push({ label: s.title, detail: qsTr("Reversed"), value: s.descKey, checked: key === s.key && desc });
        });
        Nav.choose(qsTr("Sort by"), opts, function (v) { root.sort = v; root.reload(); grid.forceActiveFocus(); });
    }
    function chooseFilter(f) {
        if (!f) return;
        var af = Object.assign({}, activeFilters);
        if (f.filterType === "boolean") {
            if (af[f.filter]) delete af[f.filter]; else af[f.filter] = { value: 1, title: qsTr("On") };
            activeFilters = af;
            reload();
            return;
        }
        Api.get(src, f.key, {}, function (d) {
            var values = Api.items(d);
            var opts = [{ label: qsTr("Any"), value: null, checked: !af[f.filter] }].concat(values.map(x => ({
                label: x.title, value: { value: x.key, title: x.title }, checked: af[f.filter] && af[f.filter].value === x.key })));
            Nav.choose(f.title, opts, function (v) {
                if (v === null) delete af[f.filter]; else af[f.filter] = v;
                root.activeFilters = af;
                root.reload();
                grid.forceActiveFocus();
            });
        });
    }

    // ---- header and tabs

    Row {
        id: header
        x: Theme.margin; y: Theme.px(48)
        spacing: Theme.px(24)
        visible: root.tab !== "recommended"
        Text {
            id: titleText
            text: root.listTitle !== "" ? root.listTitle : (root.library ? root.library.title : "")
            font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.Bold
            color: Theme.text
        }
        Text {
            anchors.baseline: titleText.baseline
            text: root.total >= 0 ? root.total + qsTr(" items") : ""
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall
            color: Theme.dim
        }
        Text {
            anchors.baseline: titleText.baseline
            visible: Object.keys(root.activeFilters).length > 0
            text: Object.keys(root.activeFilters).map(k => root.activeFilters[k].title).join(" · ")
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.accent
        }
    }

    ListView {
        id: tabBar
        anchors { right: parent.right; rightMargin: Theme.margin; top: parent.top; topMargin: Theme.px(44) }
        z: 5
        visible: root.tabs.length > 0
        orientation: ListView.Horizontal
        width: contentWidth; height: Theme.px(56)
        spacing: Theme.px(10)
        interactive: false
        keyNavigationEnabled: true
        model: root.tabs
        currentIndex: Math.max(0, root.tabs.findIndex(t => t.id === root.tab))
        Keys.onReturnPressed: root.tab = root.tabs[currentIndex].id
        Keys.onDownPressed: content().forceActiveFocus()
        Keys.onLeftPressed: (e) => { if (currentIndex === 0) Nav.focusRail(); else decrementCurrentIndex(); }
        delegate: Rectangle {
            required property var modelData
            required property int index
            readonly property bool focused: ListView.isCurrentItem && tabBar.activeFocus
            readonly property bool selected: modelData.id === root.tab
            width: tabLabel.implicitWidth + Theme.px(40); height: tabBar.height
            radius: height / 2
            color: focused ? Theme.accent : selected ? Theme.panelHi : Qt.rgba(0.09, 0.09, 0.106, 0.7)
            border.color: selected && !focused ? Theme.accent : "transparent"
            border.width: Theme.px(2)
            Text {
                id: tabLabel
                anchors.centerIn: parent
                text: modelData.label
                font.family: Theme.font; font.pixelSize: Theme.sizeSmall; font.weight: Font.DemiBold
                color: parent.focused ? Theme.onAccent : parent.selected ? Theme.text : Theme.dim
            }
            MouseArea { anchors.fill: parent; onClicked: root.tab = modelData.id }
        }
    }
    function content() { return root.tab === "recommended" ? recommendedLoader.item : grid; }

    Row {
        anchors { right: parent.right; rightMargin: Theme.margin; top: tabBar.visible ? tabBar.bottom : parent.top
                  topMargin: tabBar.visible ? Theme.px(14) : Theme.px(56) }
        visible: root.tab === "library" && root.listKey === "" && !root.src
        spacing: Theme.px(10)
        Icon { name: "tune"; size: Theme.px(26); color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
        Text {
            text: qsTr("Sort & filter")
            font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim
            anchors.verticalCenter: parent.verticalCenter
        }
        ButtonHint { button: "start"; anchors.verticalCenter: parent.verticalCenter }
    }

    // Recommended: the library's own rows
    Loader {
        id: recommendedLoader
        anchors.fill: parent
        active: root.tab === "recommended"
        focus: active
        sourceComponent: HomeScreen {
            focus: true
            src: root.src
            path: "/hubs/sections/" + root.library.key
            emptyText: qsTr("Nothing to recommend yet")
            Keys.onUpPressed: tabBar.forceActiveFocus()
            // nothing to recommend: show the library itself
            onLoadingChanged: if (!loading && hubs.length === 0 && root.tab === "recommended") root.tab = "library"
        }
    }

    GridView {
        id: grid
        visible: root.tab !== "recommended"
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; topMargin: Theme.px(56) }
        leftMargin: Theme.margin
        rightMargin: Theme.margin
        focus: root.tab !== "recommended"
        clip: true
        model: root.allItems
        readonly property int columns: root.tiles ? 5 : root.square ? 6 : 7
        cellWidth: (width - Theme.margin * 2) / columns
        cellHeight: root.tiles ? Theme.px(150) : root.square ? cellWidth + Theme.px(110) : (cellWidth - Theme.gap) * 1.5 + Theme.px(130)
        highlightMoveDuration: Theme.anim
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: Theme.px(30)
        preferredHighlightEnd: height - cellHeight
        cacheBuffer: Theme.px(1500)
        onCurrentIndexChanged: if (currentIndex > root.allItems.length - columns * 3) root.loadMore()
        Keys.onLeftPressed: (e) => { if (currentIndex % columns === 0) Nav.focusRail(); else e.accepted = false; }
        Keys.onUpPressed: (e) => { if (currentIndex < columns && tabBar.visible) tabBar.forceActiveFocus(); else e.accepted = false; }
        delegate: Item {
            required property var modelData
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            Loader {
                anchors { top: parent.top; topMargin: Theme.px(14); horizontalCenter: parent.horizontalCenter }
                focus: parent.GridView.isCurrentItem
                sourceComponent: modelData._tile ? tileCard : posterCard
                Component {
                    id: posterCard
                    PosterCard {
                        cardWidth: grid.cellWidth - Theme.gap
                        square: root.square
                        item: modelData
                        focus: true
                        onActivated: { grid.currentIndex = index; root.activate(modelData) }
                    }
                }
                Component {
                    id: tileCard
                    TileCard {
                        width: grid.cellWidth - Theme.gap
                        height: grid.cellHeight - Theme.px(24)
                        text: modelData.title || ""
                        icon: modelData._tile === "folders" ? (modelData.type && modelData.type !== "folder" ? "movie" : "folder") : "collections_bookmark"
                        focus: true
                        onActivated: { grid.currentIndex = index; root.activate(modelData) }
                    }
                }
            }
        }
    }

    Text {
        anchors.centerIn: grid
        visible: root.tab !== "recommended" && !root.loading && root.allItems.length === 0
        text: Object.keys(root.activeFilters).length ? qsTr("Nothing matches these filters")
             : root.tab === "collections" ? qsTr("No collections in this library")
             : root.tab === "playlists" ? qsTr("No playlists yet")
             : qsTr("Nothing here")
        font.family: Theme.font; font.pixelSize: Theme.sizeHeading; color: Theme.dim
    }
}
