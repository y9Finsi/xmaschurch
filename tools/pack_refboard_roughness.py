#!/usr/bin/env python3
"""Pack registered ambientCG roughness into the alpha of existing color maps.

Run with --terrain-originals and --asphalt-originals pointing to the folders
with the corresponding original 1K-JPG files. RGB pixel values are untouched.
Room-specific wetness is authored in shaders, not a luminance-derived map.
"""

import argparse
import hashlib
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True
import numpy as np
from PIL import Image

from build_pilot_relief import periodic_resize


def digest(data):
    return hashlib.sha256(data).hexdigest()


def pack(src, color, out, calibration):
    src_bytes = src.read_bytes()
    im = Image.open(color).convert("RGB")
    roughness = np.asarray(Image.open(src).convert("L"), dtype=np.float32) / 255.0
    small = periodic_resize(roughness)
    assert small.shape == (im.height, im.width), (src, color, small.shape, im.size)
    center, target, amount, lo, hi = calibration
    fitted = np.clip(target + (small - center) * amount, lo, hi)
    channel = np.rint(fitted * 255).astype(np.uint8)
    rgba = im.copy()
    rgba.putalpha(Image.fromarray(channel))
    rgba.save(out, optimize=True)
    preserved = Image.open(out).convert("RGB").tobytes()
    assert preserved == im.tobytes()
    return {
        "input": src.name,
        "input_sha256": digest(src_bytes),
        "output": out.name,
        "output_sha256": digest(out.read_bytes()),
        "exact_rgb_sha256": digest(preserved),
        "size": list(im.size),
        "native_roughness_p05_median_p95": np.quantile(small, [.05, .5, .95]).round(3).tolist(),
        "packed_alpha_p05_median_p95": np.quantile(channel / 255.0, [.05, .5, .95]).round(3).tolist(),
        "calibration": {"src_center": center, "center": target, "gain": amount, "clamp": [lo, hi]},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--terrain-originals", type=Path, required=True)
    parser.add_argument("--asphalt-originals", type=Path, required=True)
    args = parser.parse_args()
    texture_root = args.root / "assets/textures"
    out = texture_root / "pbr_refboard"
    out.mkdir(parents=True, exist_ok=True)
    inputs = (
        (args.terrain_originals, "Snow004", "refboard_pilot/cemetery_powder_color.png",
         "snow_powder_color_roughness.png", (.63, .925, .48, .87, .98)),
        (args.terrain_originals, "Ground078", "refboard_pilot/cemetery_packed_grit_color.png",
         "snow_compacted_color_roughness.png", (.57, .78, .56, .70, .86)),
        (args.asphalt_originals, "Asphalt030", "refboard_world/dream_frosted_asphalt_color.png",
         "dream_asphalt_color_roughness.png", (.61, .77, .86, .66, .90)),
    )
    for folder, asset, color, name, values in inputs:
        result = pack(folder / f"{asset}_1K-JPG_Roughness.jpg", texture_root / color, out / name, values)
        print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
