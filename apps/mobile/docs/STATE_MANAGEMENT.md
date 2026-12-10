# Panduan Reviewer State Management

## Peta Kode

| Layer | Lokasi | Tanggung jawab |
|---|---|---|
| Config | `apps/mobile/lib/config/api_config.dart` | Konfigurasi `API_BASE_URL`, mode API/lokal, dan timeout HTTP |
| Screen | `apps/mobile/lib/screens/` | Merender state dan menerima input pengguna |
| Widget | `apps/mobile/lib/widgets/` | Komponen UI reusable (`AdaptiveContainer`, `ProfileForm`) |
| Model | `apps/mobile/lib/models/` | Model immutable `BillSession` dan `UserProfile` |
| Repository | `apps/mobile/lib/repositories/` | Kontrak akses data, local persistence (`shared_preferences`), API, dan in-memory |
| Validator | `apps/mobile/lib/validators/` | Aturan validasi form sesi dan profil |
| State management | `apps/mobile/lib/providers/` | `AsyncNotifier` untuk fetch, retry, submit, update profil, dan guard double-tap |
| Service | `apps/mobile/lib/services/` | HTTP API client, `AppLogger`, dan adapter layanan perangkat |
| Utils | `apps/mobile/lib/utils/ui_feedback.dart` | Helper SnackBar terpusat untuk status sukses, error, dan loading |

## Alur Fitur

```mermaid
flowchart TD
  A[Dashboard dibuka] --> B[BillSessionsNotifier.build]
  B --> C{Hasil repository}
  C -->|loading| D[Spinner]
  C -->|data kosong| E[Empty state]
  C -->|data| F[Daftar sesi]
  C -->|error| G[Error + Coba Lagi]
  G --> B

  H[Form sesi baru] --> I[Validasi field]
  I -->|invalid| J[Pesan validasi]
  I -->|valid| K[CreateSessionNotifier.submit]
  K --> L{Sedang submit?}
  L -->|ya| M[Tombol disabled + spinner]
  L -->|tidak| N[Repository create/update]
  N --> O[Invalidate dashboard]
```

## Bukti Kondisi

| Kondisi | Widget test (`apps/mobile/test/widget/bill_session_test.dart`) | Dokumentasi screenshot |
|---|---|---|
| Initial loading | `menampilkan initial loading` | [01_dashboard.png](../screenshots/01_dashboard.png) |
| Data berhasil dimuat | `menampilkan data berhasil dimuat` | [01_dashboard.png](../screenshots/01_dashboard.png) |
| Empty state | `menampilkan empty state` | Terverifikasi oleh widget test |
| Error + retry | `menampilkan error dan retry berhasil` | Terverifikasi oleh widget test |
| Validasi input | `menampilkan validasi input form` | [02_create_session.png](../screenshots/02_create_session.png) |
| Loading submit | `menampilkan loading submit dan mencegah double tap` | [02_create_session.png](../screenshots/02_create_session.png) |

> Catatan: Screenshot pada `apps/mobile/screenshots/` diambil saat demonstrasi layar utama (`01_dashboard.png`, `02_create_session.png`, `03_session_detail.png`, `04_profile.png`).

## Prompt AI yang Dipakai

1. Aturan proyek: baca `Architecture.md`, gunakan Bahasa Indonesia, Riverpod, pemisahan screen/repository/validator/provider, dan jangan menambahkan komentar yang tidak perlu.
2. Analisis tanpa mengubah kode: petakan kondisi UI dan titik state management yang dibutuhkan.
3. Fondasi repository: buat struktur `apps/mobile`, model immutable, repository interface, dan konfigurasi Riverpod.
4. Fitur dashboard: implementasikan `AsyncNotifier` untuk loading, data, empty, error, dan retry.
5. Fitur form: implementasikan validasi input, submit async, loading, serta pencegahan double tap pada UI dan notifier.
6. Widget test: tulis test untuk enam kondisi utama dengan fake repository yang deterministik.
7. Review AI: cari race condition, state loading yang hilang, retry yang tidak memanggil ulang repository, dan test yang tidak membuktikan perilaku.
8. Dokumentasi: isi peta kode, alur, bukti test, dan catatan pemeriksaan manual.

## Titik yang Saya Periksa dan Perbaiki

- Memastikan `CreateSessionNotifier.submit` mengembalikan lebih awal saat `state.isLoading`, sehingga pemanggilan kedua tidak membuat sesi kedua.
- Memastikan tombol form ikut disabled saat notifier loading, sehingga UI dan guard notifier konsisten.
- Memastikan retry mengubah state ke `AsyncLoading` sebelum menjalankan fetch ulang.
- Memastikan error submit tetap berada pada state notifier dan ditampilkan sebagai pesan Bahasa Indonesia pada form yang sedang disubmit.
- Memastikan test retry mengubah fake repository dari gagal menjadi berhasil, sehingga test memeriksa fetch ulang nyata.
- Mengganti default repository saat tanpa `API_BASE_URL` ke `LocalBillSessionRepository` dan `LocalProfileRepository` agar aplikasi langsung dapat dipakai tanpa backend berjalan.
- Memastikan fitur kamera/GPS pada form tidak menampilkan data simulasi palsu dan menjelaskan input manual secara jujur.

## Status Verifikasi

`flutter analyze` dan `flutter test` telah dijalankan dan seluruh unit test serta widget test lulus.
