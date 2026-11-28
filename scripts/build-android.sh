#!/bin/bash
# Membangun aplikasi pendamping Android dan menaruh APK-nya di mac/Resources/ (dibundel ke Keconnect.app).
set -euo pipefail
cd "$(dirname "$0")/../android"

# Android Studio membawa Java sendiri; dipakai bila JAVA_HOME belum diatur.
if [ -z "${JAVA_HOME:-}" ]; then export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"; fi
[ -x "$JAVA_HOME/bin/java" ] || { echo "❌ Java tidak ditemukan. Jalankan ./scripts/check-env.sh"; exit 1; }
[ -f local.properties ] || echo "sdk.dir=${ANDROID_HOME:-$HOME/Library/Android/sdk}" > local.properties

echo "Membangun aplikasi Android..."
./gradlew -q assembleDebug
cp app/build/outputs/apk/debug/app-debug.apk ../mac/Resources/Keconnect-companion.apk
# Mac memasang ulang APK bila versionCode di HP lebih lama dari ini.
grep -E '^\s*versionCode\s*=' app/build.gradle.kts | grep -oE '[0-9]+' | head -1 > ../mac/Resources/companion-version
echo "✅ APK (versi $(cat ../mac/Resources/companion-version)) disalin ke mac/Resources. Lanjutkan: ./scripts/build-mac.sh"
