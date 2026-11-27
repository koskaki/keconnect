# Menyiapkan HP (Poco M6 Pro / HyperOS)

Langkah ini cukup dilakukan **sekali**. Nama menu bisa sedikit berbeda tergantung versi HyperOS dan bahasa HP.

## 1. Nyalakan "Opsi pengembang"
1. Buka **Setelan** → **Tentang ponsel**.
2. Ketuk **Versi OS** (tulisan "HyperOS ...") **7 kali** berturut-turut.
3. Masukkan PIN/pola bila diminta. Muncul tulisan "Anda sekarang adalah pengembang".

## 2. Nyalakan USB debugging
1. Buka **Setelan** → **Setelan tambahan** → **Opsi pengembang**.
2. Nyalakan **Debugging USB** → ketuk **OK**.
3. Nyalakan **Instal via USB** (agar Mac bisa memasang aplikasi Keconnect ke HP).
4. Nyalakan **Debugging USB (Setelan keamanan)**.
   - Ini **wajib** agar mouse/keyboard Mac bisa mengontrol HP.
   - Syaratnya: sudah masuk **Mi Account** dan ada **kartu SIM** di HP. Mungkin juga perlu data seluler menyala sebentar.

## 3. Sambungkan ke Mac
1. Colok HP ke Mac dengan **kabel USB data** (bukan kabel khusus cas).
2. Bila HP menanyakan mode USB, pilih **Transfer file**.
3. Di layar HP muncul dialog **"Izinkan debugging USB?"** → centang **Selalu izinkan dari komputer ini** → ketuk **Izinkan**.
4. Di Mac, jalankan `./scripts/check-env.sh` → baris "HP tersambung" harus ✅.

## Bila ada masalah
- **HP tidak terdeteksi:** ganti kabel atau port USB, lalu matikan-nyalakan lagi Debugging USB.
- **Dialog Izinkan tidak muncul:** di Opsi pengembang, ketuk **Cabut otorisasi debugging USB**, lalu colok ulang kabel.
- **"Setelan keamanan" tidak bisa dinyalakan:** pastikan Mi Account sudah login dan SIM terpasang, lalu coba lagi.
