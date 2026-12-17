#!/usr/bin/env python3
"""
HadirMetrik Local FastAPI Face Recognition Microservice.
Keeps SCRFD + ArcFace ONNX models warm in RAM for low-latency verification (~100-250 ms).

Run:
    uvicorn scripts.face_service:app --host 127.0.0.1 --port 8001
"""

from __future__ import annotations

import os
import sys
from functools import lru_cache
from pathlib import Path
from typing import List, Optional

from fastapi import FastAPI
from pydantic import BaseModel, Field

sys.path.insert(0, str(Path(__file__).resolve().parent))
from face_engine import FaceRecognitionEngine

app = FastAPI(
    title="HadirMetrik Face Recognition Service",
    version="1.0.0",
    description="SCRFD + ArcFace ONNX 1:1 Face Verification Service",
)


@lru_cache(maxsize=1)
def get_engine() -> FaceRecognitionEngine:
    variant = os.environ.get("FACE_MODEL_VARIANT", "buffalo_s")
    return FaceRecognitionEngine(variant=variant)


class ExtractRequest(BaseModel):
    image_path: str = Field(..., description="Absolute path to face image on server")


class VerifyRequest(BaseModel):
    probe_path: str = Field(..., description="Absolute path to clock-in/out photo")
    gallery_embeddings: Optional[List[List[float]]] = Field(
        default=None,
        description="Pre-computed 512-D embeddings from face_templates.metadata",
    )
    gallery_paths: Optional[List[str]] = Field(
        default=None,
        description="Fallback list of reference image paths if embeddings are not stored yet",
    )
    threshold: float = Field(default=0.45, ge=0.0, le=1.0)
    require_liveness: bool = Field(default=False)
    liveness_threshold: float = Field(default=0.45, ge=0.0, le=1.0)


@app.get("/health")
def health() -> dict:
    engine = get_engine()
    return {
        "status": "ok",
        "variant": engine.variant,
        "model_version": engine.model_version,
    }


@app.post("/extract")
def extract(payload: ExtractRequest) -> dict:
    engine = get_engine()
    res = engine.extract_from_path(payload.image_path)
    if res is None:
        return {
            "detected": False,
            "embedding": None,
            "det_score": 0.0,
            "model_version": engine.model_version,
            "message": "Wajah tidak terdeteksi pada foto.",
        }
    return {
        "detected": True,
        **res,
        "message": "Embedding wajah berhasil diekstrak.",
    }


@app.post("/verify")
def verify(payload: VerifyRequest) -> dict:
    engine = get_engine()
    return engine.verify(
        probe_path=payload.probe_path,
        gallery_embeddings=payload.gallery_embeddings,
        gallery_paths=payload.gallery_paths,
        threshold=payload.threshold,
        require_liveness=payload.require_liveness,
        liveness_threshold=payload.liveness_threshold,
    )


if __name__ == "__main__":
    import uvicorn

    port = int(os.environ.get("FACE_SERVICE_PORT", "8001"))
    uvicorn.run(app, host="127.0.0.1", port=port)
