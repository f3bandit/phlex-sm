#!/bin/bash
# Builds a self-contained AppImage (Qt, libmpv and their libraries bundled) into dist/.
# Needs: Qt 6.8+ (QT_DIR), libmpv-dev, libsdl2-dev, ninja, linuxdeploy + linuxdeploy-plugin-qt in TOOLS_DIR.
set -euo pipefail
cd "$(dirname "$0")/.."
QT_DIR=${QT_DIR:-/opt/qt/6.8.3/gcc_64}
TOOLS_DIR=${TOOLS_DIR:-$HOME/tools}
ID=io.github.f3bandit.PhlexSM

[ -d build-drm/drm-player ] || ./packaging/fetch-drm-player.sh
cmake -S . -B build-release -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$QT_DIR" -DCMAKE_INSTALL_PREFIX=/usr
ninja -C build-release
rm -rf AppDir build-release/AppDir && DESTDIR="$PWD/AppDir" ninja -C build-release install
install -Dm644 packaging/$ID.desktop AppDir/usr/share/applications/$ID.desktop
install -Dm644 packaging/$ID.png AppDir/usr/share/icons/hicolor/256x256/apps/$ID.png

export QMAKE="$QT_DIR/bin/qmake" QML_SOURCES_PATHS="$PWD/qml" LD_LIBRARY_PATH="$QT_DIR/lib:${LD_LIBRARY_PATH:-}"
export EXTRA_QT_MODULES="svg" EXTRA_PLATFORM_PLUGINS="libqwayland-egl.so;libqwayland-generic.so"
export APPIMAGE_EXTRACT_AND_RUN=1 NO_STRIP=1
rm -rf dist && mkdir -p dist
export VERSION=$(sed -n 's/^project(.*VERSION \([0-9.]*\).*/\1/p' CMakeLists.txt)
export OUTPUT="dist/Phlex-SM-x86_64.AppImage"
# graphics, video-decode, audio and display libraries come from the system, so the Steam Machine's own drivers
# (VA-API on the AMD GPU, PipeWire, gamescope's X/Wayland) are used
# (libXpresent is kept in the bundle: SteamOS does not ship it)
EXCLUDES=()
for l in 'libva*' 'libdrm*' 'libgbm*' 'libvulkan*' 'libEGL*' 'libGL*' 'libOpenCL*' 'libvdpau*' \
         'libpulse*' 'libpipewire*' 'libasound*' 'libjack*' 'libwayland-*' 'libdecor*' \
         'libX11*' 'libXau*' 'libXcursor*' 'libXdmcp*' 'libXext*' 'libXfixes*' 'libXi.*' 'libXrandr*' 'libXrender*' 'libXss*' 'libXv*' 'libxcb.so*' 'libxcb-dri3*' 'libxcb-render.so*' 'libxcb-shape*' 'libxcb-shm*' 'libxcb-xfixes*' 'libxkbcommon*' 'libsystemd*' 'libudev*' 'libdbus-1*' 'libusb-1*'; do
    EXCLUDES+=(--exclude-library "$l")
done
"$TOOLS_DIR/linuxdeploy-x86_64.AppImage" --appdir AppDir --plugin qt "${EXCLUDES[@]}" \
    -d AppDir/usr/share/applications/$ID.desktop -i AppDir/usr/share/icons/hicolor/256x256/apps/$ID.png
# the protected-title player goes in as it is (linuxdeploy must not rewrite Electron or pull in its libraries)
mkdir -p AppDir/usr/lib/phlex-sm
cp -a build-drm/drm-player AppDir/usr/lib/phlex-sm/
ARCH=x86_64 "$TOOLS_DIR/appimagetool-x86_64.AppImage" --no-appstream AppDir "$OUTPUT"
ls -la dist
