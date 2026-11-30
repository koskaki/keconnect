#!/bin/bash
# Membangun Keconnect.app dan memasangnya di folder Aplikasi (/Applications).
set -euo pipefail
cd "$(dirname "$0")/../mac"

echo "Membangun Keconnect..."
# Dibangun dua kali (Apple Silicon + Intel) lalu digabung jadi satu aplikasi universal.
# Hasil tiap arsitektur disalin dulu karena swift build bisa memakai folder keluaran yang sama.
for A in arm64 x86_64; do
    swift build -c release --arch $A --product Keconnect
    cp "$(swift build -c release --arch $A --show-bin-path)/Keconnect" ".build/Keconnect-$A"
done
BIN=".build/Keconnect-universal"
lipo -create .build/Keconnect-arm64 .build/Keconnect-x86_64 -output "$BIN"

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

# adb dibundel agar aplikasi tidak bergantung pada Android Studio. Versi universal (Apple Silicon + Intel).
ADB_SRC="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
[ -x "$ADB_SRC" ] || { echo "❌ adb tidak ditemukan di $ADB_SRC. Jalankan ./scripts/check-env.sh"; exit 1; }
cp "$ADB_SRC" "$APP/Contents/Resources/adb"
codesign --force --sign - "$APP/Contents/Resources/adb"

codesign --force --deep --sign - "$APP"


pkill -x Keconnect 2>/dev/null && sleep 1 || true
rm -rf "/Applications/Keconnect.app"
cp -R "$APP" /Applications/
echo "✅ Keconnect.app terpasang di folder Aplikasi"
