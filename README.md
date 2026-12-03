# Bimora

Aplikasi pencatat dan perangkum audio universal di Android (Flutter) + Web Pembaca (Flutter Web di GitHub Pages) dengan backend Firebase paket Spark.

## Fitur Utama
- **Android (`lib/main.dart`):**
  - Rekam audio AAC mono 40 kbps dengan pemotongan otomatis per 10 menit (~3 MB) dan *foreground service* agar tetap berjalan saat layar terkunci.
  - Impor file audio eksternal (file > 12 MB dipotong otomatis via native Android `MediaExtractor`/`MediaMuxer` tanpa FFmpeg).
  - Transkripsi AI per potongan (Gemini via Firebase AI Logic + Remote Config), layar koreksi transkrip dengan pemutar audio per segmen, dan rangkuman JSON terstruktur lengkap dengan penanda waktu.
  - Pemutar audio tersemat (`just_audio`) dengan fitur putar langsung dari penanda waktu di Ringkasan, Transkrip, dan Tindak Lanjut.
  - Cadangan manual audio ke folder terlihat `Google Drive / Bimora/` (scope `drive.file`, *resumable upload* + verifikasi ukuran + hapus salinan lokal aman + putar dari Drive).
  - Pengaturan lengkap: pintasan optimasi baterai, tampilan model AI aktif, dan hapus akun permanen (re-auth + hapus semua data Firestore + hapus audio lokal + hapus akun Auth).
- **Web Pembaca (`lib/main_web.dart`):**
  - Tata letak split-view di laptop untuk membaca catatan, pencarian teks penuh, filter pembicara/kategori, salin Markdown, centang tindak lanjut selesai yang langsung tersinkron ke HP, serta kelola akun.

## Menjalankan Secara Lokal

```bash
# Aplikasi HP Android
flutter run

# Web Pembaca di Chrome
flutter run -d chrome -t lib/main_web.dart

# Pengujian & analisis
flutter analyze
flutter test
```

## Deploy Landing Page & Web Pembaca ke GitHub Pages

Workflow CI/CD tersedia di `.github/workflows/web.yml`.

1. Di GitHub: buka **Settings -> Pages -> Build and deployment -> Source**, pilih **GitHub Actions**.
2. Di Firebase Console (`bimora-87f9d`): buka **Authentication -> Settings -> Authorized domains**, tambahkan `<username>.github.io`.
3. Push ke branch `main`; workflow otomatis menjalankan analisis, tes, dan deploy:
   - Landing page showcase & unduh APK: `https://<username>.github.io/<nama-repo>/`
   - Web Pembaca: `https://<username>.github.io/<nama-repo>/app/`

## Build Rilis Android (APK / AAB)

1. Buat release keystore (simpan aman, **jangan** commit ke Git):
   ```powershell
   keytool -genkey -v -keystore android/app/bimora-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias bimora
   ```
2. Buat file `android/key.properties` (sudah masuk `.gitignore`):
   ```properties
   storePassword=<password-keystore>
   keyPassword=<password-key>
   keyAlias=bimora
   storeFile=bimora-release.jks
   ```
3. Ambil SHA-1 & SHA-256 release keystore (`keytool -list -v -keystore android/app/bimora-release.jks -alias bimora`), lalu daftarkan keduanya di:
   - **Firebase Console -> Project Settings -> Bimora (Android) -> Add fingerprint** (unduh ulang `google-services.json` ke `android/app/google-services.json`).
   - **Firebase Console -> App Check -> Apps -> Bimora (Android) -> Play Integrity** (untuk distribusi via Google Play Internal Testing).
4. Bangun paket rilis:
   ```bash
   # APK rilis untuk uji langsung
   flutter build apk --release

   # App Bundle (.aab) untuk Google Play Console / Internal Testing
   flutter build appbundle --release
   ```

## Dokumentasi Rancangan
Lihat [docs/design.md](docs/design.md) untuk rincian arsitektur, model data, dan milestone pengerjaan.
