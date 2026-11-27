#!/bin/bash
# Mengecek apakah Mac siap untuk membangun Keconnect.
cd "$(dirname "$0")/.."
GAGAL=0
ok()   { echo "✅ $1"; }
salah(){ echo "❌ $1"; echo "   → Cara memperbaiki: $2"; GAGAL=1; }
awas() { echo "⚠️  $1"; echo "   → $2"; }

echo "=== Cek lingkungan Keconnect ==="

if command -v swift >/dev/null 2>&1; then ok "Swift: $(swift --version 2>&1 | grep -o 'Swift version [0-9.]*' | head -1)"
else salah "Swift tidak ditemukan" "jalankan 'xcode-select --install' (Command Line Tools saja, BUKAN Xcode penuh)"; fi

if command -v codesign >/dev/null 2>&1; then ok "codesign tersedia"
else salah "codesign tidak ditemukan" "jalankan 'xcode-select --install'"; fi

ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
ADB="$(command -v adb || echo "$ANDROID_HOME/platform-tools/adb")"
if [ -x "$ADB" ]; then ok "adb: $("$ADB" version | head -1)"
else salah "adb tidak ditemukan" "buka Android Studio → Settings → Android SDK → tab SDK Tools → centang 'Android SDK Platform-Tools'"; ADB=""; fi

# Android Studio membawa JDK sendiri; dipakai bila JAVA_HOME belum diatur.
JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
if [ -n "$JAVA_HOME" ] && [ -x "$JAVA_HOME/bin/java" ]; then ok "Java (JAVA_HOME): $("$JAVA_HOME/bin/java" -version 2>&1 | head -1)"
elif [ -x "$JBR/bin/java" ]; then ok "Java bawaan Android Studio: $("$JBR/bin/java" -version 2>&1 | head -1)"
else salah "Java tidak ditemukan" "install Android Studio (sudah membawa Java), atau atur JAVA_HOME"; fi

SISA_GB=$(df -g / | awk 'NR==2 {print $4}')
if [ "$SISA_GB" -ge 5 ]; then ok "Sisa storage: ${SISA_GB} GB"
else salah "Sisa storage tinggal ${SISA_GB} GB (kurang dari 5 GB)" "jalankan ./scripts/clean.sh dan hapus file yang tidak terpakai"; fi

if [ -n "$ADB" ]; then
  HP=$("$ADB" devices | awk 'NR>1 && NF>=2 {print $2}')
  if echo "$HP" | grep -qx device; then ok "HP tersambung: $("$ADB" shell getprop ro.product.model 2>/dev/null | tr -d '\r')"
  elif echo "$HP" | grep -qx unauthorized; then salah "HP terdeteksi tapi belum diizinkan" "buka layar HP, ketuk 'Izinkan' pada dialog USB debugging (centang 'Selalu izinkan')"
  elif [ -n "$HP" ]; then salah "HP terdeteksi tapi statusnya '$HP'" "cabut lalu colok lagi kabelnya"
  else salah "Tidak ada HP tersambung" "colok HP dengan kabel USB data dan aktifkan USB debugging (lihat docs/SETUP-HP.md)"; fi
fi

if [ -f third_party/scrcpy/scrcpy-server ]; then ok "scrcpy-server versi $(cat third_party/scrcpy/VERSION)"
else awas "scrcpy-server belum diunduh" "jalankan ./scripts/fetch-deps.sh"; fi

echo
if [ $GAGAL -eq 0 ]; then echo "🎉 Semua siap!"; else echo "Masih ada yang perlu diperbaiki (lihat tanda ❌ di atas)."; fi
exit $GAGAL
