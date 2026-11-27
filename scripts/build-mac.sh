#!/bin/bash
# Membangun Keconnect.app dan memasangnya di folder Aplikasi (/Applications).
set -euo pipefail
cd "$(dirname "$0")/../mac"

echo "Membangun Keconnect..."
swift build -c release --arch arm64 --product Keconnect
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Keconnect"

APP=".build/Keconnect.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Keconnect"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --deep --sign - "$APP"


pkill -x Keconnect 2>/dev/null && sleep 1 || true
rm -rf "/Applications/Keconnect.app"
cp -R "$APP" /Applications/
echo "✅ Keconnect.app terpasang di folder Aplikasi"
