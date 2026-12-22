#!/usr/bin/env python3
"""Author a shallow, unmarked metric stone profile, unrelated to atlas values.

This is procedural height, not an AI image, a grayscale texture, or a source
for arbitrary atlas normals. Output wraps over .32 x .32 metres.
"""
import argparse
from pathlib import Path
import sys

sys.dont_write_bytecode = True
import numpy as np
from PIL import Image
from build_pilot_relief import height_to_gl, image_bytes


def build():
    size, extent = 256, .32
    rng = np.random.default_rng(42026)
    y, x = np.mgrid[:size, :size] * extent / size
    k = np.fft.fftfreq(size, extent / size)
    k_sq = k[:, None] ** 2 + k[None, :] ** 2
    coeffs = np.fft.fft2(rng.standard_normal((size, size)))
    # Only shallow grains at radii comparable to sandstone constituents, not
    # model-scale bands, brick seams, inscriptions, or painted shadows.
    profile = np.fft.ifft2(coeffs * np.exp(-.5 * k_sq / 48**2)).real
    height = profile / profile.std() * .00018
    for _ in range(130):
        cx, cy = rng.uniform(0., extent, 2)
        dx = (x - cx + extent / 2) % extent - extent / 2
        dy = (y - cy + extent / 2) % extent - extent / 2
        a = rng.uniform(0., np.pi)
        t = dx * np.cos(a) + dy * np.sin(a)
        u = -dx * np.sin(a) + dy * np.cos(a)
        width = rng.uniform(.0013, .0038)
        r = np.sqrt((t / width) ** 2 + (u / (width * rng.uniform(.64, 1.0))) ** 2)
        profile = np.clip(1.0 - r, 0., 1.)
        height -= profile**2 * (3.0 - 2.0 * profile) * rng.uniform(.00038, .00115)
    return height_to_gl(height, (extent, extent), 1)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    v = build()
    Image.fromarray(image_bytes(v)).save(args.output, optimize=True)
    angle = np.degrees(np.arccos(np.clip(v[:, :, 2], -1, 1)))
    print("stone profile angle p50/p95/p99", np.quantile(angle, [.50, .95, .99]).round(2).tolist())
