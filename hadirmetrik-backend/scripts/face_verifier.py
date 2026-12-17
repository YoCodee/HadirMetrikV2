#!/usr/bin/env python3
"""
HadirMetrik Biometric Face Verifier CLI (ONNX SCRFD + ArcFace)
Used directly as a CLI fallback when the FastAPI face_service is not running.

Examples:
  Verify using pre-stored embeddings:
    python scripts/face_verifier.py --mode verify --probe probe.jpg --embeddings-json embeddings.json --threshold 0.45

  Verify using gallery photos:
    python scripts/face_verifier.py --mode verify --probe probe.jpg --gallery ref1.jpg ref2.jpg --threshold 0.45

  Extract 512-D embedding for enrollment:
    python scripts/face_verifier.py --mode extract --probe sample.jpg
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

# Ensure sibling imports work regardless of cwd
sys.path.insert(0, str(Path(__file__).resolve().parent))

from face_engine import FaceRecognitionEngine


def main() -> int:
    parser = argparse.ArgumentParser(description="HadirMetrik SCRFD + ArcFace CLI")
    parser.add_argument("--mode", choices=["verify", "extract"], default="verify")
    parser.add_argument("--probe", required=True, help="Path to probe image")
    parser.add_argument("--gallery", nargs="*", default=[], help="Paths to enrolled reference images")
    parser.add_argument("--embeddings-json", default=None, help="Path to JSON file containing list of 512-D embeddings")
    parser.add_argument("--threshold", type=float, default=0.45, help="Cosine similarity threshold (0.0 to 1.0)")
    parser.add_argument("--require-liveness", action="store_true", help="Enforce passive anti-spoofing liveness check")
    parser.add_argument("--liveness-threshold", type=float, default=0.45, help="Liveness score threshold (0.0 to 1.0)")
    parser.add_argument("--variant", default=os.environ.get("FACE_MODEL_VARIANT", "buffalo_s"))
    args = parser.parse_args()

    try:
        engine = FaceRecognitionEngine(variant=args.variant)
    except Exception as exc:
        print(
            json.dumps(
                {
                    "matched": False,
                    "detected": False,
                    "score": 0.0,
                    "similarity": 0.0,
                    "message": f"Model biometrik belum siap: {exc}",
                }
            )
        )
        return 0

    if args.mode == "extract":
        res = engine.extract_from_path(args.probe)
        if res is None:
            print(
                json.dumps(
                    {
                        "detected": False,
                        "embedding": None,
                        "det_score": 0.0,
                        "model_version": engine.model_version,
                        "message": "Wajah tidak terdeteksi pada foto.",
                    }
                )
            )
            return 0
        print(json.dumps({"detected": True, **res, "message": "Embedding wajah berhasil diekstrak."}))
        return 0

    gallery_embeddings = None
    if args.embeddings_json and os.path.exists(args.embeddings_json):
        try:
            with open(args.embeddings_json, "r", encoding="utf-8") as fh:
                parsed = json.load(fh)
            if isinstance(parsed, list):
                gallery_embeddings = parsed
        except Exception:
            gallery_embeddings = None

    # Normalize threshold if caller accidentally sent 0..100 percentage
    threshold = args.threshold / 100.0 if args.threshold > 1.0 else args.threshold

    result = engine.verify(
        probe_path=args.probe,
        gallery_embeddings=gallery_embeddings,
        gallery_paths=args.gallery,
        threshold=threshold,
        require_liveness=args.require_liveness,
        liveness_threshold=args.liveness_threshold,
    )
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
