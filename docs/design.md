# Rancangan Aplikasi Bimora — Pencatat & Perangkum Audio Universal

Versi 2.1 (Universal Audio Notes) · 4 Desember 2026  
Platform: Android (Flutter) + Web Pembaca (Flutter Web di GitHub Pages) · Backend: Firebase paket Spark

---

## 1. Tujuan dan Ruang Lingkup

**Tujuan.** Membantu pengguna merekam percakapan atau sesi audio apa pun (seperti rapat, kuliah, diskusi, wawancara, seminar, maupun bimbingan Tugas Akhir), mengubahnya menjadi transkrip, merangkumnya menjadi catatan terstruktur (ringkasan, poin bahasan, keputusan, pertanyaan terbuka, daftar tindak lanjut), memantau tindak lanjut lintas catatan, dan membacanya kembali di HP maupun laptop.

**Pengguna & Distribusi v1.** Pengguna umum/mahasiswa/pekerja. Satu akun hanya dapat melihat dan mengubah datanya sendiri. Tahap awal dipakai sendiri terlebih dahulu, lalu diuji terbatas bersama rekan.

> **Catatan kompatibilitas skema:** Nama field internal di Firestore (`dosen`, `bab`, `revisi`) tetap dipertahankan agar tidak memutus aturan `firestore.rules` maupun data yang sudah ada, sementara seluruh label UI dan prompt AI bersifat universal (`Pembicara / Pihak`, `Kategori`, `Tindak Lanjut`). Model default dikunci ke `gemini-3.5-flash-lite` (dapat diubah sewaktu-waktu lewat Remote Config).

**Di luar lingkup versi 1.**
- Aplikasi Windows, macOS, Linux, dan iOS.
- Merekam audio lewat web.
- Pemutaran audio di web (pengguna yang ingin memutar cadangan audio di laptop bisa langsung membukanya dari folder `Bimora/` di Google Drive).
- Berbagi catatan dengan dosen atau pengguna lain.
- Transkripsi langsung (*live transcription*) saat bimbingan berlangsung.
- Ekspor catatan ke file PDF (di v1 diganti fitur salin catatan sebagai Markdown / teks rapi).

---

## 2. Keputusan Produk dan Teknis

| Topik | Keputusan Final v1 |
| --- | --- |
| Nama aplikasi | **Bimora** |
| Platform | Aplikasi HP Android (min SDK **API 26 / Android 8.0**) + Web Pembaca di **GitHub Pages** (`--base-href "/bimora/"`, hash routing `/#/`) |
| Repositori | **Satu repositori Flutter** dengan dua entry point (`main.dart` dan `main_web.dart`) |
| Bahasa antarmuka | Bahasa Indonesia saja di v1 (string terpusat agar mudah dilokalisasi nanti) |
| Sistem desain UI | **Bimora UI Kit v2.0 — Friendly Neobrutalism** (Plus Jakarta Sans, outline ink 2–3 px, hard offset shadow, palet Lavender Indigo & pastel) |
| State management | `flutter_riverpod` |
| Backend | Firebase paket **Spark** (gratis): Auth, Firestore, Firebase AI Logic, Remote Config, App Check |
| Login | Email dan password, dengan verifikasi email dan reset password |
| Perekaman | Direkam di dalam aplikasi (AAC mono 32–48 kbps), dipotong otomatis per **10 menit** |
| Impor audio | File ≤ 12 MB langsung diproses; file lebih besar dipotong tanpa re-encode via native Android `MediaExtractor`/`MediaMuxer` (tanpa FFmpeg) |
| Penyimpanan audio | Lokal di HP (penyimpanan internal aplikasi); pencadangan manual ke Google Drive |
| Google Drive | Scope **`drive.file`** ke folder terlihat **`Bimora/`** di Google Drive pengguna |
| Database lokal | **`sqflite`** (metadata potongan audio, status unggah, cache transkrip per potongan) |
| Penyimpanan transkrip | Satu dokumen bersama sesi di Firestore (mendukung pencarian teks penuh di sisi client) |
| Transkripsi & rangkuman | Gemini lewat **Firebase AI Logic** (provider **Gemini Developer API**), dua tahap: transkripsi per potongan lalu rangkuman JSON terstruktur dari transkrip terkoreksi; nama model dikelola via **Firebase Remote Config** |
| Interaksi Web Pembaca | Baca seluruh catatan, filter & cari, lihat revisi aktif lintas sesi, **centang revisi selesai** (sync Firestore), dan **salin Markdown / teks rapi** (`SelectionArea` aktif) |

---

## 3. Arsitektur

```text
HP Android (Flutter — main.dart)
 ├─ Perekam audio (Foreground Service) ──► potongan audio lokal (AAC mono, per 10 menit)
 ├─ Database lokal (sqflite) ────────────► jalur file, status potongan, teks transkrip per potongan
 ├─ Firebase Remote Config ──────────────► nama model Gemini aktif (dengan fallback lokal)
 ├─ Firebase AI Logic (Gemini Dev API) ──► transkripsi per potongan & rangkuman JSON terstruktur
 ├─ Firebase Auth ───────────────────────► login email & password
 ├─ Firestore (offline persistence) ─────► sesi bimbingan, transkrip, rangkuman, revisi, ref Drive
 └─ Google Drive API (manual, drive.file)► cadangan audio di folder Bimora/

Web Pembaca (Flutter Web — main_web.dart, GitHub Pages)
 ├─ Firebase Auth ───────────────────────► login akun yang sama
 └─ Firestore ───────────────────────────► baca catatan, cari/filter, centang revisi selesai
```

Tidak ada server buatan sendiri. Semua logika berjalan di aplikasi agar tetap berjalan di paket Spark. Tidak boleh ada kunci API Gemini yang ditanam di aplikasi; panggilan Gemini dilakukan lewat Firebase AI Logic dengan App Check aktif.

---

## 4. Sistem Desain dan Identitas Visual

Bimora mengadopsi **Bimora UI Kit v2.0 — Friendly Neobrutalism** (sumber starter kit: `bimora-neobrutalism-ui-kit-v2`, membawa logo *Guided Notes* dan identitas *Lavender Indigo*).

### Prinsip Visual
- **Garis tepi tegas:** outline `2 px` default (`3 px` untuk fokus/aksen kuat) berwarna Ink `#20202A`.
- **Hard offset shadow (tanpa blur):** kartu `(4, 4)`, tombol `(3, 3)`, elemen mengambang `(6, 6)` dengan warna `#20202A`.
- **Blok warna pastel berkontras tinggi:** di atas latar permukaan terang *Soft Ivory* `#FAF9F6` dan kartu *White* `#FFFFFF`.
- **Sudut membulat ringkas:** `6–14 px` (tombol/input `8 px`, kartu `10 px`, badge `5–6 px`).
- **Tipografi:** **Plus Jakarta Sans** (weights 400, 500, 600, 700, 800; dibundel lokal di `assets/fonts/` agar cepat dan aman offline).

### Token Warna Utama

| Token | Hex | Penggunaan di Bimora |
| --- | --- | --- |
| `ink` / `border` | `#20202A` | Teks utama, outline 2–3 px, hard shadow |
| `midnightIndigo` | `#252943` | Aksen gelap, logo/header kontras tinggi |
| `purple` | `#7779C9` | Aksi utama (*Primary Action*), progress fill, fokus input |
| `lavender` | `#B8B9EA` | Kartu ringkasan progres, status `DITRANSKRIPSI` / `DIKOREKSI` |
| `lavenderMist` | `#E9E8F5` | Status `DRAF`, permukaan sekunder lembut |
| `ivory` | `#FAF9F6` | Latar utama scaffold & area baca panjang |
| `white` | `#FFFFFF` | Kartu catatan, input, tombol sekunder |
| `lemon` | `#F5E98B` | Peringatan, badge revisi aktif, status audio belum dicadangkan, *empty state* |
| `mint` | `#B8E2CC` | Sukses, status `SELESAI`, audio `TERCADANG`, revisi tuntas |
| `coral` | `#F2A7A0` | Galat, indikator sedang merekam aktif, aksi destruktif |
| `textSecondary` | `#555568` | Metadata tanggal, nama dosen, caption |

### Komponen & Aset
- **Aset dibawa dari kit:** `bimora-primary.svg`, `bimora-symbol.svg`, `bimora-app-icon.svg`, `bimora-icon-1024.png`, `design-tokens.json`.
- **Komponen starter dari kit:** `BimoraTheme`, `BimoraColors`, `BimoraHardShadow`, `BimoraButton`, `BimoraCard`, `BimoraStatusBadge`, `BimoraProgressCard`, `BimoraEmptyState`.
- **Komponen spesifik Bimora yang dibangun di atas kit:**
  - `GuidanceSessionCard` (kartu sesi di Beranda: judul, tanggal, pembimbing, bab, badge status, jumlah revisi aktif, status cadangan audio)
  - `PendingRevisionsBanner` / `RevisionTaskRow` (ringkasan & baris revisi lintas sesi yang bisa langsung dicentang)
  - `FilterChipBar` (filter pembimbing 1/2 dan bab/topik)
  - `AudioChunkTile` & `MiniAudioPlayer` (HP saja: status potongan lokal/Drive & lompat ke timestamp)
  - `TranscriptSegmentView` (penyorotan `[tidak jelas]` + tombol `Putar dari sini`)
  - `ResponsiveScaffold` (navigasi bawah di HP, sidebar + split view daftar/detail di Web)

### Penyesuaian Wajib saat Integrasi Starter Kit (Fase 1)
1. **Lokalisasi badge:** ubah label `BimoraStatusBadge` ke Bahasa Indonesia sesuai status Bimora (`DRAF`, `DITRANSKRIPSI`, `DIKOREKSI`, `SELESAI`) serta tambahkan badge cadangan audio (`BELUM DICADANGKAN`, `TERCADANG`) dan badge revisi (`N REVISI`).
2. **Perbaikan rendering shadow & hit-test:** ubah `BimoraHardShadow` dari `Transform.translate` ke `BoxDecoration` dengan `BoxShadow(offset: Offset(x, y), blurRadius: 0)` + margin kanan-bawah agar tidak terpotong di `ListView` dan area sentuh tetap presisi.
3. **Aksesibilitas Web & keyboard:** tambahkan state hover, keyboard focus indicator, dan `Semantics` pada `BimoraButton`; bungkus seluruh konten baca di Web dengan `SelectionArea`; pastikan target sentuh minimal `48 px`; jangan menaruh teks kecil di atas warna `purple` jenuh; teks panjang selalu di atas `ivory` atau `white`.

---

## 5. Layar dan Fitur

### Aplikasi HP (Android)
- **Masuk / Daftar:** email dan password, lupa password, verifikasi email.
- **Beranda (Daftar Bimbingan):**
  - Banner/ringkasan **"Revisi Belum Selesai" lintas sesi** (bisa dibuka untuk melihat daftar semua revisi aktif lintas bimbingan dan langsung dicentang).
  - Pencarian teks penuh (judul, topik, bab, dosen, ringkasan, transkrip — dijalankan di sisi client).
  - Filter berdasarkan **Pembimbing** (mis. Pembimbing 1 / Pembimbing 2 / nama dosen) dan **Bab/Topik**.
  - Daftar sesi diurutkan terbaru dengan badge status proses, jumlah revisi tersisa, dan status cadangan audio.
- **Bimbingan Baru:** isi tanggal, pembimbing, bab/topik; lalu pilih **Rekam** atau **Impor file audio**.
- **Perekam:** timer total, indikator potongan aktif (mis. Potongan ke-3), status merekam jelas (aksen Coral), tetap berjalan saat layar terkunci (foreground service dengan notifikasi).
- **Detail Bimbingan:** 4 tab — **Ringkasan**, **Transkrip**, **Revisi**, **Audio** — ditambah tombol **Salin catatan (Markdown / teks rapi)**.
  - Poin ringkasan, revisi, dan segmen transkrip yang memiliki penanda waktu bisa diketuk untuk memutar audio dari detik terkait.
- **Koreksi Transkrip:** tinjau hasil gabungan per potongan, sorotan otomatis pada `[tidak jelas]`, putar audio di titik terkait, edit teks, lalu lanjut ke **Rangkum**.
- **Pengaturan:** hubungkan akun Google Drive, cadangkan semua audio yang belum dicadangkan, hapus salinan audio lokal yang sudah tercadang, hapus akun & seluruh data, keluar.

### Web Pembaca (GitHub Pages)
- Masuk dengan akun Firebase Auth yang sama.
- Tata letak responsif: satu kolom dengan lebar maksimum di layar kecil, dan *split view* (daftar di kiri, detail di kanan) di layar laptop/desktop.
- Fitur yang tersedia:
  - Ringkasan **"Revisi Belum Selesai" lintas sesi**.
  - Pencarian teks penuh dan filter per **Pembimbing** & **Bab/Topik**.
  - Detail bimbingan (tab Ringkasan, Transkrip, Revisi) dibungkus `SelectionArea` agar mudah copy-paste ke Word/LaTeX/Notion.
  - **Mencentang revisi selesai** (langsung tersimpan ke Firestore).
  - **Tombol salin catatan** sebagai Markdown atau teks rapi.
- Tidak ada fitur rekam, tidak ada unggah/putar audio, dan tidak ada kode HP yang ikut ter-build.

---

## 6. Alur Utama

1. Pengguna membuat bimbingan baru (isi tanggal, pembimbing, bab/topik) lalu menekan **Rekam**.
2. Aplikasi merekam dalam format AAC mono 32–48 kbps. Tiap **10 menit**, file ditutup rapi dan file baru dibuka otomatis; metadata potongan langsung dicatat di `sqflite`.
3. Setelah selesai merekam, aplikasi menampilkan daftar potongan.
4. Pengguna menjalankan **Transkripsi**: tiap potongan dikirim satu per satu ke Gemini lewat Firebase AI Logic. Hasil tiap potongan langsung disimpan ke `sqflite` (jika potongan ke-3 gagal, potongan 1–2 tetap aman dan hanya potongan gagal yang diulang).
5. Semua potongan digabung berurutan sambil menggeser penanda waktu (*timestamp offset*) sesuai durasi kumulatif potongan sebelumnya. Status sesi menjadi `ditranskripsi`.
6. Pengguna meninjau dan mengoreksi transkrip (istilah teknis, nama orang, bagian `[tidak jelas]`), sambil bisa memutar audio dari titik mana saja. Setelah disimpan, status menjadi `dikoreksi`.
7. Pengguna menekan **Rangkum**: transkrip terkoreksi dikirim ke Gemini untuk menghasilkan JSON terstruktur (`ringkasan` & `revisi` lengkap dengan `waktu_detik`).
8. Pengguna meninjau/mengedit hasil rangkuman lalu menekan **Simpan**. Dokumen sesi tersimpan ke Firestore dengan status `selesai` dan langsung muncul di Web Pembaca.
9. Kapan saja, pengguna menekan **Cadangkan ke Drive** (per sesi atau semua yang belum) untuk mengunggah potongan audio ke folder `Bimora/` di Google Drive.

**Jalur cadangan (Impor audio).** Pengguna dapat mengimpor file audio dari perekam bawaan HP. Jika ukuran file ≤ 12 MB, file langsung dipakai sebagai 1 potongan. Jika lebih besar, file dipotong per 10 menit tanpa re-encode memakai native Android `MediaExtractor`/`MediaMuxer` (untuk format M4A/MP4/AAC/MP3 yang didukung).

---

## 7. Model Data

### Firestore

Path: `users/{uid}/sessions/{sessionId}`

| Kolom | Tipe | Isi |
| --- | --- | --- |
| `tanggal` | `Timestamp` | Tanggal bimbingan |
| `dosen` | `String` | Nama atau peran pembimbing (mis. `Pembimbing 1 — Dr. X`) |
| `bab` | `String` | Bab atau tahap TA (mis. `Bab 3`, `Proposal`, `Revisi Sidang`) |
| `topik` | `String` | Judul/topik singkat sesi bimbingan |
| `status` | `String` | `draf` \| `ditranskripsi` \| `dikoreksi` \| `selesai` |
| `transkrip` | `String` | Teks transkrip gabungan (sudah diberi offset waktu kumulatif & dikoreksi) |
| `ringkasan` | `Map` | `{ singkat: String, poin_bahasan: List<TimedPoint>, keputusan: List<TimedPoint>, pertanyaan_terbuka: List<TimedPoint> }` |
| `revisi` | `List<Map>` | Tiap butir: `{ id: String, teks: String, selesai: bool, waktu_detik: int? }` |
| `audio` | `List<Map>` | Tiap potongan: `{ urutan: int, durasi_detik: int, offset_mulai_detik: int, drive_file_id: String? }` |
| `dibuat`, `diubah` | `Timestamp` | Waktu pembuatan & pembaruan terakhir |

Struktur `TimedPoint`: `{ teks: String, waktu_detik: int? }`.  
Dengan menyimpan `waktu_detik` (kumulatif dari awal sesi) dan `offset_mulai_detik` per potongan di `audio[]`, pemutar di HP selalu tahu potongan mana yang harus diputar dan posisi seek-nya tanpa parsing string yang rapuh.

**Catatan ukuran dokumen:** Batas dokumen Firestore adalah 1 MiB. Transkrip bimbingan 60 menit biasanya ~40–70 KB (jauh di bawah batas), tetapi aplikasi tetap menampilkan peringatan jika total ukuran mendekati batas aman (~750 KB).

### Database Lokal di HP (`sqflite`)

Tabel `audio_chunks` (khusus data yang hanya berlaku di perangkat lokal):
- `id` (`INTEGER PRIMARY KEY AUTOINCREMENT`)
- `session_id` (`TEXT NOT NULL`)
- `urutan` (`INTEGER NOT NULL`)
- `path_file` (`TEXT NOT NULL`)
- `ukuran_bytes` (`INTEGER NOT NULL`)
- `durasi_detik` (`INTEGER NOT NULL`)
- `offset_mulai_detik` (`INTEGER NOT NULL`)
- `transcript_text` (`TEXT`) — hasil transkrip mentah potongan ini sebelum digabung
- `transcription_status` (`TEXT NOT NULL`) — `belum` \| `proses` \| `selesai` \| `gagal`
- `backup_status` (`TEXT NOT NULL`) — `tersimpan_lokal` \| `mengunggah` \| `tercadang` \| `gagal`
- `drive_file_id` (`TEXT`)
- `updated_at` (`INTEGER NOT NULL`)

### Security Rules (Garis Besar)
- Hanya pengguna terautentikasi yang boleh membaca/menulis dokumen di bawah `users/{uid}` dengan syarat `request.auth != null && request.auth.uid == uid`. Semua akses lain ditolak.
- Validasi tipe data, nilai enum `status` yang diizinkan, batas panjang field, serta daftar field yang diizinkan diterapkan pada saat pembuatan `firestore.rules` (dan diuji di Firebase Emulator).

### Prosedur Hapus Akun (Tanpa Cloud Functions)
Karena paket Spark tidak memakai Cloud Functions, penghapusan akun dijalankan berurutan dari sisi client:
1. Minta pengguna melakukan **re-authentication** (masukkan password ulang).
2. Hapus seluruh dokumen di `users/{uid}/sessions` secara *batched delete* (per 400 dokumen) di Firestore.
3. Hapus seluruh file audio lokal dan baris terkait di `sqflite` (tampilkan informasi bahwa file cadangan di folder `Bimora/` Google Drive pengguna tetap berada di Drive miliknya dan bisa dihapus manual bila diinginkan).
4. Panggil `user.delete()` pada Firebase Auth.

---

## 8. Alur AI dan Konfigurasi Model

### Konfigurasi Model via Remote Config
Nama model Gemini untuk Tahap 1 (`ai_model_transcription`) dan Tahap 2 (`ai_model_summary`) disimpan di **Firebase Remote Config** dengan nilai default lokal. Saat model lama pensiun atau ada model baru yang lebih akurat, pembaruan cukup dilakukan dari Firebase Console tanpa merilis ulang APK.

### Tahap 1: Transkripsi per Potongan
- Kirim satu potongan audio per permintaan sebagai *inline data* ke Firebase AI Logic (Gemini Developer API).
- Batas total permintaan inline adalah 20 MB; karena encoding base64 menambah ~33%, target ukuran per potongan adalah **≤ 10 MB** (10 menit AAC mono 32–48 kbps ≈ 2.5–3.6 MB — sangat lega dan juga menjaga hasil tidak terpotong batas *output token*).
- Instruksi prompt: transkripsi apa adanya dalam Bahasa Indonesia, pertahankan istilah teknis Bahasa Inggris, beri label pembicara bila terdengar jelas (`Dosen:` / `Mahasiswa:`), beri penanda waktu `[MM:SS]` di awal paragraf/pergantian topik, dan tandai bagian tidak jelas dengan `[tidak jelas]`.
- Setelah semua potongan selesai, gabungkan teks berurutan dengan mengonversi `[MM:SS]` tiap potongan memakai `offset_mulai_detik` menjadi waktu kumulatif sesi.

### Tahap 2: Rangkuman Terstruktur
- Masukan: transkrip gabungan yang sudah dikoreksi pengguna.
- Keluaran: **Structured Output (JSON Schema)** yang langsung dipetakan ke kolom `ringkasan` dan `revisi` (lengkap dengan `waktu_detik` per poin).
- Aturan prompt: jangan mengarang informasi di luar transkrip; tandai ketidakpastian secara eksplisit; sertakan `waktu_detik` yang paling mendekati sumber poin di transkrip agar fitur "putar dari sini" akurat.

### Risiko Kualitas
Campuran Indonesia–Inggris, suara dosen yang pelan/jauh dari mikrofon, dan salah identifikasi pembicara adalah risiko utama. Karena itu langkah **koreksi manual** sebelum merangkum tidak dilewati, dan kualitas prompt + model diuji terlebih dahulu di **Fase 0**.

---

## 9. Audio dan Cadangan Google Drive

- Audio disimpan di penyimpanan internal aplikasi (`getApplicationDocumentsDirectory`), sehingga akan terhapus bila aplikasi di-uninstall.
- Pencadangan bersifat **manual**: tersedia tombol cadangkan per sesi dan tombol **Cadangkan semua** di Pengaturan.
- Login Google untuk Drive terpisah dari akun Firebase Auth dan baru diminta saat pengguna pertama kali menghubungkan Drive.
- Menggunakan scope **`drive.file`**: aplikasi hanya memiliki izin atas file dan folder yang dibuatnya sendiri, dan file cadangan terlihat rapi di folder **`Bimora/`** (dengan penamaan jelas, mis. `2026-12-03_Bab3_part1.m4a`) sehingga pengguna bisa memutar atau mengunduhnya dari laptop bila perlu.
- Unggahan memakai *resumable upload*. Status diubah ke `tercadang` hanya setelah metadata file dari Google Drive mengonfirmasi ukuran file cocok dengan file lokal.
- Penghapusan salinan lokal hanya bisa dilakukan lewat tombol khusus dan hanya untuk potongan berstatus `tercadang`.
- **Catatan OAuth Consent Screen:** selama aplikasi berada di status *Testing* (maksimal 100 test users), refresh token Google OAuth kedaluwarsa tiap **7 hari** sehingga pengguna perlu menyambungkan ulang Drive saat token habis. Aplikasi harus menangani kondisi token kedaluwarsa dengan pesan yang jelas dan tombol sambung ulang cepat.

---

## 10. Keamanan, Privasi, dan Distribusi

- **Etika perekaman:** rekaman memuat suara dosen; tampilkan pengingat singkat saat pertama merekam agar pengguna meminta izin dosen terlebih dahulu.
- **Privasi data AI (free tier):** pada Gemini Developer API *free tier*, input/output dapat digunakan Google untuk meningkatkan layanan. Tampilkan pemberitahuan transparan di aplikasi agar pengguna tidak mengunggah diskusi yang bersifat rahasia/paten/NDA.
- **Keamanan Firebase:** konfigurasi client Firebase di Web bersifat publik; keamanan data sepenuhnya bergantung pada **Firestore Security Rules** dan autentikasi.
- **App Check & cara distribusi:** aktifkan App Check (Play Integrity untuk Android, reCAPTCHA Enterprise untuk Web) agar kuota AI tidak disalahgunakan pihak luar.
  - *Catatan penting:* Play Integrity umumnya gagal pada APK yang diinstal lewat *sideload* langsung. Saat dibagikan ke teman satu angkatan, distribusikan lewat **Google Play Internal Testing** (bila tersedia) atau gunakan App Check debug token selama tahap pengembangan sebelum mengaktifkan *enforcement* penuh.
- **Authorized domains:** daftarkan `<username>.github.io` di Firebase Auth Authorized Domains.
- **Backend provisioning:** jalankan `npx firebase-tools init ailogic` (bukan hanya `flutterfire configure`) agar layanan Gemini Developer API aktif di proyek Firebase.

---

## 11. Batasan Paket Spark dan Mitigasi Risiko

| Risiko | Dampak | Mitigasi |
| --- | --- | --- |
| Cloud Storage & Cloud Functions butuh Blaze | Tidak tersedia di Spark | Audio di lokal + Drive; AI dipanggil dari client via Firebase AI Logic; hapus akun via batch delete client |
| Batas 20 MB per permintaan AI & batas output token | Audio panjang gagal/transkrip terpotong | Potong otomatis per 10 menit (AAC mono 32–48 kbps ≈ 2.5–3.6 MB) |
| Kuota gratis Gemini & Firestore dipakai bersama per proyek | Kuota habis jika pengguna terlalu banyak | Cocok untuk pemakaian pribadi / satu angkatan kecil; pantau penggunaan di Console |
| Audio hilang saat aplikasi dicopot sebelum dicadangkan | Kehilangan rekaman asli | Badge `BELUM DICADANGKAN` di Beranda & Detail, pengingat di Pengaturan |
| Perekaman terhenti saat layar dikunci | Rekaman terputus di tengah bimbingan | Foreground service dengan notifikasi permanen, uji di minimal 3 merek HP berbeda |
| Jeda kecil saat pergantian potongan file | ~0.3–1 detik berpotensi hilang tiap 10 menit | Uji di Fase 2; bila terasa mengganggu, evaluasi penulisan buffer/tumpang tindih |
| Model Gemini lama pensiun / berganti nama | Fitur AI mendadak gagal di APK lama | Simpan nama model di Firebase Remote Config |
| Sideload APK gagal verifikasi Play Integrity | App Check menolak request AI | Gunakan Play Internal Testing untuk uji angkatan, dan debug token saat development |
| Token OAuth Drive mode Testing habis tiap 7 hari | Unggah cadangan gagal sementara | Tangani error token kedaluwarsa dengan alur reconnect Drive 1 ketukan |

---

## 12. Struktur Kode dan Paket

Satu repositori Flutter dengan pemisahan tegas antara fitur lintas platform dan fitur khusus HP agar `flutter build web` selalu bersih.

```text
bimora/
├─ docs/
│  ├─ design.md                 # dokumen rancangan ini
│  └─ design-tokens.json        # token desain Bimora UI Kit v2.0
├─ assets/
│  ├─ fonts/                    # Plus Jakarta Sans (400–800)
│  ├─ logo/                     # bimora-primary.svg, bimora-symbol.svg
│  └─ app_icon/                 # bimora-app-icon.svg, bimora-icon-1024.png
├─ lib/
│  ├─ main.dart                 # entry point HP Android (semua fitur)
│  ├─ main_web.dart             # entry point Web Pembaca (baca + centang revisi)
│  ├─ app/
│  │  ├─ router.dart            # go_router + auth guard (mobile)
│  │  ├─ router_web.dart        # go_router hash strategy (web)
│  │  └─ theme.dart             # BimoraTheme & BimoraColors (Neobrutalism v2)
│  ├─ core/                     # util murni Dart: format waktu/tanggal, offset timestamp,
│  │                            # formatter Markdown, Result<T>, string UI Indonesia
│  ├─ data/
│  │  ├─ models/                # GuidanceSession, Summary, TimedPoint, RevisionItem, AudioRef
│  │  ├─ repositories/          # AuthRepository, SessionRepository (Firestore), RemoteConfigRepo
│  │  └─ local/                 # HP SAJA: sqflite helper & AudioChunkDao
│  ├─ features/
│  │  ├─ auth/                  # masuk, daftar, verifikasi email, lupa password
│  │  ├─ sessions/              # beranda, revisi aktif lintas sesi, filter, detail, salin Markdown
│  │  ├─ recording/             # HP SAJA: foreground service, perekam, pemotong, pemutar, impor
│  │  ├─ transcription/         # HP SAJA: Firebase AI Logic, gabung + offset waktu, layar koreksi
│  │  ├─ summary/               # HP SAJA: prompt, JSON schema parser, layar tinjau
│  │  └─ backup/                # HP SAJA: Google Sign-In, Drive (drive.file), verifikasi unggah
│  └─ shared/widgets/           # bimora_components.dart & widget reusable lintas platform
├─ test/
├─ firestore.rules
├─ firestore.indexes.json
├─ firebase.json
└─ .github/workflows/web.yml    # flutter build web --base-href "/bimora/" & deploy GitHub Pages
```

**Arsitektur lapisan:** Widget (UI) → Controller/Notifier (`flutter_riverpod`) → Repository → Sumber data (Firestore, `sqflite`, Firebase AI Logic, Google Drive). Widget tidak pernah memanggil Firebase atau plugin perangkat secara langsung.

**Pemisahan Web:** `main_web.dart` dan seluruh berkas yang diimpornya **tidak boleh** mengimpor `features/recording`, `features/transcription`, `features/summary`, `features/backup`, atau `data/local`. CI menjalankan `flutter build web --target lib/main_web.dart --base-href "/bimora/"` pada setiap push untuk menangkap pelanggaran impor lebih awal.

### Paket yang Diusulkan (Cek Versi Terbaru saat Setup)

| Kebutuhan | Paket | Catatan |
| --- | --- | --- |
| State | `flutter_riverpod` | Ringkas, testable |
| Navigasi | `go_router` | Auth guard; hash URL di Web |
| Firebase | `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_ai`, `firebase_remote_config`, `firebase_app_check` | Setup via `flutterfire configure` + `firebase init ailogic` |
| UI & Aset | `flutter_svg` | Render logo SVG Bimora |
| Rekam | `record` | AAC, mono, 32–48 kbps |
| Pemutar | `just_audio` | Seek ke posisi `waktu_detik` tertentu |
| Layanan latar | `flutter_foreground_task` | Uji di minimal 3 merek HP (layar mati & panggilan masuk) |
| Berkas | `path_provider`, `file_picker` | Penyimpanan internal & impor audio |
| Database lokal | `sqflite`, `path` | Tabel `audio_chunks` |
| Google Drive | `google_sign_in`, `googleapis`, `http` | Scope `drive.file`, resumable upload |

### Strategi Pengujian
- **Unit test:** konversi offset timestamp lintas potongan, parser JSON rangkuman, formatter Markdown, filter dosen/bab & agregasi revisi belum selesai.
- **Security Rules test (Firebase Emulator):** akun A tidak bisa baca/tulis/hapus dokumen akun B; validasi schema field berjalan benar.
- **Widget test:** layar Beranda (filter, pencarian, revisi aktif), Detail, dan centang revisi.
- **Uji perangkat nyata:** perekaman 60 menit dengan layar terkunci dan simulasi panggilan masuk di minimal 3 merek HP berbeda.

---

## 13. Peta Navigasi dan Rancangan Layar

### Peta Navigasi

```text
Mulai ─► cek login
          ├─ belum ─► Masuk ◄─► Daftar ─► Verifikasi email
          └─ sudah ─► Beranda (Daftar Bimbingan)
                       ├─ Ringkasan "Revisi Belum Selesai" lintas sesi
                       ├─ Filter (Pembimbing, Bab/Topik) & Pencarian
                       ├─ Pengaturan (HP: Drive, hapus lokal, hapus akun, keluar | Web: keluar)
                       ├─ Detail Bimbingan (+ Salin Markdown)
                       │    ├─ tab Ringkasan (ketuk poin ─► putar audio di HP)
                       │    ├─ tab Transkrip ─► Koreksi (HP)
                       │    ├─ tab Revisi (centang selesai di HP & Web)
                       │    └─ tab Audio (HP saja) ─► Putar / Cadangkan ke Drive
                       └─ Bimbingan Baru (+) [HP saja]
                            └─ Rekam / Impor ─► Daftar Potongan
                               ─► Transkripsi ─► Koreksi ─► Rangkum
                               ─► Tinjau ─► Simpan ke Firestore
```

### Status Sesi Bimbingan
`draf` (baru dibuat/rekaman tersimpan) → `ditranskripsi` (semua potongan jadi teks) → `dikoreksi` (transkrip selesai diperiksa) → `selesai` (rangkuman disimpan ke Firestore). Pengguna dapat berhenti dan melanjutkan di tahap mana pun.

### Tata Letak Layar (Gaya Friendly Neobrutalism)

**Beranda (HP):**
- Latar `ivory` (`#FAF9F6`), AppBar dengan logo `bimora.` + tombol Pengaturan.
- Kartu ringkas warna `lemon` (`#F5E98B`) dengan outline `2 px` & hard shadow: **"5 Revisi Belum Selesai · Lihat semua →"** (sembunyi/berubah `mint` jika semua selesai).
- Kolom pencarian + baris filter chip (`Semua`, `Pembimbing 1`, `Pembimbing 2`, `Bab 1..5`).
- Daftar `GuidanceSessionCard` (`white`, outline ink, shadow 4 px): judul topik, tanggal & dosen, badge status (`SELESAI`/`DRAF`), badge revisi (`3 REVISI`), badge audio (`BELUM DICADANGKAN` / `TERCADANG`).
- Tombol aksi mengambang (FAB) warna `purple` (`+ Bimbingan`).

**Perekam (HP):**
- Fokus bersih di tengah: timer besar `32:14` (`display`, weight 800), kartu indikator `Potongan ke-3 (02:14)`, badge status `● MEREKAM` warna `coral`.
- Tombol besar `Jeda` (`white`) dan `Selesai` (`purple`) dengan efek tekan *hard press*.
- Catatan pengingat: *"Layar boleh dikunci · Perekaman tetap berjalan di latar."*

**Detail Bimbingan (HP & Web):**
- Header: judul topik, tanggal, dosen, bab, tombol **Salin Markdown**.
- Tab: `Ringkasan` | `Transkrip` | `Revisi` | (`Audio` khusus HP).
- Di **Web (layar lebar)**: daftar sesi + filter + banner revisi aktif di panel kiri; detail sesi terpilih (dibungkus `SelectionArea`) di panel kanan.

**Prinsip Antarmuka:**
- Setiap layar memiliki state kosong (`BimoraEmptyState`), memuat, galat, dan offline yang jelas beserta tombol tindakan berikutnya.
- Proses transkripsi menampilkan progres per potongan (`BimoraProgressCard`) dan memungkinkan *retry* hanya pada potongan yang gagal.
- Status cadangan audio selalu terlihat di kartu Beranda dan tab Audio.

---

## 14. Tahapan Pengerjaan dan Milestone

Asumsi: dikerjakan sendiri, paruh waktu ~10 jam/minggu.

| Milestone | Hasil | Kriteria Selesai | Perkiraan |
| --- | --- | --- | --- |
| **M0 Validasi** | Catatan hasil uji AI Studio | 2–3 rekaman asli (pendek & ~1 jam) menghasilkan transkrip layak; durasi potongan (10 menit), format audio, prompt, dan akurasi timestamp tervalidasi | 2–4 hari |
| **M1 Fondasi & UI Kit** | Proyek Flutter, integrasi Bimora UI Kit v2, Firebase Auth, Firestore, Security Rules, CRUD catatan teks, filter & revisi aktif | Bisa daftar, masuk, membuat/mencari/memfilter catatan; akun A tidak bisa membaca data akun B (terbukti di Emulator) | 1–2 minggu |
| **M2 Perekaman** | Foreground service, rekam & potong per 10 menit, `sqflite`, pemutar `just_audio`, impor file | Rekaman 60 menit dengan layar terkunci menghasilkan potongan utuh di 3 merek HP berbeda | 2–3 minggu |
| **M3 Transkripsi** | Firebase AI Logic + Remote Config, transkripsi per potongan, penggabungan + offset waktu, layar koreksi + putar dari sini | Rekaman 60 menit menjadi transkrip terkoreksi; potongan gagal bisa diulang tanpa mengulang yang sudah berhasil | ~2 minggu |
| **M4 Rangkuman** | Prompt + Structured JSON, layar tinjau, simpan ke Firestore, salin Markdown | Rangkuman & revisi (dengan `waktu_detik`) tersimpan benar; mengetuk poin memutar audio di posisi tepat | 1–2 minggu |
| **M5 Web Pembaca** | Build `main_web.dart`, deploy GitHub Pages, `SelectionArea`, centang revisi, Authorized Domain | Dari laptop: buka URL, masuk, baca/salin catatan, filter dosen/bab, dan centang revisi tersinkron ke HP | 3–5 hari |
| **M6 Cadangan Drive** | Login Google, unggah manual resumable ke `Bimora/` (`drive.file`), verifikasi ukuran, penanganan token kedaluwarsa | Audio terunggah & terlihat di folder `Bimora/` Drive, `drive_file_id` tercatat, salinan lokal yang tercadang bisa dihapus aman | 1–2 minggu |
| **M7 Polesan & Rilis** | Hapus akun lengkap, App Check, penanganan galat menyeluruh, ikon aplikasi, uji akhir | Build rilis stabil di beberapa HP, siap uji terbatas satu angkatan | 1–2 minggu |

**M0 sampai M4 adalah versi pertama yang sudah bisa dipakai untuk bimbingan sungguhan.** M5 dapat dikerjakan paralel segera setelah M1 selesai; M6 bergantung pada M2 dan tidak memblokir M3/M4.

### Titik Keputusan Lanjut atau Berhenti
1. **Setelah M0:** apakah kualitas transkrip campuran ID–EN dan akurasi timestamp layak? Jika tidak, perbaiki prompt/durasi potongan/strategi sebelum mulai M1.
2. **Setelah M2:** apakah perekaman latar stabil di HP nyata? Jika tidak, jadikan perekam bawaan HP + fitur impor sebagai alur utama.
3. **Setelah M4:** pakai langsung untuk 2–3 bimbingan sungguhan dulu sebelum mengerjakan M6 (Drive) dan M7 (Rilis).

---

## 15. Lampiran Fase 0 — Panduan Validasi di Google AI Studio

Sebelum menulis kode aplikasi, uji 2–3 rekaman bimbingan asli (minimal satu rekaman pendek 5–10 menit dan satu rekaman panjang ~45–60 menit yang dipotong per 10 menit) di Google AI Studio.

### A. Draf Prompt Tahap 1 (Transkripsi per Potongan)

```text
Anda adalah asisten transkripsi untuk sesi bimbingan Tugas Akhir mahasiswa di Indonesia.
Transkripsikan rekaman audio ini secara akurat dan apa adanya dalam Bahasa Indonesia.

Aturan:
1. Pertahankan istilah teknis, nama framework, konsep akademik, dan kata berbahasa Inggris sesuai aslinya.
2. Beri label pembicara di awal giliran bicara jika dapat dibedakan dengan jelas (gunakan "Dosen:" dan "Mahasiswa:"). Jika ragu, gunakan "Pembicara:".
3. Sertakan penanda waktu [MM:SS] di setiap pergantian pembicara atau tiap awal paragraf baru.
4. Jangan mengarang atau menebak kata yang tidak terdengar jelas; tulis [tidak jelas] pada bagian tersebut.
5. Jangan merangkum — tulis isi percakapan secara lengkap.
```

### B. Draf Prompt & Skema JSON Tahap 2 (Rangkuman Terstruktur)

```text
Anda adalah asisten catatan bimbingan Tugas Akhir.
Berdasarkan transkrip bimbingan berikut, buat rangkuman terstruktur dalam Bahasa Indonesia dalam format JSON sesuai skema yang diberikan.

Aturan ketat:
1. HANYA gunakan informasi yang benar-benar ada di transkrip. Jangan menambah saran, asumsi, atau keputusan yang tidak diucapkan.
2. Jika suatu poin atau keputusan masih ambigu di transkrip, masukkan ke "pertanyaan_terbuka" atau beri keterangan "(perlu konfirmasi)".
3. Untuk setiap item pada poin_bahasan, keputusan, pertanyaan_terbuka, dan revisi, isi "waktu_detik" dengan bilangan bulat (detik dari awal sesi berdasarkan penanda waktu [MM:SS] di transkrip) yang paling relevan. Isi null jika tidak dapat ditentukan.
4. Pisahkan tindakan perbaikan konkret yang diminta dosen ke dalam daftar "revisi" sebagai kalimat perintah singkat dan jelas.
```

**Target Skema JSON Keluaran:**

```json
{
  "singkat": "Ringkasan 2-4 kalimat mengenai inti bimbingan hari ini.",
  "poin_bahasan": [
    { "teks": "Pembahasan metodologi pengumpulan data di Bab 3.", "waktu_detik": 145 }
  ],
  "keputusan": [
    { "teks": "Dataset dikurangi menjadi periode 2023-2025.", "waktu_detik": 780 }
  ],
  "pertanyaan_terbuka": [
    { "teks": "Apakah perlu validasi ke narasumber kedua? (perlu konfirmasi)", "waktu_detik": 1320 }
  ],
  "revisi": [
    { "teks": "Tambahkan diagram alur sistem di Subbab 3.2.", "waktu_detik": 910 }
  ]
}
```

### C. Checklist Kriteria Lulus Fase 0
- [ ] Format rekaman dari perekam HP (M4A/AAC/MP3/WAV) & ukuran file per 10 menit sudah tercatat (target ≤ 10 MB/potongan).
- [ ] Potongan 10 menit tidak mengalami pemotongan jawaban (*output token truncation*) pada model Gemini yang dipilih.
- [ ] Istilah teknis ID–EN dan suara dosen yang agak pelan tertangkap dengan tingkat koreksi manual yang masih ringan (< 5 menit koreksi per 30 menit audio).
- [ ] Penanda waktu `[MM:SS]` dari potongan 10 menit cukup akurat (deviasi wajar ±5–15 detik saat dicek manual).
- [ ] Output JSON Tahap 2 konsisten mengikuti skema, tidak halusinasi, dan semua revisi utama dari dosen masuk ke array `revisi`.
- [ ] Nama model Gemini yang dipakai pada uji coba (Tahap 1 & Tahap 2) dicatat untuk nilai default Remote Config.
