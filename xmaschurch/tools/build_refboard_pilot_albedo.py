#!/usr/bin/env python3
"""Rebuild the refboard pilot's compact albedo/roughness maps from licensed originals.

Source map names and versions are in assets/textures/refboard_pilot/SOURCES.md.
No network access. RGB stays sRGB; scalar roughness stays linear. Pixel edits
are deterministic and make no new content from the reference photographs.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageOps


SOURCES = {
    "cemetery_powder_color": ("Snow004", "Color", (256, 256)),
    "cemetery_packed_grit_color": ("Ground078", "Color", (256, 128)),
    "dream_window_paint_color": ("PaintedWood009C", "Color", (256, 256)),
    "dream_window_paint_roughness": ("PaintedWood009C", "Roughness", (256, 256)),
}


def find_source(folder, asset, role):
    filename = f"{asset}_1K-JPG_{role}.jpg"
    for p in (folder / filename, folder / asset / filename):
        if p.is_file():
            return p
    raise FileNotFoundError(filename)


def integer(value):
    return max(0, min(255, round(value)))


def pixel_data(im):
    return im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()


def grade(source, name):
    if name == "dream_window_paint_roughness":
        # Keep the measured paint/seam variation, only cap slick highlights.
        return ImageOps.grayscale(source).point([integer(82 + .64 * q) for q in range(256)])
    center, rgb, contrast, retained_chroma, original_chroma = {
        # Neutral moonlight response; no painted-in blue or grain overlay.
        "cemetery_powder_color": (243, (221, 222, 222), .95, .08, (-6, 0, 6)),
        # Cool mud beside snow, not orange gravel and not black asphalt.
        "cemetery_packed_grit_color": (119, (130, 123, 113), .79, .24, (31, -5, -48)),
        # Old greige enamel instead of dark carved wood, still natural at window light.
        "dream_window_paint_color": (169, (175, 166, 150), 1.04, .65, (9, -3, -19)),
    }[name]
    im = source.convert("RGB")
    luma = pixel_data(im.convert("L"))
    pixels = []
    for local, sample in zip(luma, pixel_data(im)):
        pixels.append(tuple(
            integer(rgb[i] + (local - center) * contrast + retained_chroma * (sample[i] - local - original_chroma[i]))
            for i in range(3)
        ))
    im.putdata(pixels)
    return im


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("originals", type=Path)
    p.add_argument("destination", type=Path)
    args = p.parse_args()
    args.destination.mkdir(parents=True, exist_ok=True)
    for name, (asset, role, dims) in SOURCES.items():
        path = find_source(args.originals, asset, role)
        with Image.open(path) as im:
            assert im.width * dims[1] == im.height * dims[0], f"Unexpected aspect ratio: {path}"
            # BOX reduction is a periodic-safe mip-level downsample of the original.
            base = im.resize(dims, Image.Resampling.BOX)
            grade(base, name).save(args.destination / f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
