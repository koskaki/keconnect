<p align="center">
  <img src="site/icon.png" width="112" alt="Ikon Keconnect">
</p>

<h1 align="center">Keconnect</h1>

<p align="center">
  HP Android, menyatu dengan Mac.<br>
  Layar HP di Mac, clipboard bersama, notifikasi, dan kirim file. Gratis, tanpa akun, tanpa internet.
</p>

<p align="center">
  <a href="https://github.com/koskaki/keconnect/releases/latest/download/Keconnect-mac.zip"><b>Unduh untuk Mac</b></a>
  &nbsp;&middot;&nbsp;
  <a href="https://github.com/koskaki/keconnect/releases/latest/download/Keconnect.apk">Aplikasi Android</a>
  &nbsp;&middot;&nbsp;
  <a href="https://koskaki.github.io/keconnect">Website</a>
</p>

<p align="center"><sub>Mac Apple Silicon &amp; Intel, macOS 13+ &middot; Android 8+</sub></p>

## Fitur

- **Layar HP di Mac**: kendalikan HP pakai mouse dan keyboard, suaranya ikut keluar di Mac.
- **Clipboard bersama**: salin di HP, tempel di Mac, termasuk gambar.
- **Notifikasi**: pesan HP muncul di Mac dan bisa dibalas dari sana.
- **Kirim file dan link**: seret file ke jendela HP, atau pilih Bagikan lalu Kirim ke Mac.
- **Telepon dan cari HP**: angkat panggilan dari Mac, bunyikan HP walau sedang senyap.
- **Kamera untuk Zoom**: pakai kamera HP untuk Zoom dan Meet lewat OBS.
- **Wireless otomatis**: colok kabel sekali, selanjutnya tersambung lewat Wi-Fi.

## Cara pasang

1. Unduh `Keconnect-mac.zip`, buka, lalu seret Keconnect ke folder Aplikasi.
2. Buka Keconnect. Bila macOS menolak, buka Pengaturan Sistem, lalu Privasi & Keamanan, lalu klik "Tetap Buka". Ini karena Keconnect gratis dan tidak didaftarkan ke Apple.
3. Ikuti Panduan Setup yang muncul, lalu colok HP. Aplikasi HP terpasang otomatis.

Panduan menyiapkan HP: [docs/SETUP-HP.md](docs/SETUP-HP.md).

## Untuk pengembang

- Rencana fitur dan arsitektur: [PRD.md](PRD.md)
- Urutan pengerjaan: [ROADMAP.md](ROADMAP.md)
- Riwayat perubahan: [docs/CHANGELOG.md](docs/CHANGELOG.md)

### Membangun

```
./scripts/check-env.sh      # cek Swift, adb, Java, storage, HP
./scripts/fetch-deps.sh     # unduh scrcpy-server (versi dipatok)
./scripts/build-android.sh  # APK pendamping → mac/Resources
./scripts/build-mac.sh      # Keconnect.app → /Applications
./scripts/release.sh        # file unduhan → dist/ (untuk GitHub Releases)
```

## Privasi

Keconnect tidak memakai internet dan tidak mengirim data ke server mana pun: tanpa analitik, tanpa laporan crash otomatis, tanpa cek pembaruan, tanpa akun.

- Mac dan HP hanya berbicara lewat adb (kabel USB, atau Wi-Fi di jaringan yang sama). Server di Mac (`127.0.0.1:27200` dan port scrcpy) hanya menerima sambungan dari Mac sendiri; HP masuk lewat terowongan `adb reverse`. Aplikasi HP hanya menyambung ke `127.0.0.1`.
- Sambungan aplikasi HP dijaga token acak per HP. Kata sandi yang disalin dari pengelola sandi (ditandai "concealed") tidak dikirim ke HP.
- Isi notifikasi dan clipboard tidak pernah ditulis ke log. "Kirim Laporan Masalah…" hanya menyimpan file ke Desktop, tidak mengirimnya.
- Izin `INTERNET` di aplikasi Android dibutuhkan Android untuk socket lokal `127.0.0.1`, bukan untuk internet.
- Internet hanya dipakai saat membangun aplikasi: `scripts/fetch-deps.sh` mengunduh scrcpy-server dari GitHub (versi dan SHA-256 dipatok), dan Gradle mengunduh pustaka AndroidX.
- Yang bisa membuka sesuatu keluar hanya tindakanmu sendiri: link yang kamu kirim dari HP dibuka di browser Mac.

## Sumber referensi

Proyek pihak ketiga
- scrcpy oleh Genymobile (Apache 2.0). `scrcpy-server` dipakai apa adanya untuk mirroring, kontrol, suara, dan clipboard. Versi dipatok di `third_party/scrcpy/VERSION`. https://github.com/Genymobile/scrcpy
  - Protokol socket video/audio/control: `doc/develop.md` dan sumber `app/src/` (klien) serta `server/src/` (server) di repositori itu.

Android
- adb (Android Debug Bridge): https://developer.android.com/tools/adb
- NotificationListenerService: https://developer.android.com/reference/android/service/notification/NotificationListenerService
- Foreground service, tipe `connectedDevice`: https://developer.android.com/develop/background-work/services/fgs/service-types
- Batasan menjalankan foreground service dari latar: https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start
- Visibilitas paket (QUERY_ALL_PACKAGES): https://developer.android.com/training/package-visibility
- Jetpack Compose: https://developer.android.com/compose
- Pengaturan Autostart dan penghemat baterai HP Xiaomi: https://dontkillmyapp.com/xiaomi
- Wireless debugging Android 11+ (`adb pair`, `adb mdns`): https://developer.android.com/tools/adb#connect-to-a-device-over-wi-fi
- Format QR pairing Wireless debugging (`WIFI:T:ADB;S:…;P:…;;`), dari sumber Android Studio / AOSP `packages/modules/adb`: https://android.googlesource.com/platform/packages/modules/adb/
- FileProvider (berbagi gambar clipboard): https://developer.android.com/reference/androidx/core/content/FileProvider
- ClipboardManager: https://developer.android.com/develop/ui/views/touch-and-input/copy-paste
- MediaStore (screenshot baru): https://developer.android.com/training/data-storage/shared/media
- TelecomManager (angkat/tolak telepon): https://developer.android.com/reference/android/telecom/TelecomManager
- RemoteInput (balas notifikasi): https://developer.android.com/reference/android/app/RemoteInput
- MediaCodec (nada notifikasi ke WAV): https://developer.android.com/reference/android/media/MediaCodec
- Material 3 untuk Compose: https://developer.android.com/develop/ui/compose/designsystems/material3

Apple (macOS)
- SwiftUI `MenuBarExtra` dan `Settings`: https://developer.apple.com/documentation/swiftui/menubarextra
- VideoToolbox (dekode H.264): https://developer.apple.com/documentation/videotoolbox
- AudioToolbox / AudioQueue (suara AAC): https://developer.apple.com/documentation/audiotoolbox
- Network framework (`NWListener`, `NWConnection`): https://developer.apple.com/documentation/network
- UserNotifications: https://developer.apple.com/documentation/usernotifications
- ServiceManagement `SMAppService` (jalan saat login): https://developer.apple.com/documentation/servicemanagement/smappservice
- Core Image `CIQRCodeGenerator` (QR pairing): https://developer.apple.com/documentation/coreimage/ciqrcodegenerator
- NSPasteboard (clipboard teks & gambar): https://developer.apple.com/documentation/appkit/nspasteboard
- Core Graphics + `iconutil` (ikon aplikasi): https://developer.apple.com/documentation/coregraphics
- os.Logger (log dengan privasi bawaan): https://developer.apple.com/documentation/os/logger

Alat lain
- OBS Studio (kamera virtual untuk Zoom/Meet, dipasang terpisah): https://obsproject.com
- Swift Package Manager dan Command Line Tools: https://www.swift.org/documentation/package-manager/
- Gradle dan Android Gradle Plugin: https://developer.android.com/build

## Dibuat dengan

Keconnect dibuat dengan cara "vibe coding": pemilik proyek menentukan tujuan, menguji di HP dan Mac sungguhan, dan memberi masukan, sedangkan kodenya ditulis bersama **Claude** (Anthropic, model Claude Opus 5.5) di **Claude Code**. https://claude.com/claude-code
