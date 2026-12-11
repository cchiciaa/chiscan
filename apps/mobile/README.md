# ChiScan Mobile

Aplikasi Flutter untuk Smart Split Bill. Aplikasi mendukung pembuatan sesi
tagihan, penyimpanan lokal, state management Riverpod, dan boundary integrasi
REST API. Form sesi menerima pajak, biaya layanan, dan diskon; layar detail
menyimpan status pembayaran per peserta.

## Menjalankan

Pastikan Flutter SDK tersedia, lalu dari folder ini jalankan:

```text
flutter pub get
flutter test
flutter run
```

Tanpa backend, aplikasi menggunakan repository lokal berbasis
`shared_preferences`. Untuk memakai backend, jalankan dengan
`--dart-define=API_BASE_URL=https://api.example.com/api`; adanya nilai ini
mengaktifkan repository API. Base URL default client API adalah
`http://localhost:3000/api`. Request API memiliki timeout agar kegagalan
koneksi tidak membuat layar menunggu tanpa batas.
Android hanya mengizinkan HTTP cleartext pada build debug; release harus
menggunakan HTTPS.

Repository lokal mengisolasi sesi dan profil berdasarkan `userId` dari akun yang sedang login. Aplikasi dilengkapi layar Login & Registrasi (`LoginScreen`), token sesi bertanda tangan (`TokenService`), header `Authorization: Bearer <token>` untuk mode API, kunci percobaan gagal sementara (*rate limiting*), refresh token, serta tombol Logout. Akun demo bawaan: `nadia@chiscan.app` / `ChiScan123`.

## CI P11

Push atau pull request menjalankan analisis statis, seluruh test dalam lima
putaran (minimal 200 eksekusi), lalu membangun APK debug dan release. Kegagalan
analisis atau test menghentikan workflow sebelum build. GitHub prerelease hanya
dipublikasikan dari push/manual run pada branch `v1.0_dev`, bukan pull request.

Untuk bukti progres, buka **Actions** di GitHub, pilih workflow
**Build Android APK (v1.0_dev)** dan run terbaru, lalu ambil screenshot ringkasan
run yang menunjukkan status sukses beserta log kelima putaran test.

## Dokumentasi

- Arsitektur dan batasan proyek: [../../Architecture.md](../../Architecture.md)
- Panduan reviewer P4-P6: [../../panduan-reviewer.md](../../panduan-reviewer.md)
- Peta state management: [docs/STATE_MANAGEMENT.md](docs/STATE_MANAGEMENT.md)
