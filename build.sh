#!/bin/bash
# Builds Daybar.app (with its widget extension) using only the Command Line Tools.
#   ./build.sh            build into ./build/Daybar.app
#   ./build.sh install    build, copy to /Applications and launch
set -euo pipefail
cd "$(dirname "$0")"

TARGET="arm64-apple-macos14.0"
APP="build/Daybar.app"
APPEX="$APP/Contents/PlugIns/DaybarWidget.appex"
SWIFT_FLAGS=(-O -swift-version 5 -parse-as-library -target "$TARGET")

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS"

echo "==> Compiling app"
swiftc "${SWIFT_FLAGS[@]}" Sources/Shared/*.swift Sources/App/*.swift \
  -o "$APP/Contents/MacOS/Daybar"

echo "==> Compiling widget"
swiftc "${SWIFT_FLAGS[@]}" -application-extension \
  Sources/Shared/*.swift Sources/Widget/*.swift \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -o "$APPEX/Contents/MacOS/DaybarWidget"

cp Resources/App-Info.plist "$APP/Contents/Info.plist"
cp Resources/Widget-Info.plist "$APPEX/Contents/Info.plist"

echo "==> Icon"
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
swift scripts/make-icon.swift build/icon-1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) build/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing (ad hoc, for this Mac only)"
codesign --force --sign - --entitlements Resources/Widget.entitlements "$APPEX"
codesign --force --sign - "$APP"

echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  echo "==> Installing to /Applications"
  pkill -x Daybar 2>/dev/null || true
  rm -rf /Applications/Daybar.app
  cp -R "$APP" /Applications/Daybar.app
  open /Applications/Daybar.app
fi
