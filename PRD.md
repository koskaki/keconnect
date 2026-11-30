# PRD — Keconnect
**Android ↔ macOS, se-seamless mungkin seperti antar perangkat Apple**

| | |
|---|---|
| Versi dokumen | 1.1 (27 November 2026) |
| Pemilik | (pengguna) — bukan programmer; semua kode ditulis oleh Claude Code |
| Perangkat uji | MacBook Air M4 (256 GB, sisa ±15 GB) + Poco M6 Pro (HyperOS, Android 13/14) |
| Biaya | Rp0 — tanpa layanan berbayar, tanpa Apple Developer Program |
| Nama | **Keconnect** (bundle id Mac `com.keconnect.mac`, paket Android `com.keconnect.android`) |
| Rencana kerja | Lihat **ROADMAP.md** — 20 part kecil yang masing-masing bisa dites |

---

## 1. Ringkasan

Keconnect terdiri dari **dua aplikasi buatan sendiri**:

1. **Keconnect untuk Mac** (aplikasi utama, Swift) — ikon di menu bar, jendela mirror layar HP, kontrol pakai mouse/keyboard Mac, clipboard bersama, kirim file, notifikasi HP di Mac, kamera HP.
2. **Keconnect untuk Android** (aplikasi pendamping, Kotlin) — meneruskan notifikasi, menu Share "Kirim ke Mac", bunyikan HP, angkat/tolak panggilan.

Untuk menangkap layar/audio/kamera dan menyuntikkan input di HP, Keconnect memakai **scrcpy-server** (open source, Apache 2.0) sebagai komponen internal. Pengguna tidak pernah melihat atau memakai scrcpy secara langsung.

### Kenapa mulai dari aplikasi Mac?
- Fitur paling bernilai (mirroring, kontrol, clipboard dua arah, kirim file Mac→HP, status baterai) **bisa jalan tanpa aplikasi Android sama sekali** — cukup lewat adb + scrcpy-server.
- Pengguna langsung melihat layar HP di Mac pada Part 05.
- Aplikasi Android baru dibutuhkan untuk hal yang harus "hidup" di HP: notifikasi, Share ke Mac, panggilan (mulai Part 13).
- Nantinya aplikasi Mac yang **menginstall dan mengatur izin aplikasi Android secara otomatis** lewat adb, sehingga setup di HP minim.

---

## 2. Tujuan & bukan tujuan

### Tujuan
- Terasa "colok/buka laptop → langsung tersambung", seperti ekosistem Apple.
- Ringan: aplikasi Mac < 60 MB, tidak bikin panas, latensi rendah.
- Gratis total, bisa dibangun di Mac dengan storage terbatas (tanpa Xcode penuh).
- Prioritas: Poco M6 Pro bekerja sempurna; Android lain (Android 11+) seharusnya ikut bekerja.

### Bukan tujuan (tidak dikerjakan)
- Auto Unlock Mac dengan HP (macOS hanya mengizinkan Apple Watch).
- Sidecar / HP jadi layar kedua Mac.
- Suara telepon lewat Mac.
- Distribusi publik (App Store, notarisasi) — ini aplikasi pribadi.
- Dukungan Windows/Linux, iPhone.

---

## 3. Pemetaan fitur Apple → Keconnect

| Fitur Apple | Di Keconnect | Status | Part |
|---|---|---|---|
| iPhone Mirroring | Jendela mirror + kontrol mouse/trackpad/keyboard | ✅ | 05–07 |
| Universal Clipboard | Clipboard teks dua arah otomatis, juga saat mirror tertutup | ✅ | 09 |
| (Suara iPhone di Mac) | Audio HP diputar di Mac saat mirror | ✅ | 08 |
| Auto-connect | Deteksi USB otomatis, lanjut wireless otomatis | ✅ | 10 |
| Baterai iPhone di Mac | Persentase baterai HP di menu bar | ✅ | 11 |
| AirDrop Mac→HP | Drag file ke ikon menu bar / jendela mirror | ✅ | 12 |
| AirDrop HP→Mac | Share → "Kirim ke Mac" | ✅ | 16 |
| Notifikasi iPhone di Mac | Notifikasi asli macOS + balas langsung | ✅ | 14 |
| SMS/iMessage di Mac | Balas lewat notifikasi | ✅ | 15 |
| Handoff | Kirim link HP↔Mac (buka di browser sisi lain) | ⚠️ | 16 |
| Find My | Tombol "Bunyikan HP" | ✅ | 17 |
| Telepon di Mac | Pemberitahuan panggilan + Angkat/Tolak (suara tetap di HP) | ⚠️ | 17 |
| Continuity Camera | Jendela kamera HP → OBS Virtual Camera (gratis) | ⚠️ | 18 |
| Universal Control | Mouse Mac "menyeberang" ke HP | ⚠️ eksperimen | 20 |
| Instant Hotspot | Nyalakan hotspot dari Mac | ⚠️ eksperimen | 20 |
| Auto Unlock, Sidecar | — | ❌ | — |

---

## 4. Batasan (wajib dipatuhi Claude Code)

### Storage & tooling
- **JANGAN install Xcode penuh.** Gunakan hanya **Xcode Command Line Tools** (`swift`, `swiftc`, `codesign`, `iconutil`, SDK macOS).
- Aplikasi Mac dibangun dengan **Swift Package Manager** (`swift build`), lalu dirakit menjadi `.app` oleh skrip.
- `swift test`/XCTest kemungkinan **tidak tersedia** tanpa Xcode → jangan bergantung padanya. Untuk logika murni (parser protokol), buat target executable kecil `KeconnectSelfTest` yang menjalankan pengecekan dan keluar dengan kode 0/1.
- **JANGAN buat emulator Android.** Uji langsung di Poco via USB.
- Android dibangun dengan Gradle wrapper + JDK bawaan Android Studio (`$JAVA_HOME`).
- Sebelum mengunduh sesuatu > 200 MB, minta izin pengguna dan sebutkan ukurannya.
- Sediakan `scripts/clean.sh` untuk membersihkan `.build/`, `android/build/`, dan menyarankan `~/.gradle/caches` bila storage menipis.

### Biaya & dependensi
- Tidak ada layanan/akun berbayar.
- **Mac: tanpa library pihak ketiga.** Hanya framework Apple.
- **Android: hanya AndroidX/Jetpack + kotlinx.serialization.**
- scrcpy-server diunduh dari rilis resmi GitHub dengan **versi dipatok** dan diverifikasi **SHA-256** (`scripts/fetch-deps.sh`). Sertakan lisensi Apache 2.0 di `third_party/scrcpy/LICENSE` dan `NOTICE`.

### Target platform
- macOS 13+ (Ventura), universal (arm64 + x86_64). Swift 5.9+.
- Android minSdk 26, targetSdk terbaru yang terpasang di SDK pengguna. Fitur wireless butuh Android 11+, audio Android 11+, kamera Android 12+.

### Penandatanganan
- Ad-hoc signing: `codesign --force --deep --sign - Keconnect.app`.
- Pertama kali dibuka: klik kanan → Open (jelaskan ke pengguna). Alternatif: `xattr -dr com.apple.quarantine`.

---

## 5. Arsitektur

```
┌──────────────────── MacBook (Keconnect.app) ────────────────────┐
│ MenuBarExtra (SwiftUI)  ── Settings ── Jendela Mirror/Kamera    │
│        │                                                         │
│ DeviceManager ── ADBService (adb track-devices, push, reverse)   │
│        │                                                         │
│ ScrcpySession ──┬─ video socket ─▶ VideoRenderer (VideoToolbox) │
│                 ├─ audio socket ─▶ AudioPlayer (AudioQueue AAC) │
│                 └─ control sock ◀▶ InputController / Clipboard  │
│ CompanionServer (127.0.0.1:27200, Network.framework) ◀─┐        │
│ NotificationService (UserNotifications)                │        │
└────────────────────────────────────────────────────────┼────────┘
                 USB atau Wi-Fi (adb)                    │ adb reverse
┌──────────────────── Poco M6 Pro ───────────────────────┼────────┐
│ scrcpy-server (app_process, hak shell — tanpa root)    │        │
│ Keconnect Companion (Kotlin) ── localhost:27200 ───────┘        │
│   NotificationListenerService, Share target, Foreground Service │
└──────────────────────────────────────────────────────────────────┘
```

### Keputusan desain penting
1. **Semua lewat adb.** USB maupun Wi-Fi memakai jalur adb. Keamanan ikut otorisasi adb (kunci RSA yang disetujui di HP), jadi tidak perlu sistem pairing/TLS buatan sendiri.
2. **Saluran pendamping lewat `adb reverse`.** Aplikasi Android cukup konek ke `127.0.0.1:27200` di HP; adb meneruskannya ke Mac. Tidak perlu Bonjour, tidak perlu firewall, berfungsi sama di USB dan Wi-Fi. (Bonjour + TLS hanya opsi masa depan bila ingin tersambung tanpa adb.)
3. **Mode latar tanpa mirror.** Saat jendela mirror tertutup, tetap jalankan sesi scrcpy-server dengan `video=false audio=false control=true` agar clipboard HP→Mac tetap otomatis. Hak shell milik scrcpy-server melewati larangan Android 10+ membaca clipboard dari background.
4. **Mac yang mengatur HP.** Lewat adb, aplikasi Mac bisa: install APK pendamping, memberi izin notifikasi (`cmd notification allow_listener`), mengecualikan dari penghemat baterai (`dumpsys deviceidle whitelist +<pkg>`), membuka URL (`am start -a android.intent.action.VIEW -d <url>`), membaca baterai (`dumpsys battery`). Ini kunci rasa "plug and play".

---

## 6. Teknologi

### Mac (Swift, hanya framework Apple)
| Kebutuhan | Framework |
|---|---|
| Menu bar, pengaturan, UI | SwiftUI (`MenuBarExtra`, `Settings`) |
| Jendela mirror, event mouse/keyboard, drag & drop | AppKit (`NSWindow`, `NSView`, `NSEvent`, `NSDraggingDestination`) |
| Decode + tampil video H.264 | VideoToolbox / `AVSampleBufferDisplayLayer` (hardware decoder M4) |
| Audio AAC | AudioToolbox (`AudioQueue` dengan magic cookie AudioSpecificConfig) |
| Socket ke scrcpy-server & server pendamping | Network.framework (`NWConnection`, `NWListener`) |
| Notifikasi + balasan | UserNotifications (`UNTextInputNotificationAction`) |
| Clipboard | `NSPasteboard` (polling `changeCount` tiap 0,5 dtk) |
| Jalan saat login | ServiceManagement (`SMAppService.mainApp`) |
| Menjalankan adb | `Foundation.Process` (adb dibundel di `Contents/Resources/adb`) |

### Android
| Kebutuhan | Teknologi |
|---|---|
| Mirroring, input, audio, kamera, clipboard | scrcpy-server (Java, rilis resmi, versi dipatok) |
| UI pendamping | Kotlin + Jetpack Compose (Material 3) |
| Notifikasi | `NotificationListenerService` + `RemoteInput` untuk balas |
| Tetap hidup | Foreground Service (tipe `connectedDevice`) |
| Share ke Mac | Activity dengan intent-filter `ACTION_SEND`/`ACTION_SEND_MULTIPLE` |
| Pesan | JSON baris-per-baris dengan kotlinx.serialization |
| Panggilan | Aksi notifikasi dialer (Angkat/Tolak) — `TelecomManager` sebagai cadangan |

---

## 7. Cara kerja inti (untuk implementasi)

> **Penting:** detail biner protokol scrcpy berubah antar versi. Sebelum menulis parser, **baca `doc/develop.md` dan kode sumber scrcpy untuk versi yang dipatok** (`server/src/main/java/com/genymobile/scrcpy/control/ControlMessageReader.java`, `.../device/Streamer.java`, `.../control/DeviceMessageWriter.java`). Versi klien dan server harus identik.

### 7.1 Memulai sesi scrcpy
1. `adb -s <serial> push scrcpy-server /data/local/tmp/scrcpy-server.jar`
2. Buat `scid` acak 31-bit (hex 8 digit). Tunnel: `adb reverse localabstract:scrcpy_<scid> tcp:<port>` (Mac yang listen). Bila `reverse` gagal, pakai `adb forward tcp:<port> localabstract:scrcpy_<scid>` + `tunnel_forward=true`.
3. Jalankan:
   `adb shell CLASSPATH=/data/local/tmp/scrcpy-server.jar app_process / com.genymobile.scrcpy.Server <VERSI> scid=<scid> log_level=info video_codec=h264 audio_codec=aac max_size=1920 video_bit_rate=8000000 max_fps=60 clipboard_autosync=true`
4. Socket diterima berurutan: **video → audio → control** (yang dinonaktifkan dilewati).
5. Video: metadata (nama perangkat, codec id, lebar, tinggi), lalu paket ber-header (PTS + flag config/keyframe + panjang). Ubah Annex-B → AVCC, bangun `CMVideoFormatDescription` dari SPS/PPS pada paket config, enqueue `CMSampleBuffer` ke `AVSampleBufferDisplayLayer`.
6. Resolusi bisa berubah (rotasi) → paket config baru → buat ulang format description dan sesuaikan rasio jendela.

### 7.2 Input
- Klik/drag → pesan *inject touch* (koordinat dipetakan dari ukuran view ke ukuran frame terakhir).
- Scroll trackpad → *inject scroll* (dengan akumulasi untuk scroll halus).
- Ketikan biasa → *inject text*; tombol khusus (Enter, Backspace, panah, Esc) → *inject keycode*.
- Pintasan: `⌘B`/klik kanan = Back, `⌘H` = Home, `⌘S` = Recent apps, `⌘N` = buka panel notifikasi, `⌘O` = layar HP mati (mirror tetap jalan).

### 7.3 Clipboard
- HP→Mac: pesan perangkat *clipboard* dari control socket → tulis ke `NSPasteboard`.
- Mac→HP: polling `changeCount`; bila berubah dan bukan berasal dari HP → kirim *set clipboard* (paste=false).
- Simpan hash teks terakhir di kedua arah untuk mencegah loop.

### 7.4 Deteksi & koneksi otomatis
- Jalankan terus `adb track-devices` (output berupa daftar dengan prefiks panjang heksadesimal) → event tersambung/terputus.
- HP tersambung via USB → simpan IP Wi-Fi HP (`adb shell ip route`), jalankan `adb tcpip 5555`. Saat kabel dicabut → `adb connect <ip>:5555` otomatis dengan retry/backoff.
- Simpan perangkat yang dikenal (serial, nama, IP terakhir) di `UserDefaults`.
- Setelah HP restart, mode tcpip hilang → tampilkan "Colok kabel sekali untuk mengaktifkan wireless". (Lanjutan di Part 19: dukung Wireless Debugging Android 11+ dengan `adb pair` + `adb mdns services`.)

### 7.5 Protokol pendamping (Part 13–17)
- Mac: `NWListener` di `127.0.0.1:27200`; setiap HP tersambung → `adb reverse tcp:27200 tcp:27200`.
- Format: satu objek JSON per baris (`\n`), field wajib `type` dan `id`.
- Pesan HP→Mac: `hello`, `notification.posted`, `notification.removed`, `call.incoming`, `call.ended`, `share.text`, `share.file.begin` / data biner berbingkai panjang / `share.file.end`, `battery`.
- Pesan Mac→HP: `notification.reply`, `notification.action`, `notification.dismiss`, `call.answer`, `call.decline`, `ring.start`, `ring.stop`, `open.url`.
- File besar dikirim dalam potongan 64 KB, disimpan ke `~/Downloads/Keconnect/`.

---

## 8. Struktur proyek

```
Keconnect/
├── CLAUDE.md                  # aturan kerja untuk Claude Code
├── PRD.md                     # dokumen ini
├── mac/
│   ├── Package.swift
│   ├── Sources/Keconnect/     # App, MenuBar, ADB, Scrcpy, Video, Audio, Input,
│   │                          # Clipboard, Files, Companion, Notifications, Settings
│   ├── Sources/KeconnectSelfTest/
│   └── Resources/             # Info.plist, AppIcon.icns
├── android/                   # proyek Gradle aplikasi pendamping
├── third_party/scrcpy/        # scrcpy-server (diunduh), LICENSE, NOTICE, VERSION
├── scripts/
│   ├── check-env.sh           # cek swift, adb, java, storage, HP tersambung
│   ├── fetch-deps.sh          # unduh scrcpy-server + verifikasi SHA-256
│   ├── build-mac.sh           # swift build → rakit .app → codesign ad-hoc → /Applications
│   ├── build-android.sh       # ./gradlew assembleDebug → salin APK ke Resources Mac
│   ├── run.sh                 # build + buka aplikasi + tampilkan log
│   └── clean.sh
└── docs/
    ├── SETUP-HP.md            # panduan aktivasi Opsi Pengembang di Poco (bahasa awam)
    └── CHANGELOG.md
```

`Info.plist` minimal: `CFBundleIdentifier=com.keconnect.mac`, `LSUIElement=true` (hanya menu bar), `LSMinimumSystemVersion=14.0`.

---

## 9. Rencana pengerjaan

Pengerjaan dipecah menjadi **20 part** di **ROADMAP.md**, dikelompokkan dalam 4 milestone:

| Milestone | Part | Hasil yang dirasakan pengguna |
|---|---|---|
| M1 — Layar HP di Mac | 01–07 | Mirror + kontrol penuh lewat USB |
| M2 — Seamless dasar | 08–12 | Suara, clipboard otomatis, wireless otomatis, baterai di menu bar, kirim file ke HP |
| M3 — Aplikasi pendamping Android | 13–17 | Notifikasi + balas, Kirim ke Mac, buka link, Bunyikan HP, panggilan |
| M4 — Kamera & polesan | 18–20 | Kamera HP untuk OBS/Zoom, wizard setup, eksperimen |

Setiap part harus bisa dites pengguna sebelum part berikutnya dimulai. Status setiap part dicatat di ROADMAP.md dan `docs/CHANGELOG.md`.

---

## 10. Persyaratan non-fungsional
- **Latensi:** USB < 70 ms, Wi-Fi 5 GHz < 120 ms.
- **CPU:** mirror 1080p60 < 15% CPU di M4; mode latar mendekati 0%.
- **Stabilitas:** kabel dicabut, HP terkunci, atau Wi-Fi putus tidak boleh membuat aplikasi crash; tampilkan status dan sambung ulang sendiri.
- **Privasi:** tidak ada data yang keluar dari Mac/HP; tidak ada analitik; log tanpa isi notifikasi/clipboard.
  - Mac tidak memakai internet sama sekali (tanpa `URLSession`/update otomatis); semua listener hanya di `127.0.0.1`, tidak pernah `0.0.0.0`.
  - Port 27200 di HP bisa dicoba aplikasi lain di HP, dan di Mac bisa dicoba program lain di Mac. Karena itu `CompanionServer` wajib memakai **token rahasia**: Mac membuat token acak per HP, mengirimnya lewat adb (`am start-foreground-service … --es token <acak>`), aplikasi HP menyimpannya di penyimpanan privat dan menyertakannya di `hello`. Koneksi tanpa token yang cocok langsung ditutup. Tidak ada pesan yang diproses sebelum `hello` valid.
  - Aplikasi Android tidak memakai layanan Google/Firebase dan tidak mengirim apa pun selain ke `127.0.0.1:27200`.
- **Bahasa UI:** Bahasa Indonesia.

---

## 11. Risiko & mitigasi

| Risiko | Mitigasi |
|---|---|
| Kontrol tidak jalan di Poco | Wajib "USB debugging (Setelan keamanan)" (butuh Mi Account + SIM). Deteksi error `INJECT_EVENTS` dari log server → tampilkan panduan. |
| HyperOS mematikan aplikasi pendamping | Foreground Service + whitelist via adb + panduan aktifkan Autostart. |
| Protokol scrcpy berubah | Versi dipatok; upgrade hanya dengan sengaja, sambil membaca changelog. |
| Storage habis | `clean.sh`, tanpa emulator/Xcode; peringatan di `check-env.sh` bila < 5 GB. |
| Gatekeeper memblokir aplikasi | Panduan klik kanan → Open; codesign ad-hoc. |
| Wireless terputus setelah HP restart | Pesan jelas "colok sekali"; tahap lanjut dukung `adb pair`. |
| Encoder HP tidak kuat 60 fps | Fallback otomatis: turunkan `max_size`/`max_fps`/bitrate. |

---

## 12. Cara bekerja dengan pengguna
- Pengguna **bukan programmer**: jelaskan dalam Bahasa Indonesia sederhana, tanpa jargon, dengan langkah yang bisa langsung dicoba.
- Kerjakan **satu tahap per sesi**. Jangan lompat tahap tanpa persetujuan.
- Selalu jalankan build sendiri dan perbaiki error compile sebelum meminta pengguna mencoba.
- Bila butuh tindakan di HP (menyetujui dialog, mengaktifkan izin), beri instruksi langkah demi langkah dengan nama menu HyperOS.
- Minta pengguna mengirim screenshot atau output `./scripts/run.sh` bila ada masalah.
