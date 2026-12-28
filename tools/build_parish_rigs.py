#!/usr/bin/env python3
"""Build full-canvas parish rig layers from the provided registered author crops.

Outputs new files under assets/characters/parish_rigs; never touches originals.
Then run the shared packer + tools/build_relief_library.gd (see --help).
"""
from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path
import re

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from pack_character_rig import write_import_preset

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/characters/parish_rigs"
AUTHOR = ROOT / "assets/dream3/characters"
SHADOW = ROOT / "assets/dream3/shadow_cast"
spec = importlib.util.spec_from_file_location("author_cast", ROOT / "tools/dream3_art/build_author_cast.py")
author = importlib.util.module_from_spec(spec)
spec.loader.exec_module(author)

# The 03ae8c... unsuffixed image is a pair of white trousers (guest_scarf),
# separately confirmed by matching the author drawing. The father uses 56c7....
SLICES = {
    "guest_scarf": ("03ae8c9a279d8820", ["legs", "torso", "arm_right", "arm_left", "scarf", "head", "hair", "eyes"]),
    "guest_woman": ("8e26048e8e9e6d05", ["legs", "torso", "arm_right", "arm_left", "head", "hair", "eyes"]),
    "guest_cap": ("b3974425aead0e3d", ["legs", "torso", "arm_left", "arm_right", "head", "hair"]),
    "guest_jacket": ("6f3e71606d3211b9", ["legs", "torso", "arm_right", "arm_left", "head", "hair", "cap", "glint"]),
    "guest_braid": ("f37cb748893000fa", ["legs", "torso", "arm_right", "arm_left", "head", "hair", "hair_far", "eyes"]),
    "guest_man": ("8b8ee73cee8e370a", ["legs", "torso", "arm_right", "arm_left", "head", "eyes"]),
}

# Restore art relative to the authored registration and occlusion order. Eyes
# or cap don't take ownership of any enlargements outside the original.
ORDER = ("legs", "torso", "arm_left", "arm_right", "scarf", "cane",
         "head", "hair_far", "hair", "cap", "eyes", "glint")
PARENTS = {"legs": "", "torso": "legs", "cane": "legs", "arm_left": "torso",
           "arm_right": "torso", "scarf": "torso", "head": "torso",
           "hair_far": "head", "hair": "head", "cap": "head",
           "eyes": "head", "glint": "head"}
UPPER = {"head", "hair", "hair_far", "cap", "eyes", "glint"}
FACE = {"eyes", "glint"}
DEPTHS = {"legs": .23, "torso": .32, "arm_left": .36, "arm_right": .42,
          "scarf": .47, "cane": .28, "head": .32, "hair_far": .72,
          "hair": .78, "cap": .73, "eyes": .59, "glint": .59}


def register(key: str, ref: Image.Image, input_dir: Path) -> dict[str, Image.Image]:
    stem, names = SLICES[key]
    source = Image.open(author.SOURCES / f"{author.SPECS[key][0]}.png").convert("RGBA")
    raw_a = source.getchannel("A")
    bounds = ImageChops.darker(raw_a, author.component(raw_a)).getbbox()
    x0, y0, x1, y1 = bounds
    a, b, c, d = ref.getbbox()
    sx, sy = (x1 - x0) / (c - a), (y1 - y0) / (d - b)
    result = {}
    for number, name in enumerate(names, 1):
        suffix = "" if number == 1 else f" {number}"
        raw = Image.open(input_dir / f"Gemini_Generated_Image_{stem}{suffix}.png").convert("RGBA")
        # Supplied PNGs retain a 1px trim border around the original canvas.
        fx, fy = (raw.width - 2) / source.width, (raw.height - 2) / source.height
        fitted = raw.transform(ref.size, Image.Transform.AFFINE,
                               (sx*fx, 0, (x0-sx*a)*fx+1, 0, sy*fy, (y0-sy*b)*fy+1),
                               Image.Resampling.BICUBIC)
        alpha = np.asarray(fitted.getchannel("A")).copy()
        alpha[alpha < 24] = 0
        fitted.putalpha(Image.fromarray(alpha))
        result[name] = fitted
    return result


def same_rgb_part(ref: Image.Image, active: np.ndarray) -> Image.Image:
    arr = np.array(ref)
    arr[~active] = 0
    return Image.fromarray(arr)


def split_special(key: str, ref: Image.Image, raw: dict[str, Image.Image], art_dir: Path) -> None:
    pix = np.asarray(ref)
    h, w = pix.shape[:2]
    yy, xx = np.mgrid[:h, :w] / np.array([h, w])[:, None, None]
    if key == "guest_cap":
        # The planted shaft is its own bone. Keep the glove on the sleeve.
        cane = (yy > .581) & (xx > .818)
        raw["cane"] = same_rgb_part(raw["arm_right"], cane)
        raw["arm_right"] = same_rgb_part(raw["arm_right"], ~cane)
        raw["glint"] = same_rgb_part(ref, (yy > .091) & (yy < .128) &
                                    (xx > .25) & (xx < .47) & (pix[..., :3].min(2) > 126))
    if key == "young_stand":
        # User did not supply replacement art for this pose. Reuse its
        # exact authored appearance and extend the existing four-layer cuts.
        for part in ("legs", "torso", "head", "arm_right"):
            raw[part] = Image.open(art_dir / f"{part}.png").convert("RGBA")
        left = Image.new("L", ref.size)
        points = ((.183,.245),(.109,.277),(.059,.341),(.017,.441),(.075,.487),
                  (.164,.530),(.245,.525),(.254,.473),(.19,.438),(.202,.349))
        ImageDraw.Draw(left).polygon([(round(x*w),round(y*h)) for x,y in points], fill=255)
        raw["arm_left"] = same_rgb_part(ref, np.asarray(left) > 0)
        head_a = np.array(raw["head"])[..., 3] > 128
        rgb = pix[..., :3].astype(np.int16)
        raw["hair"] = same_rgb_part(ref, head_a & (yy < .142) &
                                    (rgb[..., 0] > rgb[..., 1]+5) &
                                    (rgb[..., 1] > rgb[..., 2]+4))
        raw["glint"] = same_rgb_part(ref, head_a & (yy > .072) & (yy < .123) &
                                    (rgb.min(2) > 125))


def clean_underlaps(mask: np.ndarray, allowed: np.ndarray, width: int) -> np.ndarray:
    return (np.asarray(Image.fromarray(mask.astype(np.uint8)*255)
                       .filter(ImageFilter.MaxFilter(2*width+1))) > 0) & allowed


def parallax(key: str, part: str) -> tuple[float, float]:
    if key == "guest_jacket" or part in ("legs", "cane", "eyes", "glint"):
        return (0., 0.)
    return (1.2, .5) if part in ("head", "hair", "hair_far", "cap") else (.65, .25)


def vec(x: float, y: float) -> str:
    return f"Vector2({x:.4f}, {y:.4f})"


def relative(path: Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def build(key: str, input_dir: Path, preview: Path | None) -> dict:
    src_dir = (AUTHOR if key in SLICES else SHADOW) / key
    ref = Image.open(src_dir / "drawing.png").convert("RGBA")
    pix = np.array(ref)
    h, w = pix.shape[:2]
    x0, y0, x1, y1 = ref.getbbox()
    yy, xx = np.mgrid[:h, :w]
    raw = register(key, ref, input_dir) if key in SLICES else {}
    split_special(key, ref, raw, src_dir)
    parts = [part for part in ORDER if part in raw]
    upsample_slice = pix[..., 3] > 128
    raw_arrays = np.stack([np.asarray(raw[p]) for p in parts])
    raw_alpha = raw_arrays[..., 3]
    united = raw_alpha.max(0) > 128
    iou = np.count_nonzero(united & upsample_slice) / np.count_nonzero(united | upsample_slice)

    # Pick the visible layer by registered alpha, paint agreement and draw depth.
    # This prevents generated halo/underpainting from stealing exact author pigment.
    error = np.abs(raw_arrays[..., :3].astype(np.int16) - pix[..., :3].astype(np.int16)).mean(3)
    score = np.where(raw_alpha >= 36, raw_alpha.astype(float)*2.8 - error*1.35, -1.0e6)
    for i, part in enumerate(parts):
        if part in FACE:
            near_open_eye = pix[..., :3].min(2) > 64
            score[i][~near_open_eye] = -1.e6
        score[i] += i*5.2
    owner = score.argmax(0)
    missing = score.max(0) < -1000
    if key in SLICES:
        _, _height, neck, elbow, split, _pins = author.SPECS[key]
    else:
        neck, elbow, split = (.497, .153), (.565,.218,.647,.318,.962,.352), .531
    nx, ny = neck
    sx, sy = elbow[:2]
    # Give a rare uncovered edge to its closest registered part, not to an
    # unrelated torso/leg that could leave ghost pixels on animated edges.
    remaining = missing & (pix[..., 3] > 0)
    seeds = [Image.fromarray(((owner == i) & ~missing).astype(np.uint8)*255) for i in range(len(parts))]
    for radius in (1, 2, 4, 8, 16):
        for i, seed in reversed(list(enumerate(seeds))):
            near = remaining & (np.asarray(seed.filter(ImageFilter.MaxFilter(2*radius+1))) > 0)
            owner[near] = i
            remaining[near] = False
        if not remaining.any():
            break
    owner[remaining] = np.where(yy[remaining] >= y0+(y1-y0)*split,
                                parts.index("legs"), parts.index("torso"))
    owner[remaining & (yy < y0+(y1-y0)*(ny+.035))] = parts.index("head")
    if key == "guest_cap":
        shaft = (yy > h*.581) & (xx > w*.818)
        owner[shaft] = parts.index("cane")
    opaque = pix[..., 3] == 255
    overlaps = {"legs": 16, "torso": 14, "arm_left": 7, "arm_right": 7,
                "head": 6, "hair": 4, "hair_far": 4, "scarf": 5}

    out = OUT / key
    out.mkdir(parents=True, exist_ok=True)
    prefix = relative(out) + "/"
    shadow_txt = (src_dir / f"{key}.rig.tres").read_text()
    feet = tuple(float(v) for v in re.search(r"^feet_pivot = Vector2\(([^,]+), ([^)]+)", shadow_txt, re.M).groups())
    target = float(re.search(r"metadata/texels_per_m = ([0-9.]+)", shadow_txt).group(1))
    reg = lambda x,y: (x0+x*(x1-x0), y0+y*(y1-y0))
    pivots = {
        "legs": feet, "cane": feet, "torso": reg(.51, .51 if key == "guest_cap" else split+.007),
        "arm_left": reg(1.-sx if key != "young_stand" else .18, sy-.008),
        "arm_right": reg(sx, sy), "head": reg(nx, ny),
        "scarf": reg(.51, .18), "hair_far": reg(nx, max(.05,ny-.06)),
        "hair": reg(nx, max(.05,ny-.09)), "cap": reg(nx, max(.05,ny-.10)),
        "eyes": reg(nx, max(.05,ny-.09)), "glint": reg(nx, max(.05,ny-.09)),
    }
    text = [
        f'[gd_resource type="Resource" script_class="SpriteRigDef" load_steps={len(parts)+3} format=3]',
        '',
        '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="1"]',
        '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="2"]',
    ]
    composited = Image.new("RGBA", ref.size)
    stats = {}
    for i, part in enumerate(parts):
        visible = owner == i
        layer = np.zeros_like(pix)
        # Reuse actual supplied pigment only underneath fully opaque foreground.
        # Overlap remains interior so the rest pose preserves even translucent
        # edges bit-for-bit. Protect all children/eyes against a doubled outline.
        if part in overlaps:
            under = clean_underlaps(visible & opaque, (owner > i) & opaque, overlaps[part])
            # Use donor inpainting if its registered alpha confirms the layer.
            under &= raw_alpha[i] >= 100
            layer[under] = raw_arrays[i][under]
            layer[under, 3] = 255
        else:
            under = np.zeros_like(visible)
        layer[visible] = pix[visible]
        layer[layer[...,3] == 0] = 0
        li = Image.fromarray(layer)
        li.save(out / f"{part}.png", optimize=True)
        composited.alpha_composite(li)
        stats[part] = {"visible_px": int(np.count_nonzero(visible & (pix[...,3] > 0))),
                       "hidden_overlap_px": int(np.count_nonzero(under)),
                       "alpha_bbox": li.getbbox()}
        assert stats[part]["visible_px"] > 4, (key, part, stats[part])
        text.extend(("", f'[sub_resource type="Resource" id="{part}"]',
                     'script = ExtResource("2")', f'key = "{part}"',
                     f'parent = "{PARENTS[part]}"', f'pivot = {vec(*pivots[part])}',
                     f'z_index = {i}', f'depth = {DEPTHS[part]:.3f}',
                     f'parallax = {vec(*parallax(key, part))}',
                     f'texture_path = "{prefix}{part}.png"',
                     f'normal_path = "{relative(src_dir / "normal.png")}"'))
    compare = np.asarray(composited)
    # Transparent RGB has no visible meaning; all alpha>0 pixels must be exact.
    assert np.array_equal(compare[...,3], pix[...,3]), (key, 'rest alpha')
    assert np.array_equal(compare[pix[...,3] > 0], pix[pix[...,3] > 0]), (key, 'rest color')

    rgb = pix[..., :3].astype(np.int16)
    skin = (pix[...,3] > 16) & (np.isin(owner, [parts.index(p) for p in UPPER if p in parts])) & (rgb.max(2) < 52)
    cloth = (pix[...,3] > 16) & ~skin & np.isin(owner,[parts.index(p) for p in parts if p not in UPPER])
    hair = (pix[...,3] > 16) & np.isin(owner,[parts.index(p) for p in ("hair","hair_far") if p in parts])
    # Straight RGBA material channels; data alpha is the hair classification.
    masks = np.stack((skin,np.zeros_like(skin),cloth,hair),2).astype(np.uint8)*255
    Image.fromarray(masks).save(out / "surface_masks.png", optimize=True)
    write_import_preset(out / "surface_masks.png", 0, 0, False, True)
    portrait = "eyes" if "eyes" in parts else "glint"
    e = stats[portrait]["alpha_bbox"]
    midpoint = (e[0]+e[2])*0.5/w
    eye_y = (e[1]+e[3])*0.5/h
    separation = (e[2]-e[0])*.25/w if (e[2]-e[0]) / w > .11 else 0
    res_list = ", ".join(f'SubResource("{p}")' for p in parts)
    text.extend(("", "[resource]", 'script = ExtResource("1")', f'id = "parish_{key}"',
                 f'display_name = "{key}"', f'canvas_size = Vector2i({w}, {h})',
                 f'feet_pivot = {vec(*feet)}', f'ground_pivot = {vec(*feet)}',
                 f'reference_texture = "{relative(src_dir / "drawing.png")}"',
                 f'composite_normal = "{relative(src_dir / "normal.png")}"',
                 f'layers = Array[ExtResource("2")]([{res_list}])',
                 f'metadata/left_eye = {vec(midpoint-separation,eye_y)}',
                 f'metadata/right_eye = {vec(midpoint+separation,eye_y)}',
                 f'metadata/texels_per_m = {target:.6f}', ""))
    (out / f"{key}.rig.tres").write_text("\n".join(text))
    if preview:
        preview.mkdir(parents=True, exist_ok=True)
        composited.save(preview / f"{key}_rest.png")
        colors = np.array([(240,90,90),(90,215,100),(240,170,60),(90,115,230),(210,60,180),
                           (230,210,90),(75,205,225),(125,190,115),(215,110,220),(205,190,90),
                           (235,235,235),(235,235,235)], dtype=np.uint8)
        chart = np.dstack((colors[owner],pix[...,3]))
        Image.fromarray(chart).save(preview / f"{key}_owners.png")
    return {"pose": key, "canvas": ref.size, "donor_slices": len(SLICES[key][1]) if key in SLICES else 0,
            "raw_silhouette_iou": round(iou, 6), "rest_visible_rgba_exact": True, "layers": stats}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-dir", type=Path, default=Path.home() / "Downloads")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    reports = [build(k,args.input_dir,args.preview) for k in (*SLICES,"young_stand")]
    (OUT / "registration.json").write_text(json.dumps(reports, indent=2)+"\n")
    for row in reports:
        print(f'{row["pose"]:15s} {len(row["layers"])} layers, {row["donor_slices"]} donors, IoU={row["raw_silhouette_iou"]:.5f}; exact visible RGBA')


if __name__ == "__main__":
    main()
