#!/usr/bin/env python3
"""
HadirMetrik Face Recognition ML Evaluation Script
Evaluates SCRFD + ArcFace + Cosine Similarity on a labeled face dataset:

Dataset folder layout:
  dataset/
    budi/
      front.jpg
      glasses.jpg
      lowlight.jpg
    siti/
      front.jpg
      side.jpg

Usage:
  python scripts/evaluate_face_model.py --dataset path/to/dataset --threshold 0.45 --output-json eval_report.json
"""

from __future__ import annotations

import argparse
import itertools
import json
import os
import sys
from pathlib import Path
from typing import Dict, List, Tuple

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from face_engine import FaceRecognitionEngine, cosine_similarity

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}


def load_dataset_embeddings(
    engine: FaceRecognitionEngine, dataset_dir: Path
) -> Tuple[Dict[str, List[Tuple[str, np.ndarray]]], List[str]]:
    per_person: Dict[str, List[Tuple[str, np.ndarray]]] = {}
    failed: List[str] = []

    for person_dir in sorted(p for p in dataset_dir.iterdir() if p.is_dir()):
        items: List[Tuple[str, np.ndarray]] = []
        for img_path in sorted(person_dir.iterdir()):
            if img_path.suffix.lower() not in IMAGE_EXTS:
                continue
            res = engine.extract_from_path(str(img_path))
            if res is None:
                failed.append(str(img_path))
                continue
            items.append((img_path.name, np.asarray(res["embedding"], dtype=np.float32)))
        if items:
            per_person[person_dir.name] = items

    return per_person, failed


def evaluate_at_threshold(
    genuine_scores: List[float], impostor_scores: List[float], threshold: float
) -> dict:
    tp = sum(1 for s in genuine_scores if s >= threshold)
    fn = sum(1 for s in genuine_scores if s < threshold)
    fp = sum(1 for s in impostor_scores if s >= threshold)
    tn = sum(1 for s in impostor_scores if s < threshold)

    total = tp + tn + fp + fn
    accuracy = (tp + tn) / total if total else 0.0
    precision = tp / (tp + fp) if (tp + fp) else 0.0
    recall = tp / (tp + fn) if (tp + fn) else 0.0
    f1 = (2 * precision * recall / (precision + recall)) if (precision + recall) else 0.0
    far = fp / (fp + tn) if (fp + tn) else 0.0
    frr = fn / (fn + tp) if (fn + tp) else 0.0

    return {
        "threshold": round(threshold, 2),
        "tp": tp,
        "tn": tn,
        "fp": fp,
        "fn": fn,
        "accuracy": round(accuracy, 4),
        "precision": round(precision, 4),
        "recall": round(recall, 4),
        "f1_score": round(f1, 4),
        "far": round(far, 4),
        "frr": round(frr, 4),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Evaluate HadirMetrik Face Recognition Model (FAR/FRR/Confusion Matrix)")
    parser.add_argument("--dataset", required=True, help="Path to labeled face dataset directory")
    parser.add_argument("--variant", default=os.environ.get("FACE_MODEL_VARIANT", "buffalo_s"))
    parser.add_argument("--threshold", type=float, default=0.45, help="Primary Cosine Similarity threshold to highlight")
    parser.add_argument("--output-json", default=None, help="Optional path to save full JSON evaluation report")
    args = parser.parse_args()

    dataset_dir = Path(args.dataset)
    if not dataset_dir.exists() or not dataset_dir.is_dir():
        print(f"Error: Dataset directory not found: {dataset_dir}", file=sys.stderr)
        return 1

    engine = FaceRecognitionEngine(variant=args.variant)
    per_person, failed = load_dataset_embeddings(engine, dataset_dir)

    if len(per_person) < 2:
        print("Error: Need at least 2 person folders with detectable faces for genuine & impostor evaluation.", file=sys.stderr)
        return 1

    genuine_scores: List[float] = []
    impostor_scores: List[float] = []

    people = list(per_person.keys())
    for person in people:
        samples = per_person[person]
        for (_, emb1), (_, emb2) in itertools.combinations(samples, 2):
            genuine_scores.append(cosine_similarity(emb1, emb2))

    for p1, p2 in itertools.combinations(people, 2):
        for _, emb1 in per_person[p1]:
            for _, emb2 in per_person[p2]:
                impostor_scores.append(cosine_similarity(emb1, emb2))

    sweep_thresholds = [round(0.25 + i * 0.05, 2) for i in range(11)]  # 0.25 .. 0.75
    sweep = [evaluate_at_threshold(genuine_scores, impostor_scores, t) for t in sweep_thresholds]
    primary = evaluate_at_threshold(genuine_scores, impostor_scores, args.threshold)
    best_by_eer = min(sweep, key=lambda r: abs(r["far"] - r["frr"]) + (r["far"] + r["frr"]) * 0.5)

    report = {
        "model_version": engine.model_version,
        "variant": engine.variant,
        "identities": len(per_person),
        "total_images_detected": sum(len(v) for v in per_person.values()),
        "failed_detections": len(failed),
        "genuine_pairs": len(genuine_scores),
        "impostor_pairs": len(impostor_scores),
        "genuine_mean_similarity": round(float(np.mean(genuine_scores)), 4) if genuine_scores else 0.0,
        "impostor_mean_similarity": round(float(np.mean(impostor_scores)), 4) if impostor_scores else 0.0,
        "primary_evaluation": primary,
        "recommended_threshold": best_by_eer,
        "threshold_sweep": sweep,
    }

    print(f"=== HadirMetrik Face Recognition Evaluation ({engine.model_version}) ===")
    print(f"Identities: {report['identities']} | Detected Images: {report['total_images_detected']} | Failed: {report['failed_detections']}")
    print(f"Genuine Pairs: {report['genuine_pairs']} (mean sim: {report['genuine_mean_similarity']})")
    print(f"Impostor Pairs: {report['impostor_pairs']} (mean sim: {report['impostor_mean_similarity']})")
    print()
    print(f"Primary Threshold ({primary['threshold']}):")
    print(f"  Confusion Matrix -> TP: {primary['tp']}, TN: {primary['tn']}, FP: {primary['fp']}, FN: {primary['fn']}")
    print(f"  Accuracy: {primary['accuracy']*100:.2f}% | Precision: {primary['precision']*100:.2f}% | Recall: {primary['recall']*100:.2f}% | F1: {primary['f1_score']*100:.2f}%")
    print(f"  FAR: {primary['far']*100:.2f}% | FRR: {primary['frr']*100:.2f}%")
    print()
    print("Threshold Sweep:")
    print(f"{'Thresh':>6} | {'Acc':>7} | {'FAR':>7} | {'FRR':>7} | {'F1':>7}")
    print("-" * 46)
    for row in sweep:
        print(
            f"{row['threshold']:>6.2f} | {row['accuracy']*100:>6.2f}% | {row['far']*100:>6.2f}% | {row['frr']*100:>6.2f}% | {row['f1_score']*100:>6.2f}%"
        )
    print()
    print(f"Recommended Optimal Threshold: {best_by_eer['threshold']} (FAR={best_by_eer['far']*100:.2f}%, FRR={best_by_eer['frr']*100:.2f}%, Acc={best_by_eer['accuracy']*100:.2f}%)")

    if args.output_json:
        with open(args.output_json, "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=2)
        print(f"Saved JSON report to {args.output_json}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
