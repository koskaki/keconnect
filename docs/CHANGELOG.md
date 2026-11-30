# Changelog Keconnect

Catatan setiap part yang sudah selesai dan dites.

## Part 01 — Fondasi proyek & cek lingkungan (27 November 2026)
- Struktur folder sesuai PRD §8 (`mac/`, `android/`, `third_party/scrcpy/`, `scripts/`, `docs/`).
- `scripts/check-env.sh`: cek Swift, codesign, adb, Java (JAVA_HOME atau JDK bawaan Android Studio), sisa storage, HP tersambung, scrcpy-server.
- `scripts/fetch-deps.sh`: scrcpy-server v5.0.1 dipatok + verifikasi SHA-256, LICENSE dan NOTICE.
- `scripts/clean.sh`, `.gitignore`, `docs/SETUP-HP.md`.
- Dites: semua cek ✅ dengan Poco M6 Pro (2312FPCA6G) tersambung via USB.

## Part 02 — Aplikasi menu bar pertama (27 November 2026)
- Swift Package `mac/` (target `Keconnect` dengan SwiftUI `MenuBarExtra`, dan `KeconnectSelfTest`).
- `Info.plist` (`com.keconnect.mac`, `LSUIElement`, macOS 14+) dan ikon sementara `AppIcon.icns`.
- `scripts/build-mac.sh` (build → rakit .app → codesign ad-hoc → `/Applications`) dan `scripts/run.sh` (build, buka, tampilkan log).
- Lokasi pasang diubah dari `~/Applications` ke `/Applications` agar mudah ditemukan di Finder.

## Part 03 — Deteksi HP otomatis (27 November 2026)
- `adb` (arm64) dibundel ke `Keconnect.app/Contents/Resources/` saat build.
- `KeconnectCore`: parser `adb track-devices` (prefiks panjang heksadesimal), dites di `KeconnectSelfTest`.
- `ADBService` (perintah async + `track-devices` yang otomatis dijalankan ulang) dan `DeviceManager` (status, nama pasar, versi Android).
- Menu: "POCO M6 Pro — Tersambung (USB)", "Buka HP dan ketuk Izinkan", atau "Tidak ada HP".

## Part 04 — Menyalakan mesin mirroring (27 November 2026)
- `ScrcpySession`: push scrcpy-server, `scid` acak, `adb reverse`, jalankan `app_process`, terima socket video + control, hapus reverse saat berhenti.
- `KeconnectCore/VideoStream.swift`: parser socket video scrcpy v5.0.1 (nama perangkat, codec, paket session, paket media) + terjemahan error server ke pesan ramah (termasuk `INJECT_EVENTS` Xiaomi).
- Menu "Tes koneksi mirroring" → "Terhubung: 864×1920, H.264, N fps diterima". Timer fps memakai run loop `.common` agar tetap benar saat menu terbuka.
- `build-mac.sh` membundel scrcpy-server dan versinya.
- PRD §10 + Part 13: aturan privasi (tanpa internet, listener hanya 127.0.0.1, token rahasia untuk port 27200).
- Dites: Poco M6 Pro, 15–55 fps saat layar digeser.

## Part 05 — Layar HP tampil di Mac (27 November 2026)
- `VideoRenderer`: Annex-B → AVCC, format dari SPS/PPS, tampil lewat `AVSampleBufferDisplayLayer` (decoder hardware).
- `MirrorWindow`: jendela berjudul nama HP, rasio sesuai layar HP dan terkunci saat di-resize.
- Menu "Tampilkan Layar HP" / "Tutup Layar HP"; menutup jendela menghentikan sesi.
- Dekode video di antrean socket (bukan main thread) agar mulus.
- Dites: buka-tutup berkali-kali tanpa macet.

## Part 06 — Kontrol mouse & trackpad (27 November 2026)
- `KeconnectCore/ControlMessage.swift`: pesan control scrcpy v5.0.1 (touch, scroll, back-or-screen-on, keycode), dites byte per byte di `KeconnectSelfTest`.
- `InputView`: klik → tap, klik-geser → swipe, scroll trackpad → scroll (0,1 takik per poin, seperti scrcpy), klik kanan → Back, klik tengah → Home. Koordinat dipetakan ke ukuran video.
- Socket memakai TCP_NODELAY agar pesan sentuh/scroll tidak ditahan.
- Dites: klik dan scroll bekerja; scroll sempat terasa agak lag (sudah dipasang TCP_NODELAY, perlu dicek ulang).

## Part 07 — Keyboard, pintasan & rotasi (27 November 2026)
- `ControlMessage`: inject text (maks 300 byte, dipotong utuh per huruf), keycode dengan repeat, panel notifikasi, layar HP mati/nyala, putar layar. Dites di `KeconnectSelfTest`.
- `InputView`: huruf/simbol → teks; Enter, Backspace, Delete, panah, Tab, Esc, Home/End, PgUp/PgDn → keycode.
- Pintasan ⌘B Back, ⌘H Home, ⌘S Recent, ⌘N notifikasi, ⌘O layar HP mati/nyala, ⌘R putar. Ditangkap sebelum macOS (⌘H tidak menyembunyikan aplikasi).
- Menu "Pintasan keyboard". Jendela ikut berputar (sudah dari Part 05).
- Perbaikan: fps tidak lagi ditampilkan di menu (hanya di log) agar menu tidak digambar ulang tiap detik dan submenu tidak tertutup sendiri.
- Belum didukung: huruf lewat dead key/IME.

## Part 08 — Suara HP di Mac (27 November 2026)
- Socket audio AAC (`audio_codec=aac`); urutan socket video → audio → control. Socket audio yang tertutup (Android < 11) tidak menghentikan mirroring.
- `AudioPlayer`: AudioQueue + magic cookie. AudioQueue menolak AudioSpecificConfig mentah (`!dat`), jadi dibungkus ESDS (`aacMagicCookie`, dites).
- Latensi: mulai setelah 3 paket (±64 ms), paket dibuang bila antre > 7 (±150 ms).
- Toggle menu "Suara HP di Mac" (tersimpan). Mengubahnya saat mirror terbuka menjalankan ulang sesi di jendela yang sama, karena mode `output` scrcpy membisukan speaker HP.
- Suara pelan: penyebabnya volume musik HP untuk jalur `remote_submix` hanya 5/15. Kini dinaikkan penuh otomatis lewat tombol volume (`cmd media_session volume --set` diabaikan HP Xiaomi). Penguat software (dicoba 3×/5×) dihapus.
- Dites: suara keluar dan toggle bekerja. Perbaikan volume penuh belum didengar pengguna.

## Part 09 — Clipboard dua arah otomatis (27 November 2026)
- `KeconnectCore`: `ControlMessage.setClipboard` dan `DeviceMessageParser` (clipboard dari HP; ack & UHID dilewati). Dites.
- `ClipboardSync`: HP→Mac ke `NSPasteboard`; Mac→HP dengan memantau `changeCount` tiap 0,3 dtk. Anti memantul dengan mengingat teks terakhir. Teks "concealed" (pengelola sandi) tidak dikirim.
- Mode latar: saat HP tersambung dan jendela tertutup, sesi `video=false audio=false send_device_meta=false power_on=false` (layar HP tidak dinyalakan). Mulai ulang otomatis 3 dtk bila berhenti.
- Toggle menu "Clipboard bersama".
- Dites: dua arah berhasil.

## Part 10 — Wireless otomatis & sambung ulang (27 November 2026)
- `DeviceManager`: HP via USB → simpan IP Wi-Fi (`wifiAddress(fromIPRoute:)`, dites) di `UserDefaults` dan `adb tcpip 5555` bila belum. USB + Wi-Fi sekaligus → Wi-Fi diputus (pakai USB).
- Tanpa HP → `adb connect` dengan jeda 2, 4, 8 … 30 dtk; langsung dicoba saat Mac bangun atau jaringan berubah. Entri "offline" diputus dulu. Pesan "HP restart — colok kabel sekali…" bila ditolak.
- Setelah connect, nomor seri dicocokkan; perangkat lain di IP yang sama diputus.
- Jendela mirror tidak ditutup saat sambungan putus: "Menyambung ulang…" sampai 30 dtk, lalu lanjut di jalur USB/Wi-Fi yang tersedia. Sesi latar clipboard ikut pindah.
- Wi-Fi: video 1600 px / 4 Mbps (USB 1920 px / 8 Mbps).
- Izin Jaringan Lokal: `NSLocalNetworkUsageDescription`; adb server kini selalu dinyalakan Keconnect (`kill-server` saat mulai) karena izin mengikuti siapa yang menyalakan server.
- Perbaikan: sesi tidak lagi dimulai dua kali (`running` diset sebelum kerja async; sesi lama dihentikan); server scrcpy sisa di HP dibersihkan (`pkill`) sebelum sesi baru.
- Perbaikan Part 08: tombol volume naik dihapus (menaikkan volume speaker/dering bila tak ada suara); diganti `cmd audio set-device-volume 3 <maks> 32768` (khusus remote_submix). Pembatas jeda suara kini memakai jam AudioQueue (maks 0,5 dtk), bukan jumlah antrean yang membuang separuh suara saat lewat Wi-Fi.
- Alat tes: `open -a Keconnect --args --mirror` membuka layar HP otomatis.
- Dites: kabel dicabut/colok, sleep, suara. Wi-Fi dengan sinyal lemah (-72 dBm, 11n) masih patah-patah.

## Part 11 — Baterai, status & pengaturan (28 November 2026)
- Ikon menu bar: kabel (USB), HP + gelombang (Wi-Fi), atau HP dicoret (tidak ada HP).
- Baterai dari `dumpsys battery` (`BatteryInfo.parse`, dites) tiap 60 dtk dan saat HP tersambung; ⚡ saat mengisi. Opsi tampil di samping ikon.
- Jendela Pengaturan (⌘,): kualitas Otomatis/Hemat/Seimbang/Tajam, maks fps 30/60, suara, clipboard, baterai di ikon, "Jalankan saat login" (`SMAppService`). Ubah kualitas → mirror dimulai ulang.
- Fallback encoder: memakai `downsize_on_error` bawaan scrcpy-server (aktif default) yang menurunkan resolusi bila encoder HP gagal.
- Catatan: setelah HP restart tetap perlu colok kabel sekali (mode tcpip Android hilang); dukungan `adb pair` di Part 19.

## Part 12 — Kirim file Mac → HP (28 November 2026)
- `FileSender`: `adb push` file/folder ke `/sdcard/Download/Keconnect/` (antre bila sedang mengirim), siaran media scan untuk Android lama (Android 11+ otomatis).
- Sumber: seret ke jendela mirror, seret ke ikon menu bar (jendela ikon didaftarkan untuk drop, objek ini jadi delegate-nya), menu "Kirim File ke HP…".
- Progres di menu dari ukuran file di HP (`du -sk` tiap detik, karena adb tidak menampilkan progres tanpa terminal). Notifikasi macOS "Terkirim ke …" / "Gagal …".
- `.apk` → "Instal di HP?" → `adb install -r`, pesan ramah untuk penolakan Xiaomi (`installError`, dites). Nama file dikutip aman untuk `adb shell` (`shellQuote`, dites).
- Dites: kirim file berhasil.

## Part 13 — Aplikasi Android pendamping (kerangka) (28 November 2026)
- `android/`: Gradle Kotlin + Compose (AGP 9.5.2, Kotlin 2.2.10, versi disamakan dengan cache Android Studio), minSdk 26, JSON memakai `org.json` bawaan Android.
- `ConnectionService` (foreground `connectedDevice`): konek ke 127.0.0.1:27200, kirim `hello` + token, tunggu `hello.ok`; Mac kirim `ping` tiap 20 dtk, diam 60 dtk = sambung ulang (jeda 1 dtk sampai 60 dtk). Mulai saat boot.
- Layar HP: status sambungan dan izin (notifikasi, penghemat baterai, Autostart Xiaomi).
- Mac `CompanionServer`: `NWListener` hanya 127.0.0.1:27200, token rahasia per HP (`ro.serialno`) di `UserDefaults`; hello tanpa token/salah, baris > 4 KB, atau diam 5 dtk ditolak (dites). Setiap HP tersambung: `adb reverse`, instal APK bila belum ada/lebih lama, `deviceidle whitelist`, `pm grant POST_NOTIFICATIONS`, `am start-foreground-service --es token`.
- `scripts/build-android.sh` → APK + `companion-version` ke `mac/Resources/`, dibundel `build-mac.sh`.
- Emoji dihapus dari teks aplikasi (menu, layar HP); petir baterai memakai simbol `bolt.fill`.
- Dites: aktif lewat USB, Wi-Fi, dan setelah HP dikunci.

## Part 14 — Notifikasi HP muncul di Mac (28 November 2026)
- Android `NotificationListener`: kirim `notification.posted` (key, paket, nama aplikasi, judul, teks maks 2000 huruf, ikon aplikasi 96 px base64) dan `notification.removed`. Dilewati: Keconnect sendiri, notifikasi berjalan/foreground/progres, ringkasan grup, isi yang tidak berubah.
- `ConnectionService.send`: satu thread pengirim (listener jalan di main thread). Izin `QUERY_ALL_PACKAGES` untuk nama/ikon aplikasi. Layar HP: baris "Akses notifikasi". Versi APK 2.
- Mac: `cmd notification allow_listener` otomatis. `PhoneNotifications`: notifikasi macOS (judul, nama aplikasi, isi, ikon sebagai lampiran), dikelompokkan per aplikasi, identifier = key HP (diperbarui/dihapus ikut HP).
- Pengaturan: daftar aplikasi HP yang diteruskan (centang), "Bunyi juga di Mac" (bawaan mati, HP sudah berbunyi).
- `README.md` dengan daftar sumber referensi.
- Dites: notifikasi WhatsApp muncul di Mac.

## Part 15 — Balas & tutup notifikasi dari Mac (28 November 2026)
- Android: `notification.posted` membawa tombol (maks 3; `reply` bila punya RemoteInput teks bebas). Perintah Mac `notification.reply` (RemoteInput), `notification.action`, `notification.dismiss` (`cancelNotification`) dijalankan di main thread.
- Mac: tombol HP → kategori `UNNotificationCategory` (kolom Balas = `UNTextInputNotificationAction`), selalu `customDismissAction` agar menutup di Mac juga menghapus di HP. Delegate notifikasi pindah dari `FileSender` ke `PhoneNotifications`.
- Penyiapan aplikasi HP dicoba ulang 30 dtk bila adb belum siap/instal gagal (sebelumnya pembaruan bisa terlewat).
- Pengaturan: sakelar "Tampilkan notifikasi HP di Mac" dan "Bunyikan dengan nada notifikasi HP"; daftar semua aplikasi HP (HP mengirim daftar aplikasi launcher saat tersambung).
- Nada notifikasi bawaan HP didekode di HP (MediaCodec → WAV) dan disimpan di `~/Library/Sounds/Keconnect-HP.wav`. Nada khusus per aplikasi tidak bisa dibaca.
- Teks "tidak ada HP" di menu dipersingkat agar menu tidak melebar. APK versi 4.
- Dites: balas WhatsApp dan hapus dua arah berhasil.

## Part 16 — Kirim ke Mac & buka link (28 November 2026)
- Android `ShareActivity` (target Share "Kirim ke Mac", tanpa tampilan): izin baca file diteruskan ke `ConnectionService` lewat clipData. `ShareSender`: `share.text`, atau `share.file.begin/chunk/end` dengan potongan 64 KB base64 dari thread sendiri (notifikasi tetap bisa lewat di sela potongan), progres di notifikasi HP. Tidak crash bila file tidak boleh dibaca. APK versi 6.
- Mac `ShareReceiver`: file ke `~/Downloads/Keconnect/` (nama aman via `safeFileName`, dites; nama ganda jadi "(2)"; ditulis ke `.part` lalu dipindah; dibuang bila HP putus atau kelebihan ukuran). Notifikasi "Diterima dari HP" + "Tampilkan di Finder". Link tunggal http(s) → browser (`singleWebURL`, dites); teks lain → clipboard.
- Menu "Buka Link di HP": link dari clipboard Mac → `am start -a android.intent.action.VIEW`.
- Lint Android: `QUERY_ALL_PACKAGES` ditandai sengaja (bukan aplikasi Play Store).
- Dites: foto, link Chrome, dan buka link di HP berhasil.

## Part 17 — Bunyikan HP & panggilan masuk (28 November 2026)
- Android `PhoneActions`: `ring.start` → nada alarm (`USAGE_ALARM`, looping, volume alarm maks lalu dikembalikan), berhenti setelah 30 dtk / `ring.stop` / ketuk notifikasi HP, lalu kirim `ring.stopped`. `call.answer`/`call.decline` → `TelecomManager.acceptRingingCall()` / `endCall()`.
- Android `NotificationListener`: notifikasi kategori panggilan + status berdering (`TelephonyManager.callState`) → `call.incoming` (nama/nomor dari judul); diangkat/selesai → `call.ended`. Izin `READ_PHONE_STATE`, `ANSWER_PHONE_CALLS` (diberikan Mac lewat `pm grant`, atau dari layar HP). APK versi 7.
- Mac: notifikasi "Panggilan dari …" dengan tombol Angkat/Tolak; menu "Bunyikan HP" / "Hentikan Bunyi HP".
- Dites: bunyikan HP saat senyap, tolak dan angkat telepon dari Mac.

## Part 18 — Kamera HP untuk OBS/Zoom (30 November 2026)
- `CameraController`: sakelar menu "Pakai Kamera HP" → sesi scrcpy `video_source=camera` (tanpa suara/kontrol) di jendela tanpa bingkai "Keconnect Kamera" (geser dari mana saja, opsi cermin & selalu di atas). Bisa jalan bersamaan dengan mirror dan sesi latar clipboard; pembersihan server sisa dipisah per jenis sesi.
- OBS dijalankan di latar dengan kamera virtual langsung menyala (bisa dimatikan), ikut ditutup bila dibuka oleh Keconnect.
- Pengaturan "Kamera HP": depan/belakang, 720p/1080p, 30/60 fps, cermin, selalu di atas. Perubahan membuka ulang jendela.
- Menu dirapikan: status ringkas satu baris, sakelar suara/clipboard dan daftar pintasan pindah ke Pengaturan.
- `docs/KAMERA-OBS.md`: panduan OBS → Zoom/Meet.
- Dites: kamera HP tampil di Meet lewat OBS Virtual Camera.

## Part 19 — Wizard setup & polesan (30 November 2026)
- Mac `SetupWizard`: jendela "Panduan Setup" (muncul saat pertama kali, lalu dari menu) dengan 7 langkah bergambar SF Symbols, dicek otomatis tiap 2 dtk lewat adb: HP terdeteksi, diizinkan, USB debugging (Setelan keamanan) via `input keyevent 0`, aplikasi pendamping + akses notifikasi, Autostart (centang manual), Wireless debugging.
- Wireless debugging Android 11+: pairing lewat QR (format `WIFI:T:ADB;S:…;P:…;;`, dicari via `adb mdns services`), kode 6 angka, atau IP & port langsung (Wi-Fi kantor memblokir mDNS). Sambung ulang mencoba alamat `_adb-tls-connect` bila port 5555 gagal. Parser `mdnsAddress` dites.
- Sambung ulang Wi-Fi: jeda maks 10 dtk (sebelumnya 30). Bluetooth TWS di Mac berbagi antena dengan Wi-Fi sehingga percobaan sering gagal; mematikan Bluetooth hanya memicu coba ulang segera.
- HP saya (Pengaturan): daftar HP, HP utama, Jadikan utama, Lupakan. Satu HP dipakai dalam satu waktu; USB/Wi-Fi/Wireless debugging dari HP yang sama dikenali via `phoneID` (dites). Menu menampilkan "2 HP terdeteksi" bila ada.
- Kontrol Mac dari HP (`PhoneRemote`): `mac.set` / `mac.state` untuk layar HP, suara, kamera (+ depan/belakang), clipboard, notifikasi. Setelan detail tetap di Mac.
- HP menampilkan nama Mac yang tersambung; Putuskan (`phone.pause`) membuat Mac berhenti memakai HP itu (disimpan), Sambungkan lagi dari HP atau menu Mac.
- Android: tampilan baru (kartu status, daftar izin dengan centang, Cara pakai, mode gelap, sakelar berlabel untuk pembaca layar). APK versi 10.
- Ikon final laptop + HP untuk Mac (`scripts/make-icons.swift`) dan Android (adaptive + monochrome).
- Pesan error dalam bahasa awam; start aplikasi pendamping yang gagal kini dicoba ulang. Menu "Kirim Laporan Masalah…" menyimpan info perangkat + log 3 jam ke Desktop (isi notifikasi/clipboard tidak dicatat). Versi Mac 0.19.
- Dites: wizard, tampilan Android, kontrol dari HP, putus/sambung dari HP.

## Part 20b — Clipboard gambar (30 November 2026)
- Mac → HP: `ClipboardSync` mengenali gambar di clipboard Mac (PNG, atau JPEG bila > 5 MB; file Finder dan isi "concealed" dilewati) dan mengirim `clipboard.image` lewat aplikasi pendamping (scrcpy hanya teks). HP menyimpannya di cache dan memasang clipboard berupa URI `FileProvider`.
- HP → Mac: Android melarang membaca clipboard di latar, jadi `ClipboardImage` memantau screenshot baru (MediaStore, folder Screenshots, 15 dtk terakhir, maks 5 MB) dan mengirimnya ke clipboard Mac. Izin `READ_MEDIA_IMAGES` diberikan Mac lewat `pm grant`.
- Ikut sakelar Clipboard bersama; tidak memantul balik. Tip "Gambar bolak-balik" di aplikasi HP. APK versi 12.
- Dites: screenshot Mac ditempel di HP, screenshot HP ditempel di Mac.

## Part 20 — Eksperimen ditutup (30 November 2026)
- Dikerjakan: 20b Clipboard gambar. Dilewati atas pilihan pengguna: 20a Mouse menyeberang, 20c Hotspot dari Mac, 20d SMS di Mac.
- Pemeriksaan privasi seluruh kode: tidak ada sambungan ke internet/server (tanpa analitik, cek pembaruan, atau laporan otomatis). Semua server hanya di `127.0.0.1`; aplikasi HP hanya ke `127.0.0.1` lewat `adb reverse`. Internet hanya saat build (scrcpy-server dengan SHA-256 dipatok, pustaka Gradle).
- README: bagian Privasi, daftar sumber dilengkapi, dan catatan dibuat bersama Claude (Anthropic) di Claude Code.
