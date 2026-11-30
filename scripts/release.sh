#!/bin/bash
# Menyiapkan file untuk GitHub Releases di folder dist/:
#   Keconnect-mac.zip (Mac Apple Silicon + Intel) dan Keconnect.apk (Android).
# Unggah keduanya ke halaman Releases dengan nama persis seperti ini, karena tombol unduh di website memakai nama tersebut.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-android.sh
./scripts/build-mac.sh

rm -rf dist && mkdir dist
# ditto menjaga tanda tangan dan atribut aplikasi (zip biasa bisa merusaknya).
ditto -c -k --keepParent mac/.build/Keconnect.app dist/Keconnect-mac.zip
cp mac/Resources/Keconnect-companion.apk dist/Keconnect.apk
VERSI=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" mac/Resources/Info.plist)
echo "Siap diunggah (versi $VERSI):"
ls -lh dist
