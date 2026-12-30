# Phlex-SM

A Plex client for the Steam Machine and SteamOS Game Mode, made to be driven with a controller.
Phlex-SM is not affiliated with or endorsed by Plex, Inc.

Phlex-SM is a native Qt 6 / QML app with mpv for playback. It runs as a non-Steam game, follows the
Phosphor theme with an amber accent by default (the accent can be changed with a colour picker in Settings),
and every screen works with a gamepad, d-pad or keyboard.

## Features

- **Sign in** with a PIN at plex.tv/link, Plex Home user picker with PIN pad, server picker
- **Home** with your server's hubs, Continue Watching and On Deck
- **Libraries**: Recommended, Library, Collections, Categories, Playlists and Folders tabs, with the
  server's own sort and filter options
- **Details**: seasons and episodes, trailers and extras, cast and crew (person pages), related titles,
  versions, media info, watchlist, watched/unwatched
- **Plex's online services**: Discover, Watchlist, free Movies & Shows and Live TV (What's On and a
  channel guide)
- **Free titles protected with DRM** play inside the app, in a separate Widevine player (see below)
- **Player**: direct play or transcoding with quality choices, audio and subtitle tracks, subtitle style,
  speed, audio/subtitle delay, chapters, skip intro and credits (automatic if you want), autoplay next
  episode, sleep timer, zoom, night mode, playback stats
- **Music and photos**: artists, albums, tracks with a now-playing screen; photo viewer
- **Search** across your server and Plex Discover
- **Screensaver**: Steam's screensaver stays off while a video plays
- **Settings**: menu items, start page, playback and subtitle defaults, accent colour, hide DRM titles
- **Updates itself** from this repository's releases

## Controller

![What each controller button does](docs/controller.png)

Each button shows two lines: "Menus:" is what it does while browsing, "Video:" is what it does while a video
plays. In the app, Settings > Controller buttons shows the same on Steam's own drawing of the Steam Controller.

## Install on SteamOS

1. Download `Phlex-SM-x86_64.AppImage` from Releases and put it in `~/Applications/Phlex-SM/` in Desktop Mode.
2. Make it executable: right-click it, Properties, Permissions, "Is executable" (or `chmod +x`).
3. Add it to Steam: right-click it and choose "Add to Steam", or use "Add a Non-Steam Game" in Steam.
4. Back in Game Mode, open Phlex-SM and sign in with the code it shows at plex.tv/link.

Library artwork (capsule, wide capsule, hero, logo, icon) is in `packaging/steam/`.

## Updates

Phlex-SM checks this repository's latest release each time it starts (Settings > Check for updates
does it any time, and the automatic check can be turned off there). When a newer version is out it
asks before doing anything, then downloads `Phlex-SM-x86_64.AppImage` from the release, checks it
against the SHA-256 GitHub lists for the file, puts it in place of the running AppImage and offers
to restart into it. A download that doesn't match is thrown away. Nothing is asked or installed
while a video is playing.

## Building

Needs Qt 6.8 or later, libmpv, SDL2, CMake and Ninja.

```sh
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=/path/to/Qt/6.8.3/gcc_64
cmake --build build
./build/phlex-sm
```

The AppImage is built with `packaging/build-appimage.sh`, which needs `linuxdeploy`,
`linuxdeploy-plugin-qt` and `appimagetool` in `TOOLS_DIR` (default `~/tools`). It runs
`packaging/fetch-drm-player.sh` first if the protected player hasn't been fetched yet.

Other scripts:

- `packaging/make-artwork.py` makes the Steam library artwork and the app icon
- `tools/controller-diagram.py` draws the controller diagram above (`docs/controller.png`), which is also the app's
  fallback when Steam's own drawing isn't on the machine
- `tools/subset-icons.py` rebuilds the icon font from Material Symbols, with the outlines merged
  and the custom clapperboard icon (`tools/clapper.py`) added

## The protected player

Most of Plex's free movies and shows are protected with Widevine DRM, which mpv can't play.
`packaging/fetch-drm-player.sh` downloads castLabs' Electron for Content Security (Electron with
Google's Widevine module) and puts Phlex-SM's own player page (`drmplayer/`, built on Shaka Player)
in it. Phlex-SM starts it full screen for protected titles, with the same controller controls and
an on-screen display in the Phosphor style. It reports progress back to Plex like the main player.

## Third-party components

- [Qt](https://www.qt.io/) (LGPL v3)
- [mpv / libmpv](https://mpv.io/) (LGPL v2.1+)
- [SDL2](https://www.libsdl.org/) (zlib)
- [Inter](https://rsms.me/inter/) font (SIL Open Font License 1.1, see `assets/fonts/Inter-LICENSE.txt`)
- [Material Symbols](https://github.com/google/material-design-icons) (Apache 2.0, see
  `assets/fonts/MaterialSymbols-LICENSE.txt`)
- [Shaka Player](https://github.com/shaka-project/shaka-player) (Apache 2.0, see `drmplayer/shaka-LICENSE.txt`)
- [castLabs Electron for Content Security](https://github.com/castlabs/electron-releases), downloaded
  at build time, not included in this repository

Plex is a trademark of Plex, Inc.
