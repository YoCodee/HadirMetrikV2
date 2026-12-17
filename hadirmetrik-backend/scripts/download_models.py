#!/usr/bin/env python3
"""
Download official InsightFace ONNX models (SCRFD detector + ArcFace recognizer)
into hadirmetrik-backend/ml_models/.

Default variant: buffalo_s (SCRFD det_500m + ArcFace MobileFaceNet w600k_mbf, ~18 MB)
Optional variant: buffalo_l (SCRFD det_10g + ArcFace ResNet50 w600k_r50, ~180 MB)
"""

import argparse
import os
import sys
import urllib.request
import zipfile
from pathlib import Path

MODEL_URLS = {
    "buffalo_s": [
        "https://github.com/deepinsight/insightface/releases/download/v0.7/buffalo_s.zip",
    ],
    "buffalo_l": [
        "https://github.com/deepinsight/insightface/releases/download/v0.7/buffalo_l.zip",
    ],
}

VARIANT_FILES = {
    "buffalo_s": {
        "detector": "det_500m.onnx",
        "recognizer": "w600k_mbf.onnx",
    },
    "buffalo_l": {
        "detector": "det_10g.onnx",
        "recognizer": "w600k_r50.onnx",
    },
}


def download_file(url: str, dest: Path) -> None:
    print(f"Downloading {url} -> {dest}")
    req = urllib.request.Request(url, headers={"User-Agent": "HadirMetrik-ModelDownloader/1.0"})
    with urllib.request.urlopen(req, timeout=120) as resp, open(dest, "wb") as out:
        total = int(resp.headers.get("Content-Length", 0))
        downloaded = 0
        chunk_size = 1024 * 256
        while True:
            chunk = resp.read(chunk_size)
            if not chunk:
                break
            out.write(chunk)
            downloaded += len(chunk)
            if total > 0:
                pct = (downloaded / total) * 100
                print(f"\r  {downloaded / (1024*1024):.1f} MB / {total / (1024*1024):.1f} MB ({pct:.1f}%)", end="", flush=True)
        print()


def main() -> int:
    parser = argparse.ArgumentParser(description="Download InsightFace ONNX models for HadirMetrik")
    parser.add_argument(
        "--variant",
        choices=list(MODEL_URLS.keys()),
        default="buffalo_s",
        help="Model pack to download (default: buffalo_s)",
    )
    parser.add_argument(
        "--out-dir",
        default=str(Path(__file__).resolve().parent.parent / "ml_models"),
        help="Target directory for ONNX models",
    )
    args = parser.parse_args()

    out_dir = Path(args.out_dir) / args.variant
    out_dir.mkdir(parents=True, exist_ok=True)

    needed = list(VARIANT_FILES[args.variant].values())
    if all((out_dir / f).exists() for f in needed):
        print(f"Models for {args.variant} already present in {out_dir}")
        for f in needed:
            size_mb = (out_dir / f).stat().st_size / (1024 * 1024)
            print(f"  - {f} ({size_mb:.2f} MB)")
        return 0

    zip_path = out_dir / f"{args.variant}.zip"
    last_err = None
    for url in MODEL_URLS[args.variant]:
        try:
            download_file(url, zip_path)
            last_err = None
            break
        except Exception as exc:
            last_err = exc
            print(f"Failed from {url}: {exc}", file=sys.stderr)

    if last_err is not None or not zip_path.exists():
        print(f"Error: Unable to download {args.variant}: {last_err}", file=sys.stderr)
        return 1

    print(f"Extracting required ONNX models into {out_dir}...")
    with zipfile.ZipFile(zip_path, "r") as zf:
        for member in zf.namelist():
            base = os.path.basename(member)
            if base in needed:
                target = out_dir / base
                with zf.open(member) as src, open(target, "wb") as dst:
                    dst.write(src.read())
                size_mb = target.stat().st_size / (1024 * 1024)
                print(f"  Extracted {base} ({size_mb:.2f} MB)")

    try:
        zip_path.unlink()
    except OSError:
        pass

    missing = [f for f in needed if not (out_dir / f).exists()]
    if missing:
        print(f"Error: Missing expected files after extraction: {missing}", file=sys.stderr)
        return 1

    print(f"Done! {args.variant} models are ready in {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
