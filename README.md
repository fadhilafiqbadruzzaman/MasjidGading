# Masjid Gading (Masjid BGC)

Aplikasi mobile (Android & Web) dan REST API untuk manajemen serta pelayanan digital **Masjid BGC (Bukit Gading Cisoka)**. Frontend dibangun dengan **Flutter & Dart (GetX + Dio)** dan backend menggunakan **Python FastAPI** dengan autentikasi **JWT & Google OAuth 2.0** serta database **MariaDB / MySQL**.

> Dokumentasi kebutuhan terbaru tersedia di folder [`Dokumen/`](Dokumen/):
> - `BRD mobile revisi.pdf` (Business Requirements Document)
> - `PRD mobile revisi.pdf` (Product Requirements Document)

---

## Fitur-Fitur Utama

- **Beranda, Jadwal Salat & Offline-First (`Aplikasi/LayarBeranda.dart`, `Bersama/Komponen/KartuSalatBerikutnya.dart`)**: Kalkulasi waktu salat astronomis metode Kemenag RI untuk wilayah Cisoka (`-6.2640, 106.4240`, UTC+7) dengan hitung mundur real-time, cache lokal (`SharedPreferences`), indikator offline, dan banner unduh APK pada versi web.
- **Autentikasi, Google OAuth & Profil (`Fitur/Autentikasi`, `Fitur/Profil`)**: Registrasi publik (`jamaah`), login email/password, Google Sign-In OAuth 2.0 dengan alur *account linking* (`ACCOUNT_LINK_REQUIRED`), wajib lengkapi profil (HP `08...` & alamat), serta ubah foto avatar.
- **Warta & Pengumuman (`Fitur/Pengumuman`)**: Daftar, detail, dan bookmark offline.
- **Kegiatan & Kajian (`Fitur/Kegiatan`)**: Daftar jadwal, filter favorit offline, pendaftaran peserta (wajib login), dan riwayat kegiatan saya.
- **Donasi Online & Midtrans Snap (`Fitur/Donasi`, `Fitur/Pembayaran`)**: Kampanye infaq dengan progres, nominal preset/bebas (min. Rp 10.000), pembayaran Midtrans Snap (WebView di mobile / tab baru di web), sinkronisasi status (`sync-status`), pembatalan, riwayat donasi, dan invoice PDF.
- **Keuangan Live & Jejak Amanah (`Fitur/Keuangan`, `Fitur/Transparansi`)**: Ringkasan kas *live* dengan filter periode & jenis transaksi, ekspor **PDF (`fpdf2`)** dan **Excel `.xlsx` (`openpyxl`)**, serta transparansi alokasi & realisasi program.
- **Zakat, Qurban & Bansos (`Fitur/ZakatQurbanSosial`)**: Zakat (Fitrah & Kalkulator Maal — 4 tab), Qurban (Paket, Hewan, Distribusi, Kepesertaan — 4 tab), dan Bantuan Sosial / Bansos (2 tab).
- **Lapor Kerusakan & Tugas Marbot (`Fitur/Pemeliharaan`)**: Form laporan kerusakan fasilitas lengkap dengan unggah foto awal (`before`) serta layar pengelolaan tugas pemeliharaan Marbot.
- **Pusat Admin Mobile (`Fitur/Admin`)**: `AdminHubScreen` berisi 10 tab pengelolaan lengkap (*Warta, Kegiatan, Donasi, Bansos, Qurban, Zakat & Salur, Kas & Marbot, Laporan, Pengguna, Activity Log*) khusus peran `super_admin`.

**Peran pengguna:** `jamaah`, `marbot`, dan `super_admin`.

---

## Prasyarat & Versi

| Komponen | Versi / Target | Cara Cek |
| :--- | :--- | :--- |
| **Flutter SDK** | Mengikuti Dart `^3.5.3` | `flutter --version` |
| **Dart SDK** | `^3.5.3` | `dart --version` |
| **Python** | `3.12+` | `python3 --version` / `python --version` |
| **MariaDB / MySQL** | `10.11+` | `mariadb --version` / `mysql --version` |
| **ADB** *(untuk HP Android)* | Termasuk Android Platform Tools | `adb version` |
| **Docker** *(opsional)* | Docker Engine + Compose | `docker compose version` |

---

## Struktur Project Singkat

- `lib/` — Kode sumber Flutter (`Aplikasi/`, `Inti/`, `Bersama/`, `Fitur/`, `main.dart`).
- `BackendFastApi/` — REST API FastAPI (`Aplikasi/Utama.py`, `Aplikasi/Autentikasi.py`, `Aplikasi/BasisData.py`, `Aplikasi/Konfigurasi.py`, `CadanganBasisData.sql`, `requirements.txt`).
- `Dokumen/` — Dokumen BRD & PRD (`BRD mobile revisi.pdf`, `PRD mobile revisi.pdf`).
- `Aset/` — Aset video pembuka dan media.
- `docker-compose.yml` — Konfigurasi stack lengkap (`db`, `api`, `web`).
- `AturBasisData.sh` — Script inisialisasi database lokal di Ubuntu/WSL.

---

## 1. Menjalankan Backend & Database

### Opsi A — Paling Cepat dengan Docker Compose (DB + API + Web)
Jalankan dari root folder project:
```bash
docker compose up -d --build
```
Layanan yang aktif:
- **Flutter Web**: `http://localhost:8088` (termasuk tautan unduh `/MasjidBGC.apk`)
- **Backend FastAPI**: `http://localhost:8000` (Swagger UI: `http://localhost:8000/docs`, port alternatif `8008`)
- **MariaDB**: `127.0.0.1:3308` (DB `masjid_bgc`)

Untuk menghentikan:
```bash
docker compose down
```

### Opsi B — Manual di Lokal (Ubuntu / WSL)
1. Siapkan database MariaDB:
   ```bash
   chmod +x AturBasisData.sh
   ./AturBasisData.sh
   mysql -h 127.0.0.1 -u masjid_user -pmasjid_password_2024 masjid_bgc < BackendFastApi/CadanganBasisData.sql
   ```
2. Setup & jalankan FastAPI:
   ```bash
   cd BackendFastApi
   python3 -m venv .venv
   source .venv/bin/activate
   pip install -r requirements.txt
   cp .env.example .env   # Lewati jika .env sudah ada dan terisi
   uvicorn Aplikasi.Utama:app --host 0.0.0.0 --port 8000 --reload
   ```

### Opsi C — Manual di Lokal (Windows PowerShell)
```powershell
cd BackendFastApi
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
if (!(Test-Path .env)) { Copy-Item .env.example .env }
uvicorn Aplikasi.Utama:app --host 0.0.0.0 --port 8000 --reload
```
*(Pastikan MariaDB sudah aktif dan `DATABASE_URL` di `BackendFastApi/.env` mengarah ke database `masjid_bgc`.)*

---

## 2. Menjalankan di Local Web (Flutter Web)

Pastikan backend FastAPI sudah berjalan di port `8000`, lalu dari root project jalankan:
```bash
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
```
Atau jika menggunakan Microsoft Edge di Windows:
```powershell
flutter run -d edge --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
```
Jika ingin menjalankan lewat server web lokal di port tetap:
```bash
flutter run -d web-server --web-port=8088 --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
```
Lalu buka `http://localhost:8088` di browser.

---

## 3. Menjalankan di Mobile Android (HP Fisik dengan `adb connect`)

### A. Persiapan di HP Android
1. Aktifkan **Opsi Pengembang (Developer Options)**: *Pengaturan → Tentang Ponsel → Ketuk Nomor Build 7×*.
2. Aktifkan **USB Debugging** dan/atau **Wireless Debugging**.
3. Pastikan HP dan laptop berada di **jaringan Wi-Fi yang sama**.

### B. Koneksi Nirkabel via `adb connect`

#### Cara 1 — Android 11+ (Wireless Debugging tanpa kabel)
1. Buka *Opsi Pengembang → Wireless Debugging → Pair device with pairing code*.
2. Catat **IP:Port pairing** dan **kode pairing**, lalu jalankan:
   ```bash
   adb pair <IP_HP>:<PORT_PAIRING>
   ```
   Masukkan kode pairing saat diminta.
3. Kembali ke halaman utama *Wireless Debugging*, catat **IP:Port utama**, lalu jalankan:
   ```bash
   adb connect <IP_HP>:<PORT_KONEKSI>
   ```
4. Pastikan HP terdeteksi:
   ```bash
   adb devices
   flutter devices
   ```

#### Cara 2 — Android 10 ke bawah (atau lewat kabel dulu)
1. Colokkan HP ke laptop dengan kabel USB, lalu pastikan terdeteksi:
   ```bash
   adb devices
   ```
2. Aktifkan mode TCP/IP di port `5555`:
   ```bash
   adb tcpip 5555
   ```
3. Cabut kabel USB, cek IP HP di pengaturan Wi-Fi, lalu hubungkan:
   ```bash
   adb connect <IP_HP>:5555
   ```

### C. Cek IP Laptop & Jalankan Aplikasi di HP
Cek IP LAN laptop agar HP bisa mengakses backend FastAPI:
- **Windows PowerShell/CMD**: `ipconfig` *(lihat `IPv4 Address` di adapter Wi-Fi)*
- **Linux/WSL**: `hostname -I`

Kemudian jalankan Flutter ke HP yang sudah tersambung:
```bash
flutter pub get
flutter run -d <DEVICE_ID> --dart-define=API_BASE_URL=http://<IP_LAPTOP>:8000/api
```
Contoh jika IP laptop `192.168.100.10` dan device dari `adb devices` adalah `192.168.100.25:5555`:
```bash
flutter run -d 192.168.100.25:5555 --dart-define=API_BASE_URL=http://192.168.100.10:8000/api
```

> **Tips Alternatif (tanpa pusing IP LAN / Firewall):**
> Jika HP sudah tersambung via `adb`, jalankan port forwarding:
> ```bash
> adb reverse tcp:8000 tcp:8000
> ```
> Lalu cukup jalankan dengan `127.0.0.1`:
> ```bash
> flutter run -d <DEVICE_ID> --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
> ```

### D. Menjalankan di Emulator Android
Emulator Android mengakses `localhost` laptop melalui alamat khusus `10.0.2.2`:
```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
```

### E. Build File APK Android (Opsional)
```bash
flutter build apk --debug --dart-define=API_BASE_URL=http://<IP_LAPTOP>:8000/api
```
Hasil APK berada di `build/app/outputs/flutter-apk/app-debug.apk`.

---

## Troubleshooting Singkat

- **`adb connect` gagal / `offline`**: Pastikan HP & laptop satu Wi-Fi, lalu jalankan:
  ```bash
  adb kill-server
  adb start-server
  adb connect <IP_HP>:<PORT>
  ```
- **HP gagal koneksi ke API (`Connection refused` / `Timeout`)**:
  - Pastikan backend FastAPI dijalankan dengan `--host 0.0.0.0 --port 8000` (bukan `127.0.0.1`).
  - Izinkan port `8000` di Windows Defender Firewall, atau gunakan trik `adb reverse tcp:8000 tcp:8000`.
  - Tes akses dari browser HP ke `http://<IP_LAPTOP>:8000/docs`.
- **Login Google di Android/Web**: Pastikan `GOOGLE_CLIENT_ID` di `BackendFastApi/.env` dan `--dart-define=GOOGLE_WEB_CLIENT_ID=...` sesuai konfigurasi Google Cloud Console.
- **Pembayaran Midtrans**: Saat ini menggunakan **Midtrans Sandbox** (`app.sandbox.midtrans.com`).

---

## Menjalankan Pengujian

```bash
# Test Backend FastAPI
cd BackendFastApi
python3 UjiApi.py

# Test Widget & Unit Flutter
flutter test test/UjiWidget.dart
```

---

## Konfigurasi `API_BASE_URL`

Base URL default diatur di [`lib/Inti/Konstanta/KonstantaApi.dart`](lib/Inti/Konstanta/KonstantaApi.dart) dan dapat selalu ditimpa saat `flutter run` / `flutter build` dengan `--dart-define=API_BASE_URL=...`:

| Target | `API_BASE_URL` |
| :--- | :--- |
| **Flutter Web (lokal)** | `http://127.0.0.1:8000/api` |
| **Emulator Android** | `http://10.0.2.2:8000/api` |
| **HP Fisik (via IP LAN)** | `http://<IP_LAPTOP>:8000/api` |
| **HP Fisik (via `adb reverse`)** | `http://127.0.0.1:8000/api` |
