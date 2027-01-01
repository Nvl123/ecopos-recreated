# ECO POS — Agent Guidelines

Gunakan **[PLAYBOOK.md](PLAYBOOK.md)** sebagai satu-satunya sumber acuan utama (*single source of truth*) untuk roadmap, arsitektur, aturan eksekusi, dan checkpoint progres proyek ini.

## Protokol Wajib Update Playbook & Persentase

Setiap kali sebuah sub-fase selesai (`[x]`) atau daftar sub-fase di **Bagian 5** `PLAYBOOK.md` ditambah/dihapus, model **WAJIB**:

1. **Verifikasi dulu sebelum menandai selesai** — jangan tandai `[x]` atau menaikkan persentase sebelum:
   - `flutter analyze` menghasilkan `No issues found!`
   - `flutter test` lulus seluruhnya.
2. **Perbarui keempat bagian berikut di `PLAYBOOK.md` pada giliran yang sama:**
   - Checkbox sub-fase di **Bagian 5** (`[ ]` / `[-]` → `[x]`).
   - Kolom `Status` & `Progress` baris fase terkait di **Bagian 2** (`**XX%** (selesai/total)`).
   - Banner **Total Penyelesaian Proyek**, progress bar 20 blok, dan baris **`TOTAL`** di **Bagian 2**.
   - Satu baris baru di **Log Checkpoint** (**Bagian 7**).
3. **Gunakan rumus eksak (jangan diperkirakan):**
   - Hitung **hanya** checkbox sub-fase bernomor (`0.1`–`6.3`) di Bagian 5.
   - Persentase per fase: `round(selesai_fase / total_fase * 100)% (selesai_fase/total_fase)`.
   - Persentase keseluruhan: `round(total_selesai / total_subfase * 100, 1)%`.
   - Progress bar 20 blok: `filled = round(persentase / 5)` blok `█` diikuti `(20 - filled)` blok `░`.
   - Jumlah fase penuh: hitung jumlah fase yang bernilai `100%` dari total `7` fase.
   - Status fase: `Belum mulai` (`0%`), `Berjalan` (`1%–99%`), `Selesai` (`100%`). Status `TOTAL`: `Selesai` hanya jika `100.0%`.

## Batasan Proyek

- Jangan pernah commit `.env`, `.dev.vars`, atau file *keystore* rahasia.
- Jangan melakukan `git push` kecuali pengguna memintanya secara eksplisit.
- Tambahkan paket pihak ketiga ke `pubspec.yaml` hanya saat fase terkait mulai dikerjakan.
- Untuk **Fase 3**, gunakan arsitektur **Cloudflare Workers + D1 + R2** dengan strategi sinkronisasi **Opsi 1 (Near-Realtime)**: push saat ada perubahan lokal, pull saat aplikasi dibuka/resume, polling ringan berkala, dan tombol/refresh manual.
- Berkomunikasi dengan ringkas dalam bahasa Indonesia dan sertakan tautan file `file:///` yang dapat diklik.
