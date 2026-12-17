#!/usr/bin/env python3
"""
HadirMetrik Deep Learning Face Recognition Engine
Pipeline:
  1. SCRFD (CNN) -> Face Detection + 5-Point Facial Landmarks
  2. Similarity Transform -> 112x112 Aligned Face Crop
  3. ArcFace (CNN / ONNX Runtime) -> 512-D L2-Normalized Face Embedding
  4. Cosine Similarity -> 1:1 Identity Verification
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path
from typing import Any, List, Optional, Sequence, Tuple

import cv2
import numpy as np
import onnxruntime as ort

# Standard ArcFace 112x112 5-point reference landmarks
ARCFACE_DST = np.array(
    [
        [38.2946, 51.6963],
        [73.5318, 51.5014],
        [56.0252, 71.7366],
        [41.5493, 92.3655],
        [70.7299, 92.2041],
    ],
    dtype=np.float32,
)

VARIANT_CONFIGS = {
    "buffalo_s": {
        "detector": "det_500m.onnx",
        "recognizer": "w600k_mbf.onnx",
        "model_version": "insightface_arcface_buffalo_s_v1",
    },
    "buffalo_l": {
        "detector": "det_10g.onnx",
        "recognizer": "w600k_r50.onnx",
        "model_version": "insightface_arcface_buffalo_l_v1",
    },
}


@dataclass
class DetectedFace:
    bbox: np.ndarray  # [x1, y1, x2, y2]
    score: float
    kps: np.ndarray  # (5, 2)


def _nms(dets: np.ndarray, thresh: float = 0.4) -> List[int]:
    x1 = dets[:, 0]
    y1 = dets[:, 1]
    x2 = dets[:, 2]
    y2 = dets[:, 3]
    scores = dets[:, 4]

    areas = (x2 - x1 + 1.0) * (y2 - y1 + 1.0)
    order = scores.argsort()[::-1]

    keep: List[int] = []
    while order.size > 0:
        i = int(order[0])
        keep.append(i)
        xx1 = np.maximum(x1[i], x1[order[1:]])
        yy1 = np.maximum(y1[i], y1[order[1:]])
        xx2 = np.minimum(x2[i], x2[order[1:]])
        yy2 = np.minimum(y2[i], y2[order[1:]])

        w = np.maximum(0.0, xx2 - xx1 + 1.0)
        h = np.maximum(0.0, yy2 - yy1 + 1.0)
        inter = w * h
        ovr = inter / (areas[i] + areas[order[1:]] - inter + 1e-6)
        inds = np.where(ovr <= thresh)[0]
        order = order[inds + 1]
    return keep


def _distance2bbox(points: np.ndarray, distance: np.ndarray) -> np.ndarray:
    x1 = points[:, 0] - distance[:, 0]
    y1 = points[:, 1] - distance[:, 1]
    x2 = points[:, 0] + distance[:, 2]
    y2 = points[:, 1] + distance[:, 3]
    return np.stack([x1, y1, x2, y2], axis=-1)


def _distance2kps(points: np.ndarray, distance: np.ndarray) -> np.ndarray:
    preds = []
    for i in range(0, distance.shape[1], 2):
        px = points[:, i % 2] + distance[:, i]
        py = points[:, i % 2 + 1] + distance[:, i + 1]
        preds.append(px)
        preds.append(py)
    return np.stack(preds, axis=-1)


def align_face(img_bgr: np.ndarray, kps: np.ndarray, image_size: int = 112) -> np.ndarray:
    dst = ARCFACE_DST.copy()
    if image_size != 112:
        dst = dst * (image_size / 112.0)
    m, _ = cv2.estimateAffinePartial2D(kps.astype(np.float32), dst, method=cv2.LMEDS)
    if m is None:
        # Fallback to bounding crop resize if affine estimation fails
        x_min, y_min = np.maximum(0, kps.min(axis=0).astype(int) - 20)
        x_max, y_max = kps.max(axis=0).astype(int) + 20
        crop = img_bgr[y_min:y_max, x_min:x_max]
        if crop.size == 0:
            return cv2.resize(img_bgr, (image_size, image_size))
        return cv2.resize(crop, (image_size, image_size))
    return cv2.warpAffine(img_bgr, m, (image_size, image_size), borderValue=0.0)


def cosine_similarity(emb1: Sequence[float] | np.ndarray, emb2: Sequence[float] | np.ndarray) -> float:
    v1 = np.asarray(emb1, dtype=np.float32).flatten()
    v2 = np.asarray(emb2, dtype=np.float32).flatten()
    if v1.size == 0 or v1.shape != v2.shape:
        return 0.0
    n1 = float(np.linalg.norm(v1))
    n2 = float(np.linalg.norm(v2))
    if n1 < 1e-8 or n2 < 1e-8:
        return 0.0
    return float(np.dot(v1, v2) / (n1 * n2))


class FaceRecognitionEngine:
    """Thread-safe ONNX Runtime wrapper for SCRFD + ArcFace."""

    def __init__(
        self,
        variant: Optional[str] = None,
        models_root: Optional[str | Path] = None,
        det_thresh: float = 0.45,
        nms_thresh: float = 0.40,
        det_size: Tuple[int, int] = (640, 640),
    ) -> None:
        self.variant = variant or os.environ.get("FACE_MODEL_VARIANT", "buffalo_s")
        if self.variant not in VARIANT_CONFIGS:
            raise ValueError(f"Unsupported model variant: {self.variant}")

        cfg = VARIANT_CONFIGS[self.variant]
        self.model_version = cfg["model_version"]
        self.det_thresh = det_thresh
        self.nms_thresh = nms_thresh
        self.det_size = det_size

        base_dir = Path(models_root) if models_root else Path(__file__).resolve().parent.parent / "ml_models"
        model_dir = base_dir / self.variant
        det_path = model_dir / cfg["detector"]
        rec_path = model_dir / cfg["recognizer"]

        if not det_path.exists() or not rec_path.exists():
            raise FileNotFoundError(
                f"ONNX model files missing in {model_dir}. "
                f"Run: python scripts/download_models.py --variant {self.variant}"
            )

        sess_opts = ort.SessionOptions()
        sess_opts.intra_op_num_threads = max(1, min(4, os.cpu_count() or 2))
        providers = ["CPUExecutionProvider"]

        self.det_session = ort.InferenceSession(str(det_path), sess_options=sess_opts, providers=providers)
        self.rec_session = ort.InferenceSession(str(rec_path), sess_options=sess_opts, providers=providers)

        self.det_input_name = self.det_session.get_inputs()[0].name
        self.rec_input_name = self.rec_session.get_inputs()[0].name
        self._anchor_cache: dict[Tuple[int, int, int], np.ndarray] = {}

    def _get_anchor_centers(self, height: int, width: int, stride: int, num_anchors: int = 2) -> np.ndarray:
        key = (height, width, stride)
        if key not in self._anchor_cache:
            centers = np.stack(np.mgrid[:height, :width][::-1], axis=-1).astype(np.float32)
            centers = (centers * stride).reshape((-1, 2))
            if num_anchors > 1:
                centers = np.stack([centers] * num_anchors, axis=1).reshape((-1, 2))
            self._anchor_cache[key] = centers
        return self._anchor_cache[key]

    def detect(self, img_bgr: np.ndarray) -> List[DetectedFace]:
        if img_bgr is None or img_bgr.size == 0:
            return []

        input_w, input_h = self.det_size
        im_ratio = float(img_bgr.shape[0]) / float(img_bgr.shape[1])
        model_ratio = float(input_h) / float(input_w)
        if im_ratio > model_ratio:
            new_h = input_h
            new_w = max(1, int(new_h / im_ratio))
        else:
            new_w = input_w
            new_h = max(1, int(new_w * im_ratio))

        det_scale = float(new_h) / float(img_bgr.shape[0])
        resized = cv2.resize(img_bgr, (new_w, new_h))
        det_img = np.zeros((input_h, input_w, 3), dtype=np.uint8)
        det_img[:new_h, :new_w, :] = resized

        blob = cv2.dnn.blobFromImage(
            det_img,
            1.0 / 128.0,
            (input_w, input_h),
            (127.5, 127.5, 127.5),
            swapRB=True,
        )
        net_outs = self.det_session.run(None, {self.det_input_name: blob})

        fmc = 3
        strides = [8, 16, 32]
        num_anchors = 2

        scores_list: List[np.ndarray] = []
        bboxes_list: List[np.ndarray] = []
        kpss_list: List[np.ndarray] = []

        for idx, stride in enumerate(strides):
            scores = net_outs[idx]
            bbox_preds = net_outs[idx + fmc] * stride
            kps_preds = net_outs[idx + fmc * 2] * stride

            if scores.ndim == 3:
                scores = scores[0]
            if bbox_preds.ndim == 3:
                bbox_preds = bbox_preds[0]
            if kps_preds.ndim == 3:
                kps_preds = kps_preds[0]

            scores = scores.reshape(-1)
            height = input_h // stride
            width = input_w // stride
            anchor_centers = self._get_anchor_centers(height, width, stride, num_anchors)

            pos_inds = np.where(scores >= self.det_thresh)[0]
            if pos_inds.size == 0:
                continue

            bboxes = _distance2bbox(anchor_centers, bbox_preds)
            kpss = _distance2kps(anchor_centers, kps_preds).reshape((-1, 5, 2))

            scores_list.append(scores[pos_inds][:, None])
            bboxes_list.append(bboxes[pos_inds])
            kpss_list.append(kpss[pos_inds])

        if not scores_list:
            return []

        scores_all = np.vstack(scores_list)
        bboxes_all = np.vstack(bboxes_list) / det_scale
        kpss_all = np.vstack(kpss_list) / det_scale

        pre_det = np.hstack((bboxes_all, scores_all)).astype(np.float32, copy=False)
        order = scores_all.ravel().argsort()[::-1]
        pre_det = pre_det[order, :]
        kpss_all = kpss_all[order, :, :]

        keep = _nms(pre_det, self.nms_thresh)
        faces: List[DetectedFace] = []
        for idx in keep:
            faces.append(
                DetectedFace(
                    bbox=pre_det[idx, :4],
                    score=float(pre_det[idx, 4]),
                    kps=kpss_all[idx],
                )
            )
        return faces

    def select_primary_face(self, faces: List[DetectedFace], img_shape: Tuple[int, ...]) -> Optional[DetectedFace]:
        if not faces:
            return None
        if len(faces) == 1:
            return faces[0]

        h, w = img_shape[:2]
        img_cx, img_cy = w / 2.0, h / 2.0

        def rank_key(face: DetectedFace) -> float:
            x1, y1, x2, y2 = face.bbox
            area = max(1.0, float((x2 - x1) * (y2 - y1)))
            cx, cy = (x1 + x2) / 2.0, (y1 + y2) / 2.0
            dist_penalty = ((cx - img_cx) ** 2 + (cy - img_cy) ** 2) * 0.5
            return area - dist_penalty

        return max(faces, key=rank_key)

    def get_embedding_from_aligned(self, aligned_bgr: np.ndarray) -> np.ndarray:
        blob = cv2.dnn.blobFromImage(
            aligned_bgr,
            1.0 / 127.5,
            (112, 112),
            (127.5, 127.5, 127.5),
            swapRB=True,
        )
        emb = self.rec_session.run(None, {self.rec_input_name: blob})[0][0]
        norm = float(np.linalg.norm(emb))
        if norm > 1e-8:
            emb = emb / norm
        return emb.astype(np.float32)

    def extract_from_bgr(self, img_bgr: np.ndarray) -> Optional[dict[str, Any]]:
        faces = self.detect(img_bgr)
        face = self.select_primary_face(faces, img_bgr.shape)
        if face is None:
            return None

        aligned = align_face(img_bgr, face.kps, image_size=112)
        embedding = self.get_embedding_from_aligned(aligned)
        return {
            "embedding": [round(float(x), 6) for x in embedding.tolist()],
            "det_score": round(float(face.score), 4),
            "bbox": [round(float(v), 1) for v in face.bbox.tolist()],
            "face_count": len(faces),
            "model_version": self.model_version,
        }

    def extract_from_path(self, img_path: str) -> Optional[dict[str, Any]]:
        if not img_path or not os.path.exists(img_path):
            return None
        img = cv2.imread(img_path)
        if img is None:
            return None
        return self.extract_from_bgr(img)

    def check_liveness(
        self,
        img_bgr: np.ndarray,
        bbox: Sequence[float],
        liveness_threshold: float = 0.45,
    ) -> dict[str, Any]:
        """
        Passive Anti-Spoofing / Liveness check on the detected face region.
        Combines:
          1. Focus/Texture sharpness (Laplacian variance)
          2. Screen Moire / Print frequency ratio (2D FFT)
          3. Skin chrominance diversity (YCrCb + HSV)
          4. Exposure / glare sanity
        """
        h, w = img_bgr.shape[:2]
        x1 = max(0, int(bbox[0]))
        y1 = max(0, int(bbox[1]))
        x2 = min(w, int(bbox[2]))
        y2 = min(h, int(bbox[3]))

        crop = img_bgr[y1:y2, x1:x2]
        if crop.size == 0 or crop.shape[0] < 32 or crop.shape[1] < 32:
            return {
                "passed": False,
                "liveness_score": 0.0,
                "method": "passive_cv_liveness",
                "reason": "Area wajah terlalu kecil untuk uji liveness.",
                "signals": {},
            }

        resized = cv2.resize(crop, (128, 128))
        gray = cv2.cvtColor(resized, cv2.COLOR_BGR2GRAY)

        # 1. Sharpness / texture richness (too blurry < 18 or unnaturally harsh print edges)
        lap_var = float(cv2.Laplacian(gray, cv2.CV_64F).var())
        sharpness_score = min(1.0, max(0.0, (lap_var - 15.0) / 85.0))

        # 2. 2D FFT high-frequency energy ratio (detects screen pixel-grid moire)
        f = np.fft.fftshift(np.fft.fft2(gray.astype(np.float32)))
        mag = np.abs(f)
        cy, cx = 64, 64
        yy, xx = np.ogrid[:128, :128]
        r = np.sqrt((yy - cy) ** 2 + (xx - cx) ** 2)
        low_energy = float(np.mean(mag[(r >= 4) & (r < 24)])) + 1e-6
        high_energy = float(np.mean(mag[(r >= 36) & (r < 60)]))
        hf_ratio = high_energy / low_energy
        # Real faces have moderate hf_ratio (~0.05..0.35); moire screens spike higher (>0.55)
        moire_score = 1.0 if hf_ratio <= 0.42 else max(0.0, 1.0 - (hf_ratio - 0.42) / 0.35)

        # 3. Color & skin chrominance diversity (YCrCb + HSV)
        ycrcb = cv2.cvtColor(resized, cv2.COLOR_BGR2YCrCb)
        hsv = cv2.cvtColor(resized, cv2.COLOR_BGR2HSV)
        cr_std = float(np.std(ycrcb[:, :, 1]))
        cb_std = float(np.std(ycrcb[:, :, 2]))
        sat_std = float(np.std(hsv[:, :, 1]))
        chroma_score = min(1.0, max(0.0, ((cr_std + cb_std) / 2.0 - 3.0) / 10.0)) * 0.6 + min(
            1.0, max(0.0, (sat_std - 8.0) / 25.0)
        ) * 0.4

        # 4. Exposure & screen-glare check
        mean_luma = float(np.mean(gray))
        glare_ratio = float(np.mean(gray > 248))
        exposure_ok = 35.0 <= mean_luma <= 225.0 and glare_ratio < 0.18
        exposure_score = 1.0 if exposure_ok else 0.25

        liveness_score = round(
            (sharpness_score * 0.35)
            + (moire_score * 0.25)
            + (chroma_score * 0.25)
            + (exposure_score * 0.15),
            4,
        )
        passed = (
            liveness_score >= liveness_threshold
            and exposure_ok
            and sharpness_score >= 0.10
            and chroma_score >= 0.10
        )

        reason = "Uji liveness lolos."
        if not exposure_ok:
            reason = "Pencahayaan tidak wajar atau terdeteksi pantulan layar (glare)."
        elif sharpness_score < 0.10 or chroma_score < 0.10:
            reason = "Tekstur atau warna kulit wajah tidak alami (indikasi foto/layar datar)."
        elif not passed:
            reason = "Indikasi spoof/foto layar terdeteksi pada uji liveness."

        return {
            "passed": bool(passed),
            "liveness_score": liveness_score,
            "threshold": liveness_threshold,
            "method": "passive_cv_liveness",
            "reason": reason,
            "signals": {
                "laplacian_var": round(lap_var, 2),
                "fft_hf_ratio": round(hf_ratio, 4),
                "cr_std": round(cr_std, 2),
                "cb_std": round(cb_std, 2),
                "mean_luma": round(mean_luma, 1),
                "glare_ratio": round(glare_ratio, 4),
            },
        }

    def verify(
        self,
        probe_path: str,
        gallery_embeddings: Optional[List[Sequence[float]]] = None,
        gallery_paths: Optional[List[str]] = None,
        threshold: float = 0.45,
        require_liveness: bool = False,
        liveness_threshold: float = 0.45,
    ) -> dict[str, Any]:
        if not probe_path or not os.path.exists(probe_path):
            return {
                "matched": False,
                "liveness_passed": False,
                "score": 0.0,
                "similarity": 0.0,
                "confidence": 0.0,
                "threshold": threshold,
                "model_version": self.model_version,
                "message": "Foto presensi tidak ditemukan.",
            }

        img_bgr = cv2.imread(probe_path)
        if img_bgr is None:
            return {
                "matched": False,
                "liveness_passed": False,
                "score": 0.0,
                "similarity": 0.0,
                "confidence": 0.0,
                "threshold": threshold,
                "model_version": self.model_version,
                "message": "Foto presensi tidak dapat dibaca.",
            }

        probe = self.extract_from_bgr(img_bgr)
        if probe is None:
            return {
                "matched": False,
                "liveness_passed": False,
                "score": 0.0,
                "similarity": 0.0,
                "confidence": 0.0,
                "threshold": threshold,
                "model_version": self.model_version,
                "message": "Wajah tidak terdeteksi dengan jelas pada foto presensi. Pastikan pencahayaan cukup dan wajah menghadap kamera.",
            }

        liveness = self.check_liveness(img_bgr, probe["bbox"], liveness_threshold=liveness_threshold)
        if require_liveness and not liveness["passed"]:
            return {
                "matched": False,
                "liveness_passed": False,
                "liveness": liveness,
                "score": 0.0,
                "similarity": 0.0,
                "confidence": 0.0,
                "det_score": probe["det_score"],
                "threshold": threshold,
                "model_version": self.model_version,
                "message": f"Uji liveness ditolak: {liveness['reason']}",
            }

        probe_emb = np.asarray(probe["embedding"], dtype=np.float32)
        candidates: List[Tuple[str, np.ndarray]] = []

        if gallery_embeddings:
            for idx, emb in enumerate(gallery_embeddings):
                arr = np.asarray(emb, dtype=np.float32)
                if arr.size == probe_emb.size:
                    candidates.append((f"embedding_{idx}", arr))

        if not candidates and gallery_paths:
            for gpath in gallery_paths:
                ext = self.extract_from_path(gpath)
                if ext is not None:
                    candidates.append((os.path.basename(gpath), np.asarray(ext["embedding"], dtype=np.float32)))

        if not candidates:
            return {
                "matched": False,
                "liveness_passed": bool(liveness["passed"]),
                "liveness": liveness,
                "score": 0.0,
                "similarity": 0.0,
                "confidence": 0.0,
                "threshold": threshold,
                "model_version": self.model_version,
                "message": "Wajah referensi tidak dapat diekstrak. Silakan lakukan pendaftaran wajah ulang.",
            }

        best_sim = -1.0
        best_sample = None
        for label, gal_emb in candidates:
            sim = cosine_similarity(probe_emb, gal_emb)
            if sim > best_sim:
                best_sim = sim
                best_sample = label

        clamped_sim = max(0.0, min(1.0, best_sim))
        percent_score = round(clamped_sim * 100.0, 1)
        is_matched = best_sim >= threshold

        return {
            "matched": bool(is_matched),
            "liveness_passed": bool(liveness["passed"]),
            "liveness": liveness,
            "score": percent_score,
            "similarity": round(float(best_sim), 4),
            "confidence": round(clamped_sim, 4),
            "det_score": probe["det_score"],
            "threshold": threshold,
            "matched_sample": best_sample,
            "model_version": self.model_version,
            "message": (
                f"Wajah terverifikasi cocok (Cosine Similarity: {best_sim:.3f} / {percent_score}%)."
                if is_matched
                else f"Verifikasi biometrik ditolak. Wajah tidak cocok (Cosine Similarity: {best_sim:.3f} < {threshold:.2f})."
            ),
        }
