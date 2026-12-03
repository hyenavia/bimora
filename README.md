# Bimora

Aplikasi pencatat dan perangkum audio universal di Android (Flutter) + Web Pembaca (Flutter Web di GitHub Pages) dengan backend Firebase paket Spark.

## Fitur Utama
- **Android (`lib/main.dart`):** rekam audio AAC mono (otomatis dipotong per 10 menit, tetap berjalan saat layar terkunci via foreground service), impor file audio, transkripsi AI per potongan + layar koreksi + rangkuman JSON terstruktur (Gemini via Firebase AI Logic & Remote Config), putar audio langsung dari penanda waktu, dan kelola tindak lanjut lintas catatan.
- **Web Pembaca (`lib/main_web.dart`):** tata letak split-view di laptop untuk membaca catatan, pencarian teks penuh, filter pembicara/kategori, salin catatan dalam format Markdown, dan centang tindak lanjut selesai yang langsung tersinkron ke HP.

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

## Deploy Web Pembaca ke GitHub Pages

Workflow CI/CD sudah disiapkan di `.github/workflows/web.yml`. Setiap push ke branch `main` akan menjalankan `flutter analyze`, `flutter test`, membangun `lib/main_web.dart`, dan men-deploy ke GitHub Pages.

1. Push proyek ini ke repositori GitHub (branch `main`).
2. Di GitHub: buka **Settings -> Pages -> Build and deployment -> Source**, pilih **GitHub Actions**.
3. Di Firebase Console (`bimora-87f9d`): buka **Authentication -> Settings -> Authorized domains**, klik **Add domain**, lalu tambahkan `<username>.github.io` (tanpa `https://` dan tanpa nama repo).
4. Setelah workflow `Deploy Web Pembaca to GitHub Pages` selesai, buka `https://<username>.github.io/<nama-repo>/`.

## Dokumentasi Rancangan
Lihat [docs/design.md](docs/design.md) untuk rincian arsitektur, model data, dan milestone pengerjaan.
