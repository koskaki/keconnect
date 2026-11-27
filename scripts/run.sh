#!/bin/bash
# Build, buka Keconnect, lalu tampilkan log-nya (tekan Ctrl+C untuk berhenti melihat log).
set -euo pipefail
cd "$(dirname "$0")"
./build-mac.sh
open /Applications/Keconnect.app
echo "Keconnect dibuka. Log di bawah ini (Ctrl+C untuk keluar dari log; aplikasi tetap jalan):"
exec /usr/bin/log stream --style compact --level info --predicate 'subsystem == "com.keconnect.mac"'
