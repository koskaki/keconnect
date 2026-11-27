#!/bin/bash
# Menghapus hasil build untuk menghemat storage.
cd "$(dirname "$0")/.."
echo "Sisa storage sebelum: $(df -h / | awk 'NR==2 {print $4}')"
rm -rf mac/.build android/build android/app/build android/.gradle
echo "✅ Hasil build Keconnect dihapus."
echo "Sisa storage sesudah: $(df -h / | awk 'NR==2 {print $4}')"
if [ -d "$HOME/.gradle/caches" ]; then
  echo
  echo "Cache Gradle memakai $(du -sh "$HOME/.gradle/caches" 2>/dev/null | cut -f1)."
  echo "Bila storage masih kurang, boleh dihapus (akan diunduh ulang saat build Android):"
  echo "   rm -rf ~/.gradle/caches"
fi
