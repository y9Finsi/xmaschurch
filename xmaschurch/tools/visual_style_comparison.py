"""Build a fixed-camera A/B contact sheet from the actual Godot renders."""
from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageStat

FRAMES = (
    ("church-front", "Night / approach"),
    ("church-nave", "Evening / nave"),
    ("dream-forest", "Dream 1 / forest"),
    ("church-nave-night", "Night / narrative lighting"),
)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("before", type=Path)
    p.add_argument("after", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--width", type=int, default=760, help="Width of each image")
    args = p.parse_args()
    width = args.width
    height = round(width * 9 / 16)
    pad = 16
    stride = height + 32
    canvas = Image.new("RGB", (width * 2 + pad * 3, 44 + len(FRAMES) * stride), "#11151b")
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default(size=16)
    for col, keyword in enumerate(("BEFORE / previous pass", "AFTER / relit")):
        draw.text((pad + col * (width + pad), 13), keyword, font=font, fill="#e8edf4")
    for row, (name, label) in enumerate(FRAMES):
        y = 44 + row * stride
        draw.text((pad, y), label, font=font, fill="#e8edf4")
        for col, root in enumerate((args.before, args.after)):
            with Image.open(root / f"{name}.png") as source:
                rgb = source.convert("RGB")
            if rgb.size != (960, 540):
                raise ValueError(f"{name} is {rgb.size}, expected fixed 960×540")
            hist = rgb.convert("L").histogram()
            pixels = rgb.width * rgb.height
            print(f"{name} {col}: mean luma {ImageStat.Stat(rgb.convert('L')).mean[0]:.1f},"
                  f" <=12: {sum(hist[:13]) / pixels:.1%}, >=245: {sum(hist[245:]) / pixels:.1%}")
            canvas.paste(rgb.resize((width, height), Image.Resampling.LANCZOS),
                         (pad + col * (width + pad), y + 22))
    canvas.save(args.output, quality=94)


if __name__ == "__main__":
    main()
