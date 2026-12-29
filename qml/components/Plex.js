// Small helpers for Plex metadata: titles, lines under a poster, durations, which picture to show.
.pragma library

function container(data) {
    return (data && data.MediaContainer) ? data.MediaContainer : {};
}

function items(data) {
    var c = container(data);
    return c.Metadata || c.Directory || [];
}

function duration(ms) {
    if (!ms) return "";
    var m = Math.round(ms / 60000);
    if (m < 60) return m + " min";
    return Math.floor(m / 60) + " h " + (m % 60 ? (m % 60) + " min" : "");
}

function clock(seconds) {
    seconds = Math.max(0, Math.floor(seconds || 0));
    var h = Math.floor(seconds / 3600), m = Math.floor((seconds % 3600) / 60), s = seconds % 60;
    var mm = (h ? (m < 10 ? "0" : "") : "") + m;
    return (h ? h + ":" : "") + mm + ":" + (s < 10 ? "0" : "") + s;
}

function pad2(n) { return (n < 10 ? "0" : "") + n; }

// "S2 · E5" for an episode
function episodeCode(it) {
    if (it.type !== "episode") return "";
    return "S" + (it.parentIndex !== undefined ? it.parentIndex : "?") + " · E" + (it.index !== undefined ? it.index : "?");
}

// the main line under a poster
function title(it) {
    if (it.type === "episode") return it.grandparentTitle || it.title;
    return it.title || "";
}

// the second line under a poster
function subtitle(it) {
    switch (it.type) {
    case "episode": return episodeCode(it) + (it.title ? "  " + it.title : "");
    case "season": return it.leafCount ? it.leafCount + (it.leafCount === 1 ? " episode" : " episodes") : (it.parentTitle || "");
    case "show": return it.childCount ? it.childCount + (it.childCount === 1 ? " season" : " seasons") : (it.year || "");
    case "movie": return it.year ? String(it.year) : "";
    case "album": return it.parentTitle || "";
    default: return it.year ? String(it.year) : "";
    }
}

// poster-style art for a grid, or a wide thumb for an episode
function posterPath(it) {
    if (it.type === "episode") return it.grandparentThumb || it.parentThumb || it.thumb || "";
    if (it.type === "season") return it.thumb || it.parentThumb || "";
    return it.thumb || "";
}

function widePath(it) {
    if (it.type === "episode") return it.thumb || it.art || it.grandparentArt || "";
    return it.art || it.thumb || "";
}

function progress(it) {
    if (!it.viewOffset || !it.duration) return 0;
    return Math.min(1, it.viewOffset / it.duration);
}

function watched(it) {
    if (it.type === "show" || it.type === "season") return it.leafCount && it.viewedLeafCount === it.leafCount;
    return (it.viewCount || 0) > 0 && !it.viewOffset;
}

function unwatchedCount(it) {
    if (it.type === "show" || it.type === "season") return Math.max(0, (it.leafCount || 0) - (it.viewedLeafCount || 0));
    return 0;
}

function isPlayable(it) {
    return it.type === "movie" || it.type === "episode" || it.type === "clip" || it.type === "track";
}

// a title from Plex's free service that is protected with DRM (only a browser or Plex's own apps can play it)
function isProtected(it) {
    return !!(it && it._src && (it.Media || []).some(m => m.drm === true));
}

// the title on Plex's web app, for playing protected titles in a browser
function webUrl(it) {
    var provider = it._src === "vod" ? "tv.plex.provider.vod" : "tv.plex.provider.discover";
    return "https://app.plex.tv/desktop/#!/provider/" + provider + "/details?key=" + encodeURIComponent("/library/metadata/" + it.ratingKey);
}
