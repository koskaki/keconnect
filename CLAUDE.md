# CLAUDE.md — Keconnect

Keconnect = aplikasi Mac (Swift) + aplikasi Android pendamping (Kotlin) agar Android terasa seamless dengan Mac, seperti antar perangkat Apple.

- **PRD.md**: sumber kebenaran untuk fitur, arsitektur, protokol, dan batasan.
- **ROADMAP.md**: 20 part berurutan. Kerjakan **hanya part yang diminta pengguna**.

## Aturan utama
- Pengguna bukan programmer. Jawab dalam **Bahasa Indonesia** sederhana, tanpa jargon. Beri langkah tes yang jelas.
- Storage Mac sangat terbatas (±15 GB). **Jangan** install Xcode penuh, **jangan** buat emulator Android, dan minta izin sebelum mengunduh apa pun > 200 MB.
- Gratis total: tanpa layanan berbayar. Mac hanya memakai framework Apple; Android hanya AndroidX + kotlinx.serialization.
- Build Mac: `./scripts/build-mac.sh` (Swift Package Manager + Command Line Tools, codesign ad-hoc). Build Android: `./scripts/build-android.sh`.
- Jangan bergantung pada `swift test`/XCTest; gunakan target `KeconnectSelfTest`.
- Versi scrcpy-server dipatok di `third_party/scrcpy/VERSION`. Baca sumber scrcpy versi tersebut sebelum menyentuh protokol.
- Bundle id `com.keconnect.mac`, paket Android `com.keconnect.android`, port pendamping `27200`.

## Alur setiap part
1. Baca bagian part tersebut di ROADMAP.md. Pastikan part yang menjadi syaratnya sudah ✅. Bila belum, beri tahu pengguna.
2. Ubah status part menjadi 🟨 di papan status ROADMAP.md.
3. Kerjakan **hanya** isi part itu. Jangan mencicil part lain.
4. Build sendiri dan perbaiki sampai tidak ada error. Jalankan `KeconnectSelfTest` bila relevan. Uji ke HP bila tersambung.
5. Beri pengguna **langkah tes** (salin dari ROADMAP, disesuaikan).
6. Setelah pengguna bilang berhasil: ubah status menjadi ✅, tulis ringkasan di `docs/CHANGELOG.md`, lalu commit git dengan pesan `Part NN: <judul>`.
7. Sarankan pengguna mengetik `/clear` sebelum part berikutnya.
