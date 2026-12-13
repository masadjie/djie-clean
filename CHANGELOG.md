# Catatan rilis

## v0.1.4 (13 Desember 2026)

- **Pindai Cerdas**: modul yang dibuka lewat tombol **Tinjau** kini punya tombol **Kembali ke Pindai Cerdas** (juga ⌘[), jadi bisa langsung kembali ke hasil pemindaian tanpa lewat sidebar.
- **Versi terlihat**: nomor versi app kini tampil di bawah nama Djie Clean di sidebar. Klik untuk membuka halaman Tentang.
- **Bahasa**: teks "sampah", "temuan", dan "dipilih" di Pindai Cerdas dan Sampah Sistem sudah diterjemahkan di mode English.

## v0.1.3 (6 Desember 2026)

- **Jalan di latar belakang**: menutup jendela atau menekan ⌘Q tidak lagi menghentikan Djie Clean. Ikon Dock hilang, dan app tetap memantau dari menu bar seperti layanan latar belakang. Untuk keluar sepenuhnya, pilih **Keluar dari Djie Clean** di pengaturan menu bar.
- **Ikon menu bar baru**: logo "D" dengan kilau, menyesuaikan menu bar terang dan gelap.
- **Mulai saat login**: Djie Clean langsung masuk ke menu bar tanpa membuka jendela.

## v0.1.2 (6 Desember 2026)

- **Lampiran Chat**: Status WhatsApp (story) dan cache WhatsApp sekarang tampil sebagai grup sendiri di urutan paling atas, jadi gampang dipilih dan dilegakan. Cache WhatsApp sebelumnya belum ikut terpindai (di Mac pengujian: 2 GB lebih).
- **Pembaruan Aplikasi**: label sumber "Situs pembuat" kini ikut diterjemahkan di mode English.

## v0.1.1 (5 Desember 2026)

- **Speedtest**: angka unduh & unggah sekarang bergerak live selama pengujian, lengkap dengan jarum, busur, dan grafik kecepatan. Ada label tahap (menghubungkan, unduh, unggah, selesai).
- **Pembersihan Cloud**: pemindaian iCloud jauh lebih cepat (34 ribu file: dari ±30 detik jadi ±2 detik), ada progres, dan hasilnya menjelaskan kalau semua file sudah hanya di cloud.
- **Monitor**: jauh lebih ringan (CPU ±28% → ±2%). Kartu spesifikasi tidak lagi digambar ulang tiap 2 detik, dan daftar "Paling berat" tidak bertumpuk saat urutannya berubah.
- **Bahasa**: teks yang masih berbahasa Indonesia di mode English (menu bar, Monitor, Peta Ruang) sudah diterjemahkan.

## v0.1.0 — rilis pertama (5 Desember 2026)

Djie Clean versi pertama untuk macOS 14 Sonoma ke atas (Apple Silicon & Intel), dalam Bahasa Indonesia & English.

- **Pindai Cerdas**: lima kartu (pembersihan, keamanan, Tempat Sampah, aplikasi, file) dipindai dan dijalankan sekali klik.
- **Pembersihan**: Sampah Sistem, Deep Clean (cache browser & aplikasi, backup iPhone lama, sisa Xcode, `node_modules` lama, installer terlupa), Lampiran Chat (media WhatsApp, Telegram, Pesan, Signal, rekaman Zoom per chat), Pembersihan Cloud (hapus salinan lokal iCloud/Google Drive/OneDrive/Dropbox), Tempat Sampah.
- **File**: Peta Ruang (peta gelembung), File Besar & Lama, File Duplikat, Foto Mirip, Penghapus Permanen.
- **Keamanan**: Perlindungan Malware (adware & malware Mac yang dikenal, app & agen tak resmi, profil, ekstensi browser, status Gatekeeper/SIP/Firewall/FileVault/XProtect) dan Privasi (riwayat & cookie browser, item terbaru, Wi-Fi lama).
- **Aplikasi**: Uninstaller (banyak app sekaligus, sampai sisa filenya), Pembaruan Aplikasi (App Store, Sparkle, Homebrew), Startup & Agen.
- **Optimasi & jaringan**: Perawatan (DNS, RAM, Spotlight, Time Machine, Homebrew, Docker, dll.), Scan Jaringan, Speedtest, Password Wi-Fi.
- **Menu bar**: Kesehatan Mac, disk, memori, CPU, jaringan, baterai, app terberat (keluar paksa), peringatan kesehatan, jalan saat login.
- Semua yang dibersihkan masuk Trash dulu; tugas admin memakai kotak password bawaan macOS.
