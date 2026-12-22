#!/usr/bin/env python3
"""Build the palette variants used by the full Xmaschurch surface pass.

Existing atlas footprints, seams and source-to-normal correspondence are
preserved. Uses Pillow, runs offline and does not edit source textures.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageOps


LOAF = Path("assets/LoafbrrAssets/GothicLikeStructures/textures")
DEST = Path("assets/textures/refboard_world")

# Source path, derived size, neutral sRGB pivot, local contrast, grade hue.
# Large chart values remain based on authored color, never on reference photos.
CHURCH = {
    "church_masonry_color": (LOAF / "Wall_Brick_A/Wall_Brick_A_Diffuse_1K.png",
                             512, 184, .96, (181, 177, 167)),
    "church_dressed_stone_color": (LOAF / "Wall_Trim_A/Wall_Trim_A_Diffuse_1K.png",
                                   512, 182, .86, (185, 181, 174)),
    "church_nave_pavers_color": (LOAF / "FloorBricks_A/Floor_Brick_A_Diffuse_1K.png",
                                 512, 159, .91, (154, 150, 144)),
    "church_step_flags_color": (Path("assets/models/psx_chapel/textures/temple_flags.png"),
                                128, 119, .80, (150, 145, 136)),
}


def pixels(im):
    return im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()


def rgb_grade(image, pivot, gain, hue, chroma=0.30):
    im = image.convert("RGB")
    values = pixels(im.convert("L"))
    def limit(v):
        return min(255, max(0, round(v)))

    im.putdata([
        tuple(limit(hue[i] + gain * (t - pivot) + chroma * (rgb[i] - t)) for i in range(3))
        for t, rgb in zip(values, pixels(im))
    ])
    return im


def build_church(root, dst):
    for name, (relative, side, pivot, gain, hue) in CHURCH.items():
        with Image.open(root / relative) as source:
            if source.width != source.height or source.width % side:
                raise ValueError(f"Unexpected source footprint: {relative}")
            image = rgb_grade(source.resize((side, side), Image.Resampling.BOX), pivot, gain, hue)
            image.save(dst / f"{name}.png", optimize=True)


def build_scan_derivatives(originals, dst):
    # A tiny textured veneer rather than a new color wash.
    from build_pilot_relief import make as build_normal
    from build_pilot_relief import normalize
    import numpy as np

    for name, asset, dims, pivot, contrast, hue in (
        ("dream_cast_concrete", "Concrete034", (256, 128), 184, 1.14, (185, 181, 172)),
        ("dream_frosted_asphalt", "Asphalt030", (256, 256), 157, 1.04, (116, 114, 110)),
        ("vestibule_woven_mat", "Fabric036", (256, 256), 186, 0.83, (107, 104, 97)),
    ):
        prefix = originals / asset / f"{asset}_1K-JPG_"
        with Image.open(str(prefix) + "Color.jpg") as source:
            assert source.width * dims[1] == source.height * dims[0], asset
            image = rgb_grade(source.resize(dims, Image.Resampling.BOX), pivot, contrast, hue, .28)
            image.save(dst / f"{name}_color.png", optimize=True)
        build_normal(Path(str(prefix) + "NormalGL.jpg"), dst / f"{name}_n.png")

    # The shower already models its seams. Extract the interior of one scanned
    # tile and mirrored-periodize it rather than painting a second grid across
    # each mesh. Flip tangent component on each corresponding normal quadrant.
    asset = "Tiles002"
    tile_box = (58, 56, 208, 206)
    prefix = originals / asset / f"{asset}_1K-JPG_"
    with Image.open(str(prefix) + "Color.jpg") as raw:
        sample = raw.crop(tile_box).resize((128, 128), Image.Resampling.BOX)
        tile = rgb_grade(sample, 209, 0.74, (178, 177, 168), .30)
    color = Image.new("RGB", (256, 256))
    for x in (0, 1):
        for y in (0, 1):
            child = ImageOps.mirror(tile) if x else tile
            color.paste(ImageOps.flip(child) if y else child, (128*x, 128*y))
    with Image.open(str(prefix) + "Roughness.jpg") as raw:
        sample = raw.convert("L").crop(tile_box).resize((128, 128), Image.Resampling.BOX)
        sample = sample.point([max(144, min(229, int(x*0.72+76))) for x in range(256)])
    roughness = Image.new("L", (256, 256))
    with Image.open(str(prefix) + "NormalGL.jpg") as raw:
        sample_n = np.array(raw.crop(tile_box).resize((128, 128), Image.Resampling.BOX).convert("RGB"), dtype=float) / 127.5 - 1
    normal = np.empty((256, 256, 3))
    for x in (0, 1):
        for y in (0, 1):
            child = ImageOps.mirror(sample) if x else sample
            roughness.paste(ImageOps.flip(child) if y else child, (128*x, 128*y))
            n = sample_n[:, ::-1, :] * [-1, 1, 1] if x else sample_n
            n = n[::-1, :, :] * [1, -1, 1] if y else n
            normal[128*y:128*(y+1),128*x:128*(x+1),:] = n
    # Quiet mineral mottling under glaze: mix the consistent, photo-derived
    # cement pair at 1/5 strength. A pure Tiles002 interior was flat (sRGB
    # stdev < 0.1); the small irregularity prevents toy-plastic reflections.
    detail = np.tile(np.array(Image.open(dst / "dream_cast_concrete_color.png").convert("L"), dtype=float), (2, 1))
    center = detail - detail.mean()
    diffuse = np.asarray(color, dtype=float) + (center * 0.53)[:, :, None]
    rgba = Image.fromarray(np.rint(np.clip(diffuse, 0, 255)).astype(np.uint8))
    relief = np.tile(np.asarray(Image.open(dst / "dream_cast_concrete_n.png"), dtype=float), (2, 1, 1)) / 127.5 - 1
    normal[:, :, :2] += relief[:, :, :2] * .21
    rough = np.asarray(roughness, dtype=float) + 27 - center * .59
    rgba.putalpha(Image.fromarray(np.rint(np.clip(rough, 140, 193)).astype(np.uint8)))
    rgba.save(dst / "shower_glaze_color_roughness.png", optimize=True)
    Image.fromarray(np.rint(np.clip(normalize(normal) * .5 + .5, 0, 1) * 255).astype(np.uint8)).save(dst / "shower_glaze_n.png", optimize=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("project", type=Path)
    cli.add_argument("--out", type=Path)
    cli.add_argument("--originals", type=Path, help="Unpacked ambientCG 1K-JPG source directories")
    args = cli.parse_args()
    dest = args.out or args.project / DEST
    dest.mkdir(parents=True, exist_ok=True)
    build_church(args.project, dest)
    if args.originals:
        build_scan_derivatives(args.originals, dest)
