Kamu adalah Senior DevOps Engineer dan Technical Writer. Buatkan sebuah repository GitHub yang lengkap, rapi, ringan, dan siap pakai untuk tool CLI bernama `dps` (Coolify-Aware Docker Process Viewer) — sebuah command/alias permanen di terminal Linux untuk memetakan container Docker di server Coolify agar mudah dibaca, lengkap dengan nama panel, project, server, network, dan status eksposur jaringannya.

Gunakan placeholder `<GITHUB_USER>/<NAMA_REPO>` untuk URL repository di seluruh dokumentasi dan script installer.

### 1. Struktur Repository yang Harus Dibuat
Buat file-file berikut dengan kode dan dokumentasi yang siap langsung digunakan:
- `bin/dps` — Script executable utama berbasis Python 3 (HANYA standard library, tanpa dependency pihak ketiga).
- `install.sh` — Script installer satu baris (mendukung instalasi ke `/usr/local/bin/dps`, mendukung custom nama command/alias lewat env `CMD_NAME`, dan otomatis mendeteksi root/sudo).
- `uninstall.sh` — Script untuk menghapus tool dengan bersih tanpa menyisakan sampah di `~/.bashrc`.
- `README.md` — Dokumentasi lengkap dalam Bahasa Inggris (dengan tautan switch bahasa ke `README.id.md` di bagian paling atas).
- `README.id.md` — Dokumentasi lengkap dalam Bahasa Indonesia (dengan tautan switch bahasa ke `README.md` di bagian paling atas).
- `LICENSE` — Lisensi MIT.

### 2. Spesifikasi Teknis `bin/dps`
- **Kompatibilitas:** Python 3.8+, menggunakan `docker ps` dan `docker inspect` (parsing JSON penuh agar anti-error terhadap spasi atau karakter khusus).
- **Kolom Tabel:**
  1. `ST` — Status container (`UP`, `RST`, `OFF`).
  2. `SERVER` — Diambil dari label `coolify.serverName`, fallback ke hostname server.
  3. `PROJECT` — Diambil dari `coolify.projectName`, fallback ke `com.docker.compose.project`, atau `coolify-sys` untuk container sistem Coolify.
  4. `PANEL NAME` — Diambil dari `coolify.resourceName`, fallback ke `coolify.serviceName`, `coolify.name`, `com.docker.compose.service`, atau nama container.
  5. `CONTAINER` — Nama container Docker asli.
  6. `NETWORK` — Daftar semua Docker network yang terpasang (atau `host` jika memakai host network).
  7. `ACCESS` — Deteksi otomatis visibilitas jaringan:
     - `EXPOSE (host-net)` — jika `NetworkMode == "host"`.
     - `EXPOSE (:port,...)` — jika port di-bind ke `0.0.0.0`, `::`, atau host IP publik/kosong.
     - `LOCAL (:port,...)` — jika port hanya di-bind ke `127.0.0.1` atau `::1`.
     - `PRIVATE (proxy)` — jika tidak ada port host yang terbuka dan label `traefik.enable=true`.
     - `PRIVATE (internal)` — jika terisolasi penuh di jaringan internal Docker.
- **Pengurutan & Tampilan:**
  - Urutkan project aplikasi user di atas (per Project lalu Panel Name), dan kelompokkan container sistem Coolify di bagian bawah.
  - Tabel menggunakan box-drawing yang rapi dan otomatis menyesuaikan lebar terminal (`shutil.get_terminal_size`).
  - Warna ANSI hanya aktif jika output berupa TTY dan menghormati environment variable `NO_COLOR`.
  - Tampilkan ringkasan footer: total container, jumlah EXPOSE, LOCAL, PRIVATE, dan hostname.
- **Opsi CLI:**
  - `dps` — Tampilkan semua container yang berjalan.
  - `dps <kata1> [kata2...]` — Filter multi-kata secara case-insensitive di seluruh kolom (contoh: `dps expose`, `dps net-database`, `dps prod postgres`).
  - `dps -a` / `--all` — Sertakan container yang sedang berhenti (`OFF`).
  - `dps -w` / `--wide` — Mode lebar tanpa pemotongan teks kolom.
  - `dps -v` / `--version` dan `dps -h` / `--help`.

### 3. Standar Dokumentasi Markdown (`README.md` & `README.id.md`)
- Gaya penulisan bersih, langsung ke inti, mudah dibaca sysadmin, tanpa basa-basi berlebihan.
- Wajib memuat:
  1. Deskripsi singkat masalah yang diselesaikan (nama container acak Coolify vs tampilan panel).
  2. Contoh tampilan output tabel yang realistis di dalam code block.
  3. Penjelasan arti setiap status di kolom `ACCESS` (`EXPOSE`, `LOCAL`, `PRIVATE (proxy)`, `PRIVATE (internal)`).
  4. Cara instalasi cepat (1 perintah `curl`) dan instalasi manual.
  5. Cara menggunakan custom alias/nama command jika user ingin mengganti `dps` ke nama lain.
  6. Cheat sheet contoh penggunaan (`dps`, filter, `-a`, `-w`).
  7. Cara update dan cara uninstall bersih.
  8. Prasyarat sistem (Linux, Docker, Python 3).
- Pastikan isi teknis, contoh perintah, dan struktur antara `README.md` dan `README.id.md` 100% sinkron.

### 4. Wajib Lakukan Audit & Pengecekan Ulang Sebelum Finalisasi
Sebelum memberikan jawaban akhir, lakukan review menyeluruh terhadap semua kode dan dokumentasi yang kamu buat:
1. **Audit Kode Python (`bin/dps`):**
   - Pastikan tidak ada syntax error, typo nama key JSON `docker inspect`, atau crash jika `Labels`, `Networks`, atau `Ports` bernilai `null`/kosong.
   - Pastikan port duplikat akibat binding IPv4 + IPv6 (`0.0.0.0:80` dan `:::80`) digabung rapi tanpa duplikasi.
   - Pastikan handling error jelas jika Docker belum terpasang, service Docker mati, user tidak punya izin akses socket Docker, atau belum ada container yang berjalan.
   - Pastikan pemotongan kolom tidak pernah menghasilkan panjang negatif di terminal sempit.
2. **Audit Script Shell (`install.sh` & `uninstall.sh`):**
   - Wajib menggunakan `set -euo pipefail`.
   - Cek validitas path `/usr/local/bin`, izin eksekusi `chmod 755`, penanganan `sudo` vs `root`, dan validasi input `CMD_NAME` agar aman dari path traversal.
3. **Audit Markdown:**
   - Verifikasi semua blok kode punya bahasa syntax highlighting yang tepat (`bash`, `text`), tidak ada tautan rusak antara `README.md` dan `README.id.md`, serta seluruh flag CLI di dokumentasi 100% cocok dengan implementasi di `bin/dps`.

Sertakan ringkasan singkat hasil audit yang sudah kamu cek di bagian akhir responsmu.