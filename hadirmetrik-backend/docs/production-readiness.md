# HadirMetrik — Panduan Production Readiness (Phase 9 / M9)

Dokumen operasional ini melengkapi checklist **Phase 9 (M9)** di [roadmap.md](roadmap.md) agar sistem siap diuji, di-deploy, dan diaudit secara aman.

---

## 1. Kepatuhan Privasi & Retensi Data (UU No. 27 Tahun 2022 — UU PDP)

- **Retensi Otomatis Biometrik & Foto Presensi:**
  - Command: `php artisan hadirmetrik:purge-biometrics`
  - Mode simulasi (tanpa hapus): `php artisan hadirmetrik:purge-biometrics --dry-run`
  - Jadwal otomatis: berjalan setiap hari pukul **02:00** via Laravel Scheduler (`routes/console.php`).
  - Konfigurasi `.env`:
    - `DATA_RETENTION_BIOMETRIC_DAYS=30` (hapus foto sampel & embedding dari template yang `revoked`/`deleted` setelah 30 hari).
    - `DATA_RETENTION_ATTENDANCE_PHOTO_DAYS=90` (hapus foto clock-in/out lokal lebih tua dari 90 hari).
  - Setiap eksekusi purge tercatat di tabel `audit_logs` (`action = biometrics.purged`).
- **Pembatasan Akses Data Sensitif:**
  - Seluruh foto biometrik & lampiran disimpan di disk `local` privat (bukan `public/`).
  - Endpoint HR wajib melewati middleware `['auth:sanctum', 'password.changed', 'hr.role']`.

---

## 2. Backup & Uji Restore PostgreSQL

### Backup Harian (Contoh Cron Linux / Docker)
```bash
docker compose exec -T db pg_dump -U hadirmetrik -F c hadirmetrik > backup_$(date +%Y%m%d_%H%M).dump
```

### Uji Restore ke Database Staging
```bash
docker compose exec -T db pg_restore -U hadirmetrik -d hadirmetrik_staging --clean --if-exists < backup_YYYYMMDD_HHMM.dump
```
*Wajib dilakukan uji restore berkala minimal 1× per bulan untuk memastikan file backup valid.*

---

## 3. Keamanan Jaringan, TLS, & Service ML Internal

- **TLS / HTTPS:** Terminasi HTTPS melalui Nginx / Caddy di depan Laravel (`APP_URL=https://api.hadirmetrik.site`, `SESSION_SECURE_COOKIE=true`).
- **Isolasi Service ML (`face_service.py`):**
  - Bind **hanya** ke `127.0.0.1:8001` (jangan ekspos port 8001 ke publik).
  - Jalankan dengan process manager (`systemd` / `supervisor`):
    ```bash
    uvicorn scripts.face_service:app --host 127.0.0.1 --port 8001 --workers 2
    ```
- **Rate Limiting:** Semua route `/api/v1/*` sudah dilindungi `throttle:api`; endpoint login memiliki proteksi rate limit tersendiri.

---

## 4. Uji Beban (Load Test) Jam Puncak Presensi

Skenario puncak yang disarankan sebelum rilis produksi (misal dengan `k6` atau `locust`):
- **Target:** 100–300 pengguna melakukan `POST /api/v1/clock-in` serentak pada rentang 07:55–08:05.
- **Metrik yang dipantau:**
  - Latency P95 endpoint `/clock-in` < 1.5 detik (dengan FastAPI `face_service` aktif).
  - Error rate 5xx = 0%.
  - Queue backlog (`jobs` / `failed_jobs`) = 0.

---

## 5. Monitoring & Prosedur Incident / Rollback

- **Health Check Endpoint:** `GET /api/v1/health` (Laravel + DB) dan `GET http://127.0.0.1:8001/health` (ML Service).
- **Emergency Kill-Switch Verifikasi Wajah:**
  - Jika terjadi lonjakan gagal verifikasi wajah saat jam masuk, HR dapat langsung mematikan verifikasi wajah sementara melalui **Pengaturan Perusahaan → Keamanan → Verifikasi wajah (OFF)** atau set `FACE_VERIFICATION_ENABLED=false` di `.env` tanpa perlu redeploy kode.
- **Rollback Deployment:**
  1. Aktifkan maintenance mode: `php artisan down`
  2. Checkout tag/commit stabil sebelumnya + `composer install --no-dev`
  3. Rollback migrasi bila diperlukan: `php artisan migrate:rollback --step=1`
  4. Pulihkan layanan: `php artisan up`
