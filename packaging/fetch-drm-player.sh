#!/bin/bash
# Puts together the protected-title player in build-drm/drm-player: castLabs' Electron for Content Security
# (Electron with Google's Widevine module, MIT-licensed builds from github.com/castlabs/electron-releases)
# with Phlex-SM's player page (drmplayer/) as its app. CMake installs it next to the app when it's there.
set -euo pipefail
cd "$(dirname "$0")/.."
ECS_VERSION=${ECS_VERSION:-v41.10.3+wvcus}
out=build-drm/drm-player
zip=build-drm/electron-$ECS_VERSION-linux-x64.zip
mkdir -p build-drm
if [ ! -f "$zip" ]; then
    curl -fL -o "$zip" "https://github.com/castlabs/electron-releases/releases/download/${ECS_VERSION//+/%2B}/electron-${ECS_VERSION//+/%2B}-linux-x64.zip"
fi
rm -rf "$out" && mkdir -p "$out"
unzip -q "$zip" -d "$out"
rm -f "$out/resources/default_app.asar"
# English only: the player's own text is English
find "$out/locales" -name '*.pak' ! -name 'en-US.pak' -delete
mkdir -p "$out/resources/app"
cp -r drmplayer/. "$out/resources/app/"
echo "drm player ready in $out ($(du -sh "$out" | cut -f1))"
