# dps — Coolify-Aware Docker Process Viewer

[English](README.md) | **Bahasa Indonesia**

`dps` adalah CLI satu file untuk server Linux yang menjalankan [Coolify](https://coolify.io). Tool ini memetakan setiap container Docker ke nama yang kamu lihat di panel Coolify, dan langsung menunjukkan container mana saja yang bisa dijangkau dari jaringan.

- Satu file, hanya Python 3 standard library — tanpa pip, tanpa dependency.
- Terpasang sebagai command permanen di `/usr/local/bin` (tanpa mengubah `~/.bashrc`).
- Read-only: hanya menjalankan `docker ps` dan `docker inspect`.

## Masalah yang diselesaikan

Coolify memberi nama container berdasarkan UUID resource yang acak:

```text
$ docker ps --format '{{.Names}}'
m8gw4kcs04oo0ckg4g8k8kss-094112837201
x4k8s0wco0kc8g0g4sws0ccc-101523145817
postgresql-ug0ock0wwo4s8w4c
redis-ws8kc0ggc44wg0s4
```

Yang mana API production? Database mana yang ter-publish di `0.0.0.0`? `docker ps` tidak bisa menjawab — informasinya tersembunyi di label container, network settings, dan port binding. `dps` membaca semuanya lalu menampilkan satu tabel yang jelas.

## Contoh output

```text
$ dps
┌─────┬─────────┬────────────────┬──────────────────┬────────────────────────────┬──────────────────────┬──────────────────────────────────┐
│ ST  │ SERVER  │ PROJECT        │ PANEL NAME       │ CONTAINER                  │ NETWORK              │ ACCESS                           │
╞═════╪═════════╪════════════════╪══════════════════╪════════════════════════════╪══════════════════════╪══════════════════════════════════╡
│ UP  │ prod-01 │ acme-prod      │ api-backend      │ m8gw4kcs04oo0ckg4g8k8kss-… │ coolify,net-database │ PRIVATE (proxy)                  │
│ UP  │ prod-01 │ acme-prod      │ postgres-main    │ postgresql-ug0ock0wwo4s8w… │ net-database         │ LOCAL (:5432)                    │
│ UP  │ prod-01 │ acme-prod      │ web-frontend     │ x4k8s0wco0kc8g0g4sws0ccc-… │ coolify              │ PRIVATE (proxy)                  │
├─────┼─────────┼────────────────┼──────────────────┼────────────────────────────┼──────────────────────┼──────────────────────────────────┤
│ RST │ prod-01 │ acme-staging   │ redis-cache      │ redis-ws8kc0ggc44wg0s4     │ coolify              │ EXPOSE (:6379)                   │
├─────┼─────────┼────────────────┼──────────────────┼────────────────────────────┼──────────────────────┼──────────────────────────────────┤
│ UP  │ prod-01 │ internal-tools │ uptime-kuma      │ uptime-kuma-k0sw4og8c8gs   │ k0sw4og8c8gs         │ PRIVATE (proxy)                  │
├─────┼─────────┼────────────────┼──────────────────┼────────────────────────────┼──────────────────────┼──────────────────────────────────┤
│ UP  │ prod-01 │ coolify-sys    │ coolify          │ coolify                    │ coolify              │ EXPOSE (:8000)                   │
│ UP  │ prod-01 │ coolify-sys    │ coolify-sentinel │ coolify-sentinel           │ host                 │ EXPOSE (host-net)                │
│ UP  │ prod-01 │ coolify-sys    │ postgres         │ coolify-db                 │ coolify              │ PRIVATE (internal)               │
│ UP  │ prod-01 │ coolify-sys    │ redis            │ coolify-redis              │ coolify              │ PRIVATE (internal)               │
│ UP  │ prod-01 │ coolify-sys    │ soketi           │ coolify-realtime           │ coolify              │ EXPOSE (:6001,:6002)             │
│ UP  │ prod-01 │ coolify-sys    │ traefik          │ coolify-proxy              │ coolify              │ EXPOSE (:80,:443,:443/udp,:8080) │
└─────┴─────────┴────────────────┴──────────────────┴────────────────────────────┴──────────────────────┴──────────────────────────────────┘
 11 containers | EXPOSE: 5 | LOCAL: 1 | PRIVATE: 5 | host: prod-01
```

Project milik user tampil di atas (urut per project, lalu panel name); container bawaan Coolify dikelompokkan di bawah sebagai `coolify-sys`. Tabel otomatis menyesuaikan lebar terminal; gunakan `-w` untuk melihat nilai lengkap.

## Kolom

| Kolom | Sumber data (nilai pertama yang tidak kosong dipakai) |
| --- | --- |
| `ST` | Status container: `UP` berjalan, `RST` restarting, `OFF` stopped/exited/paused/created |
| `SERVER` | Label `coolify.serverName` → hostname server |
| `PROJECT` | `coolify-sys` untuk container sistem Coolify → label `coolify.projectName` → `com.docker.compose.project` → `-` |
| `PANEL NAME` | Label `coolify.resourceName` → `coolify.serviceName` → `coolify.name` → `com.docker.compose.service` → nama container |
| `CONTAINER` | Nama container Docker asli |
| `NETWORK` | Semua Docker network yang terpasang (dipisah koma), atau `host` untuk host networking |
| `ACCESS` | Status eksposur jaringan, lihat di bawah |

Container sistem Coolify adalah `coolify` dan `coolify-*` (misalnya `coolify-db`, `coolify-redis`, `coolify-proxy`) yang tidak punya label `coolify.projectName`.

## Kolom `ACCESS`

| Nilai | Arti | Bisa diakses dari internet? |
| --- | --- | --- |
| `EXPOSE (host-net)` | Container memakai `network_mode: host`; semua port yang di-listen langsung terbuka di server. | **Ya**, jika aplikasi listen di interface publik |
| `EXPOSE (:port,...)` | Port di-publish ke `0.0.0.0`, `::`, host IP kosong, atau host IP apa pun selain loopback. | **Ya** (kecuali diblokir firewall eksternal) |
| `LOCAL (:port,...)` | Port hanya di-publish ke `127.0.0.1` / `::1`. | Tidak — hanya dari server itu sendiri (atau SSH tunnel) |
| `PRIVATE (proxy)` | Tidak ada port host yang di-publish, tetapi container punya label proxy (`traefik.enable=true`, atau label Caddy). Trafik masuk lewat proxy Coolify (domain/HTTPS). | Hanya lewat proxy |
| `PRIVATE (internal)` | Tidak ada port host dan tidak ada label proxy. Hanya bisa dijangkau container lain di Docker network yang sama. | Tidak |

Catatan:

- Binding IPv4 dan IPv6 untuk port yang sama (`0.0.0.0:80` + `:::80`) digabung menjadi satu entri (`:80`). Port non-TCP diberi akhiran, misalnya `:443/udp`.
- Jika container punya port publik sekaligus port loopback, `EXPOSE` yang dipakai dan hanya port publik yang ditampilkan.
- Untuk container yang berhenti (`-a`), eksposur dihitung dari konfigurasi port binding.

> **Tips keamanan:** Docker mem-publish port lewat aturan iptables miliknya sendiri, sehingga melewati `ufw`. Database yang berstatus `EXPOSE` bisa diakses dari internet walaupun `ufw` bilang sebaliknya. Gunakan `dps expose` untuk audit server dalam hitungan detik.

## Prasyarat

- Linux (distribusi apa pun)
- Docker Engine dengan CLI `docker`
- Python 3.8 atau lebih baru (`python3`), hanya standard library
- Izin mengakses Docker socket (root, `sudo`, atau anggota grup `docker`)
- `curl` atau `wget` untuk installer satu baris

## Instalasi

### Instalasi cepat (satu perintah)

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | bash
```

Yang dilakukan installer:

1. memvalidasi `CMD_NAME` dan mengecek Python 3.8+ (memberi peringatan jika Docker belum ada),
2. mengunduh `bin/dps` lalu memverifikasinya (shebang, marker, cek syntax Python),
3. memasangnya ke `/usr/local/bin/dps` dengan mode `755` — langsung jika root, atau lewat `sudo` jika diperlukan,
4. menolak menimpa file lain dengan nama yang sama yang bukan `dps` (paksa dengan `FORCE=1`).

Jika kamu bukan root dan `sudo` tidak tersedia, installer otomatis memakai `~/.local/bin` dan, hanya jika folder itu belum ada di `PATH`, menambahkan blok kecil bertanda di `~/.bashrc` (akan dihapus lagi oleh uninstaller).

### Instalasi manual

Dari hasil clone:

```bash
git clone https://github.com/alfannite/alias-command-clfy.git
cd alias-command-clfy
./install.sh
```

Atau tanpa installer:

```bash
sudo install -m 755 bin/dps /usr/local/bin/dps
dps --version
```

## Custom nama command

Ingin nama lain (misalnya karena `dps` bentrok dengan tool lain)? Set `CMD_NAME`:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | CMD_NAME=cps bash
```

```bash
# dari hasil clone
CMD_NAME=cps ./install.sh
```

Aturan `CMD_NAME`: huruf, angka, `.`, `_`, `-`; harus diawali huruf atau angka; maksimal 64 karakter; tanpa `/` dan tanpa `..` (path traversal ditolak). Teks help dan output `--version` otomatis memakai nama yang terpasang.

## Cheat sheet penggunaan

| Perintah | Keterangan |
| --- | --- |
| `dps` | Tampilkan semua container yang berjalan |
| `dps <kata> [kata...]` | Filter case-insensitive di seluruh kolom; semua kata harus cocok |
| `dps -a` / `dps --all` | Sertakan container yang berhenti (`OFF`) |
| `dps -w` / `dps --wide` | Mode lebar: kolom tidak pernah dipotong |
| `dps -v` / `dps --version` | Tampilkan versi |
| `dps -h` / `dps --help` | Tampilkan bantuan |

```bash
dps                    # semua yang sedang berjalan
dps expose             # hanya container yang bisa dijangkau dari jaringan
dps net-database       # container yang terhubung ke network "net-database"
dps prod postgres      # baris yang cocok dengan "prod" DAN "postgres"
dps coolify-sys        # hanya container bawaan Coolify
dps "private (proxy)"  # hanya container yang dilayani proxy Coolify
dps -a                 # sertakan container yang berhenti
dps -a off             # hanya container yang berhenti
dps -w                 # lebar penuh, tanpa pemotongan
dps -aw acme           # gabungkan flag dan filter
dps | less -S          # scroll daftar yang panjang
```

Filter mencocokkan potongan teks di kolom mana pun, jadi `dps proxy` juga cocok dengan container bernama `coolify-proxy`. Beri tanda kutip untuk mencocokkan frasa persis.

Warna hanya aktif jika output berupa terminal (TTY) dan dimatikan jika environment variable `NO_COLOR` di-set:

```bash
NO_COLOR=1 dps
```

## Update

Jalankan ulang installer. Instalasi lama akan terdeteksi dan diganti secara atomic:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | bash
```

Jika memakai nama custom, berikan `CMD_NAME` yang sama:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | CMD_NAME=cps bash
```

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/uninstall.sh | bash
```

Tanpa `CMD_NAME`, uninstaller menghapus semua salinan `dps` yang ditemukan di `/usr/local/bin` dan `~/.local/bin` (dengan nama apa pun, dikenali lewat marker internal). Untuk menghapus satu nama tertentu saja:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/uninstall.sh | CMD_NAME=cps bash
```

Dari hasil clone: `./uninstall.sh` (atau `CMD_NAME=cps ./uninstall.sh`).

Yang dibersihkan:

- file executable yang terpasang, memakai `sudo` hanya jika diperlukan;
- blok `PATH` bertanda di `~/.bashrc`, `~/.bash_aliases`, `~/.zshrc`, `~/.profile` (hanya ada setelah instalasi fallback ke `~/.local/bin`);
- tidak ada yang lain — file yang tidak dikenali sebagai `dps` tidak pernah dihapus (kecuali `CMD_NAME` dan `FORCE=1` di-set). Alias yang ditulis manual hanya dilaporkan, tidak dihapus.

Uninstall manual:

```bash
sudo rm -f /usr/local/bin/dps
```

## Troubleshooting

| Pesan | Solusi |
| --- | --- |
| `Docker CLI not found in PATH` | Install Docker Engine. |
| `Docker daemon is not running or unreachable` | `sudo systemctl start docker` |
| `Permission denied while accessing the Docker socket` | Jalankan `sudo dps`, atau `sudo usermod -aG docker "$USER"` lalu login ulang. |
| `No running containers found` | Tidak ada container yang berjalan; coba `dps -a`. |
| Baris tabel terpotong ke bawah (wrap) | Terminal terlalu sempit; perlebar atau gunakan `less -S`. |

## Lisensi

[MIT](LICENSE)
