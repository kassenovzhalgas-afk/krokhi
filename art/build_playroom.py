"""Детская ночью — открытый мир «КРОХИ» (масштаб 1 = 1 см, герой 2,3 см).

Комната 360 x 300 x 250 см: x — от кровати (запад) к столу (восток), z — от окна (север, −z)
к телевизору (юг, +z). Всё — игрушечный стиль палитры-сетки, крупные фаски.
Сломанные Ошибкой устройства — с крышками (DYN_LID_*), подвижные игрушки — DYN_*,
точки геймплея пишутся в game/data/playroom.json.

Запуск: blender -b --factory-startup -P art/build_playroom.py -> game/assets/models/playroom.glb
"""
import sys
import os
import json
import math
import random

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy
from mathutils import Vector, Matrix
import kit
from kit import mat, use_collection, font
import palette
import pgkit
from pgkit import S
import rk
from rk import P, gbox, gcyl, glathe, gtube, gslab, gdisk, puffy, grid_mesh, gstar, gtext, col_box, col_cyl, \
    col_ramp, light, mark, dyn, xform, rnd, sweep, col_sweep, oval_path, helix, prism

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "playroom.glb")
OUT_JSON = os.path.join(ROOT, "game", "data", "playroom.json")

kit.reset_scene()
random.seed(2026)
FONT = font(os.path.join(ROOT, "game", "assets", "fonts", "Montserrat-Black.ttf"))
FONT_R = font(os.path.join(ROOT, "game", "assets", "fonts", "Nunito-Regular.ttf"))

# ---------------------------------------------------------------- размеры комнаты
X0, X1 = -180.0, 180.0
Z0, Z1 = -150.0, 150.0
H = 250.0
RUG_Y = 0.4            # ковёр: всё, что стоит на ковре, стоит на этой высоте
WIN = dict(x0=-30.0, x1=90.0, y0=95.0, y1=215.0)

# спецматериалы (их подменяет MaterialLibrary в Godot)
M_WALLPAPER = mat("pr_wallpaper", (0.45, 0.36, 0.7), 0.9)
M_GLASS = mat("pr_glass_window", (0.7, 0.8, 1.0), 0.05, alpha=0.2)
M_GLASS_C = mat("pr_glass_clear", (0.8, 0.9, 1.0), 0.05, alpha=0.3)
M_SKY = mat("pr_sky", (0.05, 0.06, 0.15), 1.0)
M_MOON = mat("pr_moon", (1.0, 0.97, 0.88), 1.0)
M_HALO = mat("pr_halo", (0.6, 0.7, 1.0), 1.0)
M_CITY = mat("pr_city_window", (1.0, 0.75, 0.4), 1.0)
M_STAR = mat("pr_glow_star", (0.7, 1.0, 0.6), 1.0)
M_DOOR = mat("pr_door_glow", (1.0, 0.6, 0.3), 0.4)
M_NEON_O = mat("pr_neon_orange", (1.0, 0.5, 0.1), 0.4)
M_NEON_P = mat("pr_neon_pink", (1.0, 0.3, 0.6), 0.4)
M_NEON_C = mat("pr_neon_cyan", (0.2, 0.9, 1.0), 0.4)
M_TV = mat("pr_tv_screen", (0.02, 0.02, 0.03), 0.1)
M_LED_R = mat("pr_led_red", (1.0, 0.1, 0.1), 0.3)
M_LED_G = mat("pr_led_green", (0.1, 1.0, 0.3), 0.3)
M_SNOW = S("paper", 0.75, 1.0)

ALL_STATIC = []


def keep(*objs):
    for o in rk._flat(list(objs)):
        ALL_STATIC.append(o)
    return objs[0] if len(objs) == 1 else objs


# ============================================================================ ПОЛ
use_collection("Floor")
# доски вдоль X, ряды по 12 см, швы со сдвигом; тон каждой доски чуть свой
row_w = 12.0
z = Z0
row = 0
while z < Z1 - 0.01:
    w = min(row_w, Z1 - z)
    x = X0 - rnd(0, 70) if row % 2 else X0
    while x < X1 - 0.01:
        L = min(rnd(70, 125), X1 - x)
        if L < 8:
            break
        lo, hi = rnd(0.16, 0.3), rnd(0.6, 0.84)
        keep(gbox("plank", (L - 0.3, 2.0, w - 0.3), (x + L / 2, -1.0, z + w / 2), "floor", lo, hi, bevel=0.3))
        x += L
    z += w
    row += 1
col_box("floor", (X1 - X0 + 40, 4, Z1 - Z0 + 40), (0, -2.0, 0))

# =========================================================================== СТЕНЫ
use_collection("Walls")
T = 12.0   # толщина стены наружу


def wall_x(x_in, sign):
    """Стена с постоянным x (запад/восток). sign — куда «внутрь» (+1 для западной)."""
    cx = x_in - sign * T / 2
    keep(gbox("wall_low", (T, 90, Z1 - Z0 + 2 * T), (cx, 45, 0), "wainscot", 0.15, 1.0, bevel=0.5))
    keep(gbox("wall_up", (T, H - 90, Z1 - Z0 + 2 * T), (cx, 90 + (H - 90) / 2, 0), mats=[M_WALLPAPER], bevel=0.3))
    col_box("wall_x", (T, H + 20, Z1 - Z0 + 2 * T), (cx, H / 2, 0))


def wall_z(z_in, sign, holes=()):
    """Стена с постоянным z (север/юг), с прямоугольными проёмами holes [(x0, x1, y0, y1)]."""
    cz = z_in - sign * T / 2
    xs = [X0 - T]
    for h in holes:
        xs += [h[0], h[1]]
    xs.append(X1 + T)
    # сплошные куски между проёмами
    segs = [(xs[i], xs[i + 1]) for i in range(0, len(xs), 2)]
    for (a, b) in segs:
        if b - a > 0.1:
            keep(gbox("wall_low", (b - a, 90, T), ((a + b) / 2, 45, cz), "wainscot", 0.15, 1.0, bevel=0.5))
            keep(gbox("wall_up", (b - a, H - 90, T), ((a + b) / 2, 90 + (H - 90) / 2, cz), mats=[M_WALLPAPER], bevel=0.3))
            col_box("wall_z", (b - a, H + 20, T), ((a + b) / 2, H / 2, cz))
    for h in holes:
        x0, x1, y0, y1 = h
        if y0 > 0.1:
            lo_h = min(y0, 90)
            keep(gbox("wall_low", (x1 - x0, lo_h, T), ((x0 + x1) / 2, lo_h / 2, cz), "wainscot", 0.15, 1.0, bevel=0.5))
            if y0 > 90:
                keep(gbox("wall_up", (x1 - x0, y0 - 90, T), ((x0 + x1) / 2, 90 + (y0 - 90) / 2, cz), mats=[M_WALLPAPER]))
            col_box("wall_below", (x1 - x0, y0, T), ((x0 + x1) / 2, y0 / 2, cz))
        keep(gbox("wall_up", (x1 - x0, H - y1, T), ((x0 + x1) / 2, y1 + (H - y1) / 2, cz), mats=[M_WALLPAPER], bevel=0.3))
        col_box("wall_above", (x1 - x0, H - y1 + 20, T), ((x0 + x1) / 2, y1 + (H - y1 + 20) / 2, cz))


DOOR = dict(x0=102.0, x1=172.0, y1=206.0)
wall_x(X0, +1)
wall_x(X1, -1)
wall_z(Z0, +1, holes=[(WIN["x0"], WIN["x1"], WIN["y0"], WIN["y1"])])
wall_z(Z1, -1, holes=[(DOOR["x0"], DOOR["x1"], 0.0, DOOR["y1"])])

# Панели-«вагонка» на нижней части стен: рамки через каждые 40 см
def wainscot_panels():
    out = []
    for (axis, fixed, sign, a0, a1) in [("z", Z0, 1, X0, X1), ("z", Z1, -1, X0, X1), ("x", X0, 1, Z0, Z1), ("x", X1, -1, Z0, Z1)]:
        n = int((a1 - a0) / 42)
        step = (a1 - a0) / n
        for i in range(n):
            c = a0 + step * (i + 0.5)
            if axis == "z":
                if fixed == Z0 and WIN["x0"] - 4 < c < WIN["x1"] + 4:
                    continue
                if fixed == Z1 and DOOR["x0"] - 18 < c < DOOR["x1"] + 18:
                    continue
                out.append(gbox("panel", (step - 9, 58, 0.9), (c, 44, fixed + sign * 0.4), "wainscot", 0.35, 1.0, bevel=0.4))
                out.append(gbox("panel_in", (step - 15, 50, 0.6), (c, 44, fixed + sign * 0.9), "wainscot", 0.1, 0.7, bevel=0.3))
            else:
                out.append(gbox("panel", (0.9, 58, step - 9), (fixed + sign * 0.4, 44, c), "wainscot", 0.35, 1.0, bevel=0.4))
                out.append(gbox("panel_in", (0.6, 50, step - 15), (fixed + sign * 0.9, 44, c), "wainscot", 0.1, 0.7, bevel=0.3))
    return out


keep(wainscot_panels())

# плинтус, молдинг на высоте 90 и карниз под потолком
def trims():
    out = []
    for (y, hgt, dep, strip, lo, hi) in [(0, 9, 1.6, "paper", 0.45, 1.0), (88.5, 3.5, 2.2, "oak", 0.3, 1.0),
                                         (H - 7, 7, 3.0, "paper", 0.5, 1.0)]:
        cy = y + hgt / 2
        # север (с окном) — двумя кусками, если это не верхний карниз
        for (a, b) in [(X0, X1)]:
            out.append(gbox("trim_n", (b - a, hgt, dep), ((a + b) / 2, cy, Z0 + dep / 2), strip, lo, hi, bevel=0.5))
        south = [(X0, DOOR["x0"] - 6), (DOOR["x1"] + 6, X1)] if y < 200 else [(X0, X1)]
        for (a, b) in south:
            out.append(gbox("trim_s", (b - a, hgt, dep), ((a + b) / 2, cy, Z1 - dep / 2), strip, lo, hi, bevel=0.5))
        out.append(gbox("trim_w", (dep, hgt, Z1 - Z0), (X0 + dep / 2, cy, 0), strip, lo, hi, bevel=0.5))
        out.append(gbox("trim_e", (dep, hgt, Z1 - Z0), (X1 - dep / 2, cy, 0), strip, lo, hi, bevel=0.5))
    return out


keep(trims())

# =========================================================================== ПОТОЛОК
use_collection("Ceiling")
keep(gbox("ceiling", (X1 - X0 + 2 * T, 6, Z1 - Z0 + 2 * T), (0, H + 3, 0), "paper", 0.0, 0.45, bevel=0.5))
col_box("ceiling", (X1 - X0 + 40, 6, Z1 - Z0 + 40), (0, H + 3, 0))
# люстра-тарелка (выключена, ночь)
keep(glathe("ceil_lamp", [(0, 0), (22, 0), (24, 1.5), (21, 6), (12, 9), (0, 10)], (0, H - 10, 0), "paper", 0.4, 1.0, segs=48))
keep(gcyl("ceil_lamp_ring", 8, 2.0, (0, H - 1, 0), "oak", segs=32))
# светящиеся в темноте звёздочки (наклейки) над кроватью и в центре
for i in range(34):
    if i < 18:
        x, z = rnd(-175, -70), rnd(-140, 50)
    else:
        x, z = rnd(-60, 160), rnd(-130, 130)
    r = rnd(2.2, 5.5)
    keep(gstar("glowstar", r, r * 0.45, 0.25, (x, H - 0.3, z), [M_STAR], facing="down", yaw=rnd(0, 72)))
# луна-наклейка
moon_pts = []
for k in range(40):
    a = math.radians(-120 + 240 * k / 39)
    moon_pts.append((9 * math.cos(a), 9 * math.sin(a)))
for k in range(40):
    a = math.radians(110 - 220 * k / 39)
    moon_pts.append((3.5 + 7 * math.cos(a), 7 * math.sin(a)))
m = prism("glowmoon", moon_pts, 0.25, [M_STAR])
m.matrix_world = rk.M((-130, H - 0.3, -40), 30) @ Matrix.Rotation(math.radians(180), 4, 'X')
keep(m)

# ============================================================================ ОКНО
use_collection("Window")
wx0, wx1, wy0, wy1 = WIN["x0"], WIN["x1"], WIN["y0"], WIN["y1"]
wcx = (wx0 + wx1) / 2
fd = Z0 - T / 2
win = []
# откосы (внутренняя четверть стены вокруг проёма)
win.append(gbox("reveal_l", (2.0, wy1 - wy0, T), (wx0 + 1.0, (wy0 + wy1) / 2, fd), "paper", 0.3, 0.9, bevel=0.3))
win.append(gbox("reveal_r", (2.0, wy1 - wy0, T), (wx1 - 1.0, (wy0 + wy1) / 2, fd), "paper", 0.3, 0.9, bevel=0.3))
win.append(gbox("reveal_t", (wx1 - wx0, 2.0, T), (wcx, wy1 - 1.0, fd), "paper", 0.3, 0.9, bevel=0.3))
# рама: наружный короб + створки + импост крестом
fz = Z0 - 8.0
for (sx, sy, cx, cy) in [(wx1 - wx0, 5.5, wcx, wy0 + 2.75), (wx1 - wx0, 5.5, wcx, wy1 - 2.75),
                         (5.5, wy1 - wy0, wx0 + 2.75, (wy0 + wy1) / 2), (5.5, wy1 - wy0, wx1 - 2.75, (wy0 + wy1) / 2),
                         (4.0, wy1 - wy0, wcx, (wy0 + wy1) / 2), (wx1 - wx0, 4.0, wcx, wy0 + (wy1 - wy0) * 0.62)]:
    win.append(gbox("frame", (sx, sy, 5.0), (cx, cy, fz), "paper", 0.4, 1.0, bevel=0.6))
# ручка створки
win.append(gbox("win_handle_base", (2.2, 5.0, 1.2), (wcx + 4.5, wy0 + (wy1 - wy0) * 0.45, fz + 3.0), "chrome", 0.3, 1.0, bevel=0.4))
win.append(gtube("win_handle", [(wcx + 4.5, wy0 + (wy1 - wy0) * 0.45, fz + 3.6), (wcx + 4.5, wy0 + (wy1 - wy0) * 0.45 - 6, fz + 4.4)],
                 0.6, "chrome", 0.3, 1.0))
keep(win)
# стёкла — отдельной группой: в игре они не отбрасывают тень, и луна светит в комнату
use_collection("WindowGlass")
for (x0, x1, y0, y1) in [(wx0 + 5.5, wcx - 2, wy0 + 5.5, wy0 + (wy1 - wy0) * 0.62 - 2), (wcx + 2, wx1 - 5.5, wy0 + 5.5, wy0 + (wy1 - wy0) * 0.62 - 2),
                         (wx0 + 5.5, wcx - 2, wy0 + (wy1 - wy0) * 0.62 + 2, wy1 - 5.5), (wcx + 2, wx1 - 5.5, wy0 + (wy1 - wy0) * 0.62 + 2, wy1 - 5.5)]:
    keep(gbox("glass", (x1 - x0, y1 - y0, 0.3), ((x0 + x1) / 2, (y0 + y1) / 2, fz), mats=[M_GLASS], bevel=0.0))
use_collection("Window")
# подоконник (широкий, на нём гирлянда) и снег снаружи на отливе
SILL_Y = 92.0
keep(gbox("sill", (wx1 - wx0 + 16, 3.0, 26), (wcx, SILL_Y - 1.5, Z0 + 26 / 2 - 4), "paper", 0.35, 1.0, bevel=0.8))
col_box("sill", (wx1 - wx0 + 16, 3.0, 26), (wcx, SILL_Y - 1.5, Z0 + 26 / 2 - 4))
keep(gbox("sill_out", (wx1 - wx0, 2.0, 8), (wcx, wy0 - 1.5, Z0 - T - 3), "plastic", 0.2, 0.7, bevel=0.5))
keep(gbox("snow_out", (wx1 - wx0 - 4, 1.6, 6), (wcx, wy0 + 0.3, Z0 - T - 3), mats=[M_SNOW], bevel=0.7))

# карниз и шторы (горчичные, с мягкими складками и подхватами)
use_collection("Curtains")
rod_y = 232.0
keep(gtube("rod", [(wx0 - 55, rod_y, Z0 + 7), (wx1 + 55, rod_y, Z0 + 7)], 1.1, "oak", 0.3, 1.0, sides=16))
for sx in (-1, 1):
    ex = wx0 - 58 if sx < 0 else wx1 + 58
    keep(glathe("finial", [(0, -2.2), (1.6, -1.6), (2.6, 0), (1.6, 1.8), (0, 2.6)], (ex, rod_y, Z0 + 7), "oak", 0.3, 1.0,
                segs=20, roll=90))
    keep(gbox("bracket", (1.4, 6, 8), (ex + sx * -3, rod_y + 1, Z0 + 3.5), "oak", 0.3, 1.0, bevel=0.4))


def curtain(x_out, x_in, tie_y=118.0, bot=58.0):
    """Штора от x_out (у стены) к x_in (к окну), складки синусом; у подхвата собрана к стене."""
    w = abs(x_in - x_out)
    sgn = 1 if x_in > x_out else -1
    top = rod_y - 1.5

    def fn(u, v):
        y = top + (bot - top) * v
        # насколько собрана штора на этой высоте (1 — у подхвата)
        g = math.exp(-((y - tie_y) / 34.0) ** 2)
        width = w * (1.0 - 0.55 * g) * (1.0 + 0.25 * max(0.0, (tie_y - y) / (tie_y - bot)))
        x = x_out + sgn * u * width
        folds = math.sin(u * math.pi * 9.0) * (1.6 + 1.2 * g) + math.sin(u * math.pi * 3.3 + 1.0) * 0.8
        z = Z0 + 4.5 + folds + g * 1.5
        return (x, y, z)

    c = grid_mesh("curtain", 36, 40, fn, [S("mustard", 0.05, 1.0)], solid=0.5)
    keep(c)
    # подхват-ленточка
    ty = tie_y
    g_w = w * 0.45
    keep(gtube("tieback", [(x_out, ty, Z0 + 2), (x_out + sgn * g_w * 0.5, ty - 1.5, Z0 + 9.0), (x_out + sgn * g_w, ty, Z0 + 5.5)],
               0.9, "coral", 0.2, 1.0, smooth=3.0))
    # кольца на карнизе
    for i in range(7):
        rx = x_out + sgn * (w * i / 6.0)
        keep(glathe("ring", [(1.4, -0.4), (1.9, 0), (1.4, 0.4), (1.2, 0)], (rx, rod_y, Z0 + 7), "oak", 0.4, 1.0, segs=14, roll=90))


curtain(wx0 - 52, wx0 - 4)
curtain(wx1 + 52, wx1 + 4, tie_y=128.0, bot=80.0)

# батарея под окном (секции, трубы, вентиль)
use_collection("Radiator")
rad = []
nsec = 14
for i in range(nsec):
    rx = wx0 + 12 + i * ((wx1 - wx0 - 24) / (nsec - 1))
    rad.append(gbox("rad_sec", (5.2, 52, 6.5), (rx, 44, Z0 + 6.5), "paper", 0.2, 0.9, bevel=1.2))
rad.append(gtube("rad_pipe_t", [(wx0 + 8, 66, Z0 + 6.5), (wx1 - 8, 66, Z0 + 6.5)], 1.5, "paper", 0.3, 0.9))
rad.append(gtube("rad_pipe_b", [(wx0 + 8, 22, Z0 + 6.5), (wx1 - 8, 22, Z0 + 6.5)], 1.5, "paper", 0.3, 0.9))
rad.append(gtube("rad_feed", [(wx1 - 8, 22, Z0 + 6.5), (wx1 - 4, 22, Z0 + 6.5), (wx1 - 4, 0, Z0 + 6.5)], 1.3, "chrome", 0.2, 0.9, smooth=2))
rad.append(glathe("rad_valve", [(0, 0), (2.2, 0), (2.2, 4), (1.4, 5), (2.6, 5.5), (2.6, 8), (0, 8.5)],
                  (wx0 + 4, 60, Z0 + 6.5), "paper", 0.3, 1.0, segs=20))
keep(rad)
col_box("radiator", (wx1 - wx0 - 10, 60, 9), (wcx, 38, Z0 + 6))

# ============================================================================ ДВЕРЬ
use_collection("Door")
dx0, dx1, dy1 = DOOR["x0"], DOOR["x1"], DOOR["y1"]
dcx = (dx0 + dx1) / 2
door = []
door.append(gbox("door_leaf", (dx1 - dx0 - 1, dy1 - 1.4, 4), (dcx, 1.4 + (dy1 - 1.4) / 2, Z1 + 1.5), "oak", 0.25, 0.95, bevel=0.7))
for (py, ph) in [(150, 70), (55, 90)]:
    door.append(gbox("door_panel", (dx1 - dx0 - 18, ph, 1.2), (dcx, py, Z1 - 0.8), "oak", 0.45, 1.0, bevel=0.8))
    door.append(gbox("door_panel_in", (dx1 - dx0 - 26, ph - 8, 0.8), (dcx, py, Z1 - 1.3), "oak", 0.15, 0.75, bevel=0.5))
# наличник
for (sx, sy, cx, cy) in [(7, dy1 + 6, dx0 - 3.5, (dy1 + 6) / 2), (7, dy1 + 6, dx1 + 3.5, (dy1 + 6) / 2),
                         (dx1 - dx0 + 14, 7, dcx, dy1 + 3.5)]:
    door.append(gbox("architrave", (sx, sy, 2.0), (cx, cy, Z1 - 1.0), "paper", 0.4, 1.0, bevel=0.6))
# ручка-рычаг и замок
hx = dx0 + 8
door.append(gbox("handle_rose", (5, 14, 1.0), (hx, 98, Z1 - 0.9), "gold", 0.3, 1.0, bevel=0.45))
door.append(gtube("handle", [(hx, 103, Z1 - 1.4), (hx, 103, Z1 - 4.6), (hx + 11, 103, Z1 - 5.0)], 0.85, "gold", 0.3, 1.0, smooth=1.5))
door.append(gcyl("keyhole", 0.7, 0.4, (hx, 93, Z1 - 1.5), "black", axis='Z', segs=12))
keep(door)
# полоска тёплого света под дверью (из коридора)
keep(gbox("door_gap", (dx1 - dx0 - 2, 1.3, 0.4), (dcx, 0.65, Z1 + 3.8), mats=[M_DOOR], bevel=0.0))
light("omni", (dcx, 2.0, Z1 - 4), (1.0, 0.62, 0.3), 1.6, 70.0, "door")
col_box("door", (dx1 - dx0, dy1, 6), (dcx, dy1 / 2, Z1 + 2))

# розетки у плинтуса (с вилками и проводами — их кладём в Props)
SOCKETS = [(-37, Z0, "s"), (60, Z1, "n"), (X1, -8, "w"), (X0, 62, "e"), (-90, Z1, "n")]


def socket(x, z, facing):
    out = []
    yaw = {"s": 0, "n": 180, "w": -90, "e": 90}[facing]
    out.append(gbox("socket_plate", (8, 8, 1.0), (0, 0, 0.5), "paper", 0.45, 1.0, bevel=0.5))
    for sx in (-1.6, 1.6):
        out.append(gcyl("socket_hole", 0.45, 0.4, (sx, 0, 1.0), "black", axis='Z', segs=10))
    return xform(out, (x, 18, z), yaw)


for (sx_, sz_, f) in SOCKETS:
    off = {"s": (0, 0.5), "n": (0, -0.5), "w": (-0.5, 0), "e": (0.5, 0)}[f]
    keep(socket(sx_ + off[0], sz_ + off[1], f))

# =========================================================================== СНАРУЖИ
use_collection("Outside")
out = []
# небо — большая плоскость с шейдером (звёзды мерцают), луна с ореолом
out.append(gbox("sky", (1700, 1100, 2), (60, 250, -760), mats=[M_SKY], bevel=0.0))
moon_c = (150.0, 395.0, -700.0)
out.append(gcyl("moon", 46, 2, moon_c, mats=[M_MOON], axis='Z', segs=64, bevel=0.0))
out.append(gcyl("moon_halo", 140, 1, (moon_c[0], moon_c[1], moon_c[2] - 4), mats=[M_HALO], axis='Z', segs=64, bevel=0.0))
# город: силуэты домов с огоньками окон, крыши в снегу
for i in range(26):
    bw = rnd(40, 95)
    bh = rnd(60, 260)
    bx = -620 + i * 52 + rnd(-10, 10)
    bz = -420 - rnd(0, 180)
    out.append(gbox("bld", (bw, bh, 30), (bx, -60 + bh / 2, bz), "ink", 0.0, 0.7, bevel=1.0))
    out.append(gbox("bld_snow", (bw + 2, 3, 32), (bx, -60 + bh + 1.2, bz), mats=[M_SNOW], bevel=1.0))
    cols = max(2, int(bw / 16))
    rows = max(2, int(bh / 20))
    for c in range(cols):
        for r in range(rows):
            if random.random() < 0.28:
                out.append(gbox("bwin", (5, 7, 0.6), (bx - bw / 2 + 8 + c * (bw - 16) / max(1, cols - 1), -60 + 14 + r * (bh - 24) / max(1, rows - 1), bz + 15.4),
                                mats=[M_CITY], bevel=0.0))
# ветка дерева у окна, в снегу
br = [(-150, 292, -232), (-80, 258, -228), (-20, 224, -224), (40, 207, -220), (100, 194, -216)]
out.append(gtube("branch", br, 3.2, "ink", 0.0, 0.6, sides=10, smooth=20,
                 radius_fn=lambda i, n: 3.4 - 2.4 * i / max(1, n - 1)))
for k in range(5):
    a = br[1 + k % 3]
    out.append(gtube("twig", [a, (a[0] + rnd(10, 30), a[1] + rnd(-25, 10), a[2] + rnd(-6, 6))], 1.0, "ink", 0.0, 0.5, sides=8))
for p in br[1:]:
    out.append(puffy("snowcap", (rnd(10, 18), 3.2, 6), (p[0], p[1] + 3.0, p[2]), mats=[M_SNOW], puff=0.6, cuts=4))
keep(out)

sys.modules["build_playroom"] = sys.modules[__name__]   # модули пропов берут отсюда шрифты и материалы
import pr_furniture   # noqa: E402  (кровать, тумбочка, стол, стул, шкаф, ТВ, ящик)
import pr_props       # noqa: E402  (ковёр, железная дорога, игрушки, устройства, лагерь, аттракционы)

pr_furniture.build(keep)
pr_props.build(keep)

# =========================================================================== ЭКСПОРТ
palette.build_texture(os.path.join(ROOT, "game", "assets", "textures", "palette.png"))
cols_set = set(rk.COLS)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o not in cols_set]
dyn_set = set(rk.DYN)
FAB_PREFIX = ("rug", "tassel", "blanket", "pillow", "cushion", "mattress", "sheet", "curtain", "bear_", "bunny",
              "plush", "teddy", "beanbag", "sock", "towel", "flag")
WOOD_STRIPS = {"floor", "oak", "wood"}


def pg_variant(name, strip):
    """Ткань и дерево — та же палитра, но в игре с фактурой (art → «pg_fab» / «pg_wood»)."""
    n = name.lower()
    if n.startswith(FAB_PREFIX):
        return "pg_fab"
    if strip in WOOD_STRIPS:
        return "pg_wood"
    return None


pgkit.palettize(meshes, variant=pg_variant)
groups = {}
for o in meshes:
    if o in dyn_set:
        continue
    groups.setdefault(o.users_collection[0].name, []).append(o)
static = []
for name, objs in groups.items():
    use_collection(name)
    static.append(kit.join(objs, "PR_" + name))
# уникальные имена коллизий с суффиксом в самом конце (иначе Блендер допишет «.001» и Godot их не узнает)
for i, o in enumerate(rk.COLS):
    o.name = "%s_%d-colonly" % (o.name.split("-colonly")[0], i)
for i, o in enumerate(rk.LIGHTS):
    o.name = "%s_%d" % (o.name.split(".")[0], i)
kit.export_glb(OUT, static + rk.DYN + rk.COLS + rk.LIGHTS)

data = {"units": "1 = 1 cm, Godot coords (local to Playroom node)",
        "room": {"x0": X0, "x1": X1, "z0": Z0, "z1": Z1, "h": H, "rug_y": RUG_Y},
        "marks": rk.MARKS, "paths": rk.PATHS}
with open(OUT_JSON, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False, indent=1)
print("OK playroom:", len(static), "static groups,", len(rk.DYN), "dyn,", len(rk.COLS), "colliders,",
      len(rk.LIGHTS), "lights,", len(rk.MARKS), "marks")
