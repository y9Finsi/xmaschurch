#!/usr/bin/env python3
"""Measure a guarded Atelier capture: normalized movement and authored join edges.

Run with Pillow + NumPy after qa_character_surface_motion.tscn captures PNG
readbacks. No pixel test against JPEG, no browser/vision heuristics.
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]


def motion(record):
    actors = {}
    for actor, row in record["data"].items():
        w, h = row["canvas"]
        keys = set().union(*(frame.keys() for frame in row["samples"]))
        result = {
            "canvas": row["canvas"], "viewport": row["viewport"],
            "surface_buffer": row["surface_buffer"],
            "pose_samples": len(row["samples"]), "parts": {},
        }
        for joint in sorted(keys):
            a = np.array([frame[joint] for frame in row["samples"] if joint in frame])
            if len(a) < 2:
                continue
            d = np.ptp(a[:, 2:4], axis=0) * (w / h, 1)
            pivot = np.ptp(a[:, :2], axis=0) * (w / h, 1)
            result["parts"][joint] = {
                "motion_percent_height": round(100 * np.linalg.norm(d), 3),
                "motion_px_at_540px_height": round(540 * np.linalg.norm(d), 3),
                "rise_fall_percent_height": round(100 * d[1], 3),
                "pivot_offset_percent_height": round(100 * np.linalg.norm(pivot), 3),
                "angle_peak_to_peak_deg": round(float(np.ptp(a[:, 4])), 3),
            }
        actors[actor] = result
    return actors


def rgba(f):
    return np.asarray(Image.open(f).convert("RGBA"), dtype=np.float32) / 255


def alpha_transform(path, transform, size):
    m = np.eye(3)
    m[:2, :] = np.array(transform).reshape(2, 3)
    src = Image.open(ROOT / path.removeprefix("res://")).convert("RGBA").getchannel("A")
    arg = np.linalg.inv(m)[:2].reshape(-1).tolist()
    return src.transform(size, Image.Transform.AFFINE, arg, Image.Resampling.BILINEAR)


def seams(folder):
    registered = json.loads((folder / "young_tea-registration.json").read_text())
    old_ink = rgba(folder / "young_tea-ink-old.png")
    new_ink = rgba(folder / "young_tea-ink-new.png")
    rob = old_ink[..., 3]
    actual = new_ink[..., 3]
    h, w = rob.shape
    alpha = {part: alpha_transform(data["asset"], data["transform"], (w, h))
             for part, data in registered.items()}
    edge = np.zeros_like(rob)
    for part in ("arm_left", "arm_right", "torso"):
        grown = np.asarray(alpha[part].filter(ImageFilter.MaxFilter(9)), np.float32)
        eroded = np.asarray(alpha[part].filter(ImageFilter.MinFilter(9)), np.float32)
        edge = np.maximum(edge, (grown - eroded) / 255)
    y, x = np.mgrid[:h, :w]
    core_source = Image.open(ROOT / "assets/dream3/shadow_cast/young_tea/drawing.png").getchannel("A")
    core = np.asarray(core_source.resize((w, h)).filter(ImageFilter.MinFilter(17))) > 246
    roi = ((y > h * .205) & (y < h * .627) & (x > w * .12) & (x < w * .91))
    join = (edge > .34) & core & roi & (np.maximum(rob, actual) > .3)
    slope_pixels = {}
    for name in ("old", "old_hull_only", "old_fine_only", "normal_fix", "new"):
        old_slope = rgba(folder / f"young_tea-slope-{name}.png")
        if old_slope.shape[:2] != (h, w):
            raw = Image.open(folder / f"young_tea-slope-{name}.png").convert("RGBA")
            old_slope = np.asarray(raw.resize((w, h), Image.Resampling.BILINEAR), np.float32) / 255
        xy = 2 * old_slope[..., :2] / np.maximum(old_slope[..., 3:4], .01) - 1
        g1 = np.linalg.norm(np.diff(xy, axis=1, prepend=xy[:, :1]), axis=2)
        g2 = np.linalg.norm(np.diff(xy, axis=0, prepend=xy[:1, :]), axis=2)
        sample = np.maximum(g1, g2)[join & (rob > .90) & (actual > .90)]
        slope_pixels[name] = {
            "count": int(sample.size),
            "high_gradient_over_0_15": int(np.count_nonzero(sample > .15)),
            "p95_slope_jump": round(float(np.quantile(sample, .95)), 5),
            "p99_slope_jump": round(float(np.quantile(sample, .99)), 5),
        }
    return {
        "join_band_pixels": int(join.sum()),
        "old_undercoverage_pixels_alpha_below_0_94": int(np.count_nonzero(join & (rob < .94))),
        "new_undercoverage_pixels_alpha_below_0_94": int(np.count_nonzero(join & (actual < .94))),
        "newly_covered_pixels": int(np.count_nonzero(join & (actual - rob > .08))),
        "slope_excludes_actual_alpha_holes": slope_pixels,
        "outer_core_changed_pixels": int(np.count_nonzero((~core) & (abs(actual-rob) > .05))),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    args = parser.parse_args()
    folder = args.folder
    result = {
        "motion": motion(json.loads((folder / "surface-motion.json").read_text())),
    }
    if (folder / "young_tea-registration.json").exists():
        result["young_tea_join"] = seams(folder)
    (folder / "surface-metrics.json").write_text(json.dumps(result, indent=2) + "\n")
    for actor, row in result["motion"].items():
        print(actor, row["viewport"], " ".join(
            f"{joint}={m['motion_px_at_540px_height']:.1f}px" for joint, m in row["parts"].items()
        ))
    if "young_tea_join" in result:
        print(json.dumps(result["young_tea_join"], indent=2))


if __name__ == "__main__":
    main()
