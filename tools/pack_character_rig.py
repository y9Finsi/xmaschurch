#!/usr/bin/env python3
"""Universal character rig packer & SDF volume field generator.

Reads one or more SpriteRigDef (.rig.tres) files, cleans invisible alpha dust,
zeroes RGB under alpha==0, crops technical copies (keeping original PNGs intact),
proportionally crops layer normal maps if present, generates SDF-based hull
normal fields for ReliefLibrary (*_fields.res), writes VRAM .import presets,
and patches packed_texture_path / packed_normal_path / content_offset /
content_size in each .rig.tres without touching source texture_path entries.
"""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PAD = 4
ALPHA_FLOOR = 16
FIELD_SIZE = 128


def res_to_path(res_path: str) -> Path:
    return ROOT / res_path.replace("res://", "", 1)


def path_to_res(path: Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def parse_rig_tres(rig_path: Path) -> dict:
    text = rig_path.read_text(encoding="utf-8")
    m_size = re.search(r"canvas_size = Vector2i\((\d+),\s*(\d+)\)", text)
    if m_size:
        canvas_w, canvas_h = int(m_size.group(1)), int(m_size.group(2))
    else:
        canvas_w, canvas_h = 1344, 2985

    layers = []
    # Find all layer subresources
    for block in re.finditer(r"\[sub_resource type=\"Resource\"[^\]]*\](.*?)(?=\n\[|\Z)", text, re.S):
        body = block.group(1)
        m_tex = re.search(r'^texture_path = "([^"]+)"', body, re.M)
        if not m_tex:
            continue
        m_key = re.search(r'^key = "([^"]+)"', body, re.M)
        m_norm = re.search(r'^normal_path = "([^"]+)"', body, re.M)
        layers.append({
            "key": m_key.group(1) if m_key else "",
            "texture_path": m_tex.group(1),
            "normal_path": m_norm.group(1) if m_norm else "",
        })
    return {"canvas_size": (canvas_w, canvas_h), "layers": layers}


def build_sdf_field(alpha_arr: np.ndarray, out_path: Path) -> None:
    """Pure-numpy smooth hull normal field (R=nx, G=ny, B=height) from alpha mask."""
    h, w = alpha_arr.shape
    mask = (alpha_arr > 24).astype(np.float32)
    # Resize to compact square field preserving proportions inside bbox
    im_m = Image.fromarray((mask * 255).astype(np.uint8), mode="L").resize(
        (FIELD_SIZE, FIELD_SIZE), Image.Resampling.BILINEAR
    )
    m = np.array(im_m, dtype=np.float32) / 255.0

    # Iterative separable Gaussian-like diffusion gives a smooth interior pillow height
    # strictly zero outside the silhouette — fast, no scipy needed.
    height = m.copy()
    for _ in range(18):
        p = np.pad(height, 1, mode="constant", constant_values=0.0)
        blurred = (
            p[:-2, :-2] + 2 * p[:-2, 1:-1] + p[:-2, 2:]
            + 2 * p[1:-1, :-2] + 4 * p[1:-1, 1:-1] + 2 * p[1:-1, 2:]
            + p[2:, :-2] + 2 * p[2:, 1:-1] + p[2:, 2:]
        ) / 16.0
        height = np.maximum(blurred * m, m * 0.05)

    # Extra gentle smoothing for clean gradients
    for _ in range(4):
        p = np.pad(height, 1, mode="edge")
        height = (
            p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + 4 * p[1:-1, 1:-1]
        ) / 8.0

    # Compute surface slope from smoothed height field
    p = np.pad(height, 1, mode="edge")
    gx = (p[1:-1, 2:] - p[1:-1, :-2]) * 6.5
    gy = (p[2:, 1:-1] - p[:-2, 1:-1]) * 6.5
    norm = np.sqrt(gx * gx + gy * gy + 1.0)
    nx = np.clip((gx / norm) * 0.5 + 0.5, 0.0, 1.0)
    ny = np.clip((gy / norm) * 0.5 + 0.5, 0.0, 1.0)
    bh = np.clip(height, 0.0, 1.0)

    rgb = np.stack([nx * 255.0, ny * 255.0, bh * 255.0], axis=-1).astype(np.uint8)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgb, mode="RGB").save(out_path, optimize=True)


def write_import_preset(png_path: Path, compress_mode: int, normal_map: int, fix_alpha: bool, mipmaps: bool) -> None:
    imp = (
        '[remap]\n\n'
        'importer="texture"\n'
        'type="CompressedTexture2D"\n\n'
        '[params]\n\n'
        f'compress/mode={compress_mode}\n'
        'compress/high_quality=false\n'
        'compress/lossy_quality=0.7\n'
        f'compress/normal_map={normal_map}\n'
        f'mipmaps/generate={"true" if mipmaps else "false"}\n'
        'mipmaps/limit=-1\n'
        f'process/fix_alpha_border={"true" if fix_alpha else "false"}\n'
        'process/premult_alpha=false\n'
    )
    png_path.with_suffix(png_path.suffix + ".import").write_text(imp, encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rig", action="append", required=True, help="Path to .rig.tres (relative to repo root or absolute)")
    ap.add_argument("--out", required=True, help="Output folder (e.g. assets/characters/angel_opt)")
    ap.add_argument("--fields-out", required=True, help="Output ReliefLibrary .res path (e.g. scenes/characters/angel/angel_fields.res)")
    ap.add_argument("--no-patch-tres", action="store_true")
    ap.add_argument("--lossless-close", action="store_true",
                    help="Store close original pigment and slope copies losslessly (far cards are separate).")
    args = ap.parse_args()

    out_dir = Path(args.out) if Path(args.out).is_absolute() else ROOT / args.out
    out_dir.mkdir(parents=True, exist_ok=True)
    fields_dir = out_dir / "fields"
    fields_dir.mkdir(parents=True, exist_ok=True)

    rig_paths = [Path(r) if Path(r).is_absolute() else ROOT / r for r in args.rig]
    seen_textures: dict[str, dict] = {}
    seen_normals: dict[str, str] = {}
    fields_manifest = {}

    total_orig = 0
    total_packed = 0

    for rig_path in rig_paths:
        info = parse_rig_tres(rig_path)
        cw, ch = info["canvas_size"]
        rig_tag = rig_path.stem.replace(".rig", "")

        for layer in info["layers"]:
            src_res = layer["texture_path"]
            if src_res in seen_textures:
                continue
            src_path = res_to_path(src_res)
            if not src_path.exists():
                print(f"SKIP missing: {src_res}")
                continue

            im = Image.open(src_path).convert("RGBA")
            iw, ih = im.size
            arr = np.array(im, dtype=np.uint8)
            alpha = arr[..., 3]
            alpha[alpha <= ALPHA_FLOOR] = 0
            arr[..., 3] = alpha
            trans = alpha == 0
            arr[trans, 0] = 0
            arr[trans, 1] = 0
            arr[trans, 2] = 0

            ys, xs = np.nonzero(alpha)
            if ys.size == 0:
                x0, y0, x1, y1 = 0, 0, 2, 2
            else:
                x0 = max(0, int(xs.min()) - PAD)
                y0 = max(0, int(ys.min()) - PAD)
                x1 = min(iw, int(xs.max()) + 1 + PAD)
                y1 = min(ih, int(ys.max()) + 1 + PAD)
                x0 = (x0 // 2) * 2
                y0 = (y0 // 2) * 2
                x1 = min(iw, ((x1 + 1) // 2) * 2)
                y1 = min(ih, ((y1 + 1) // 2) * 2)

            rel_sub = f"{rig_tag}/{src_path.name}"
            out_tex = out_dir / rel_sub
            out_tex.parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(arr[y0:y1, x0:x1], mode="RGBA").save(out_tex, optimize=True)

            is_small_face = src_path.stem in ("eyes", "mouth", "brows", "nose")
            write_import_preset(out_tex, 0 if is_small_face or args.lossless_close else 2, 0, True, True)

            # Scale offset/size if texture resolution differs from rig canvas_size
            sx = cw / float(iw)
            sy = ch / float(ih)
            ox_c = round(x0 * sx)
            oy_c = round(y0 * sy)
            bw_c = max(2, round((x1 - x0) * sx))
            bh_c = max(2, round((y1 - y0) * sy))

            orig_b = src_path.stat().st_size
            pack_b = out_tex.stat().st_size
            total_orig += orig_b
            total_packed += pack_b

            meta = {
                "source": src_res,
                "packed": path_to_res(out_tex),
                "content_offset": [ox_c, oy_c],
                "content_size": [bw_c, bh_c],
                "pixel_bbox": [x0, y0, x1 - x0, y1 - y0],
                "orig_size": [iw, ih],
            }

            # Generate SDF field for MovingNormals hull lighting
            if layer["key"] not in ("eyes", "mouth", "nose", "brows"):
                f_path = fields_dir / f"{rig_tag}_{src_path.stem}_f.png"
                build_sdf_field(alpha[y0:y1, x0:x1], f_path)
                write_import_preset(f_path, 0, 0, False, False)
                fields_manifest[src_res] = {
                    "field_path": path_to_res(f_path),
                    "bounds": [ox_c, oy_c, bw_c, bh_c],
                }

            # Optionally crop matching per-layer normal if normal matches layer texture bounds
            # (Shared composite normal maps are kept uncropped so UV stays consistent.)
            norm_res = layer["normal_path"]
            if norm_res and "composite" not in norm_res and norm_res.endswith("_n.png"):
                n_src = res_to_path(norm_res)
                if n_src.exists():
                    nim = Image.open(n_src).convert("RGB")
                    nw, nh = nim.size
                    nsx = nw / float(iw)
                    nsy = nh / float(ih)
                    nx0 = max(0, min(nw - 1, round(x0 * nsx)))
                    ny0 = max(0, min(nh - 1, round(y0 * nsy)))
                    nx1 = min(nw, max(nx0 + 1, round(x1 * nsx)))
                    ny1 = min(nh, max(ny0 + 1, round(y1 * nsy)))
                    n_out = out_dir / f"{rig_tag}/normals/{n_src.name}"
                    n_out.parent.mkdir(parents=True, exist_ok=True)
                    nim.crop((nx0, ny0, nx1, ny1)).save(n_out, optimize=True)
                    write_import_preset(n_out, 0 if args.lossless_close else 2, 1, False, True)
                    meta["normal_packed"] = path_to_res(n_out)
                    total_orig += n_src.stat().st_size
                    total_packed += n_out.stat().st_size

            seen_textures[src_res] = meta
            print(f"  {rel_sub:40s} {orig_b/1024:7.1f}KB -> {pack_b/1024:6.1f}KB  crop={x1-x0}x{y1-y0}@{x0},{y0}")

        # Patch .rig.tres
        if not args.no_patch_tres:
            text = rig_path.read_text(encoding="utf-8")
            text = re.sub(r"^(packed_texture_path|packed_normal_path|content_offset|content_size) = .*\n", "", text, flags=re.M)

            def repl(m):
                src = m.group(1)
                meta = seen_textures.get(src)
                if not meta:
                    return m.group(0)
                ox, oy = meta["content_offset"]
                bw, bh = meta["content_size"]
                extra = f'\npacked_texture_path = "{meta["packed"]}"'
                if "normal_packed" in meta:
                    extra += f'\npacked_normal_path = "{meta["normal_packed"]}"'
                extra += f"\ncontent_offset = Vector2({ox}, {oy})"
                extra += f"\ncontent_size = Vector2({bw}, {bh})"
                return m.group(0) + extra

            new_text = re.sub(r'^texture_path = "([^"]+)"$', repl, text, flags=re.M)
            rig_path.write_text(new_text, encoding="utf-8")
            print(f"Patched {rig_path}")

    manifest = {
        "fields_out": args.fields_out if args.fields_out.startswith("res://") else path_to_res(ROOT / args.fields_out),
        "fields": fields_manifest,
        "layers": seen_textures,
    }
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"---\nTOTAL: {total_orig/1024/1024:.2f}MB -> {total_packed/1024/1024:.2f}MB | fields={len(fields_manifest)} | manifest={manifest_path}")


if __name__ == "__main__":
    main()
