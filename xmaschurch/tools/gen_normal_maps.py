#!/usr/bin/env python3
"""Генератор карт нормалей для 2.5D-ригов (addons/sprite_rig).

Берёт слои персонажа (RGBA, единый холст) и делает:
  normals/<layer>_n.png   — тангенциальная карта нормалей каждого слоя (для 2D Light2D);
  normals/composite_n.png — композитная карта нормалей всего персонажа (для SpriteRig3D).

Высота = альфа (бевел силуэта) + яркость (объём из светотени). Требует pillow + numpy:
  python3 -m pip install pillow numpy
Запуск:
  python3 tools/gen_normal_maps.py assets/characters/demon_girl
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

# Порядок отрисовки слоёв (снизу вверх), совпадает с z-index рига.
DRAW_ORDER = ["legs", "arm_left", "head", "eyes", "brows", "nose", "mouth", "hair", "torso", "arm_right"]
SCALE = 0.5          # нормали в половинном разрешении — хватает с запасом
BEVEL_BLUR = 14.0    # размытие альфы для объёмной фаски силуэта
LUM_BLUR = 5.0       # размытие яркости (сглаживает шум в светотени)
STRENGTH = 7.0       # сила рельефа
INVERT_Y = False     # Godot ждёт OpenGL-конвенцию (Y+ вверх)


def load_rgba(path, size):
    img = Image.open(path).convert("RGBA")
    if img.size != size:
        img = img.resize(size, Image.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.0


def blur_channel(channel, radius):
    img = Image.fromarray(np.clip(channel * 255.0, 0, 255).astype(np.uint8), mode="L")
    img = img.filter(ImageFilter.GaussianBlur(radius=radius))
    return np.asarray(img, dtype=np.float32) / 255.0


def normal_from_height(height, strength):
    gy, gx = np.gradient(height)
    nx = -gx * strength
    ny = (gy if INVERT_Y else -gy) * strength
    nz = np.ones_like(nx)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / length, ny / length, nz / length], axis=-1)


def encode_normal(n):
    return np.clip((n * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)


def process(char_dir):
    src_dir = char_dir
    out_dir = os.path.join(char_dir, "normals")
    os.makedirs(out_dir, exist_ok=True)

    probe = Image.open(os.path.join(src_dir, "legs.png"))
    size = (max(1, int(probe.width * SCALE)), max(1, int(probe.height * SCALE)))
    print("canvas:", size)

    # Композит: стартуем с плоской нормали (0, 0, 1).
    composite = np.zeros((size[1], size[0], 3), dtype=np.float32)
    composite[..., 2] = 1.0

    for name in DRAW_ORDER:
        path = os.path.join(src_dir, name + ".png")
        if not os.path.exists(path):
            print("skip (нет файла):", name)
            continue
        rgba = load_rgba(path, size)
        alpha = rgba[..., 3]
        lum = rgba[..., 0] * 0.299 + rgba[..., 1] * 0.587 + rgba[..., 2] * 0.114

        bevel = blur_channel(alpha, BEVEL_BLUR)
        lum_smooth = blur_channel(lum, LUM_BLUR)
        height = (bevel * 0.65 + lum_smooth * bevel * 0.35).astype(np.float32)

        normal = normal_from_height(height, STRENGTH)
        encoded = encode_normal(normal)
        Image.fromarray(encoded, mode="RGB").save(os.path.join(out_dir, name + "_n.png"), optimize=True)
        print("normal:", name, "alpha px:", int((alpha > 0.5).sum()))

        # Композит по маске слоя.
        mask = alpha[..., None]
        composite = composite * (1.0 - mask) + normal * mask

    comp_encoded = encode_normal(composite)
    comp_img = Image.fromarray(comp_encoded, mode="RGB")
    comp_img.save(os.path.join(out_dir, "composite_n.png"), optimize=True)
    print("saved:", os.path.join(out_dir, "composite_n.png"))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    process(sys.argv[1])
