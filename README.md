<p align="center"><img src="site/assets/brand/icon-512.png" width="128" alt="Djie Clean" /></p>
<h1 align="center">Djie Clean</h1>
<p align="center"><b>Mac kamu, lega lagi.</b> Pembersih & perawatan Mac gratis — Bahasa Indonesia & English.</p>
<p align="center">
  <a href="https://github.com/masadjie/djie-clean/releases/latest/download/Djie-Clean-macOS.dmg"><b>Download untuk Mac</b></a> ·
  <a href="https://masadjie.github.io/djie-clean/">Website</a> ·
  <a href="CHANGELOG.md">Catatan rilis</a>
</p>

![Djie Clean](site/assets/screens/smart-scan.jpg)

## Fitur

| | |
|---|---|
| **Pindai Cerdas** | Semua pemeriksaan dalam sekali klik |
| **Monitor & menu bar** | Disk, RAM, CPU, jaringan, baterai, app terberat, spesifikasi Mac, peringatan kesehatan |
| **Pembersihan** | Sampah Sistem, Deep Clean, Lampiran Chat (WhatsApp, Telegram, Pesan…), Pembersihan Cloud, Tempat Sampah |
| **File** | Peta Ruang, File Besar & Lama, File Duplikat, Foto Mirip, Penghapus Permanen |
| **Keamanan** | Perlindungan Malware, Privasi |
| **Aplikasi** | Uninstaller, Pembaruan Aplikasi, Startup & Agen |
| **Optimasi & jaringan** | Perawatan, Scan Jaringan, Speedtest, Password Wi-Fi |

Semua yang dibersihkan dipindah ke Trash dulu. Pemindaian berjalan di Mac kamu — tanpa akun, tanpa server.

## Install

1. Download `Djie-Clean-macOS.dmg`, buka, seret **Djie Clean** ke Applications.
2. App belum dinotarisasi Apple. Saat pertama dibuka: **System Settings → Privacy & Security → Open Anyway**.
3. Kalau muncul pesan "rusak", jalankan sekali: `xattr -cr "/Applications/Djie Clean.app"`
4. Beri **Akses Disk Penuh** saat diminta.

Butuh macOS 14 Sonoma atau lebih baru (Apple Silicon & Intel).

## Build sendiri

```bash
brew install xcodegen
./build.sh            # → dist/Djie Clean.app
./build.sh --install  # sekalian salin ke /Applications
```

Teks di kode ditulis dalam Bahasa Indonesia dan dibungkus `L("…")`; terjemahan Inggris ada di `i18n/en.json`. Cek yang belum diterjemahkan dengan `python3 tools/i18n-keys.py`.

## Versi iPhone

Kodenya ada di `ios/` (iOS 17+, belum dirilis). Isinya: Pindai Cerdas, foto kembar dan mirip, screenshot, video besar, Pembersih WhatsApp, kontak ganda, file besar dan duplikat dari folder pilihan, Peta Ruang, Monitor, Jaringan, dan Speedtest.

iOS tidak mengizinkan app membuka data app lain. Jadi cache app, isi chat WhatsApp, uninstaller, dan pemindai malware dari versi Mac diganti panduan langkah demi langkah.

```sh
cd ios && xcodegen generate && open DjieCleanMobile.xcodeproj
```

## Dukung

Djie Clean dibuat oleh Adjie Kurniawan dan dibagikan gratis. Kalau bermanfaat, [traktir kopi lewat Saweria](https://saweria.co/adjiedotapk) (QRIS, GoPay, OVO, DANA, LinkAja).

Lisensi MIT · Keluarga: [Djie Shell](https://github.com/masadjie/djie-shell)
