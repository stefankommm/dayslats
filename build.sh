#!/bin/bash
# Builds Dayslats.app (with its widget extension) using only the Command Line Tools.
#   ./build.sh            build into ./build/Dayslats.app
#   ./build.sh install    build, copy to /Applications and launch
#   ./build.sh dmg        build, then pack ./build/Dayslats.dmg (needs python3)
set -euo pipefail
cd "$(dirname "$0")"

TARGET="arm64-apple-macos14.0"
APP="build/Dayslats.app"
APPEX="$APP/Contents/PlugIns/DayslatsWidget.appex"
DMGBUILD_VERSION="2.0.0"
# -wmo optimises across files: a quicker build and a slightly smaller binary.
SWIFT_FLAGS=(-O -wmo -swift-version 5 -parse-as-library -target "$TARGET")

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS"

echo "==> Compiling app"
swiftc "${SWIFT_FLAGS[@]}" Sources/Shared/*.swift Sources/App/*.swift \
  -o "$APP/Contents/MacOS/Dayslats"

echo "==> Compiling widget"
swiftc "${SWIFT_FLAGS[@]}" -application-extension \
  Sources/Shared/*.swift Sources/Widget/*.swift \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -o "$APPEX/Contents/MacOS/DayslatsWidget"

cp Resources/App-Info.plist "$APP/Contents/Info.plist"
cp Resources/Widget-Info.plist "$APPEX/Contents/Info.plist"

# The words that change with a count, per language. The widget is a bundle of
# its own and looks in its own copy.
mkdir -p "$APPEX/Contents/Resources"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APPEX/Contents/Resources/"

echo "==> Icon"
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
swift scripts/make-icon.swift build/icon-1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) build/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Local symbols are not needed to run; without them the download is under half the size.
strip -x "$APP/Contents/MacOS/Dayslats" "$APPEX/Contents/MacOS/DayslatsWidget"

echo "==> Signing (ad hoc, for this Mac only)"
codesign --force --sign - --entitlements Resources/Widget.entitlements "$APPEX"
codesign --force --sign - "$APP"

echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  echo "==> Installing to /Applications"
  pkill -x Dayslats 2>/dev/null || true
  rm -rf /Applications/Dayslats.app
  cp -R "$APP" /Applications/Dayslats.app
  # A widget process from the old copy would keep running, and the system
  # throws away what it draws once its version no longer matches the app on
  # disk: widgets freeze, and a newly added or resized one stays blank.
  pkill -x DayslatsWidget 2>/dev/null || true
  open /Applications/Dayslats.app
fi

if [ "${1:-}" = "dmg" ]; then
  echo "==> Disk image background"
  swiftc "${SWIFT_FLAGS[@]}" \
    Sources/Shared/*.swift scripts/render-dmg-background.swift -o build/render-dmg-background
  build/render-dmg-background build/dmg-background.png build/dmg-background@2x.png
  # One TIFF holding both sizes, so the picture is sharp on Retina displays.
  tiffutil -cathidpicheck build/dmg-background.png build/dmg-background@2x.png \
    -out build/dmg-background.tiff >/dev/null

  echo "==> Disk image"
  # dmgbuild writes the window layout straight into the image. Unlike
  # scripting Finder, that also works on a build server with no desktop.
  python3 -m venv build/dmg-venv
  build/dmg-venv/bin/pip install --quiet --disable-pip-version-check "dmgbuild==$DMGBUILD_VERSION"
  build/dmg-venv/bin/dmgbuild -s scripts/dmg-settings.py \
    -D app="$APP" \
    -D icon="$APP/Contents/Resources/AppIcon.icns" \
    -D background=build/dmg-background.tiff \
    Dayslats build/Dayslats.dmg >/dev/null
  echo "Built build/Dayslats.dmg"
fi
