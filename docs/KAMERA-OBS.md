# Kamera HP untuk Zoom, Google Meet, dan aplikasi lain

Keconnect menampilkan kamera HP di jendela **"Keconnect Kamera"**. OBS (gratis) mengubah jendela itu jadi kamera virtual yang bisa dipilih di Zoom, Google Meet, Teams, dan lainnya.

Butuh: HP Android 12 atau lebih baru, dan OBS Studio (sekali pasang, sekitar 500 MB dari https://obsproject.com).

## 1. Nyalakan kamera HP

1. Klik ikon Keconnect di menu bar, lalu nyalakan **Pakai Kamera HP**. Keconnect juga menjalankan OBS di latar dan langsung menyalakan kamera virtualnya (bisa dimatikan di Pengaturan → Kamera HP).
2. Jendela kamera muncul tanpa bingkai. Geser dari bagian mana saja untuk memindahkannya, dan tarik ujungnya untuk mengubah ukuran.
3. Untuk mengganti kamera depan/belakang, resolusi (720p/1080p), fps, cermin, atau selalu di atas, buka **Pengaturan → Kamera HP**. Jendela kamera akan dibuka ulang dengan pengaturan baru.
4. Untuk berhenti, matikan **Pakai Kamera HP**. OBS ikut ditutup bila tadi dijalankan oleh Keconnect.

## 2. Siapkan OBS (sekali saja, saat kamera HP menyala)

1. Buka OBS. Kalau muncul wizard pengaturan otomatis, pilih **Optimize just for using the virtual camera**.
2. Di kotak **Sources** (bawah), klik **+**, pilih **macOS Screen Capture**, lalu beri nama "Kamera HP".
3. Di **Method**, pilih **Window Capture**. Di **Window**, pilih **[Keconnect] Keconnect Kamera**.
4. Kalau macOS meminta izin **Screen Recording** untuk OBS, izinkan di Pengaturan Sistem, lalu buka ulang OBS.
5. Klik kanan sumber "Kamera HP", lalu pilih **Transform → Fit to Screen** agar gambar memenuhi layar. Kalau ada pinggiran hitam, tahan **Option** sambil menggeser tepi gambar untuk memotongnya (crop).
6. Tutup OBS. Mulai sekarang OBS dijalankan dan kamera virtualnya dinyalakan otomatis oleh Keconnect.

## 3. Pakai di Zoom atau Google Meet

- **Google Meet** (Chrome/Safari): ikon titik tiga, **Settings → Video → Camera → OBS Virtual Camera**.
- **Zoom**: **Settings → Video → Camera → OBS Virtual Camera**.

Cukup sekali: browser dan Zoom mengingat pilihan kamera. Kalau OBS Virtual Camera tidak muncul di daftar, tutup lalu buka ulang Zoom atau browser setelah Pakai Kamera HP menyala.

## Tips

- Pasang HP di tripod atau sandaran, dan colok kabel supaya baterai tidak habis dan gambar lebih lancar.
- Lewat Wi-Fi gambar bisa tersendat bila sinyal lemah. Pilih 720p dan 30 fps.
- Kamera belakang HP biasanya jauh lebih tajam daripada kamera laptop.
- Jendela Keconnect Kamera boleh tertutup jendela lain, tapi jangan di-minimize, karena OBS tidak bisa menangkap jendela yang di-minimize.
