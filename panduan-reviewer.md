# Panduan Reviewer: P4 – P12 (ChiScan Mobile)

Dokumen ini disusun untuk memudahkan reviewer/dosen dalam memeriksa dan menguji implementasi milestone proyek **ChiScan (Smart Split Bill)**:
- **P4**: State Management (Riverpod, Form, Validasi, 6 Kondisi UI, Anti Double-Tap)
- **P5**: Local Data & Persistence (`shared_preferences`, Data Model, CRUD, Persistence Test)
- **P6**: Integrasi API & Vertical Slice (REST API, Timeout & Error Handling, Unit Test)
- **P7**: MVP Lengkap & Boundary Layanan Perangkat (Navigasi Full Flow, Kalkulasi Proporsional, Status Pembayaran, Salin WA, Adapter Kamera/Lokasi/Notifikasi)
- **P8**: Kualitas UI/UX & Aksesibilitas (Layout Adaptif, Keyboard-Safe UI, A11y, Feedback Aksi)
- **P9**: Refactor & Pemisahan Tanggung Jawab (Zero Code Duplication, SRP)
- **P10–P11**: Runtime Logging (`AppLogger`), Build APK, & CI 5 Putaran Test (`v1.0_dev`)
- **P12**: Identifikasi Risiko Keamanan (Penyimpanan Lokal, Log, dan Transport)

---

## 1. Peta Posisi Kode (Code Structure)

Sistem dibangun dengan arsitektur bersih yang memisahkan tanggung jawab (*Separation of Concerns*):

| Layer | File / Lokasi | Tanggung Jawab & Implementasi |
|---|---|---|
| **Konfigurasi** | [`api_config.dart`](apps/mobile/lib/config/api_config.dart) | Mengatur `API_BASE_URL` via `--dart-define`, penentuan mode lokal vs API (`ApiConfig.useApi`), dan `requestTimeout`. |
| **Data Model & Entity** | [`auth_models.dart`](apps/mobile/lib/models/auth_models.dart)<br>[`bill_session.dart`](apps/mobile/lib/models/bill_session.dart)<br>[`user_profile.dart`](apps/mobile/lib/models/user_profile.dart) | Model immutable `AuthUser`, `AuthSession` (`maskedToken`, `isExpiredAt`), `BillSession`, dan `UserProfile` dengan `toJson()`, `fromJson()`, serta kalkulasi proporsional `BillSession.calculateShares()`. |
| **API Client (REST Service)** | [`auth_api_client.dart`](apps/mobile/lib/services/auth_api_client.dart)<br>[`bill_session_api_client.dart`](apps/mobile/lib/services/bill_session_api_client.dart) | **P6 & Keamanan API:** Service HTTP `/api/auth/*` dan `/api/sessions` yang otomatis menyertakan header `Authorization: Bearer <token>`, `withApiTimeout`, dan `ApiException`. |
| **Token, Logging, & Device Adapters** | [`token_service.dart`](apps/mobile/lib/services/token_service.dart)<br>[`app_logger.dart`](apps/mobile/lib/services/app_logger.dart)<br>[`camera_scan_service.dart`](apps/mobile/lib/services/camera_scan_service.dart)<br>[`location_service.dart`](apps/mobile/lib/services/location_service.dart)<br>[`notification_service.dart`](apps/mobile/lib/services/notification_service.dart) | **Keamanan, P10, & P7:** `TokenService` menangani salt acak, hashing sandi `HMAC-SHA256`, penandatanganan & verifikasi `accessToken` (`HS256`), serta `refreshToken`. `AppLogger` mencatat startup & error dengan redaksi otomatis token/password/email/nomor panjang. |
| **Repository Layer** | [`auth_repository.dart`](apps/mobile/lib/repositories/auth_repository.dart)<br>[`bill_session_repository.dart`](apps/mobile/lib/repositories/bill_session_repository.dart)<br>[`profile_repository.dart`](apps/mobile/lib/repositories/profile_repository.dart) | Kontrak akses data:<br>1. `Api*Repository`: Memanggil backend REST API dengan Bearer token.<br>2. `Local*Repository`: Menyimpan akun/sesi/profil via `shared_preferences` terisolasi per `userId` dengan proteksi *rate-limiting* login.<br>3. `InMemory*Repository`: Untuk test/mock. |
| **State Management (Riverpod)** | [`auth_provider.dart`](apps/mobile/lib/providers/auth_provider.dart)<br>[`bill_session_provider.dart`](apps/mobile/lib/providers/bill_session_provider.dart)<br>[`profile_provider.dart`](apps/mobile/lib/providers/profile_provider.dart)<br>[`advanced_features_provider.dart`](apps/mobile/lib/providers/advanced_features_provider.dart) | **P4 & Auth Gate:** Mengelola status sesi login (`AuthNotifier`), memilih repository lokal/API sesuai `API_BASE_URL`, dan mengisolasi data per pengguna. |
| **Validator** | [`auth_validator.dart`](apps/mobile/lib/validators/auth_validator.dart)<br>[`bill_session_validator.dart`](apps/mobile/lib/validators/bill_session_validator.dart)<br>[`profile_validator.dart`](apps/mobile/lib/validators/profile_validator.dart) | Aturan validasi form autentikasi (nama, email, kekuatan sandi, konfirmasi), sesi, dan profil. |
| **Routes & Utils** | [`app_routes.dart`](apps/mobile/lib/routes/app_routes.dart)<br>[`ui_feedback.dart`](apps/mobile/lib/utils/ui_feedback.dart)<br>[`currency_formatter.dart`](apps/mobile/lib/utils/currency_formatter.dart) | Pemusatan rute navigasi, helper SnackBar `UiFeedback`, serta format Rupiah (`formatRupiah`) dan persentase (`formatBasisPointsPercentage`). |
| **UI Screens & Widgets** | [`login_screen.dart`](apps/mobile/lib/screens/login_screen.dart)<br>[`dashboard_screen.dart`](apps/mobile/lib/screens/dashboard_screen.dart)<br>[`create_session_screen.dart`](apps/mobile/lib/screens/create_session_screen.dart)<br>[`session_detail_screen.dart`](apps/mobile/lib/screens/session_detail_screen.dart)<br>[`profile_screen.dart`](apps/mobile/lib/screens/profile_screen.dart)<br>[`profile_form.dart`](apps/mobile/lib/widgets/profile_form.dart)<br>[`adaptive_container.dart`](apps/mobile/lib/widgets/adaptive_container.dart) | Auth Gate + layar Login/Daftar/Masuk Token, dashboard & detail MVP lengkap, kartu Keamanan & Sesi Login (Salin/Verifikasi/Perbarui Token & Keluar) di Profil, layout adaptif, dan form aman keyboard. |
| **Unit & Widget Tests** | [`test/unit/`](apps/mobile/test/unit)<br>[`test/widget/`](apps/mobile/test/widget)<br>[`widget_test.dart`](apps/mobile/test/widget_test.dart) | **Unit & Widget Tests** mencakup keamanan auth/token/hash/rate-limit/redaksi log, Bearer header, API & validasi, persistence, isolasi per user, P4–P9, dan alur login/logout. |

---

## 2. P6: Integrasi API & Vertical Slice

### A. Apakah Sudah Ada Koneksi ke API?
**YA, SUDAH ADA.**
- **File API Client**: [`bill_session_api_client.dart`](apps/mobile/lib/services/bill_session_api_client.dart) dan [`profile_repository.dart`](apps/mobile/lib/repositories/profile_repository.dart) (`ApiProfileRepository`).
- Menggunakan `package:http` untuk panggilan HTTP REST API dengan timeout 15 detik (`ApiConfig.requestTimeout`):
  - `GET /api/sessions`, `POST /api/sessions`, `PUT /api/sessions/:id`, `DELETE /api/sessions/:id`
  - `GET /api/profile`, `PUT /api/profile`
- Mode default aplikasi memakai penyimpanan lokal (`shared_preferences`). Menambahkan `--dart-define=API_BASE_URL=https://api.example.com/api` mengaktifkan repository API.

### B. Alur Slice Vertikal (UI => Provider => Repository => API Client => Backend)
```mermaid
flowchart LR
  subgraph Frontend ["Frontend (UI)"]
    UI[Dashboard / Form / Profile]
  end
  subgraph StateManagement ["State Management"]
    Notifier[AsyncNotifier Providers]
  end
  subgraph RepositoryLayer ["Repository Layer"]
    Repo[Local / Api Repository]
  end
  subgraph ServiceLayer ["Service Layer"]
    Client[BillSessionApiClient / http]
  end
  subgraph Server ["Backend REST API"]
    Backend["/api/sessions & /api/profile"]
  end

  UI -->|Action / Event| Notifier
  Notifier -->|Invoke CRUD| Repo
  Repo -->|HTTP Call| Client
  Client -->|GET / POST / PUT / DELETE| Backend
  Backend -->|JSON Response| Client
  Client -->|Parse Data / Throw ApiException| Repo
  Repo -->|Model / Error| Notifier
  Notifier -->|AsyncData / AsyncError / AsyncLoading| UI
```

### C. 5 Kondisi UI saat Terhubung Data/API
1. **Loading**: Menampilkan spinner `CircularProgressIndicator` dan teks `"Memuat sesi tagihan..."`.
2. **Empty**: Menampilkan `"Belum ada sesi tagihan."` saat daftar kosong.
3. **Error**: Menampilkan pesan `"Sesi tagihan gagal dimuat."` saat request gagal.
4. **Retry**: Menyediakan tombol `"Coba Lagi"` yang memanggil `ref.read(billSessionsProvider.notifier).retry()`.
5. **Success**: Menampilkan daftar card sesi tagihan beserta aksi pengingat, ubah, dan hapus.

### D. Pengujian Unit Test API (Teruji dengan `MockClient`)
Terletak pada [`bill_session_api_test.dart`](apps/mobile/test/unit/bill_session_api_test.dart) dan [`profile_repository_test.dart`](apps/mobile/test/unit/profile_repository_test.dart), mencakup:
1. Model Valid (`BillSession.fromJson` & round-trip `PaymentStatus`).
2. Model Invalid (`FormatException` saat field wajib hilang atau tipe salah).
3. API Sukses (`HTTP 200 OK` -> `List<BillSession>` / `UserProfile`).
4. Data Kosong (`HTTP 200 OK []` -> list kosong).
5. HTTP Gagal (`HTTP 500` -> `ApiException` dengan status code).
6. JSON Rusak & Non-Objek (`ApiException` dengan keterangan format rusak).
7. Request Timeout (`ApiException('Request timed out.')`).
8. Penyimpanan & Pembaruan (`POST /api/sessions`, `PUT /api/sessions/:id`, `PUT /api/profile`).

---

## 3. P7: MVP Lengkap & Boundary Layanan Perangkat

### A. Alur Utama MVP
1. **Dashboard Utama** (`/`): Kartu ringkasan tagihan & pelunasan, pencarian & filter status (`Semua`, `Belum Lunas`, `Lunas`), daftar sesi, tombol **Kirim Pengingat** (menyalin teks pengingat lengkap beserta rekening host), tombol **Ubah Sesi**, **Hapus Sesi** (dialog konfirmasi), dan **Profil Pengguna**.
2. **Form Buat/Ubah Sesi** (`/create-session`): Input judul, host (dengan chip cepat dari profil), peserta interaktif (chip + koma), item pesanan dengan alokasi konsumen (*pribadi* vs *patungan* vs *semua*), mode bagi rata cepat tanpa rincian item, pajak & layanan (dengan preset cepat), diskon nominal `Rp` atau persentase `%`, ringkasan perhitungan live, validasi input, dan anti double-tap saat submit.
3. **Halaman Detail Sesi** (`/session-detail`): Total tagihan proporsional & rincian biaya, kartu rekening transfer host dengan tombol salin rekening, pembagian & rincian per peserta (`BillSession.calculateShares()`), toggle status pelunasan (`PENDING` / `PAID` / `UNPAID`), tombol **Tandai Lunas** semua, tombol ubah sesi di AppBar, daftar item & konsumennya, tombol **Kirim Pengingat**, dan **Salin WA**.
4. **Halaman Profil** (`/profile`): Edit nama, email, nomor WhatsApp, bank/e-wallet, nomor rekening host, serta tombol **Log Aplikasi** untuk melihat/menyalin/membersihkan `AppLogger`.

### B. Status Layanan Lanjutan (Kamera, Lokasi, Notifikasi)
- Adapter layanan perangkat didefinisikan pada [`camera_scan_service.dart`](apps/mobile/lib/services/camera_scan_service.dart), [`location_service.dart`](apps/mobile/lib/services/location_service.dart), dan [`notification_service.dart`](apps/mobile/lib/services/notification_service.dart) lengkap dengan pemodelan status izin (`granted`, `denied`) dan pembatalan pengguna (`cancelled`).
- Pada UI form aktif ([`create_session_screen.dart`](apps/mobile/lib/screens/create_session_screen.dart)), input dilakukan secara manual dan jujur (tanpa tombol simulasi kamera/GPS palsu) dengan dukungan chip nama host dari profil, alokasi item per peserta, preset pajak/layanan, diskon nominal/persentase, serta ringkasan perhitungan live.
- Fitur pengingat pada dashboard dan detail sesi berjalan nyata melalui penyalinan ringkasan tagihan ke clipboard perangkat sehingga dapat langsung ditempel ke WhatsApp/Telegram tanpa bergantung pada izin notifikasi OS.

---

## 4. P4: State Management (Riverpod) & 6 Kondisi UI

1. **Initial Loading**: Spinner saat dashboard pertama kali dimuat.
2. **Data Berhasil Dimuat**: Daftar card sesi tagihan.
3. **Empty State**: Pesan `"Belum ada sesi tagihan."` beserta panduan aksi.
4. **Error State dengan Retry**: Pesan error + tombol `"Coba Lagi"`.
5. **Validasi Input Form**: Pesan error pada field wajib (`Nama sesi wajib diisi.`, `Nama host wajib diisi.`, validasi persentase, dan validasi diskon).
6. **Loading saat Submit (Anti Double-Tap)**: Tombol submit disabled (`onPressed: null`) dengan spinner dan guard `if (state.isLoading) return false;` di `CreateSessionNotifier`.

---

## 5. P5: Local Data & Persistence (`shared_preferences`)

1. **Local Data**: Menggunakan `shared_preferences` dengan key terisolasi per `userId` (`chiscan_bill_sessions_<userId>` dan `chiscan_user_profile_<userId>`), serta migrasi key legacy untuk user default.
2. **Data Model**: `BillSession` dan `UserProfile` immutable dengan `toJson()`/`fromJson()`.
3. **CRUD Lengkap**: Create, Read, Update, Delete sesi (beserta dialog konfirmasi) dan Read/Update profil.
4. **Persistence & Isolation Test**: Teruji di [`bill_session_test.dart`](apps/mobile/test/widget/bill_session_test.dart) dan [`profile_repository_test.dart`](apps/mobile/test/unit/profile_repository_test.dart).

---

## 6. P8: Kualitas UI, UX, & Aksesibilitas (01 – 04)

1. **01 Layout Adaptif**: [`AdaptiveContainer`](apps/mobile/lib/widgets/adaptive_container.dart) menjaga tampilan bebas overflow di layar kecil (320px) dan terpusat rapi di layar lebar (1024px).
2. **02 Keyboard-Safe UI**: `ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag)`, `scrollPadding: EdgeInsets.only(bottom: 140)`, `TextInputAction.next/done`, dan `FocusScope.of(context).unfocus()` saat area luar ditekan.
3. **03 Aksesibilitas Dasar (A11y)**: Widget `Semantics`, target sentuh tombol minimal 48dp, `labelText`, `hintText`, dan `helperText`.
4. **04 Feedback Aksi**: Seluruh aksi (simpan, hapus, salin ringkasan, gagal hapus, pull-to-refresh) memberikan feedback visual instan via `UiFeedback` dan spinner progres.

---

## 7. P9: Refactor & Pemisahan Tanggung Jawab

| Komponen | File Implementasi | Tanggung Jawab Tunggal |
|---|---|---|
| **ProfileForm (UI)** | [`profile_form.dart`](apps/mobile/lib/widgets/profile_form.dart)<br>[`profile_screen.dart`](apps/mobile/lib/screens/profile_screen.dart) | Input form profil, inisial avatar, dan status UI. |
| **Validation (Aturan Input)** | [`profile_validator.dart`](apps/mobile/lib/validators/profile_validator.dart)<br>[`bill_session_validator.dart`](apps/mobile/lib/validators/bill_session_validator.dart) | Aturan validasi murni tanpa ketergantungan UI. |
| **Repository (Data Access)** | [`profile_repository.dart`](apps/mobile/lib/repositories/profile_repository.dart)<br>[`bill_session_repository.dart`](apps/mobile/lib/repositories/bill_session_repository.dart) | Request API dan persistence lokal dengan helper terpusat tanpa duplikasi logika. |
| **UI Feedback & Kalkulasi** | [`ui_feedback.dart`](apps/mobile/lib/utils/ui_feedback.dart)<br>[`bill_session.dart`](apps/mobile/lib/models/bill_session.dart) | Helper SnackBar tunggal (`_showSnackBar`) dan rumus total terpusat (`computeGrandTotal`). |

---

## 8. P10–P12: Logging, CI/CD APK, & Identifikasi Risiko

- **P10 Runtime Logging**: [`AppLogger`](apps/mobile/lib/services/app_logger.dart) dipanggil dari [`main.dart`](apps/mobile/lib/main.dart) (`FlutterError.onError` dan `runZonedGuarded`) untuk mencatat startup, aktivitas login/logout aman, dan error tak tertangani dengan redaksi otomatis token, kata sandi, email, dan nomor panjang (`AppLogger.sanitize`).
- **P11 CI/CD Workflow**: [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml) menjalankan `flutter analyze`, 5 putaran `flutter test`, membangun Debug & Release APK, serta memublikasikan GitHub prerelease pada branch `v1.0_dev`.
- **P12 Identifikasi Risiko & Mitigasi**:
  - **Risiko Autentikasi, Umur Token, & Sesi**: Diatasi dengan salt acak + hashing kata sandi `HMAC-SHA256` iteratif, verifikasi tanda tangan & umur token (`1 Menit`, `15 Menit`, `24 Jam`) pada `accessToken` (`HS256`), penolakan aksi (`token_expired`) & request API (`401`) bila token tidak valid/kedaluwarsa, *rate-limiting* 5 kali gagal login (kunci 30 detik), serta header `Authorization: Bearer <token>` ke REST API.
  - **Risiko Kebocoran Log**: Diatasi melalui `AppLogger.sanitize()` yang menyensor token Bearer, nilai `password`/`token`, email, dan deret angka 8+ digit.
  - **Risiko Penyimpanan Lokal (Terbuka)**: `LocalAuthRepository`, `LocalProfileRepository`, dan `LocalBillSessionRepository` masih menyimpan data JSON di `SharedPreferences` tanpa enkripsi OS; mitigasi lanjutan adalah migrasi token dan data sensitif ke `flutter_secure_storage`.
  - **Risiko Transport HTTP**: Konfigurasi cleartext HTTP hanya aktif di [`apps/mobile/android/app/src/debug/`](apps/mobile/android/app/src/debug/AndroidManifest.xml) untuk pengembangan lokal, sedangkan build release mewajibkan HTTPS.

---

## 9. Verifikasi Otomatis

Jalankan dari direktori `apps/mobile`:

```bash
flutter analyze
flutter test --reporter expanded
```

Ringkasan eksekusi terakhir:
- `flutter analyze`: **No issues found!**
- `flutter test`: **81/81 passed** (unit test autentikasi/token/TTL/keamanan, guard 401/expired, validasi, API, isolation, persistence, serta widget test P4/P5/P7/P8/P9 dan Masuk Token).
