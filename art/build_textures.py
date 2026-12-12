"""Процедурные текстуры: этикетка батарейки (как на референсе — чёрная с жёлтым «плюсом» и молнией).
UV батарейки (art/parts.py: battery_aaa): u — по окружности (0..1), v — вдоль длины (0 = минус, 1 = плюс).
Запуск: blender -b --factory-startup -P art/build_textures.py
"""
import os
import sys
import numpy as np
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "textures")

W, H = 1024, 512
CIRC, LENGTH = 33.0, 44.5      # мм: окружность и длина AAA


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def poly_mask(us, vs, poly):
    """Чёт-нечет: какие точки (us, vs) внутри многоугольника poly [(u, v), ...]."""
    inside = np.zeros(us.shape, dtype=bool)
    n = len(poly)
    for i in range(n):
        u1, v1 = poly[i]
        u2, v2 = poly[(i + 1) % n]
        cond = (v1 > vs) != (v2 > vs)
        with np.errstate(divide="ignore", invalid="ignore"):
            x = (u2 - u1) * (vs - v1) / (v2 - v1 + 1e-12) + u1
        inside ^= cond & (us < x)
    return inside


def save(name, rgb):
    img = bpy.data.images.new(name, W, H, alpha=False)
    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[..., :3] = rgb
    img.pixels.foreach_set(rgba.ravel())
    path = os.path.join(OUT, name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    imp = path + ".import"
    if not os.path.exists(imp):
        with open(imp, "w", encoding="utf-8") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
                    'compress/mode=0\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')
    print("OK texture", path)


def battery():
    # координаты пикселя в мм: x — по окружности, y — вдоль длины (0 = минус)
    xs = (np.arange(W) + 0.5) / W * CIRC
    ys = (np.arange(H) + 0.5) / H * LENGTH
    X, Y = np.meshgrid(xs, ys)          # строки — снизу вверх (как пиксели Блендера)
    t = Y / LENGTH
    body_lo, body_hi = hexc("#121126"), hexc("#2b2850")
    gold_lo, gold_hi = hexc("#f08a0c"), hexc("#ffd84a")
    # мягкая «светотень» по окружности (как у палитры-сетки): одна сторона светлее
    shade = 0.5 + 0.5 * np.cos((X / CIRC) * 2 * np.pi)
    rgb = body_lo + (body_hi - body_lo) * shade[..., None] * 0.8
    band = t > 0.70
    g = gold_lo + (gold_hi - gold_lo) * (0.35 + 0.65 * shade[..., None])
    rgb = np.where(band[..., None], g, rgb)
    # светлая разделительная полоска и тонкая полоска у минуса
    line = (np.abs(t - 0.70) < 0.012) | (np.abs(t - 0.06) < 0.008)
    rgb = np.where(line[..., None], hexc("#fff3c8"), rgb)
    # молния вдоль корпуса (два раза — видно с любой стороны)
    bolt = [(0.0, 13.0), (-2.6, 1.2), (0.3, 1.9), (-1.2, -11.0), (3.0, 2.8), (0.1, 2.0), (1.6, 13.0)]
    for cx in (CIRC * 0.25, CIRC * 0.75):
        poly = [(cx + bx * 1.1, 17.0 + by * 0.95) for bx, by in bolt]
        m = poly_mask(X, Y, poly)
        yl = hexc("#ffc21a") * (0.75 + 0.25 * shade[..., None])
        rgb = np.where(m[..., None], yl, rgb)
    # «+» на жёлтом поясе и «−» у минуса
    for cx in (CIRC * 0.25, CIRC * 0.75):
        plus = ((np.abs(X - cx) < 0.55) & (np.abs(Y - 37.5) < 2.4)) | ((np.abs(Y - 37.5) < 0.55) & (np.abs(X - cx) < 2.4))
        rgb = np.where(plus[..., None], hexc("#1a1530"), rgb)
        minus = (np.abs(Y - 5.6) < 0.5) & (np.abs(X - cx) < 2.0)
        rgb = np.where(minus[..., None], hexc("#e8e4ff"), rgb)
    # мелкий «текст» — полоски-штрихи под молнией (читаются как надпись)
    for cx in (CIRC * 0.25, CIRC * 0.75):
        for k, w_ in enumerate((5.5, 3.6)):
            yy = 27.5 - k * 1.6
            strip = (np.abs(Y - yy) < 0.38) & (np.abs(X - (cx + 6.0)) < w_ * 0.5)
            rgb = np.where(strip[..., None], hexc("#cfc8f2"), rgb)
    save("battery_wrap", rgb)


os.makedirs(OUT, exist_ok=True)
battery()
