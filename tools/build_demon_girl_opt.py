#!/usr/bin/env python3
"""Build optimized, alpha-cleaned, cropped copies of demon_girl layers and material masks.

Original author PNGs in assets/characters/demon_girl/ are NEVER modified.
Outputs go to assets/characters/demon_girl_opt/.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
from PIL import Image
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets/characters/demon_girl"
OUT = ROOT / "assets/characters/demon_girl_opt"
CANVAS_W, CANVAS_H = 1344, 2985
PAD = 4
ALPHA_FLOOR = 16
MASK_W, MASK_H = 336, 746

POSES = {
    "surprised": [
        "legs.png", "torso.png", "arm_left.png", "arm_right.png",
        "head.png", "eyes.png", "brows.png", "nose.png", "mouth.png", "hair.png",
    ],
    "thinking": [
        "legs.png", "grin/torso.png", "thinking/arm_left.png", "arm_right.png",
        "head.png", "eyes.png", "brows.png", "nose.png", "mouth.png", "hair.png",
        "thinking/glove.png",
    ],
    "angry": [
        "legs.png", "angry/torso.png", "angry/arm_left.png", "angry/arm_right.png",
        "head.png", "angry/eyes.png", "angry/brows.png", "nose.png", "angry/mouth.png", "hair.png",
    ],
    "grin": [
        "legs.png", "grin/torso.png", "grin/arm_left.png", "arm_right.png",
        "head.png", "grin/eyes.png", "brows.png", "nose.png", "grin/mouth.png", "hair.png",
    ],
}

def normal_for(layer_rel: str) -> str:
    p = Path(layer_rel)
    if str(p.parent) == ".":
        return f"normals/{p.stem}_n.png"
    return f"{p.parent.as_posix()}/normals/{p.stem}_n.png"

def clean_and_crop_layer(rel: str) -> dict:
    src_path = SRC / rel
    im = Image.open(src_path).convert("RGBA")
    arr = np.array(im, dtype=np.uint8)
    alpha = arr[..., 3]
    # Remove invisible low-alpha remnants that blow up PNG size and cause edge dust.
    alpha[alpha <= ALPHA_FLOOR] = 0
    arr[..., 3] = alpha
    # Zero RGB under fully transparent pixels for much better compression.
    transparent = alpha == 0
    arr[transparent, 0] = 0
    arr[transparent, 1] = 0
    arr[transparent, 2] = 0

    ys, xs = np.nonzero(alpha)
    if ys.size == 0:
        x0, y0, x1, y1 = 0, 0, 2, 2
    else:
        x0 = max(0, int(xs.min()) - PAD)
        y0 = max(0, int(ys.min()) - PAD)
        x1 = min(CANVAS_W, int(xs.max()) + 1 + PAD)
        y1 = min(CANVAS_H, int(ys.max()) + 1 + PAD)
        # Align to even pixels so normal maps (half resolution) map cleanly.
        x0 = (x0 // 2) * 2
        y0 = (y0 // 2) * 2
        x1 = min(CANVAS_W, ((x1 + 1) // 2) * 2)
        y1 = min(CANVAS_H, ((y1 + 1) // 2) * 2)

    cropped = Image.fromarray(arr[y0:y1, x0:x1], mode="RGBA")
    out_path = OUT / rel
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cropped.save(out_path, optimize=True)

    entry = {
        "source": f"res://assets/characters/demon_girl/{rel}",
        "packed": f"res://assets/characters/demon_girl_opt/{rel}",
        "content_offset": [x0, y0],
        "content_size": [x1 - x0, y1 - y0],
        "orig_bytes": src_path.stat().st_size,
        "packed_bytes": out_path.stat().st_size,
    }

    n_rel = normal_for(rel)
    n_src = SRC / n_rel
    if n_src.exists():
        nim = Image.open(n_src).convert("RGB")
        nw, nh = nim.size
        nx0 = min(nw - 1, x0 // 2)
        ny0 = min(nh - 1, y0 // 2)
        nx1 = min(nw, max(nx0 + 1, (x1 + 1) // 2))
        ny1 = min(nh, max(ny0 + 1, (y1 + 1) // 2))
        ncropped = nim.crop((nx0, ny0, nx1, ny1))
        n_out = OUT / n_rel
        n_out.parent.mkdir(parents=True, exist_ok=True)
        ncropped.save(n_out, optimize=True)
        entry["normal_source"] = f"res://assets/characters/demon_girl/{n_rel}"
        entry["normal_packed"] = f"res://assets/characters/demon_girl_opt/{n_rel}"
        entry["normal_orig_bytes"] = n_src.stat().st_size
        entry["normal_packed_bytes"] = n_out.stat().st_size

    return entry

def build_surface_mask(pose_name: str, layers: list[str]) -> str:
    """RGBA mask at 336x746:
    R = skin (warm bright face/neck/hands)
    G = horns / leather glove accent
    B = cloth / outfit
    A = hair (red hair strands)
    """
    skin = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    horn = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    cloth = np.zeros((MASK_H, MASK_W), dtype=np.float32)
    hair = np.zeros((MASK_H, MASK_W), dtype=np.float32)

    yy, _xx = np.mgrid[0:MASK_H, 0:MASK_W]

    for rel in layers:
        im = Image.open(SRC / rel).convert("RGBA").resize((MASK_W, MASK_H), Image.Resampling.BILINEAR)
        arr = np.array(im, dtype=np.float32)
        a = arr[..., 3] / 255.0
        solid = (a > 0.15).astype(np.float32)
        r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
        luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        stem = Path(rel).stem

        if stem == "head":
            # Pale warm skin vs dark outlines
            is_skin = ((r > 165) & (g > 110) & (b > 100)).astype(np.float32) * solid
            skin = np.maximum(skin, is_skin)
            # Dark upper-edge regions on head belong to cloth/shadow/horns, not skin
        elif stem == "hair":
            # Bright red hair vs dark maroon/plum horns at the crown
            is_red_hair = ((r > 105) & ((r - g) > 55) & ((r - b) > 50)).astype(np.float32) * solid
            is_horn = ((yy < int(MASK_H * 0.13)) & (is_red_hair < 0.5) & (luma < 115)).astype(np.float32) * solid
            hair = np.maximum(hair, is_red_hair)
            horn = np.maximum(horn, is_horn)
        elif stem == "glove":
            horn = np.maximum(horn, solid * 0.9)
        elif stem in ("torso", "legs", "arm_left", "arm_right"):
            # Expose small warm skin regions on neck/hands if present
            is_skin = ((r > 180) & (g > 125) & (b > 115) & (r - b < 95)).astype(np.float32) * solid
            is_cloth = np.clip(solid - is_skin, 0.0, 1.0)
            skin = np.maximum(skin, is_skin)
            cloth = np.maximum(cloth, is_cloth)
        elif stem in ("eyes", "brows", "nose", "mouth"):
            skin = np.maximum(skin, solid * 0.5)

    # Clear cloth where hair/horns/skin dominate so channels stay crisp
    cloth = np.clip(cloth * (1.0 - np.maximum(hair, horn) * 0.65), 0.0, 1.0)
    mask = np.stack([
        np.clip(skin * 255.0, 0, 255),
        np.clip(horn * 255.0, 0, 255),
        np.clip(cloth * 255.0, 0, 255),
        np.clip(hair * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)

    out_dir = OUT / "masks"
    out_dir.mkdir(parents=True, exist_ok=True)
    out_path = out_dir / f"{pose_name}_surface_masks.png"
    Image.fromarray(mask, mode="RGBA").save(out_path, optimize=True)
    return f"res://assets/characters/demon_girl_opt/masks/{pose_name}_surface_masks.png"

def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    unique_layers = sorted({rel for layers in POSES.values() for rel in layers})
    manifest = {"canvas_size": [CANVAS_W, CANVAS_H], "layers": {}, "masks": {}}

    orig_total = 0
    packed_total = 0
    for rel in unique_layers:
        entry = clean_and_crop_layer(rel)
        manifest["layers"][entry["source"]] = entry
        orig_total += entry["orig_bytes"] + entry.get("normal_orig_bytes", 0)
        packed_total += entry["packed_bytes"] + entry.get("normal_packed_bytes", 0)
        print(
            f"{rel:22s}  {entry['orig_bytes']/1024:6.1f}KB -> {entry['packed_bytes']/1024:5.1f}KB  "
            f"crop={entry['content_size'][0]}x{entry['content_size'][1]}@{entry['content_offset'][0]},{entry['content_offset'][1]}"
        )

    for pose_name, layers in POSES.items():
        manifest["masks"][pose_name] = build_surface_mask(pose_name, layers)

    manifest_path = OUT / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"---\nTOTAL disk (color+normals): {orig_total/1024/1024:.2f}MB -> {packed_total/1024/1024:.2f}MB")
    print(f"Manifest written: {manifest_path}")

if __name__ == "__main__":
    main()
