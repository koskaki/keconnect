#!/bin/bash
# Mengunduh scrcpy-server versi yang dipatok dan memverifikasi keasliannya.
# Upgrade hanya dengan sengaja: ubah VERSI + SHA256 di bawah setelah membaca changelog scrcpy.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSI="5.0.1"
SHA256="764eb6f79811d5211fe9df341120882ba9994c7a61b897d7bf3fb662e53bc536"
DIR="third_party/scrcpy"
URL="https://github.com/Genymobile/scrcpy/releases/download/v$VERSI/scrcpy-server-v$VERSI"

mkdir -p "$DIR"
if [ -f "$DIR/scrcpy-server" ] && [ "$(shasum -a 256 "$DIR/scrcpy-server" | cut -d' ' -f1)" = "$SHA256" ]; then
  echo "✅ scrcpy-server v$VERSI sudah ada dan asli."
else
  echo "Mengunduh scrcpy-server v$VERSI (±0,7 MB)..."
  TMP="$(mktemp)"
  curl -fL --retry 3 -o "$TMP" "$URL" || { echo "❌ Gagal mengunduh. Cek koneksi internet lalu coba lagi."; rm -f "$TMP"; exit 1; }
  if [ "$(shasum -a 256 "$TMP" | cut -d' ' -f1)" != "$SHA256" ]; then
    echo "❌ File yang diunduh tidak cocok dengan sidik jari resminya (mungkin rusak). Coba lagi."
    rm -f "$TMP"; exit 1
  fi
  mv "$TMP" "$DIR/scrcpy-server"
  echo "✅ scrcpy-server v$VERSI terunduh dan terverifikasi."
fi

echo "$VERSI" > "$DIR/VERSION"
curl -fsL "https://raw.githubusercontent.com/Genymobile/scrcpy/v$VERSI/LICENSE" -o "$DIR/LICENSE" \
  || { echo "❌ Gagal mengunduh LICENSE."; exit 1; }
cat > "$DIR/NOTICE" <<NOTICE
Keconnect memuat scrcpy-server v$VERSI
Copyright (C) 2018 Genymobile
Copyright (C) 2018-2026 Romain Vimont
Dilisensikan di bawah Apache License 2.0 (lihat LICENSE).
Sumber: https://github.com/Genymobile/scrcpy
NOTICE
echo "✅ LICENSE dan NOTICE tersimpan di $DIR/"
