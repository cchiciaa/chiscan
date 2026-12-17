# Arsitektur Smart Split Bill (ChiScan)

## Tujuan

ChiScan adalah aplikasi Flutter berbahasa Indonesia untuk membuat sesi split bill,
mengelola participant, item pesanan, pajak, biaya layanan, diskon, serta profil
pembayar utama secara lokal maupun melalui integrasi REST API. Mata uang yang
didukung adalah Rupiah (IDR).

## Struktur Proyek

```text
apps/mobile/
├── lib/
│   ├── main.dart
│   ├── app.dart
│   ├── config/
│   │   └── api_config.dart
│   ├── models/
│   │   ├── auth_models.dart
│   │   ├── bill_session.dart
│   │   └── user_profile.dart
│   ├── providers/
│   │   ├── advanced_features_provider.dart
│   │   ├── auth_provider.dart
│   │   ├── bill_session_provider.dart
│   │   └── profile_provider.dart
│   ├── repositories/
│   │   ├── auth_repository.dart
│   │   ├── bill_session_repository.dart
│   │   └── profile_repository.dart
│   ├── routes/
│   │   └── app_routes.dart
│   ├── screens/
│   │   ├── dashboard_screen.dart
│   │   ├── create_session_screen.dart
│   │   ├── login_screen.dart
│   │   ├── session_detail_screen.dart
│   │   └── profile_screen.dart
│   ├── services/
│   │   ├── app_logger.dart
│   │   ├── auth_api_client.dart
│   │   ├── bill_session_api_client.dart
│   │   ├── camera_scan_service.dart
│   │   ├── location_service.dart
│   │   ├── notification_service.dart
│   │   └── token_service.dart
│   ├── utils/
│   │   ├── currency_formatter.dart
│   │   └── ui_feedback.dart
│   ├── validators/
│   │   ├── auth_validator.dart
│   │   ├── bill_session_validator.dart
│   │   └── profile_validator.dart
│   └── widgets/
│       ├── adaptive_container.dart
│       └── profile_form.dart
└── test/
    ├── unit/
    ├── widget/
    └── widget_test.dart
```

## Pembagian Tanggung Jawab

- **Screen** merender UI, menerima input, dan memicu aksi pengguna.
- **Widget** menyediakan komponen UI reusable seperti `AdaptiveContainer` dan
  `ProfileForm`.
- **Provider** mengelola state asynchronous dengan Riverpod, termasuk loading,
  error, retry, submit, dan pencegahan double-tap.
- **Repository** menjadi kontrak akses data. Implementasi lokal memakai
  `shared_preferences` (terisolasi per `userId`), implementasi API memakai
  `BillSessionApiClient` dan `http`, dan implementasi in-memory digunakan untuk
  test.
- **Service** menangani batas integrasi HTTP (`AuthApiClient`,
  `BillSessionApiClient`), keamanan token & password hashing (`TokenService`),
  runtime logging dengan redaksi sensitif (`AppLogger`), serta adapter layanan
  perangkat (`CameraScanService`, `LocationService`, `NotificationService`).
- **Model** memvalidasi data (`BillSession`, `UserProfile`), menghitung pembagian
  tagihan proporsional, serta menyediakan serialisasi JSON.
- **Validator** berisi aturan validasi form sesi dan profil.
- **Utils** menyediakan helper umpan balik UI (`UiFeedback`) dan pemformatan
  Rupiah/persentase (`currency_formatter.dart`) secara terpusat.
- **Routes** memusatkan rute dashboard, form sesi, detail sesi, dan profil.

## Alur Data

```mermaid
flowchart LR
  UI[Screen] --> Provider[Riverpod Provider]
  Provider --> Repository[Repository]
  Repository --> Local[(shared_preferences)]
  Repository --> Api[HTTP API Client]
  Api --> Backend[REST API]
  Provider --> UI
```

Tanpa `API_BASE_URL`, aplikasi memakai repository lokal berbasis
`shared_preferences`, sehingga dapat dijalankan tanpa backend. Menambahkan
`--dart-define=API_BASE_URL=https://api.example.com/api` mengaktifkan repository
API. Base URL default client API adalah `http://localhost:3000/api`.

## Fitur yang Dicakup

1. **P4 State Management**: dashboard dan profil memiliki loading, success,
   empty, error, retry, serta form dengan validasi dan anti double-tap.
2. **P5 Local Data & Persistence**: sesi dan profil disimpan secara lokal
   dengan `shared_preferences` (terisolasi per `userId`) dan mendukung CRUD.
3. **P6 API & Vertical Slice**: API client menyediakan GET, POST, PUT, dan
   DELETE untuk `/api/sessions` serta GET/PUT `/api/profile`, lengkap dengan
   timeout dan penanganan error.
4. **P7 MVP & Batas Layanan Perangkat**: navigasi dashboard–form–detail–profil,
   alokasi item per peserta (pribadi/patungan), bagi rata cepat tanpa rincian item,
   kalkulasi proporsional pajak/layanan/diskon (nominal Rp maupun persentase %),
   ringkasan perhitungan live, info rekening transfer host otomatis di detail dan
   pesan pengingat WA, status pembayaran per peserta + tandai semua lunas,
   pencarian & filter sesi, serta penampil log runtime di profil. Adapter
   kamera/lokasi/notifikasi disiapkan di layer `services/`.
5. **P8 UI & UX Quality**:
   - **01 Layout Adaptif**: `AdaptiveContainer` memastikan tampilan proporsional
     pada layar ponsel sempit (320px) maupun tablet/desktop lebar (1024px+).
   - **02 Keyboard-Safe UI**: `ListView` dengan `keyboardDismissBehavior: onDrag`,
     `scrollPadding: 140`, `TextInputAction.next/done`, dan penutup keyboard
     otomatis saat area luar ditekan.
   - **03 Aksesibilitas Dasar (A11y)**: pemanfaatan `Semantics` label, target
     sentuh nyaman (min 48dp), dan teks bantuan/hint pada form.
   - **04 Feedback Aksi**: status visual instan saat aksi berlangsung melalui
     `UiFeedback`, spinner simpan anti double-tap, dialog konfirmasi hapus, dan
     pull-to-refresh.
6. **P9 Refactor & Pemisahan Tanggung Jawab**: pemisahan `ProfileForm`,
   `profile_validator.dart`, `profile_repository.dart`, `UiFeedback`, serta
   helper kalkulasi dan parsing terpusat tanpa duplikasi kode.
7. **P10–P11 Logging & CI/CD**: `AppLogger` mencatat startup dan error runtime,
   disertai GitHub Actions workflow `.github/workflows/build-apk.yml` untuk
   `flutter analyze`, 5 putaran `flutter test`, dan build APK debug/release.

8. **Keamanan, Autentikasi, & Token Sesi**:
   - **Auth Gate, Login/Registrasi, & Masuk Token**: aplikasi membuka layar
     autentikasi (`LoginScreen`) sebelum mengakses dashboard, mendukung akun
     demo (`nadia@chiscan.app` / `ChiScan123`), pendaftaran akun baru, serta
     mode **Masuk Token** (login langsung menggunakan `accessToken` `HS256` yang
     tervalidasi, dilengkapi chip **Buat Token Demo** dan tombol **Salin/Verifikasi
     Token** di kartu Keamanan Profil).
   - **Password Hashing, Umur Token (TTL), & Penegakan Akses**: kata sandi di-hash
     dengan salt acak (`TokenService.hashPassword`) menggunakan `HMAC-SHA256`
     iteratif; `accessToken` `HS256` mendukung pilihan umur token (`1 Menit`,
     `15 Menit`, `24 Jam`) beserta `refreshToken` dan `expiresAt`. Seluruh
     request API wajib menyertakan `Authorization: Bearer <token>` valid (menolak
     token kosong/kedaluwarsa dengan `401`), dan aksi perubahan data di UI
     otomatis dikunci apabila token sudah kedaluwarsa hingga diperbarui.
   - **Proteksi Brute-Force**: 5 percobaan login gagal mengunci sementara akun
     selama 30 detik (`rate_limited`).
   - **Isolasi Data & Redaksi Log**: sesi tagihan dan profil diisolasi per
     `userId`; `AppLogger.sanitize` menyensor token, kata sandi, email, dan
     nomor panjang sebelum disimpan ke log.

## Batasan yang Disengaja

- Backend Node.js/Express dan database MySQL belum berada di repository ini;
  API client autentikasi, profil, dan sesi hanya mendefinisikan boundary
  integrasi dan diuji dengan mock HTTP.
- Adapter kamera, lokasi, dan notifikasi pada `lib/services/` masih berupa
  stub/simulasi dan belum diaktifkan di layar input agar pengguna tidak melihat
  data palsu sebagai hasil pemindaian nyata.
- OCR struk otomatis, payment gateway, multi-currency, dan sinkronisasi
  real-time tidak termasuk versi ini.

## Validasi

Jalankan analisis dan test dari direktori `apps/mobile`:

```text
flutter analyze
flutter test
```

Test unit dan widget mencakup validasi model dan form, kalkulasi proporsional,
boundary HTTP API (sukses, kosong, HTTP 500, JSON rusak, timeout, POST/PUT),
kondisi UI utama, persistence `shared_preferences`, isolasi data per user, serta
kualitas UI/UX.
