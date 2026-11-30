# ROADMAP — Keconnect

Pengerjaan Keconnect dibagi menjadi **20 part kecil**. Setiap part dikerjakan dalam **satu sesi Claude Code**, menghasilkan sesuatu yang **bisa kamu tes sendiri**, dan baru lanjut ke part berikutnya setelah kamu bilang "berhasil".

Detail teknis (arsitektur, protokol, batasan) ada di **PRD.md**.

---

## Cara memakai dokumen ini

1. Buka Terminal:
   ```
   cd ~/Projects/Keconnect
   claude
   ```
2. Ketik perintah untuk part berikutnya, misalnya:
   ```
   Kerjakan Part 01 sesuai ROADMAP.md
   ```
3. Claude Code akan menulis kode, build sendiri, lalu memberi **langkah tes**.
4. Ikuti langkah tes, lalu balas:
   - **"Part 01 berhasil"** → Claude menandai part selesai, dan kamu lanjut ke part berikutnya di sesi baru, atau
   - **"Gagal: …"** + screenshot atau output error → Claude memperbaiki dulu.
5. Untuk menghemat kuota, **mulai sesi baru (`/clear`) di setiap part**. CLAUDE.md, PRD.md, dan ROADMAP.md sudah cukup untuk mengingatkan Claude konteksnya.

---

## Urutan & alasannya

```
M1 Layar HP di Mac      01 → 02 → 03 → 04 → 05 → 06 → 07
M2 Seamless dasar       08 → 09 → 10 → 11 → 12
M3 Pendamping Android   13 → 14 → 15 → 16 → 17
M4 Kamera & polesan     18 → 19 → 20 (opsional)
```

- **Mac dulu**, karena mirroring, kontrol, clipboard, wireless, baterai, dan kirim file ke HP semuanya bisa jalan tanpa aplikasi Android. Hasilnya cepat terasa.
- **Android menyusul di M3**, saat fitur yang harus hidup di HP dibutuhkan (notifikasi, Share ke Mac, panggilan). Saat itu aplikasi Mac sudah bisa menginstal dan mengatur izin aplikasi Android secara otomatis.
- **Kamera dan polesan terakhir**, karena tergantung semua fondasi sebelumnya.
- Setiap part sengaja dibuat kecil. Kalau ada yang rusak, mudah dicari penyebabnya.

---

## Papan status

| Part | Judul | Platform | Status |
|---|---|---|---|
| 01 | Fondasi proyek & cek lingkungan | Mac | ✅ |
| 02 | Aplikasi menu bar pertama | Mac | ✅ |
| 03 | Deteksi HP otomatis | Mac | ✅ |
| 04 | Menyalakan mesin mirroring | Mac + HP | ✅ |
| 05 | Layar HP tampil di Mac | Mac | ✅ |
| 06 | Kontrol mouse & trackpad | Mac | ✅ |
| 07 | Keyboard, pintasan & rotasi | Mac | ✅ |
| 08 | Suara HP di Mac | Mac | ✅ |
| 09 | Clipboard dua arah otomatis | Mac | ✅ |
| 10 | Wireless otomatis & sambung ulang | Mac | ✅ |
| 11 | Baterai, status & pengaturan | Mac | ✅ |
| 12 | Kirim file Mac → HP | Mac | ✅ |
| 13 | Aplikasi Android pendamping (kerangka) | Android + Mac | ✅ |
| 14 | Notifikasi HP muncul di Mac | Android + Mac | ✅ |
| 15 | Balas & tutup notifikasi dari Mac | Android + Mac | ✅ |
| 16 | Kirim ke Mac & buka link | Android + Mac | ✅ |
| 17 | Bunyikan HP & panggilan masuk | Android + Mac | ✅ |
| 18 | Kamera HP untuk OBS/Zoom | Mac | ✅ |
| 19 | Wizard setup & polesan | Mac + Android | ✅ |
| 20 | Eksperimen (opsional) | Mac + Android | ⬜ |

Keterangan: ⬜ belum · 🟨 sedang dikerjakan · ✅ selesai dan dites pengguna

---

# M1 — Layar HP di Mac

## Part 01 — Fondasi proyek & cek lingkungan
**Platform:** Mac · **Butuh:** –

**Dikerjakan Claude:**
- Membuat struktur folder sesuai PRD §8 (`mac/`, `android/`, `third_party/scrcpy/`, `scripts/`, `docs/`).
- `scripts/check-env.sh`: mengecek Swift, `codesign`, adb, Java (`$JAVA_HOME`), sisa storage (peringatan bila < 5 GB), dan apakah HP tersambung (`adb devices`). Outputnya berupa daftar ✅/❌ dalam Bahasa Indonesia beserta cara memperbaiki tiap ❌.
- `scripts/fetch-deps.sh`: mengunduh scrcpy-server versi stabil terbaru, mencatat versinya di `third_party/scrcpy/VERSION`, memverifikasi SHA-256, dan menyalin LICENSE/NOTICE.
- `scripts/clean.sh`, `.gitignore`, `docs/CHANGELOG.md`, `docs/SETUP-HP.md` (panduan Opsi Pengembang Poco dengan nama menu HyperOS).
- `git init` + commit pertama.

**Tes oleh kamu:**
1. Jalankan `./scripts/check-env.sh`.
2. Jalankan `./scripts/fetch-deps.sh`.

**Selesai bila:** semua baris `check-env.sh` ✅ (termasuk HP terdeteksi) dan file `third_party/scrcpy/scrcpy-server` ada.

---

## Part 02 — Aplikasi menu bar pertama
**Platform:** Mac · **Butuh:** 01

**Dikerjakan Claude:**
- Swift Package `mac/` dengan target `Keconnect` (SwiftUI `MenuBarExtra`) dan `KeconnectSelfTest`.
- `Info.plist` (`LSUIElement=true`, `com.keconnect.mac`, macOS 14+), ikon sementara `AppIcon.icns` (dibuat dari SF Symbol atau gambar sederhana lewat `iconutil`).
- `scripts/build-mac.sh`: `swift build -c release` → rakit `Keconnect.app` → `codesign` ad-hoc → salin ke `/Applications`.
- `scripts/run.sh`: build, buka aplikasi, lalu tampilkan log.
- Menu berisi "Keconnect — belum ada HP", "Tentang", dan "Keluar".

**Tes oleh kamu:**
1. `./scripts/run.sh`
2. Pertama kali: bila diblokir macOS, klik kanan `Keconnect.app` di folder Aplikasi → **Open**.

**Selesai bila:** ikon Keconnect muncul di menu bar, menu terbuka, dan "Keluar" menutup aplikasi. Tidak ada ikon di Dock.

---

## Part 03 — Deteksi HP otomatis
**Platform:** Mac · **Butuh:** 02

**Dikerjakan Claude:**
- Mem-bundel `adb` ke dalam `Keconnect.app/Contents/Resources/` (disalin dari `$ANDROID_HOME/platform-tools` saat build).
- `ADBService`: menjalankan perintah adb secara async dan `adb track-devices` terus-menerus (parser output berprefiks panjang heksadesimal, dites di `KeconnectSelfTest`).
- `DeviceManager`: daftar HP beserta status (`device`, `unauthorized`, `offline`), mengambil model dan merek (`getprop ro.product.model`, `ro.product.brand`) serta versi Android.
- Menu: "Poco M6 Pro — Tersambung (USB)". Bila `unauthorized`, tampilkan "Buka HP dan ketuk Izinkan".

**Tes oleh kamu:**
1. Buka Keconnect, lalu colok HP → nama HP muncul di menu.
2. Cabut kabel → status berubah menjadi "Tidak ada HP" dalam ±2 detik.
3. Colok lagi → muncul lagi.

**Selesai bila:** ketiga langkah berjalan tanpa membuka ulang aplikasi.

---

## Part 04 — Menyalakan mesin mirroring
**Platform:** Mac + HP · **Butuh:** 03

**Dikerjakan Claude:**
- **Wajib membaca dulu** sumber scrcpy untuk versi di `VERSION` (lihat PRD §7).
- `ScrcpySession`: push server, buat `scid`, `adb reverse`, jalankan `app_process`, terima socket video (dan control), baca metadata (nama perangkat, codec, resolusi), lalu hitung paket video yang masuk.
- Membaca log server (stderr) dan menerjemahkan error umum ke pesan ramah, terutama izin `INJECT_EVENTS` di Xiaomi.
- Menghentikan sesi dengan bersih (kill proses, hapus reverse).
- Menu: "Tes koneksi mirroring" → menampilkan "Terhubung: 1080×2400, H.264, 58 fps diterima".
- Self-test untuk parser header paket.

**Tes oleh kamu:**
1. Klik "Tes koneksi mirroring".
2. Gerakkan layar HP (scroll di beranda) selama tes berjalan.

**Selesai bila:** muncul resolusi HP dan angka fps yang bertambah saat layar HP bergerak. Belum ada gambar, itu normal.

---

## Part 05 — Layar HP tampil di Mac
**Platform:** Mac · **Butuh:** 04

**Dikerjakan Claude:**
- `VideoRenderer`: konversi Annex-B → AVCC, `CMVideoFormatDescription` dari SPS/PPS, enqueue ke `AVSampleBufferDisplayLayer` (decoder hardware M4).
- `MirrorWindow` (AppKit): jendela dengan rasio sesuai layar HP, judul = nama HP, ukuran awal pas di layar MacBook, bisa di-resize dengan rasio terkunci.
- Menu "Tampilkan Layar HP" / "Tutup Layar HP". Menutup jendela juga menghentikan sesi.

**Tes oleh kamu:**
1. Klik "Tampilkan Layar HP".
2. Buka YouTube di HP dan putar video.
3. Tutup jendela lalu buka lagi.

**Selesai bila:** layar HP tampil < 3 detik, video mulus tanpa artefak, dan buka-tutup jendela berkali-kali tidak membuat aplikasi macet.

---

## Part 06 — Kontrol mouse & trackpad
**Platform:** Mac · **Butuh:** 05

**Dikerjakan Claude:**
- Control socket aktif. `InputController` memetakan koordinat view ke frame HP.
- Klik → tap, klik-tahan-geser → swipe/drag, scroll trackpad dua jari → scroll (diakumulasi agar halus), klik kanan → Back, klik tengah → Home.
- Self-test untuk serialisasi pesan touch dan scroll.

**Tes oleh kamu:**
1. Buka aplikasi dengan klik.
2. Scroll Instagram/TikTok dengan trackpad.
3. Geser layar beranda ke kiri dan kanan.
4. Klik kanan untuk kembali.

**Selesai bila:** semua terasa responsif dan posisi tap tepat di tempat yang diklik.

---

## Part 07 — Keyboard, pintasan & rotasi
**Platform:** Mac · **Butuh:** 06

**Dikerjakan Claude:**
- Ketikan teks (termasuk huruf dan simbol) → inject text. Enter, Backspace, Delete, panah, Tab, dan Esc → keycode.
- Pintasan sesuai PRD §7.2 (`⌘B` Back, `⌘H` Home, `⌘S` Recent, `⌘N` panel notifikasi, `⌘O` layar HP mati, `⌘R` putar layar).
- Rotasi: paket config baru → jendela menyesuaikan orientasi.
- Menu "Pintasan keyboard" untuk melihat daftar pintasan.

**Tes oleh kamu:**
1. Ketik pesan WhatsApp dari keyboard Mac, lalu kirim dengan Enter.
2. Coba setiap pintasan.
3. Putar HP ke landscape (buka video full screen).

**Selesai bila:** mengetik lancar, pintasan bekerja, dan jendela ikut berputar.

🎉 **Milestone M1 selesai:** layar HP penuh di Mac lewat USB.

---

# M2 — Seamless dasar

## Part 08 — Suara HP di Mac
**Platform:** Mac · **Butuh:** 07

**Dikerjakan Claude:**
- Socket audio (`audio_codec=aac`). `AudioPlayer` memakai AudioQueue + magic cookie dari paket config.
- Buffer kecil yang stabil (target latensi < 150 ms), menangani jeda atau putus tanpa crash.
- Toggle menu "Suara HP di Mac" (tersimpan di pengaturan).

**Tes oleh kamu:**
1. Putar musik atau YouTube di HP saat mirror terbuka.
2. Matikan toggle lalu nyalakan lagi.

**Selesai bila:** suara keluar dari Mac, sinkron dengan gambar, dan toggle bekerja.

---

## Part 09 — Clipboard dua arah otomatis
**Platform:** Mac · **Butuh:** 07

**Dikerjakan Claude:**
- HP→Mac: pesan clipboard dari perangkat → `NSPasteboard`.
- Mac→HP: polling `changeCount` → set clipboard di HP. Pencegahan loop dengan hash.
- **Mode latar:** selama HP tersambung dan jendela mirror tertutup, jalankan sesi `video=false audio=false control=true` agar clipboard tetap sinkron.
- Toggle menu "Clipboard bersama".

**Tes oleh kamu (jendela mirror TERTUTUP):**
1. Copy teks di HP → `⌘V` di Notes Mac.
2. Copy teks di Mac → tekan lama, lalu Tempel di HP.
3. Ulangi 5 kali secara bergantian.

**Selesai bila:** semua tempel berhasil < 1 detik dan tidak ada teks yang "memantul" berulang.

---

## Part 10 — Wireless otomatis & sambung ulang
**Platform:** Mac · **Butuh:** 09

**Dikerjakan Claude:**
- Saat HP tersambung via USB: simpan IP Wi-Fi HP, lalu `adb tcpip 5555`.
- Kabel dicabut → otomatis `adb connect <ip>:5555` (retry dengan backoff), lalu semua sesi (mirror/clipboard) pindah tanpa tindakan pengguna.
- Mac bangun dari sleep atau Wi-Fi berubah → coba sambung ulang.
- Perangkat dikenal disimpan di `UserDefaults`. Bila HP tersambung via USB dan Wi-Fi sekaligus, pilih USB.
- Pesan "HP restart — colok kabel sekali untuk mengaktifkan wireless lagi" bila koneksi tidak bisa dipulihkan.

**Tes oleh kamu:**
1. Colok HP, buka mirror, lalu cabut kabel → mirror lanjut lewat Wi-Fi.
2. Tutup laptop 1 menit, lalu buka lagi → tersambung sendiri dan clipboard masih jalan.
3. Colok lagi → pindah ke USB.

**Selesai bila:** ketiga skenario jalan tanpa mengklik apa pun.

---

## Part 11 — Baterai, status & pengaturan
**Platform:** Mac · **Butuh:** 10

**Dikerjakan Claude:**
- Ikon menu bar menunjukkan status: tersambung USB, tersambung Wi-Fi, atau tidak ada HP.
- Persentase baterai HP (dari `dumpsys battery`, diperbarui tiap 60 detik) di menu, dengan opsi tampil di samping ikon. Ada ikon petir saat mengisi daya.
- Jendela Pengaturan (SwiftUI `Settings`): kualitas mirror (Hemat/Seimbang/Tajam → bitrate dan resolusi), maks fps, suara, clipboard, "Jalankan saat login" (`SMAppService`).
- Fallback otomatis bila encoder HP kewalahan (turunkan resolusi/fps).

**Tes oleh kamu:**
1. Cek persentase baterai sama dengan di HP. Colok charger → ikon petir muncul.
2. Ubah kualitas ke "Hemat" → mirror tampak lebih ringan.
3. Aktifkan "Jalankan saat login", restart Mac → Keconnect muncul sendiri.

**Selesai bila:** ketiganya benar dan pengaturan tetap tersimpan setelah aplikasi ditutup.

---

## Part 12 — Kirim file Mac → HP
**Platform:** Mac · **Butuh:** 10

**Dikerjakan Claude:**
- Drag file atau folder ke jendela mirror **atau** ke ikon menu bar → `adb push` ke `/sdcard/Download/Keconnect/`, lalu media scan agar langsung muncul di Galeri.
- Progres di menu, notifikasi macOS "Terkirim ke Poco M6 Pro" saat selesai.
- File `.apk` → tanya "Instal di HP?" → `adb install`.
- Menu "Kirim File ke HP…" (dialog pilih file) sebagai alternatif.

**Tes oleh kamu:**
1. Seret 3 foto ke jendela mirror → buka Galeri HP.
2. Seret video 100 MB ke ikon menu bar lewat Wi-Fi → progres terlihat.

**Selesai bila:** file muncul di Galeri/Files HP dan notifikasi selesai tampil.

🎉 **Milestone M2 selesai:** pengalaman sehari-hari sudah seamless tanpa aplikasi di HP.

---

# M3 — Aplikasi pendamping Android

## Part 13 — Aplikasi Android pendamping (kerangka)
**Platform:** Android + Mac · **Butuh:** 10

**Dikerjakan Claude (Android, `android/`):**
- Proyek Gradle Kotlin + Jetpack Compose, paket `com.keconnect.android`, minSdk 26.
- Layar utama sederhana: status "Tersambung ke Mac / Menunggu", serta daftar izin dengan tombol "Aktifkan".
- `ConnectionService` (Foreground Service tipe `connectedDevice`) yang konek ke `127.0.0.1:27200`, mengirim `hello` (model, versi aplikasi), heartbeat, dan sambung ulang otomatis.
- Mulai otomatis saat boot (`BOOT_COMPLETED`).
- `scripts/build-android.sh` → `assembleDebug` → salin APK ke `mac/Resources/`.

**Dikerjakan Claude (Mac):**
- `CompanionServer` (`NWListener` 127.0.0.1:27200, JSON per baris).
- Setiap HP tersambung: `adb reverse tcp:27200 tcp:27200`. Bila aplikasi pendamping belum terinstal atau versinya lebih lama → instal otomatis APK yang dibundel, kecualikan dari penghemat baterai, lalu jalankan servicenya.
- Menu: "Aplikasi HP: aktif ✅" atau "belum terpasang".
- **Privasi (PRD §10):** token rahasia per HP dikirim lewat adb; koneksi ke 27200 tanpa token yang cocok ditolak. Self-test: `hello` tanpa token / token salah → ditolak.

**Tes oleh kamu:**
1. `./scripts/build-android.sh` lalu `./scripts/run.sh`.
2. Colok HP → aplikasi Keconnect terpasang sendiri di HP.
3. Di HP, aktifkan **Autostart** untuk Keconnect (Claude akan memberi langkahnya).
4. Menu Mac menunjukkan "Aplikasi HP: aktif".
5. Cabut kabel (wireless) → status tetap aktif.

**Selesai bila:** status aktif bertahan lewat USB dan Wi-Fi, serta setelah HP dikunci 10 menit.

---

## Part 14 — Notifikasi HP muncul di Mac
**Platform:** Android + Mac · **Butuh:** 13

**Dikerjakan Claude:**
- Android: `NotificationListenerService` mengirim `notification.posted` / `notification.removed` (aplikasi, judul, teks, ikon kecil base64, key). Notifikasi grup diringkas, notifikasi berjalan (musik, download) dan notifikasi Keconnect sendiri diabaikan.
- Mac memberi izin listener otomatis via adb (`cmd notification allow_listener`).
- Mac: `UNUserNotificationCenter` menampilkan notifikasi asli macOS dengan nama aplikasi dan ikon. Minta izin notifikasi macOS sekali.
- Pengaturan Mac: daftar aplikasi HP yang notifikasinya diteruskan (centang/hapus centang).

**Tes oleh kamu:**
1. Minta teman mengirim WhatsApp → muncul di pojok kanan atas Mac.
2. Cek notifikasi Instagram, Gmail, dan SMS.
3. Matikan WhatsApp di pengaturan → notifikasinya tidak muncul lagi.

**Selesai bila:** notifikasi muncul < 2 detik dengan judul dan isi benar.

---

## Part 15 — Balas & tutup notifikasi dari Mac
**Platform:** Android + Mac · **Butuh:** 14

**Dikerjakan Claude:**
- Notifikasi yang punya aksi balas (WhatsApp, Telegram, SMS) diberi tombol **Balas** (`UNTextInputNotificationAction`) → `notification.reply` → Android mengirim lewat `RemoteInput`.
- Aksi lain (misalnya "Tandai dibaca") diteruskan sebagai tombol.
- Sinkron hapus: notifikasi dihapus di HP → hilang di Mac, dan sebaliknya.

**Tes oleh kamu:**
1. Balas WhatsApp dari notifikasi Mac → teman menerima balasannya.
2. Buka chat di HP → notifikasi di Mac hilang.

**Selesai bila:** balasan terkirim dan sinkron hapus bekerja dua arah.

---

## Part 16 — Kirim ke Mac & buka link
**Platform:** Android + Mac · **Butuh:** 13

**Dikerjakan Claude:**
- Android: target Share "Kirim ke Mac" untuk file (satu atau banyak), teks, dan link. File dikirim berpotongan 64 KB dengan progres di notifikasi HP.
- Mac: file disimpan ke `~/Downloads/Keconnect/`, notifikasi "Diterima dari HP" dengan tombol **Tampilkan di Finder**. Link → langsung dibuka di browser default. Teks → masuk clipboard + notifikasi.
- Mac→HP: menu "Buka link di HP" (mengambil URL dari clipboard) → `am start VIEW`.

**Tes oleh kamu:**
1. Galeri → pilih 5 foto → Share → Kirim ke Mac.
2. Chrome HP → Share → Kirim ke Mac → halaman terbuka di Mac.
3. Copy link di Mac → menu "Buka link di HP".

**Selesai bila:** ketiga arah berhasil.

---

## Part 17 — Bunyikan HP & panggilan masuk
**Platform:** Android + Mac · **Butuh:** 14

**Dikerjakan Claude:**
- **Bunyikan HP:** menu Mac → HP berbunyi keras (mengabaikan mode senyap, bila diizinkan) selama 30 detik atau sampai dihentikan dari Mac/HP.
- **Panggilan:** Android mendeteksi panggilan masuk (notifikasi dialer/`TelephonyCallback`) → Mac menampilkan notifikasi "Panggilan dari …" dengan tombol **Angkat/Tolak** → aksi dijalankan di HP. Izin `ANSWER_PHONE_CALLS`/`READ_PHONE_STATE` diminta dengan penjelasan.
- Catatan di UI: suara panggilan tetap di HP atau earphone.

**Tes oleh kamu:**
1. Sembunyikan HP dengan mode senyap aktif → klik "Bunyikan HP".
2. Minta teman menelepon → tolak dari Mac. Telepon lagi → angkat dari Mac.

**Selesai bila:** HP berbunyi dan kedua aksi panggilan berhasil.

🎉 **Milestone M3 selesai:** notifikasi, AirDrop dua arah, dan panggilan seperti ekosistem Apple.

---

# M4 — Kamera & polesan

## Part 18 — Kamera HP untuk OBS/Zoom
**Platform:** Mac · **Butuh:** 07

**Dikerjakan Claude:**
- Menu "Kamera HP" → sesi scrcpy `video_source=camera` (pilihan kamera depan/belakang, 720p/1080p, 30/60 fps) di jendela **"Keconnect Kamera"** tanpa bingkai, opsi cermin, dan selalu di atas (opsional).
- Bisa berjalan bersamaan dengan mode latar clipboard.
- `docs/KAMERA-OBS.md`: langkah OBS (Window Capture "Keconnect Kamera" → crop → **Start Virtual Camera**), lalu pilih "OBS Virtual Camera" di Zoom/Meet.

**Tes oleh kamu:**
1. Buka "Kamera HP" (belakang, 1080p).
2. Ikuti `KAMERA-OBS.md`, lalu buka Google Meet → pilih OBS Virtual Camera.

**Selesai bila:** wajahmu tampil di Meet dari kamera Poco dengan lancar.

---

## Part 19 — Wizard setup & polesan
**Platform:** Mac + Android · **Butuh:** 17

**Dikerjakan Claude:**
- **Wizard pertama kali** di Mac: langkah bergambar untuk Opsi Pengembang, USB debugging, Setelan keamanan, menyetujui dialog, Autostart, dan izin notifikasi. Setiap langkah dicek otomatis dan diberi centang hijau.
- Dukungan **Wireless Debugging Android 11+** (`adb pair` dengan kode, `adb mdns services`) agar wireless bisa pulih setelah HP restart tanpa kabel.
- Ikon aplikasi final (Mac dan Android), teks UI dirapikan, semua pesan error dalam bahasa awam.
- Menu "Kirim laporan masalah" → menyimpan log ke Desktop (tanpa isi notifikasi atau clipboard).
- Uji di satu HP Android lain bila ada (misalnya milik teman/keluarga).

**Tes oleh kamu:**
1. Hapus aplikasi Keconnect dari HP, matikan USB debugging, lalu jalankan wizard dari awal.
2. Restart HP → Keconnect tersambung lagi tanpa kabel.

**Selesai bila:** wizard membawamu dari nol sampai semua fitur aktif tanpa bantuan lain.

---

## Part 20 — Eksperimen (opsional)
**Platform:** Mac + Android · **Butuh:** 19

Dikerjakan satu per satu, bisa dipilih atau dilewati:
- **20a — Mouse menyeberang ke HP:** dorong kursor ke tepi layar Mac → kontrol pindah ke HP (mode UHID mouse/keyboard tanpa jendela). `Esc` atau dorong balik untuk kembali.
- **20b — Clipboard gambar:** screenshot di Mac → tempel di HP, dan sebaliknya (lewat aplikasi pendamping).
- **20c — Hotspot dari Mac:** menu "Nyalakan Hotspot HP" (bila HyperOS mengizinkan).
- **20d — Notifikasi SMS penuh:** daftar percakapan SMS di jendela Mac.

**Selesai bila:** fitur yang dipilih bekerja tanpa merusak fitur lain. Bila HyperOS memblokir, Claude mencatat hasilnya dan menutup eksperimen itu.

---

## Lampiran — Template perintah

| Situasi | Ketik di Claude Code |
|---|---|
| Mulai part | `Kerjakan Part 05 sesuai ROADMAP.md` |
| Part berhasil | `Part 05 berhasil, tandai selesai` |
| Ada masalah | `Part 05 gagal: <jelaskan>` + tempel output `./scripts/run.sh` atau seret screenshot ke Terminal |
| Lupa sampai mana | `Kita sudah sampai part berapa?` |
| Storage menipis | `Jalankan scripts/clean.sh dan jelaskan sisa storage` |
