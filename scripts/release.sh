#!/bin/bash
# Menyiapkan file untuk GitHub Releases di folder dist/:
#   Keconnect.dmg (Mac Apple Silicon + Intel) dan Keconnect.apk (Android).
# Unggah keduanya ke halaman Releases dengan nama persis seperti ini, karena tombol unduh di website memakai nama tersebut.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-android.sh
./scripts/build-mac.sh

rm -rf dist && mkdir dist
# DMG berisi Keconnect.app dan pintasan ke folder Aplikasi, agar cukup diseret. hdiutil bawaan macOS.
STAGE=$(mktemp -d)
cp -R mac/.build/Keconnect.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Keconnect -srcfolder "$STAGE" -format UDZO -ov dist/Keconnect.dmg >/dev/null
rm -rf "$STAGE"
cp mac/Resources/Keconnect-companion.apk dist/Keconnect.apk
VERSI=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" mac/Resources/Info.plist)
echo "Siap diunggah (versi $VERSI):"
ls -lh dist
