// The app's settings, in one place so every page sees a change at once.
pragma Singleton
import QtQuick
import QtCore

QtObject {
    property Settings playback: Settings {
        category: "playback"
        property bool autoplayNext: true
        property int subtitleSize: 46
        property string subtitleColor: "#FFFFFF"
        property bool subtitleBackground: false
        property int subtitlePosition: 100
        property bool autoSkipIntro: false
        property bool autoSkipCredits: false
        property int localQuality: 0
        property int remoteQuality: 0
        property bool hardwareDecoding: true
        property bool passthrough: false
        property string preferredAudioLang: ""
        property string preferredSubtitleLang: ""
        property bool nightMode: false
    }
    // which of Plex's online sections show in the menu, and the page the app opens on
    property Settings menu: Settings {
        category: "menu"
        property bool showDiscover: true
        property bool showWatchlist: true
        property bool showMoviesAndShows: true
        property bool showLiveTv: true
        property string startPage: "home"
        property bool hideProtected: false
    }
    // checking GitHub for a newer Phlex-SM
    property Settings updates: Settings {
        category: "updates"
        property bool autoCheck: true
    }
}
