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

# adb dibundel agar aplikasi tidak bergantung pada Android Studio. Ambil bagian arm64 saja (lebih kecil).
ADB_SRC="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
[ -x "$ADB_SRC" ] || { echo "❌ adb tidak ditemukan di $ADB_SRC. Jalankan ./scripts/check-env.sh"; exit 1; }
lipo "$ADB_SRC" -thin arm64 -output "$APP/Contents/Resources/adb" 2>/dev/null || cp "$ADB_SRC" "$APP/Contents/Resources/adb"
codesign --force --sign - "$APP/Contents/Resources/adb"

codesign --force --deep --sign - "$APP"


pkill -x Keconnect 2>/dev/null && sleep 1 || true
rm -rf "/Applications/Keconnect.app"
cp -R "$APP" /Applications/
echo "✅ Keconnect.app terpasang di folder Aplikasi"
