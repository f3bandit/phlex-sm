// Settings, in the groups the Plex apps use: account, menu and start page, look, playback, subtitles, about.
import QtQuick
import QtCore

FocusScope {
    id: root
    property int revision: 0            // bumps when a setting changes, so every row shows its new value in place
    function changed() { revision++; }
    // which rows show depends only on the account (Plex Home users): rebuild the list then, keeping the cursor on its row
    property int layoutRevision: 0
    function relayout() {
        var cur = -1;
        for (var i = 0; i < rep.count; i++) if (rep.itemAt(i) && rep.itemAt(i).activeFocus) { cur = i; break; }
        var key = cur >= 0 ? rowKey(shown[cur]) : "";
        layoutRevision++;
        revision++;
        if (key) Qt.callLater(function () {
            var j = shown.findIndex(r => rowKey(r) === key);
            if (j >= 0 && rep.itemAt(j)) rep.itemAt(j).forceActiveFocus();
        });
    }
    function rowKey(r) { return r ? (r.type + ":" + (r.label || "")) : ""; }


    readonly property var playback: Prefs.playback
    readonly property var menuPrefs: Prefs.menu
    readonly property var qualities: [
        { label: qsTr("Original (play the file as it is)"), value: 0 }, { label: qsTr("20 Mbps 1080p"), value: 20000 },
        { label: qsTr("12 Mbps 1080p"), value: 12000 }, { label: qsTr("8 Mbps 1080p"), value: 8000 },
        { label: qsTr("4 Mbps 720p"), value: 4000 }, { label: qsTr("3 Mbps 720p"), value: 3000 },
        { label: qsTr("2 Mbps 720p"), value: 2000 }, { label: qsTr("1.5 Mbps 480p"), value: 1500 }, { label: qsTr("720 kbps"), value: 720 }
    ]
    readonly property var languages: [
        { label: qsTr("Whatever the file says"), value: "" }, { label: "English", value: "en|eng" }, { label: "Español", value: "es|spa" },
        { label: "Français", value: "fr|fre|fra" }, { label: "Deutsch", value: "de|ger|deu" }, { label: "Italiano", value: "it|ita" },
        { label: "Português", value: "pt|por" }, { label: "日本語", value: "ja|jpn" }, { label: "한국어", value: "ko|kor" },
        { label: "中文", value: "zh|chi|zho" }, { label: "Русский", value: "ru|rus" }, { label: "Nederlands", value: "nl|dut|nld" },
        { label: "Svenska", value: "sv|swe" }, { label: "Polski", value: "pl|pol" }
    ]
    readonly property var startPages: [
        { label: qsTr("Home"), value: "home" }, { label: qsTr("Discover"), value: "discover" }, { label: qsTr("Watchlist"), value: "watchlist" },
        { label: qsTr("Movies & Shows"), value: "vod" }, { label: qsTr("Live TV"), value: "livetv" }
    ]
    readonly property var colours: [
        { label: qsTr("White"), value: "#FFFFFF" }, { label: qsTr("Yellow"), value: "#FFE14D" }, { label: qsTr("Light grey"), value: "#C8C8C8" },
        { label: qsTr("Cyan"), value: "#66E0FF" }, { label: qsTr("Green"), value: "#7CFF8A" }
    ]
    // the update row: what the updater is doing, and what A does next
    function updateStatus() {
        switch (updater.state) {
        case "checking": return qsTr("Checking…");
        case "uptodate": return qsTr("Up to date (%1)").arg(appVersion);
        case "available": return qsTr("Version %1 available").arg(updater.latestVersion);
        case "downloading": return qsTr("Downloading %1%").arg(Math.round(updater.progress * 100));
        case "ready": return qsTr("%1 installed: restart to finish").arg(updater.latestVersion);
        case "error": return updater.error;
        default: return qsTr("Version %1").arg(appVersion);
        }
    }
    function updateAction() {
        if (updater.state === "available") Nav.promptUpdate();
        else if (updater.state === "ready") Nav.promptRestart();
        else if (updater.state === "downloading") Nav.toast(qsTr("Downloading the update…"));
        else updater.check();
    }
    Connections {
        target: updater
        function onChanged() { root.changed() }
        function onProgressChanged() { root.changed() }
    }

    function labelOf(list, v) { var x = list.find(i => i.value === v); return x ? x.label : ""; }
    function pick(title, list, current, set) {
        Nav.choose(title, list.map(i => ({ label: i.label, value: i.value, checked: i.value === current })), function (v) { set(v); root.changed(); });
    }

    // every row: section titles, switches, choices, the colour picker, plain text
    readonly property var rows: [
        { type: "section", text: qsTr("Account") },
        { type: "choice", label: qsTr("Plex account"), value: () => plex.userName, run: () => {} },
        { type: "choice", label: qsTr("Switch user"), icon: "switch_account", show: () => plex.homeUsers.length > 1, value: () => plex.userName, run: () => plex.chooseUser() },
        { type: "toggle", label: qsTr("Ask who's watching at start"), detail: qsTr("Off: opens as the last user picked"), show: () => plex.homeUsers.length > 1,
          get: () => plex.askUserAtStart, set: v => plex.askUserAtStart = v },
        { type: "choice", label: qsTr("Server"), value: () => plex.serverName + (plex.serverLocal ? qsTr("  (home network)") : qsTr("  (remote)")), run: () => {
            Nav.choose(qsTr("Server"), plex.servers.map(s => ({ label: s.name, detail: s.owned ? qsTr("Yours") : qsTr("Shared by %1").arg(s.sourceTitle || ""),
                                                                value: s.clientIdentifier, checked: s.clientIdentifier === plex.serverId })),
                       function (v) { plex.chooseServer(v); });
        } },
        { type: "choice", label: qsTr("Sign out"), icon: "logout", value: () => "", run: () => {
            Nav.choose(qsTr("Sign out of %1?").arg(plex.userName), [{ label: qsTr("Sign out"), value: true }, { label: qsTr("Cancel"), value: false }],
                       function (v) { if (v) plex.signOut(); });
        } },

        { type: "section", text: qsTr("Menu") },
        { type: "choice", label: qsTr("Start page"), value: () => labelOf(startPages, menuPrefs.startPage),
          run: () => pick(qsTr("Start page"), startPages, menuPrefs.startPage, v => menuPrefs.startPage = v) },
        { type: "toggle", label: qsTr("Show Discover"), detail: qsTr("Trending and popular titles from Plex"), get: () => menuPrefs.showDiscover, set: v => menuPrefs.showDiscover = v },
        { type: "toggle", label: qsTr("Show Watchlist"), detail: qsTr("Your Plex watchlist"), get: () => menuPrefs.showWatchlist, set: v => menuPrefs.showWatchlist = v },
        { type: "toggle", label: qsTr("Show Movies & Shows"), detail: qsTr("Plex's free movies and shows"), get: () => menuPrefs.showMoviesAndShows, set: v => menuPrefs.showMoviesAndShows = v },
        { type: "toggle", label: qsTr("Hide DRM-protected free titles"), detail: qsTr("Most of Plex's free movies are protected; they play in the separate protected player"),
          get: () => menuPrefs.hideProtected, set: v => menuPrefs.hideProtected = v },
        { type: "toggle", label: qsTr("Show Live TV"), detail: qsTr("Plex's free live channels and guide"), get: () => menuPrefs.showLiveTv, set: v => menuPrefs.showLiveTv = v },

        { type: "section", text: qsTr("Accent colour") },
        { type: "picker" },
        { type: "toggle", label: qsTr("Hex background"), detail: qsTr("Phosphor's faint hexagon texture behind the pages"),
          get: () => Theme.store.texture, set: v => Theme.store.texture = v },

        { type: "section", text: qsTr("Playback") },
        { type: "choice", label: qsTr("Quality on your home network"), value: () => labelOf(qualities, playback.localQuality),
          run: () => pick(qsTr("Quality on your home network"), qualities, playback.localQuality, v => playback.localQuality = v) },
        { type: "choice", label: qsTr("Quality away from home"), value: () => labelOf(qualities, playback.remoteQuality),
          run: () => pick(qsTr("Quality away from home"), qualities, playback.remoteQuality, v => playback.remoteQuality = v) },
        { type: "toggle", label: qsTr("Play the next episode automatically"), detail: qsTr("Counts down at the end of an episode; any button cancels"),
          get: () => playback.autoplayNext, set: v => playback.autoplayNext = v },
        { type: "toggle", label: qsTr("Skip intros automatically"), detail: qsTr("Otherwise a Skip intro button shows"), get: () => playback.autoSkipIntro, set: v => playback.autoSkipIntro = v },
        { type: "toggle", label: qsTr("Skip credits automatically"), detail: qsTr("Goes straight to the next episode's countdown"), get: () => playback.autoSkipCredits, set: v => playback.autoSkipCredits = v },
        { type: "choice", label: qsTr("Preferred audio language"), value: () => labelOf(languages, playback.preferredAudioLang),
          run: () => pick(qsTr("Preferred audio language"), languages, playback.preferredAudioLang, v => playback.preferredAudioLang = v) },
        { type: "toggle", label: qsTr("Hardware video decoding"), detail: qsTr("Uses the GPU; turn off only if video looks wrong"),
          get: () => playback.hardwareDecoding, set: v => playback.hardwareDecoding = v },
        { type: "toggle", label: qsTr("Audio passthrough"), detail: qsTr("Sends Dolby and DTS untouched to a receiver or soundbar"),
          get: () => playback.passthrough, set: v => playback.passthrough = v },

        { type: "section", text: qsTr("Subtitles") },
        { type: "choice", label: qsTr("Preferred subtitle language"), value: () => labelOf(languages, playback.preferredSubtitleLang) || qsTr("Off unless chosen"),
          run: () => pick(qsTr("Preferred subtitle language"), [{ label: qsTr("Off unless chosen"), value: "" }].concat(languages.slice(1)), playback.preferredSubtitleLang, v => playback.preferredSubtitleLang = v) },
        { type: "choice", label: qsTr("Size"), value: () => playback.subtitleSize <= 38 ? qsTr("Small") : playback.subtitleSize >= 56 ? qsTr("Large") : qsTr("Medium"),
          run: () => pick(qsTr("Subtitle size"), [{ label: qsTr("Small"), value: 36 }, { label: qsTr("Medium"), value: 46 }, { label: qsTr("Large"), value: 60 }, { label: qsTr("Extra large"), value: 72 }],
                          playback.subtitleSize, v => playback.subtitleSize = v) },
        { type: "choice", label: qsTr("Colour"), value: () => labelOf(colours, playback.subtitleColor),
          run: () => pick(qsTr("Subtitle colour"), colours, playback.subtitleColor, v => playback.subtitleColor = v) },
        { type: "toggle", label: qsTr("Background box"), detail: qsTr("A dark box behind the text instead of an outline"),
          get: () => playback.subtitleBackground, set: v => playback.subtitleBackground = v },
        { type: "choice", label: qsTr("Position"), value: () => playback.subtitlePosition >= 100 ? qsTr("Bottom") : qsTr("Raised"),
          run: () => pick(qsTr("Subtitle position"), [{ label: qsTr("Bottom"), value: 100 }, { label: qsTr("Raised"), value: 90 }, { label: qsTr("Higher"), value: 80 }],
                          playback.subtitlePosition, v => playback.subtitlePosition = v) },

        { type: "section", text: qsTr("Controller") },
        { type: "choice", label: qsTr("Controller buttons"), icon: "sports_esports", value: () => qsTr("What each button does"), run: () => Nav.openController() },

        { type: "section", text: qsTr("About") },
        { type: "choice", label: qsTr("Check for updates"), icon: "download", value: () => root.updateStatus(), run: () => root.updateAction() },
        { type: "toggle", label: qsTr("Check for updates automatically"), detail: qsTr("Looks for a new release each time Phlex-SM starts"),
          get: () => Prefs.updates.autoCheck, set: v => Prefs.updates.autoCheck = v },
        { type: "info", text: () => gamepad.connected ? qsTr("Controller: %1").arg(gamepad.name) : qsTr("No controller found") },
        { type: "info", text: () => qsTr("Plays with mpv; built with Qt. Fonts: Inter, Material Symbols.") }
    ]
    readonly property var shown: { layoutRevision; return rows.filter(r => !r.show || r.show()); }

    Keys.onLeftPressed: Nav.focusRail()

    Flickable {
        id: page
        anchors.fill: parent
        contentHeight: col.height + Theme.px(140)
        interactive: false
        Behavior on contentY { NumberAnimation { duration: Theme.anim } }
        function reveal(item) {
            var p = item.mapToItem(col, 0, 0);
            if (p.y + item.height > contentY + height - Theme.px(80)) contentY = Math.min(contentHeight - height, p.y + item.height - height + Theme.px(140));
            else if (p.y < contentY + Theme.px(80)) contentY = Math.max(0, p.y - Theme.px(160));
        }

        Column {
            id: col
            x: Theme.margin
            width: Math.min(Theme.px(1200), root.width - Theme.margin * 2)
            spacing: Theme.px(16)
            topPadding: Theme.px(64)

            Text { text: qsTr("Settings"); font.family: Theme.font; font.pixelSize: Theme.sizeTitle; font.weight: Font.Bold; color: Theme.text }

            Repeater {
                id: rep
                model: root.shown
                Loader {
                    id: rowLoader
                    required property var modelData
                    required property int index
                    width: col.width
                    focus: index === root.firstFocusable()
                    readonly property bool focusable: modelData.type !== "section" && modelData.type !== "info"
                    sourceComponent: modelData.type === "section" ? sectionC : modelData.type === "toggle" ? toggleC
                                   : modelData.type === "choice" ? choiceC : modelData.type === "picker" ? pickerC : infoC
                    onActiveFocusChanged: if (activeFocus) page.reveal(this)
                    // up and down walk the rows that take focus
                    Keys.onUpPressed: root.move(index, -1)
                    Keys.onDownPressed: root.move(index, 1)

                    Component { id: sectionC; SectionLabel { text: rowLoader.modelData.text } }
                    Component {
                        id: infoC
                        Text { text: { root.revision; return rowLoader.modelData.text(); } font.family: Theme.font; font.pixelSize: Theme.sizeSmall; color: Theme.dim }
                    }
                    Component {
                        id: toggleC
                        ToggleRow {
                            focus: true
                            label: rowLoader.modelData.label
                            detail: rowLoader.modelData.detail || ""
                            checked: { root.revision; return !!rowLoader.modelData.get(); }
                            onToggled: { rowLoader.modelData.set(!rowLoader.modelData.get()); root.changed(); }
                        }
                    }
                    Component {
                        id: choiceC
                        ChoiceRow {
                            focus: true
                            label: rowLoader.modelData.label
                            icon: rowLoader.modelData.icon || "chevron_right"
                            value: { root.revision; return rowLoader.modelData.value() || ""; }
                            onClicked: rowLoader.modelData.run()
                        }
                    }
                    Component {
                        id: pickerC
                        ColorPicker {
                            focus: true
                            value: Theme.accent
                            onPicked: (c) => Theme.setAccent(c)
                            onUpEdge: root.move(rowLoader.index, -1)
                        }
                    }
                }
            }
        }
    }
    function firstFocusable() { for (var i = 0; i < shown.length; i++) if (shown[i].type !== "section" && shown[i].type !== "info") return i; return 0; }
    function move(from, dir) {
        for (var i = from + dir; i >= 0 && i < shown.length; i += dir) {
            var t = shown[i].type;
            if (t !== "section" && t !== "info") { rep.itemAt(i).forceActiveFocus(); return; }
        }
        if (dir < 0) page.contentY = 0;
    }
    Connections { target: plex; function onUserChanged() { root.relayout() } function onServerChanged() { root.changed() } function onHomeUsersChanged() { root.relayout() } }
}
