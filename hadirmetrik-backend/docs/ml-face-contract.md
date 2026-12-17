# Panduan Face Recognition ML & Kontrak Plug-and-Play (HadirMetrik)

Sistem verifikasi wajah di HadirMetrik dirancang **modular (plug-and-play)** dan memiliki **tombol ON/OFF**, sehingga:
1. Sudah bisa langsung berjalan sekarang menggunakan **InsightFace SCRFD + ArcFace (ONNX Runtime) + Cosine Similarity**.
2. Bisa dimatikan sementara (**OFF**) kapan saja tanpa mengganggu fitur absensi lain.
3. Siap menerima model/API buatan tim ML lain tanpa perlu mengubah kode Flutter maupun alur `ClockController` di Laravel.

---

## 1. Cara Mengatur ON / OFF Verifikasi Wajah

Ada 2 cara (berlaku langsung tanpa restart jika lewat HR Settings):

### A. Lewat API Pengaturan HR (`PUT /api/v1/hr/settings`)
```json
{
  "group": "attendance",
  "settings": {
    "require_face_clock_in": false,
    "face_verification_driver": "onnx_arcface",
    "face_verify_threshold": "0.45",
    "face_external_api_url": ""
  }
}
```
- `require_face_clock_in = false` → **OFF** (absen tetap lolos tanpa diblokir verifikasi wajah).
- `require_face_clock_in = true` → **ON** (menggunakan driver aktif).

### B. Lewat `.env`
```env
FACE_VERIFICATION_ENABLED=true
FACE_VERIFICATION_DRIVER=onnx_arcface
FACE_VERIFY_THRESHOLD=0.45
FACE_MODEL_VARIANT=buffalo_s
FACE_SERVICE_URL=http://127.0.0.1:8001
FACE_EXTERNAL_API_URL=
```

---

## 2. Engine Bawaan: SCRFD + ArcFace (ONNX Runtime)

### Download Model (sekali saja per komputer)
```bash
# Versi ringan & cepat (MobileFaceNet ArcFace, ~15 MB)
python scripts/download_models.py --variant buffalo_s

# Opsional: versi akurasi maksimal (ResNet50 ArcFace, ~180 MB)
python scripts/download_models.py --variant buffalo_l
```

### Menjalankan FastAPI Service Lokal (Disarankan untuk Demo/Produksi)
```bash
uvicorn scripts.face_service:app --host 127.0.0.1 --port 8001
```
Jika FastAPI tidak dijalankan, Laravel otomatis memakai fallback CLI (`scripts/face_verifier.py`).

---

## 3. Kontrak "Tinggal Taruh" untuk Tim ML

Jika tim ML membuat service sendiri (FastAPI / Flask / Django), cukup ubah:
- `face_verification_driver = "external_api"`
- `face_external_api_url = "http://127.0.0.1:8002"` (URL service tim ML)

### Endpoint `POST /verify` (Wajib)
**Request JSON dari Laravel:**
```json
{
  "probe_path": "D:/.../storage/app/private/attendance_photos/1/clock_in.jpg",
  "gallery_embeddings": [[0.012, -0.044, ...]],
  "gallery_paths": ["D:/.../storage/app/private/face_samples/1/v1/sample_0_front.jpg"],
  "threshold": 0.45
}
```

**Response JSON yang diharapkan Laravel:**
```json
{
  "matched": true,
  "score": 78.4,
  "similarity": 0.784,
  "model_version": "tim_ml_v1",
  "message": "Wajah terverifikasi cocok."
}
```

### Endpoint `POST /extract` (Opsional, dipanggil saat pendaftaran wajah)
**Request:** `{"image_path": "D:/.../sample_0_front.jpg"}`  
**Response:**
```json
{
  "detected": true,
  "embedding": [0.012, -0.044, ...],
  "det_score": 0.96,
  "model_version": "tim_ml_v1",
  "message": "Embedding wajah berhasil diekstrak."
}
```

---

## 4. Evaluasi Akurasi Model (FAR, FRR, Confusion Matrix)

Siapkan folder foto uji dengan struktur `dataset/<nama_orang>/*.jpg` (minimal 2 orang, masing-masing 2+ foto), lalu jalankan:

```bash
python scripts/evaluate_face_model.py --dataset ./dataset_uji --threshold 0.45 --output-json eval_report.json
```

Script ini akan menampilkan **Confusion Matrix (TP/TN/FP/FN)**, **Accuracy, Precision, Recall, F1-Score**, **FAR & FRR**, serta tabel perbandingan *threshold* `0.25 – 0.75` untuk laporan/presentasi.
