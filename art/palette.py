"""Палитра-сетка «КРОХИ»: одна маленькая текстура из градиентных полос.

Идея как у Palette Grid: грань модели ставится на полосу, и цвет, и «запечённая»
светотень берутся из градиента (низ детали тёмный и холодный, верх светлый и тёплый).
Одна текстура и один материал «pg» на весь мир, игрушечный вид, нет шума и
реалистичных текстур.

  build_texture(path)  — нарисовать palette.png (вызывают генераторы перед экспортом)
  u(name)              — координата U центра полосы
  TABLE                — какой материал Блендера на какую полосу ложится
Цвета — sRGB, остановки градиента снизу (0) вверх (1).
"""
import os

STRIP_PX = 8          # ширина полосы в пикселях
TEX_W, TEX_H = 512, 256

STRIPS = [
    # --- плата и металл
    ("pcb",        [(0.0, "#0b2d36"), (0.5, "#145c47"), (1.0, "#3e9a58")]),
    ("trace",      [(0.0, "#4f9358"), (1.0, "#d9f2a6")]),
    ("silk",       [(0.0, "#b5c8bf"), (1.0, "#fff8e4")]),
    ("metal",      [(0.0, "#3b4064"), (0.5, "#8b92b9"), (1.0, "#eef0fb")]),
    ("chrome",     [(0.0, "#545b88"), (0.55, "#c6cbe9"), (1.0, "#ffffff")]),
    ("dark_metal", [(0.0, "#1b1d35"), (0.6, "#454a70"), (1.0, "#8a90b8")]),
    ("gold",       [(0.0, "#743114"), (0.5, "#e0922e"), (1.0, "#ffe7a0")]),
    ("copper",     [(0.0, "#5a2016"), (0.5, "#c9663e"), (1.0, "#ffc39b")]),
    ("black",      [(0.0, "#0c0d1b"), (0.6, "#23243f"), (1.0, "#46476d")]),
    ("carbon",     [(0.0, "#0a0a15"), (1.0, "#2b2c46")]),
    ("navy",       [(0.0, "#0b0e24"), (0.6, "#1d2552"), (1.0, "#3d4884")]),
    # --- пластик и краска
    ("cream",      [(0.0, "#94603f"), (0.5, "#e1b682"), (1.0, "#fff2d0")]),
    ("blue",       [(0.0, "#141d66"), (0.5, "#3754d6"), (1.0, "#9cb6ff")]),
    ("sky",        [(0.0, "#1a4a96"), (0.5, "#3d8de6"), (1.0, "#aedfff")]),
    ("orange",     [(0.0, "#852112"), (0.5, "#ee6c1e"), (1.0, "#ffc650")]),
    ("yellow",     [(0.0, "#bd5410"), (0.45, "#ffb326"), (1.0, "#fff3a4")]),
    ("red",        [(0.0, "#4a0a22"), (0.5, "#cd272d"), (1.0, "#ff8c64")]),
    ("purple",     [(0.0, "#1a1436"), (0.5, "#3d2f6e"), (1.0, "#7964b0")]),
    ("lilac",      [(0.0, "#392b68"), (0.5, "#7a65b8"), (1.0, "#d0bcf4")]),
    ("white",      [(0.0, "#7a7aa6"), (0.5, "#cacbe6"), (1.0, "#ffffff")]),
    ("rubber",     [(0.0, "#282842"), (0.5, "#545676"), (1.0, "#9597ba")]),
    ("wood",       [(0.0, "#3b1a11"), (0.5, "#894a27"), (1.0, "#d69d5e")]),
    ("card",       [(0.0, "#a48f74"), (1.0, "#fcf5e4")]),
    ("green",      [(0.0, "#0e432f"), (0.5, "#2e9a52"), (1.0, "#a8e67f")]),
    ("teal",       [(0.0, "#0a384f"), (0.5, "#1b8da0"), (1.0, "#a2f2ec")]),
    ("pink",       [(0.0, "#66163e"), (0.5, "#d9437f"), (1.0, "#ffb5d1")]),
    ("hazard_dark", [(0.0, "#121222"), (1.0, "#2a2a44")]),
    # --- герой (бесёнок)
    ("skin",       [(0.0, "#b0523a"), (0.5, "#f19b74"), (1.0, "#ffd5b4")]),
    ("hair_red",   [(0.0, "#6e0c1c"), (0.45, "#de2a22"), (1.0, "#ff8e3c")]),
    ("brown",      [(0.0, "#260d0b"), (0.5, "#572317"), (1.0, "#9c4b30")]),
    ("horn",       [(0.0, "#24100d"), (0.6, "#5b2a1f"), (1.0, "#a15e43")]),
    ("shirt",      [(0.0, "#b88a6a"), (0.5, "#f0d3b0"), (1.0, "#fff4e2")]),
    # --- цвета полосок резисторов (почти плоские)
    ("b_black",    [(0.0, "#0d0d18"), (1.0, "#24243a")]),
    ("b_brown",    [(0.0, "#4a210f"), (1.0, "#86461f")]),
    ("b_red",      [(0.0, "#a0141c"), (1.0, "#ee3b2e")]),
    ("b_orange",   [(0.0, "#c9500e"), (1.0, "#ff9a2c")]),
    ("b_yellow",   [(0.0, "#e0a010"), (1.0, "#ffe25a")]),
    ("b_green",    [(0.0, "#137a36"), (1.0, "#46c866")]),
    ("b_blue",     [(0.0, "#1a3ab8"), (1.0, "#5a86ff")]),
    ("b_violet",   [(0.0, "#5e1f9e"), (1.0, "#a85cf0")]),
    ("b_gray",     [(0.0, "#5e5e78"), (1.0, "#a8a8c0")]),
    ("b_white",    [(0.0, "#c8c8dc"), (1.0, "#ffffff")]),
    ("b_gold",     [(0.0, "#9a5a1a"), (0.5, "#e8a83a"), (1.0, "#fff0a8")]),
    ("b_silver",   [(0.0, "#6a7098"), (1.0, "#f2f4ff")]),
    # --- детская (открытый мир, масштаб 1 = 1 см). Только В КОНЕЦ: U старых полос не сдвигать.
    ("wall",       [(0.0, "#2a1f4e"), (0.5, "#4b3a7d"), (1.0, "#8571bd")]),
    ("wainscot",   [(0.0, "#1b1638"), (0.6, "#2f2763"), (1.0, "#4c3f8c")]),
    ("floor",      [(0.0, "#4a2414"), (0.5, "#9a5a2e"), (1.0, "#e0a564")]),
    ("oak",        [(0.0, "#6b3a1f"), (0.5, "#b97a45"), (1.0, "#f2c88e")]),
    ("rug",        [(0.0, "#0f3c4f"), (0.5, "#1f7c8c"), (1.0, "#6fd0c8")]),
    ("mustard",    [(0.0, "#7a4410"), (0.5, "#d9952a"), (1.0, "#ffd77a")]),
    ("blanket",    [(0.0, "#1c1850"), (0.5, "#3d3aa0"), (1.0, "#8f8cf0")]),
    ("pillow",     [(0.0, "#a06a62"), (0.5, "#f0c3b0"), (1.0, "#fff1e6")]),
    ("mint",       [(0.0, "#145a4a"), (0.5, "#3fae8c"), (1.0, "#b8f5d8")]),
    ("coral",      [(0.0, "#7a1f2c"), (0.5, "#f05a5a"), (1.0, "#ffb39a")]),
    ("plastic",    [(0.0, "#3a3d5c"), (0.5, "#7d82a8"), (1.0, "#d6daf2")]),
    ("ink",        [(0.0, "#07060f"), (0.6, "#17142e"), (1.0, "#2f2a55")]),
    ("paper",      [(0.0, "#b9b2c8"), (0.6, "#ece6f2"), (1.0, "#ffffff")]),
    ("lime",       [(0.0, "#2f6a12"), (0.5, "#7ccc2c"), (1.0, "#dcff8a")]),
    ("peach",      [(0.0, "#8a3f2a"), (0.5, "#f08a5a"), (1.0, "#ffd0a8")]),
    ("magenta",    [(0.0, "#4a0a4a"), (0.5, "#c22ab8"), (1.0, "#ff9cf0")]),
]
INDEX = {name: i for i, (name, _) in enumerate(STRIPS)}
assert len(STRIPS) * STRIP_PX <= TEX_W

# Материал Блендера -> (полоса, низ, верх). Низ/верх — какую часть градиента
# занимает деталь от своей нижней точки до верхней.
TABLE = {
    "tin": ("metal", 0.25, 1.0),
    "solder": ("chrome", 0.3, 1.0),
    "lead": ("metal", 0.2, 0.95),
    "hole": ("black", 0.0, 0.2),
    "silk": ("silk", 0.75, 1.0),
    "carbon": ("carbon", 0.1, 1.0),
    "res_body": ("cream", 0.12, 1.0),
    "epoxy_black": ("black", 0.1, 1.0),
    "cap_sleeve": ("blue", 0.08, 1.0),
    "cap_top": ("metal", 0.3, 1.0),
    "cap_rubber": ("black", 0.1, 0.6),
    "ceramic_orange": ("orange", 0.1, 1.0),
    "resonator": ("yellow", 0.05, 0.95),
    "led_frame": ("chrome", 0.2, 1.0),
    "gold_wire": ("gold", 0.3, 1.0),
    "steel": ("metal", 0.1, 0.95),
    "nickel": ("chrome", 0.15, 1.0),
    "copper": ("copper", 0.2, 1.0),
    "pvc_red": ("red", 0.1, 1.0),
    "pvc_black": ("navy", 0.05, 0.9),
    "rubber_red": ("red", 0.15, 1.0),
    "case_plastic": ("purple", 0.05, 1.0),
    "pcb_edge": ("gold", 0.3, 0.9),
    "color_card": ("card", 0.6, 1.0),
    "hair": ("black", 0.2, 0.6),
    "print_white": ("white", 0.7, 1.0),
}
for _c in ("black", "brown", "red", "orange", "yellow", "green", "blue", "violet", "gray", "white", "gold", "silver"):
    TABLE["band_" + _c] = ("b_" + _c, 0.0, 1.0)


def u(name):
    """U центра полосы (в UV Блендера)."""
    i = INDEX[name]
    return (i * STRIP_PX + STRIP_PX * 0.5) / TEX_W


def _hex(h):
    h = h.lstrip("#")
    return tuple(int(h[k:k + 2], 16) / 255.0 for k in (0, 2, 4))


def sample(stops, t):
    t = min(max(t, 0.0), 1.0)
    for k in range(len(stops) - 1):
        p0, c0 = stops[k]
        p1, c1 = stops[k + 1]
        if t <= p1 or k == len(stops) - 2:
            f = 0.0 if p1 <= p0 else min(max((t - p0) / (p1 - p0), 0.0), 1.0)
            f = f * f * (3.0 - 2.0 * f) * 0.35 + f * 0.65   # мягче на остановках
            a, b = _hex(c0), _hex(c1)
            return tuple(a[i] + (b[i] - a[i]) * f for i in range(3))
    return _hex(stops[-1][1])


def build_texture(path):
    """Рисует palette.png (строки снизу вверх, как UV Блендера)."""
    import bpy
    import numpy as np
    px = np.zeros((TEX_H, TEX_W, 4), dtype=np.float32)
    px[..., 3] = 1.0
    for i, (name, stops) in enumerate(STRIPS):
        col = np.array([sample(stops, (y + 0.5) / TEX_H) for y in range(TEX_H)], dtype=np.float32)
        px[:, i * STRIP_PX:(i + 1) * STRIP_PX, :3] = col[:, None, :]
    # хвост справа — копия последней полосы (не пустота)
    last = len(STRIPS) * STRIP_PX
    if last < TEX_W:
        px[:, last:, :3] = px[:, last - 1:last, :3]
    img = bpy.data.images.get("palette_tex") or bpy.data.images.new("palette_tex", TEX_W, TEX_H, alpha=True)
    img.pixels[:] = px.ravel()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    _write_import(path)
    return path


def _write_import(path):
    """Импорт без сжатия и без мип-карт: иначе полосы сливаются вдали."""
    imp = path + ".import"
    if os.path.exists(imp):
        return
    res = "res://" + path.replace("\\", "/").split("/game/", 1)[1]
    with open(imp, "w", encoding="utf-8") as f:
        f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n'
                '[deps]\n\nsource_file="%s"\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\n'
                'compress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/normal_map=0\n'
                'compress/channel_pack=0\nmipmaps/generate=false\nmipmaps/limit=-1\nroughness/mode=0\n'
                'roughness/src_normal=""\nprocess/fix_alpha_border=false\nprocess/premult_alpha=false\n'
                'process/normal_map_invert_y=false\nprocess/hdr_as_srgb=false\nprocess/hdr_clamp_exposure=false\n'
                'process/size_limit=0\ndetect_3d/compress_to=0\n' % res)
