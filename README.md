# Keconnect

Aplikasi Mac (Swift) dan aplikasi pendamping Android (Kotlin) supaya HP Android terasa menyatu dengan Mac: layar HP di Mac, kontrol mouse/keyboard, suara, clipboard bersama, wireless otomatis, kirim file, dan notifikasi HP di Mac. Semua lewat adb, tanpa layanan internet dan tanpa biaya.

- Rencana fitur dan arsitektur: [PRD.md](PRD.md)
- Urutan pengerjaan: [ROADMAP.md](ROADMAP.md)
- Riwayat perubahan: [docs/CHANGELOG.md](docs/CHANGELOG.md)
- Menyiapkan HP: [docs/SETUP-HP.md](docs/SETUP-HP.md)

## Membangun

```
./scripts/check-env.sh      # cek Swift, adb, Java, storage, HP
./scripts/fetch-deps.sh     # unduh scrcpy-server (versi dipatok)
./scripts/build-android.sh  # APK pendamping → mac/Resources
./scripts/build-mac.sh      # Keconnect.app → /Applications
```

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

Apple (macOS)
- SwiftUI `MenuBarExtra` dan `Settings`: https://developer.apple.com/documentation/swiftui/menubarextra
- VideoToolbox (dekode H.264): https://developer.apple.com/documentation/videotoolbox
- AudioToolbox / AudioQueue (suara AAC): https://developer.apple.com/documentation/audiotoolbox
- Network framework (`NWListener`, `NWConnection`): https://developer.apple.com/documentation/network
- UserNotifications: https://developer.apple.com/documentation/usernotifications
- ServiceManagement `SMAppService` (jalan saat login): https://developer.apple.com/documentation/servicemanagement/smappservice
