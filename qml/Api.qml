// Where an item came from decides how it's loaded and played: your Plex server (no source) or one of Plex's
// online services ("vod" Movies & Shows, "epg" Live TV, "discover" Discover/watchlist). Items from a service carry
// _src so every page and the player keep talking to the right place.
pragma Singleton
import QtQuick

QtObject {
    function get(src, path, params, cb) {
        if (src) plex.providerGet(src, path, params || {}, cb);
        else plex.get(path, params || {}, cb);
    }
    function send(verb, src, path, params, cb) {
        if (src) plex.providerSend(verb, src, path, params || {}, cb || null);
        else plex.send(verb, path, params || {}, cb || null);
    }
    function mediaUrl(src, key) { return src ? plex.providerMediaUrl(src, key) : plex.mediaUrl(key); }
    function headers(src) { return src ? plex.providerPlaybackHeaders() : plex.playbackHeaders(); }
    // mark items with where they came from (in place) and hand them back
    // marks where each item came from, and drops Plex's empty "placeholder" entries (no title, no picture)
    function tag(items, src) {
        var out = (items || []).filter(it => it && it.type !== "placeholder");
        if (src) for (var i = 0; i < out.length; i++) out[i]._src = src;
        return out;
    }
    function container(data) { return (data && data.MediaContainer) ? data.MediaContainer : {}; }
    function items(data, src) {
        var c = container(data);
        return tag(c.Metadata || c.Directory || [], src);
    }
}
