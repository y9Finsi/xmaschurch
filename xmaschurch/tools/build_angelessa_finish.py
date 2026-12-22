#!/usr/bin/env python3
"""Regenerate the character-specific Angelessa v4 tangent relief and matte masks.

Install Pillow and NumPy as in tools/gen_normal_maps.py. From the game root:
  python3 tools/build_angelessa_finish.py
Only the two derivative PNGs are written; none of the five approved layers
is modified. Shape/colour guides are in the original 592 × 1032 atlas space.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ASSETS = Path(__file__).resolve().parents[1] / "assets/textures/characters/angelessa"
SIZE = (296, 516)
LAYERS = ("wing_l", "wing_r", "legs", "torso_exact", "neckline")


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def image_l(values):
    return Image.fromarray(np.uint8(np.rint(np.clip(values, 0.0, 1.0) * 255)))


def blur(values, radius):
    return np.asarray(image_l(values).filter(ImageFilter.GaussianBlur(radius)), dtype=np.float32) / 255


def layers():
    flattened = Image.new("RGBA", SIZE)
    alphas = {}
    for name in LAYERS:
        layer = Image.open(ASSETS / f"{name}.png").convert("RGBA")
        assert layer.size == (592, 1032), (name, layer.size)
        layer = layer.resize(SIZE, Image.Resampling.LANCZOS)
        alphas[name] = np.asarray(layer.getchannel("A"), dtype=np.float32) / 255
        flattened.alpha_composite(layer)
    return np.asarray(flattened, dtype=np.float32) / 255, alphas


def main():
    rgba, alphas = layers()
    red, green, blue, alpha = rgba.transpose(2, 0, 1)
    yy, xx = np.mgrid[0:SIZE[1], 0:SIZE[0]] * 2 + 1

    def broad(x, y, rx, ry):
        return np.exp(-((xx - x) / rx)**2 - ((yy - y) / ry)**2)

    # Wings hidden under the dress, hair and neckline must not affect the body.
    wing_union = 1 - (1 - alphas["wing_l"]) * (1 - alphas["wing_r"])
    wings = wing_union * (1 - alphas["legs"]) * (1 - alphas["torso_exact"]) * (1 - alphas["neckline"])
    body = np.clip(alpha - wings, 0.0, 1.0)
    # Hue is used only after spatial anchors; the blond fringe is not skin.
    face_zone = np.maximum.reduce((broad(317, 198, 81, 100),
                                    broad(277, 246, 63, 55),
                                    .77 * broad(335, 293, 42, 45)))
    skin_color = smooth(.027, .105, red - green) * smooth(.39, .74, red)
    skin = smooth(.18, .58, face_zone) * skin_color * body
    # Pin the entire face plane (including the bandage and real-time lips),
    # while excluding the outer sweep of hair on both sides.
    face_pin = smooth(.36, .66, broad(310, 185, 76, 85))
    hair = (smooth(.065, .14, green - blue) * smooth(.53, .78, green) *
            (1 - smooth(.08, .20, red - green)) *
            (1 - smooth(.33, .56, broad(248, 702, 170, 180))) * body)
    cloth = np.clip(body * (1 - hair) * (1 - skin) *
                    smooth(-.08, .06, blue - red) * smooth(.18, .39, blue), 0.0, 1.0)
    ink = rgba[..., :3] @ np.array([.26, .64, .10], dtype=np.float32)

    def mean_within(mask, radius):
        return blur(ink * mask, radius) / np.maximum(blur(mask, radius), .03)

    def tilt_from(mask, small, broad_scale, gain, broad_gain):
        # Normalized filtering prevents alpha or black outlines becoming ridges.
        a = mean_within(mask, small)
        b = mean_within(mask, broad_scale)
        gy, gx = np.gradient(gain * (a - b) + broad_gain * b)
        grazing_gate = blur(mask, 3.5)
        return np.stack((-gx, -gy), axis=-1) * grazing_gate[..., None]

    slope = tilt_from(wings, 2.7, 11.5, 9.0, 8.5)
    slope += tilt_from(hair, 3.1, 15.0, 7.6, 7.8)
    slope += tilt_from(cloth, 4.5, 17.0, 7.1, 11.3)
    # Low-frequency forms follow the actual pose rather than colour ink. They
    # keep the wing centre, shoulder and crossed knee curved in raking light.
    hulls = ((wings, broad(130, 287, 54, 170) + .74 * broad(517, 333, 48, 231), 9.5),
             (hair, broad(205, 329, 74, 157) + .9 * broad(373, 113, 61, 99), 6.0),
             (cloth, broad(300, 487, 88, 76) + .63 * broad(406, 501, 63, 96) +
              .65 * broad(412, 323, 42, 116), 12.4))
    for mask, height, strength in hulls:
        gy, gx = np.gradient(height)
        slope += np.stack((-gx, -gy), axis=-1) * blur(mask, 4)[..., None] * strength

    # Breath and wing pivot motion amount to only a few atlas texels; keep
    # the outline flat and soft so the static composite cannot make a halo.
    opaque = np.asarray(image_l(alpha).filter(ImageFilter.MinFilter(9)), dtype=np.float32) / 255
    interior = smooth(.37, .91, blur(opaque, 3))
    slope *= (interior * (1 - .995 * np.maximum(blur(skin, 4), face_pin)))[..., None]
    length = np.linalg.norm(slope, axis=-1)
    slope *= np.minimum(1.0, .50 / np.maximum(length, .001))[..., None]
    xyz = np.concatenate([slope, np.ones((*slope.shape[:2], 1))], axis=-1)
    xyz /= np.linalg.norm(xyz, axis=-1, keepdims=True)
    normal = Image.fromarray(np.uint8(np.rint((xyz * .5 + .5) * 255)))
    normal.save(ASSETS / "angelessa_relief_n.png", optimize=True)

    high_feather = broad(108, 230, 64, 158) + .93 * broad(505, 211, 60, 153)
    feather = blur(wings * (0.45 + 0.55 * np.clip(high_feather, 0.0, 1.0)), 4.0) * interior
    zones = np.stack((blur(skin, 3) * alpha, feather, blur(cloth, 3) * interior), axis=-1)
    masks = Image.fromarray(np.uint8(np.rint(np.clip(zones, 0.0, 1.0) * 255)))
    masks.save(ASSETS / "angelessa_surface_masks.png", optimize=True)
    head = (abs(xx - 310) < 28) & (abs(yy - 198) < 25) & (skin > .38)
    for name, mask in (("face", head), ("feathers", wings > .45), ("hair", hair > .45), ("cloth", cloth > .45)):
        assert np.any(mask)
        radius = np.linalg.norm(xyz[..., :2][mask], axis=-1)
        print(f"{name}: normal tilt p50={np.quantile(radius, .5):.3f}, p95={np.quantile(radius, .95):.3f}")
    assert float(np.max(np.linalg.norm(xyz[..., :2][head], axis=-1))) < .045


if __name__ == "__main__":
    main()
