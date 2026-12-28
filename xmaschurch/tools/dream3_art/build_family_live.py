#!/usr/bin/env python3
"""Build registered live family rigs from the supplied RGBA layer cutouts.

The existing in-game drawing is the authority for pixels visible at rest.
User cutouts supply ownership masks and shallow underpainting at moving joins.
Special seat, scarf, star and contact poses remain in the one-card pipeline.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from build_author_cast import component

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/dream3"
OUT = ART / "family_live"
PACK = ROOT / "tools/pack_character_rig.py"
FIELDS = "res://assets/dream3/family_live/family_fields.res"
LAYERS = ("legs", "torso", "arm_right", "arm_left", "head", "eyes", "hair")
LIZA = "3e874d521eab886c"
INPUTS = {
    # Right and left denote the visible shoulders in the author's plate.
    "liza_neutral": (LIZA, [1, 2, 3, 4, 5, 7, 6], "shadow_cast", "liza_neutral.png",
                     ((827, 897), (950, 424), (658, 422), (826, 366))),
    "liza_arms": (LIZA, [1, 2, -1, -2, 5, 7, 6], "shadow_cast", "liza_arms.png",
                  ((824, 894), (935, 430), (676, 424), (826, 368))),
    "girl_home": ("ad9b1fd97ab1e0a4", [1, 2, 3, 4, 5, 7, 6], "characters", "1797903144625.png",
                  ((950, 1421), (1006, 955), (758, 930), (839, 854))),
    "girl_glass": ("143d97dfeac1d301", [1, 2, 3, 4, 5, 7, 6], "characters", "1797902685553.png",
                   ((935, 1260), (1034, 594), (745, 598), (905, 562))),
    "father_stand": ("56c7cd83bcb79065", [1, 2, 3, 4, 5, 7, 6], "characters", "1797907136554.png",
                     ((865, 891), (1026, 410), (647, 435), (795, 364))),
}
JOINTS = ("torso", "arm_right", "arm_left", "head")
PARENTS = {"legs": "", "torso": "legs", "arm_right": "torso", "arm_left": "torso",
           "head": "torso", "eyes": "head", "hair": "head", "beard": "head"}
DEPTHS = {"legs": .32, "torso": .38, "arm_right": .55, "arm_left": .59,
          "head": .65, "eyes": .70, "hair": .78, "beard": .70}


def res(path: Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def path_for(inputs: Path, sid: str, idx: int) -> Path:
    if idx < 0:
        sid, idx = "7d91729995fbbffc", -idx
    return inputs / f"Gemini_Generated_Image_{sid}{'' if idx == 1 else ' ' + str(idx)}.png"


def get_canvas(inputs: Path, key: str):
    sid, indices, prev_root, src_name, joints = INPUTS[key]
    folder = ART / prev_root / key
    original = ART / prev_root / "sources" / src_name
    source = Image.open(original).convert("RGBA")
    source_alpha = source.getchannel("A")
    bounds = ImageChops.darker(source_alpha, component(source_alpha)).getbbox()
    reference = Image.open(folder / "drawing.png").convert("RGBA")
    ax, ay, bx, by = reference.getbbox()
    x0, y0, x1, y1 = bounds
    sx, sy = (x1 - x0) / (bx - ax), (y1 - y0) / (by - ay)
    ox, oy = x0 - sx * ax, y0 - sy * ay
    raw = []
    hashes = {}
    for idx in indices:
        path = path_for(inputs, sid, idx)
        layer = Image.open(path).convert("RGBA")
        assert layer.size == (source.width + 2, source.height + 2), (key, path.name, layer.size)
        hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
        aligned = layer.transform(reference.size, Image.Transform.AFFINE,
                                  (sx, 0, ox + 1, 0, sy, oy + 1), Image.Resampling.BICUBIC)
        arr = np.array(aligned)
        arr[arr[..., 3] < 24] = 0
        raw.append(arr)
    keys = list(LAYERS)
    if key == "father_stand":
        keys[-1] = "beard"
    rig_path = folder / (key + ".rig.tres")
    old_rig = rig_path.read_text(encoding="utf-8")
    feet = tuple(float(v) for v in re.search(r"^feet_pivot = Vector2\(([^,]+), ([^)]+)\)", old_rig, re.M).groups())
    pivots = {"legs": feet}
    for joint, (x, y) in zip(JOINTS, joints, strict=True):
        pivots[joint] = ((x - 1 - ox) / sx, (y - 1 - oy) / sy)
    pivots.update({"hair": pivots["head"], "eyes": pivots["head"], "beard": pivots["head"]})
    return reference, np.stack(raw), keys, pivots, hashes, rig_path


def match_owners(ref: np.ndarray, raw: np.ndarray) -> tuple[np.ndarray, float]:
    # Raw cutouts have tiny discrepancies at seams and prepainted joint tabs.
    # Silhouette pixels choose the compatible registered pigment layer; avoid
    # assigning sparse uncovered spots to face details.
    aa = raw[..., 3]
    face = ref[..., :3].astype(np.float32)
    difference = np.abs(raw[..., :3].astype(np.float32) - face).mean(axis=-1)
    score = difference + (1.0 - aa / 255.0) * 29.0 - np.arange(aa.shape[0])[:, None, None] * 1.1
    score[aa < 24] = 1e5
    owner = np.argmin(score, axis=0).astype(np.int8)
    missing = (aa.max(axis=0) < 24) & (ref[..., 3] > 0)
    # Rare source-outline gaps: extend semantic support by bounded dilation.
    # At wider gaps choose a body layer from the nearest raw torso/limb bbox.
    if missing.any():
        masks = [Image.fromarray(((owner == i) & ~missing & (ref[..., 3] > 0)).astype(np.uint8) * 255)
                 for i in range(len(raw))]
        for radius in (2, 5, 11, 22):
            if not missing.any():
                break
            for i in (0, 1, 2, 3, 4, 6, 5):
                add = missing & (np.asarray(masks[i].filter(ImageFilter.MaxFilter(2 * radius + 1))) > 0)
                owner[add] = i
                missing[add] = False
        for y, x in np.argwhere(missing):
            # Handle only a disconnected one-pixel source speck or tip.
            owner[y, x] = 0 if y >= ref.shape[0] * .53 else (4 if y < ref.shape[0] * .23 else 1)
    # Closely matching sleeve/torso colours must not produce isolated moving
    # islands around the shoulder stitches. Relax only within those labels;
    # neither hands and silhouettes nor hair/face/eyes lose reference pigment.
    stems = (owner >= 1) & (owner <= 3) & (ref[..., 3] > 0)
    support = np.stack([np.asarray(Image.fromarray(((owner == i) & stems).astype(np.uint8) * 255)
                                   .filter(ImageFilter.GaussianBlur(4.0))) for i in (1, 2, 3)])
    smooth = support.argmax(axis=0).astype(np.int8) + 1
    owner[stems] = smooth[stems]
    source_fg, layer_fg = ref[..., 3] > 128, aa.max(axis=0) > 128
    return owner, float(np.sum(source_fg & layer_fg) / np.sum(source_fg | layer_fg))


def make_images(reference: Image.Image, raw: np.ndarray, keys: list[str], output: Path, preview: Path):
    ref = np.array(reference)
    owner, iou = match_owners(ref, raw)
    # Preserve the exact painted edge/anti-aliasing. A hidden layer exists only
    # under an opaque part assigned to a layer above it in painter order.
    result = Image.new("RGBA", reference.size)
    surf = np.zeros_like(ref)
    label = np.zeros_like(ref)
    palette = np.asarray([[120, 75, 141], [123, 198, 180], [255, 104, 71], [247, 204, 96],
                          [152, 166, 255], [246, 245, 242], [201, 140, 230]], dtype=np.uint8)
    pixels = {}
    for i, key in enumerate(keys):
        visible = (owner == i) & (ref[..., 3] > 0)
        # A torso under an akimbo or crossed hand has a wider, genuinely
        # obscured area than the shoulder hinge; reuse that provided underpaint.
        pad = (27 if key == "torso" else 10 if key in ("legs", "head")
               else 14 if key.startswith("arm") else 0)
        a = np.zeros_like(ref)
        if pad:
            near = np.asarray(Image.fromarray(visible.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(pad * 2 + 1))) > 0
            hidden = near & (owner > i) & (raw[i, ..., 3] > 96) & (ref[..., 3] == 255)
            a[hidden] = raw[i][hidden]
        a[visible] = ref[visible]
        assert int(visible.sum()) > 10, (output, key)
        cut = Image.fromarray(a)
        cut.save(output / (key + ".png"), optimize=True)
        result.alpha_composite(cut)
        pixels[key] = int(visible.sum())
        label[visible, :3] = palette[i]
        label[visible, 3] = ref[visible, 3]

        # Material channels, not a second opacity mask. Black face remains ink.
        luminance = ref[..., :3].max(axis=-1)
        if key == "head":
            surf[visible & (luminance < 92), 0] = 196
            surf[visible & (luminance >= 92), 2] = 215
        elif key in ("beard", "hair"):
            surf[visible, 3] = 224
        elif key.startswith("arm"):
            surf[visible & (luminance < 38), 0] = 170
            surf[visible & (luminance >= 38), 2] = 223
        elif key == "eyes":
            surf[visible, 1] = 26
        else:
            surf[visible, 2] = 230

        # Actual registered per-piece normals are composited by MovingNormals.
        alpha = np.asarray(cut.getchannel("A").filter(ImageFilter.GaussianBlur(2.4)), dtype=np.float32) / 255.
        shade = np.asarray(cut.convert("L").filter(ImageFilter.GaussianBlur(1.7)), dtype=np.float32) / 255.
        dy, dx = np.gradient(alpha * .57 + shade * .20)
        normal = np.stack((-dx * 1.8, dy * 1.8, np.ones_like(dx)), axis=2)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        im = Image.fromarray(np.uint8((normal * .5 + .5) * 255.))
        im.save(output / (key + "_n.png"), optimize=True)

    rest = np.asarray(result)
    delta = ref.astype(np.int16) - rest
    delta[ref[..., 3] == 0, :3] = 0
    assert not np.any(delta), f"Visible composite changes {np.any(delta, axis=2).sum()} source pixels: {output}"
    Image.fromarray(surf).save(output / "surface_masks.png", optimize=True)
    (output / "surface_masks.png.import").write_text(
        '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
        'compress/mode=0\nmipmaps/generate=true\nprocess/fix_alpha_border=false\nprocess/premult_alpha=false\n',
        encoding="utf-8")
    preview.mkdir(parents=True, exist_ok=True)
    result.save(preview / f"{output.name}_rest.png")
    Image.fromarray(label).save(preview / f"{output.name}_layers.png")
    return {"raw_silhouette_iou": round(iou, 5), "exact_rgba_mismatch": 0, "visible_pixels": pixels}


def choose_eye_centres(path: Path, pivot: tuple[float, float]) -> list[tuple[float, float]]:
    a = np.array(Image.open(path).convert("RGBA"))
    local = (a[..., 3] > 138) & (a[..., :3].min(axis=-1) > 161)
    yy, xx = np.where(local)
    if not len(xx):
        return [pivot, pivot]
    cut = (int(xx.min()) + int(xx.max())) // 2
    centres = []
    for side in (xx <= cut, xx > cut):
        if not side.any():
            centres.append(centres[0] if centres else pivot)
        else:
            centres.append((float(xx[side].mean() + .5), float(yy[side].mean() + .5)))
    return centres


def write_resources(key: str, keys: list[str], pivots: dict, reference: Image.Image, file: Path):
    dest = OUT / key
    out = dest / (key + ".rig.tres")
    old = file.read_text(encoding="utf-8")
    meta = re.findall(r"^metadata/[a-z_]+ = .*$", old, re.M)
    tex = re.search(r'^reference_texture = "(.*?)"', old, re.M)[1]
    normal = re.search(r'^composite_normal = "(.*?)"', old, re.M)[1]
    cw, ch = reference.size
    child = key.startswith("girl_")
    points = choose_eye_centres(dest / "sliced/eyes.png", pivots["eyes"])
    eye_pivot = tuple((points[0][i] + points[1][i]) * .5 for i in [0, 1])
    pivots["eyes"] = eye_pivot
    def V(x, y): return f"Vector2({x:.5f}, {y:.5f})"
    def normalized(p): return V(p[0] / cw, p[1] / ch)
    specs = []
    for z, k in enumerate(keys):
        strength = .0 if k in ("eyes", "legs") else (0.32 if child else .60) * z
        specs.append(f'[sub_resource type="Resource" id="{k}"]\nscript = ExtResource("Layer")\n'
                     f'key = "{k}"\nparent = "{PARENTS[k]}"\npivot = {V(*pivots[k])}\n'
                     f'z_index = {z}\nparallax = {V(strength,.44*strength)}\ndepth = {DEPTHS[k]:.3f}\n'
                     f'texture_path = "{res(dest / "sliced" / (k + ".png"))}"\n'
                     f'normal_path = "{res(dest / "sliced" / (k + "_n.png"))}"')
    bindings = ", ".join(f'SubResource("{k}")' for k in keys)
    out.write_text(f'[gd_resource type="Resource" script_class="SpriteRigDef" load_steps={len(keys)+4} format=3]\n\n'
                   '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_def.gd" id="Def"]\n'
                   '[ext_resource type="Script" path="res://addons/sprite_rig/rig/sprite_rig_layer.gd" id="Layer"]\n'
                   f'[ext_resource type="Resource" path="{res(dest / "live.tres")}" id="Profile"]\n\n'
                   + "\n\n".join(specs)
                   + f'\n\n[resource]\nscript = ExtResource("Def")\nid = "{key}"\n'
                   f'display_name = "{key} — registered family plate"\nmotion_profile = ExtResource("Profile")\n'
                   f'canvas_size = Vector2i({cw}, {ch})\nfeet_pivot = {V(*pivots["legs"])}\n'
                   f'ground_pivot = {V(*pivots["legs"])}\ncomposite_normal = "{normal}"\n'
                   f'reference_texture = "{tex}"\nlayers = Array[ExtResource("Layer")]([{bindings}])\n'
                   + "\n".join(meta) + "\n", encoding="utf-8")
    head = pivots["head"]
    apex = reference.getbbox()[1] / ch
    (dest / "live.tres").write_text(
        '[gd_resource type="Resource" script_class="LivePaintingProfile" load_steps=3 format=3]\n\n'
        '[ext_resource type="Script" path="res://addons/sprite_rig/live/profile.gd" id="Profile"]\n'
        f'[ext_resource type="Resource" path="{FIELDS}" id="Fields"]\n\n'
        '[resource]\nscript = ExtResource("Profile")\nresource_name = "Registered family ink"\n'
        'moving_normals = true\ncontinuous_relief = true\nrepair_join_coverage = true\nlayer_fields = ExtResource("Fields")\n'
        f'volume = {"0.88" if key.startswith("liza") else "1.0"}\nbounce = 0.56\nrelief = 0.66\nline = 0.90\n'
        'rim = 0.18\ncontact = 0.56\nhighlights = 0.22\ncel = 0.54\n'
        f'parallax = {"0.4" if child else "0.66"}\nhair = 0.21\ninertia = 0.23\ntempo = 0.84\nbreathing = 0.36\n'
        f'paint_fps = 24\nlod = true\nfeet = false\nfollow = false\ngaze = 0.0\ncurvature = 0.0\n'
        f'head_pivot = {normalized(head)}\nhair_span = {V(apex,head[1]/ch)}\n'
        + ('' if child else 'gaze_layer = "eyes"\n') +
        f'left_eye = {normalized(points[0])}\nright_eye = {normalized(points[1])}\n'
        'layer_depths = {' + ", ".join(f'"{k}": {DEPTHS[k]}' for k in keys) + '}\n', encoding="utf-8")
    return out


def build_crowd() -> int:
    """One-quad distant cast: full UVs and authored pigments, compressed GPU copies."""
    crowd_out = ART / "mourner_opt"
    crowd_out.mkdir(exist_ok=True)
    records = {}
    for key in ("guest_woman", "guest_cap", "guest_scarf", "guest_man", "guest_jacket", "guest_braid"):
        src = ART / "characters" / key
        dst = crowd_out / key
        dst.mkdir(exist_ok=True)
        for channel in ("drawing", "legs", "torso", "head", "arm_right", "normal", "paper_field"):
            old = src / (channel + ".png")
            tex = dst / old.name
            im = Image.open(old)
            if im.mode == "RGBA":
                a = np.array(im)
                a[a[..., 3] <= 16] = 0
                Image.fromarray(a).save(tex, optimize=True)
            else:
                tex.write_bytes(old.read_bytes())
            assert Image.open(tex).size == im.size
            fix = "true" if im.mode == "RGBA" else "false"
            normal = 1 if channel == "normal" else 2
            import_file = tex.with_suffix(".png.import")
            # Leave UID/path remaps already generated by the editor intact.
            if not import_file.exists():
                import_file.write_text(
                    '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
                    f'compress/mode=2\ncompress/high_quality=true\ncompress/normal_map={normal}\n'
                    f'mipmaps/generate=true\nprocess/fix_alpha_border={fix}\nprocess/premult_alpha=false\n',
                    encoding="utf-8")
            records[res(tex)] = {"source": res(old), "size": list(im.size)}
    (crowd_out / "sources.json").write_text(json.dumps(records, indent=2) + "\n", encoding="utf-8")
    return len(records)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inputs", type=Path, default=Path.home() / "Downloads")
    parser.add_argument("--preview", type=Path, required=True, help="External directory for verification plates")
    args = parser.parse_args()
    args.preview.mkdir(parents=True, exist_ok=True)
    built = []
    checks = {}
    for key in INPUTS:
        ref, raw, keys, pivots, hashes, old_rig = get_canvas(args.inputs, key)
        d = OUT / key / "sliced"
        d.mkdir(parents=True, exist_ok=True)
        # Preview paths remain outside the importable asset tree.
        local_preview = args.preview / key
        qa = make_images(ref, raw, keys, d, local_preview)
        built.append(write_resources(key, keys, pivots, ref, old_rig))
        checks[key] = {"reference": res(old_rig.parent / "drawing.png"), "inputs": hashes, **qa}
        print(f'{key}: {len(keys)} layers, rest RGBA mismatch {qa["exact_rgba_mismatch"]}, raw IoU {qa["raw_silhouette_iou"]:.2%}')
    (OUT / "registration.json").write_text(json.dumps(checks, indent=2) + "\n", encoding="utf-8")
    pack = [sys.executable, str(PACK), "--lossless-close", "--out", str(OUT / "packed"), "--fields-out", FIELDS]
    for rig in built:
        pack.extend(["--rig", str(rig)])
    subprocess.run(pack, cwd=ROOT, check=True)
    print(f"{build_crowd()} low-cost mourner texture copies.")


if __name__ == "__main__":
    main()
