#!/usr/bin/env python3
"""Build the pilot NormalGL textures from verified ambientCG originals.

Usage: python3 tools/build_pilot_relief.py SOURCE_DIRECTORY OUTPUT_DIRECTORY
Requires Pillow and NumPy. No downloader and no albedo as a height source.
Color and roughness are authored separately by the texture pass; the three
outputs preserve source UV phase and orientation (there is no crop/rotate).
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image


SIZE = 256


def periodic_resize(data):
    """Average scalar height or linear vector components across tile edges."""
    border = 4
    channels = data.shape[2] if data.ndim == 3 else 1
    source_h, source_w = data.shape[:2]
    shrink = max(source_h, source_w) // SIZE
    assert source_h % shrink == 0 and source_w % shrink == 0
    target_h, target_w = source_h // shrink, source_w // shrink
    src_border = shrink * border
    result = []
    for channel in range(channels):
        plane = data[:, :, channel] if channels > 1 else data
        plane = np.pad(plane, src_border, mode="wrap")
        low = Image.fromarray(plane.astype(np.float32)).resize(
            (target_w + border * 2, target_h + border * 2), Image.Resampling.LANCZOS
        )
        result.append(np.asarray(low)[border:-border, border:-border])
    return np.stack(result, axis=-1) if channels > 1 else result[0]


def normalize(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-8)


def height_to_gl(height_green, extent_m, height_range_m):
    """Central differences in metres. NormalGL +Y is UV-up, not row-down."""
    height_m = height_green * height_range_m
    h, w = height_m.shape
    du = (np.roll(height_m, -1, axis=1) - np.roll(height_m, 1, axis=1)) / (2 * extent_m[0] / w)
    dv = (np.roll(height_m, -1, axis=0) - np.roll(height_m, 1, axis=0)) / (2 * extent_m[1] / h)
    return normalize(np.stack((-du, dv, np.ones_like(du)), axis=-1))


def image_bytes(vectors):
    return np.rint(np.clip(vectors * .5 + .5, 0, 1) * 255).astype(np.uint8)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def make(src, target, extent_m=None, height_range_m=0.0):
    im = Image.open(src)
    if extent_m:
        v = height_to_gl(periodic_resize(np.asarray(im.convert("L"), dtype=np.float32) / 255.0),
                         extent_m, height_range_m)
    else:
        v = normalize(periodic_resize(np.asarray(im.convert("RGB"), dtype=np.float32) / 127.5 - 1))
    q = image_bytes(v)
    Image.fromarray(q).save(target, optimize=True)
    angle = np.degrees(np.arccos(normalize(q.astype(float) / 127.5 - 1)[:, :, 2]))
    print(json.dumps({
        "source": src.name,
        "source_sha256": sha(src),
        "file": target.name,
        "sha256": sha(target),
        "p50_p95_p99_degrees": np.quantile(angle, [.5, .95, .99]).round(2).tolist(),
        "width": q.shape[1],
        "height": q.shape[0],
        "tile_m": extent_m,
        "height_range_m": height_range_m or None,
    }))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    sources = (
        ("Snow004_1K-JPG_Displacement.jpg", "snow_powder_n.png", (1.35, 1.35), .014),
        ("Ground078_1K-JPG_Displacement.jpg", "snow_compacted_n.png", (1.10, .55), .011),
        ("PaintedWood009C_1K-JPG_NormalGL.jpg", "window_painted_wood_n.png", None, 0),
    )
    for source, target, width, relief in sources:
        make(args.source / source, args.output / target, width, relief)


if __name__ == "__main__":
    main()
