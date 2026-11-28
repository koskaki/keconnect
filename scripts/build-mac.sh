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

# scrcpy-server (diunduh oleh fetch-deps.sh) dan versinya.
[ -f ../third_party/scrcpy/scrcpy-server ] || { echo "❌ scrcpy-server belum ada. Jalankan ./scripts/fetch-deps.sh"; exit 1; }
cp ../third_party/scrcpy/scrcpy-server "$APP/Contents/Resources/scrcpy-server"
cp ../third_party/scrcpy/VERSION "$APP/Contents/Resources/scrcpy-version"

# Aplikasi pendamping Android (dibuat oleh build-android.sh). Tanpa ini Keconnect tetap jalan, hanya tidak memasang APK.
if [ -f Resources/Keconnect-companion.apk ]; then
    cp Resources/Keconnect-companion.apk Resources/companion-version "$APP/Contents/Resources/"
else
    echo "⚠️  APK pendamping belum ada (jalankan ./scripts/build-android.sh dulu)"
fi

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
