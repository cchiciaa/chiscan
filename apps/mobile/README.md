# ChiScan Mobile

Aplikasi Flutter untuk Smart Split Bill. Aplikasi mendukung pembuatan sesi
tagihan, penyimpanan lokal, state management Riverpod, dan boundary integrasi
REST API.

## Menjalankan

Pastikan Flutter SDK tersedia, lalu dari folder ini jalankan:

```text
flutter pub get
flutter test
flutter run
```

Tanpa backend, aplikasi menggunakan repository lokal berbasis
`shared_preferences`. Integrasi API menggunakan base URL default
`http://localhost:3000/api` dan dapat dikonfigurasi melalui konstruktor
`BillSessionApiClient`.

## CI P11

Push ke branch `v1.0_dev` menjalankan seluruh test lima kali. Suite saat ini
memiliki 41 test, sehingga CI menjalankan 205 eksekusi test. Jika salah satu
test gagal, workflow berhenti sebelum build APK dan publish GitHub prerelease.
Jika semuanya lulus, APK dibangun dan dipublikasikan sebagai prerelease untuk
testing.

Untuk bukti progres, buka **Actions** di GitHub, pilih workflow
**Build Android APK (v1.0_dev)** dan run terbaru, lalu ambil screenshot ringkasan
run yang menunjukkan status sukses beserta log kelima putaran test.

## Dokumentasi

- Arsitektur dan batasan proyek: [../../Architecture.md](../../Architecture.md)
- Panduan reviewer P4-P6: [../../panduan-reviewer.md](../../panduan-reviewer.md)
- Peta state management: [docs/STATE_MANAGEMENT.md](docs/STATE_MANAGEMENT.md)
