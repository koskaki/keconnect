# Changelog Keconnect

Catatan setiap part yang sudah selesai dan dites.

## Part 01 — Fondasi proyek & cek lingkungan (27 November 2026)
- Struktur folder sesuai PRD §8 (`mac/`, `android/`, `third_party/scrcpy/`, `scripts/`, `docs/`).
- `scripts/check-env.sh`: cek Swift, codesign, adb, Java (JAVA_HOME atau JDK bawaan Android Studio), sisa storage, HP tersambung, scrcpy-server.
- `scripts/fetch-deps.sh`: scrcpy-server v5.0.1 dipatok + verifikasi SHA-256, LICENSE dan NOTICE.
- `scripts/clean.sh`, `.gitignore`, `docs/SETUP-HP.md`.
- Dites: semua cek ✅ dengan Poco M6 Pro (2312FPCA6G) tersambung via USB.
