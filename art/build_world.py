"""Мир внутри пульта: «цех крох» вокруг платы — потолок-крышка с кнопками,
стены из панелей, мостки с «зеброй», вентиляторы, неоновые арки, лампы,
нижние галереи с реквизитом (ЭЛТ-терминал, стеклянные колбы-конденсаторы,
запасные батарейки, ящики, верстак), стрелки-указатели.

Стиль — игрушечный: крупные фаски, всё на палитре-сетке (art/palette.py),
светятся только неон, лампы, экраны и колбы.
Свет задают пустышки «L_…» — уровень в Godot превращает их в лампы.

Запуск (после build_remote.py — берёт размеры корпуса из layout.json):
  blender -b --factory-startup -P art/build_world.py  ->  game/assets/models/world.glb
"""
import sys
import os
import json
import math
import random

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy
import bmesh
from mathutils import Vector, Matrix
import kit
from kit import g2b, mat, box, cylinder, lathe, tube, fillet, rounded_slab, text_mesh, join, use_collection, font, finish
import palette
import pgkit
from pgkit import S

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "world.glb")
LAYOUT = json.load(open(os.path.join(ROOT, "game", "data", "layout.json"), encoding="utf-8"))
C = LAYOUT["case"]
W2 = C["in_w"] / 2.0            # стена по X
Z0, Z1 = C["z0"], C["z1"]       # передняя (ИК) и задняя (батарейки) стены
FL, CE = C["floor"], C["ceil"]  # пол галерей и потолок
BW2 = C["board_w"] / 2.0
KEYS = C["keys"]


kit.reset_scene()
FONT = font(os.path.join(ROOT, "game", "assets", "fonts", "Inter.woff2"))
random.seed(11)
ALL = []          # всё, что красится палитрой и экспортируется
LIGHTS = []

# спецматериалы (их подменяет MaterialLibrary в Godot)
M_NEON_O = mat("neon_orange", (1.0, 0.5, 0.1), 0.4)
M_NEON_C = mat("neon_cyan", (0.2, 0.9, 1.0), 0.4)
M_NEON_P = mat("neon_pink", (1.0, 0.3, 0.6), 0.4)
M_BULB = mat("lamp_bulb", (1.0, 0.8, 0.5), 0.4)
M_LEAK = mat("leak_warm", (1.0, 0.7, 0.4), 0.4)
M_DOOR = mat("door_glow", (1.0, 0.6, 0.3), 0.4)
M_SCREEN = mat("screen_face", (0.2, 0.4, 1.0), 0.2)
M_SCREEN2 = mat("screen_ir", (0.2, 0.4, 1.0), 0.2)
M_CHEV = mat("chevron", (1.0, 0.5, 0.1), 0.4)
M_CHEV_R = mat("chevron_rev", (1.0, 0.5, 0.1), 0.4)
M_HAZ = mat("hazard", (1.0, 0.8, 0.1), 0.5)
M_GLASS = mat("glass_tube", (0.7, 0.9, 1.0), 0.05, alpha=0.3)
M_BOLT = mat("bolt_glow", (0.3, 0.9, 1.0), 0.3)
M_LED_R = mat("led_red", (1.0, 0.1, 0.1), 0.3)
M_LED_G = mat("led_green", (0.1, 1.0, 0.3), 0.3)
M_SUN = mat("window_sun", (1.0, 0.6, 0.3), 0.3)


def P(x, y, z):
    return g2b(x, y, z)


def keep(*objs):
    for o in objs:
        if isinstance(o, (list, tuple)):
            ALL.extend(o)
        elif o is not None:
            ALL.append(o)
    return objs[0] if len(objs) == 1 else objs


def place(objs, x, y, z, yaw=0.0):
    """Поставить группу, собранную в своих координатах Godot (перед = +Z), в мир."""
    bpy.context.view_layer.update()
    T = Matrix.Translation(P(x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, 'Z')
    for o in objs:
        o.matrix_world = T @ o.matrix_world
    return objs


def gbox(name, size, center, strip, lo=0.05, hi=1.0, bevel=None, segs=2, mats=None):
    sx, sy, sz = size
    b = bevel if bevel is not None else max(0.04, min(sx, sy, sz) * 0.17)
    return box(name, (sx, sz, sy), P(*center), mats or [S(strip, lo, hi)], bevel=b, segs=segs)


def gcyl(name, r, h, center, strip, axis='Y', segs=20, bevel=None, lo=0.05, hi=1.0, mats=None):
    ax = {'Y': 'Z', 'X': 'X', 'Z': 'Y'}[axis]
    b = bevel if bevel is not None else min(r, h) * 0.2
    return cylinder(name, r, h, P(*center), mats or [S(strip, lo, hi)], segs=segs, bevel=b, bsegs=2, axis=ax)


def light(kind, pos, color, energy, rng, name=""):
    """Пустышка-лампа: L_<вид>_<r>_<g>_<b>_<энергия*100>_<радиус*10>."""
    n = "L_%s_%d_%d_%d_%d_%d_%s" % (kind, color[0] * 100, color[1] * 100, color[2] * 100, energy * 100, rng * 10, name)
    e = bpy.data.objects.new(n, None)
    e.location = P(*pos)
    kit.link(e)
    LIGHTS.append(e)
    return e


def gtext(name, body, size, mats, depth=0.15):
    """Текст стоя, лицом к +Z (Godot), центр в начале координат."""
    t = text_mesh(name, body, size, (0, 0, 0), mats, fnt=FONT, height=depth)
    t.rotation_euler = (math.radians(90), 0, 0)
    bpy.context.view_layer.update()
    return t


def ring(name, r_in, r_out, depth, mats, segs=40):
    """Плоское кольцо лицом к +Z (Godot), толщина вдоль Z."""
    prof = [(r_in, 0.0), (r_out, 0.0), (r_out, depth), (r_in, depth), (r_in, 0.0)]
    o = lathe(name, prof, mats, segs=segs, smooth_angle=30)
    o.rotation_euler = (math.radians(90), 0, 0)   # ось вращения: Z Блендера -> -Y Блендера = +Z Godot
    bpy.context.view_layer.update()
    return o


# ======================================================================= ПОТОЛОК
use_collection("Ceiling")
CZ = (Z0 + Z1) / 2
L_IN = Z1 - Z0
ceil = rounded_slab("Ceiling", 2 * W2 + 0.2, L_IN + 0.2, CE, CE + 2.5, [S("purple", 0.0, 0.32)], corner=3.5)
ceil.location = P(0, 0, CZ)
keep(ceil)
# рёбра жёсткости крышки
for z in range(int(Z0) + 12, int(Z1), 24):
    keep(gbox("rib_x", (2 * W2, 2.2, 1.4), (0, CE - 1.1, z), "purple", 0.1, 0.5, bevel=0.35))
for x in (-W2 + 9, -BW2 - 1.5, BW2 + 1.5, W2 - 9):
    keep(gbox("rib_z", (1.4, 2.2, L_IN), (x, CE - 1.1, CZ), "purple", 0.1, 0.5, bevel=0.35))
# гнёзда кнопок: изнутри видна резиновая «изнанка» и щель, сквозь которую светит комната
for k, (x, z) in KEYS.items():
    r = 4.4 if k != "POWER" else 4.8
    # снизу кнопка — плоская шайба в потолке, по краю светится щель (там комната)
    fr = gcyl("key_plate", r + 1.3, 0.5, (x, CE - 0.25, z), "dark_metal", segs=40, lo=0.2, hi=0.8, bevel=0.2)
    leak = gcyl("key_leak", r + 0.35, 0.25, (x, CE - 0.55, z), "orange", segs=40, mats=[M_LEAK], bevel=0.05)
    cap = gcyl("key_under", r - 0.3, 0.8, (x, CE - 0.9, z), "rubber" if k != "POWER" else "red", segs=32, lo=0.2, hi=0.9, bevel=0.3)
    keep(fr, leak, cap)
    if k in ("S4", "S11", "POWER"):
        light("spot", (x, CE - 2.0, z), (1.0, 0.66, 0.4), 2.4 if k != "POWER" else 3.2, 40.0, "down")

# ================================================================ СТЕНЫ-ПАНЕЛИ
use_collection("Walls")
# особые места на стенах: (сторона, z-центр, ширина по z) — там нет обычных панелей
FANS = [(-1, 24.0), (-1, -38.0), (1, -55.0)]
DOORS = [(1, 33.0), (-1, -14.0)]
SIGNS = [(1, 6.0), (-1, 48.0)]
busy = []
for s, z in FANS:
    busy.append((s, z, 15.0, 7.0, 21.0))       # сторона, z, ширина, y0, y1
for s, z in DOORS:
    busy.append((s, z, 15.0, FL, 13.0))
for s, z in SIGNS:
    busy.append((s, z, 13.0, 6.0, 16.0))


def is_busy(s, z, half, y0, y1):
    for bs, bz, bw, by0, by1 in busy:
        if bs == s and abs(z - bz) < bw / 2 + half and y1 > by0 and y0 < by1:
            return True
    return False


ROWS = [(FL + 0.6, 4.2, "purple"), (4.6, 13.8, "lilac"), (14.2, CE - 2.6, "purple")]
PANEL = 13.0
for s in (-1, 1):
    x = s * (W2 - 0.45)
    zz = Z0 + 1.2
    col = 0
    while zz + PANEL < Z1 - 0.5:
        zc = zz + PANEL / 2
        for ri, (y0, y1, strip) in enumerate(ROWS):
            if is_busy(s, zc, PANEL / 2, y0, y1):
                continue
            st = strip if (col + ri) % 3 else ("lilac" if strip == "purple" else "purple")
            keep(gbox("panel", (0.9, y1 - y0 - 0.5, PANEL - 0.5), (x, (y0 + y1) / 2, zc), st, 0.15, 0.95, bevel=0.42))
            # заклёпки по углам
            for dy in (-1, 1):
                for dz in (-1, 1):
                    keep(gcyl("rivet", 0.35, 0.5, (x - s * 0.5, (y0 + y1) / 2 + dy * ((y1 - y0) / 2 - 1.0),
                                                  zc + dz * (PANEL / 2 - 1.0)), "metal", axis='X', segs=10, lo=0.3))
            # щели вентиляции на некоторых панелях
            if ri == 0 and col % 2 == 0:
                for k in range(4):
                    keep(gbox("vent", (0.3, 0.55, PANEL * 0.55), (x - s * 0.5, y0 + 1.3 + k * 1.0, zc), "black", 0.0, 0.4, bevel=0.1))
        zz += PANEL
        col += 1
    # плинтус и карниз
    keep(gbox("base", (1.8, 1.6, L_IN - 2), (s * (W2 - 0.9), FL + 0.8, CZ), "dark_metal", 0.1, 0.8, bevel=0.45))
    keep(gbox("cornice", (2.4, 1.6, L_IN - 2), (s * (W2 - 1.2), CE - 0.8, CZ), "dark_metal", 0.1, 0.7, bevel=0.45))

# мостки вдоль стен на высоте 9: настил, «зебра» по краю, кронштейны
for s in (-1, 1):
    segs_z = []
    z = Z0 + 3
    for bs, bz, bw, by0, by1 in sorted(busy, key=lambda b: b[1]):
        if bs != s or not (by0 < 10 < by1):
            continue
        if bz - bw / 2 - 1 > z:
            segs_z.append((z, bz - bw / 2 - 1))
        z = bz + bw / 2 + 1
    segs_z.append((z, Z1 - 3))
    for za, zb in segs_z:
        if zb - za < 4:
            continue
        zc, ln = (za + zb) / 2, zb - za
        xd = s * (W2 - 2.2)
        keep(gbox("deck", (3.6, 0.7, ln), (xd, 9.0, zc), "dark_metal", 0.2, 0.9, bevel=0.25))
        hz = gbox("deck_haz", (0.5, 1.1, ln), (s * (W2 - 4.1), 8.85, zc), "yellow", mats=[M_HAZ], bevel=0.2)
        keep(hz)
        n = max(2, int(ln / 12))
        for i in range(n + 1):
            zb_ = za + 1 + (ln - 2) * i / n
            keep(gbox("bracket", (3.0, 2.2, 0.7), (s * (W2 - 1.9), 7.6, zb_), "orange", bevel=0.25))

# кабели под потолком вдоль стен (провисают между держателями)
for s in (-1, 1):
    for ci, (strip, y, dx) in enumerate((("red", CE - 4.6, 1.6), ("blue", CE - 5.9, 2.9), ("yellow", CE - 4.0, 3.9))):
        pts = []
        z = Z0 + 4
        step = 16.0
        while z <= Z1 - 4 + 0.01:
            pts.append(P(s * (W2 - dx), y, z))
            if z + step <= Z1 - 4:
                pts.append(P(s * (W2 - dx), y - 1.5 - 0.4 * ci, z + step / 2))
            z += step
        rr = 0.55 if strip != "yellow" else 0.35
        keep(tube("cable", fillet(pts, 3.0, 4), rr, [S(strip, 0.15, 0.95)], sides=10, caps='round'))
    z = Z0 + 4
    while z <= Z1 - 4:
        keep(gbox("clip", (4.8, 0.7, 1.0), (s * (W2 - 2.6), CE - 3.6, z), "orange", bevel=0.25))
        keep(gbox("clip_post", (0.7, 2.6, 0.7), (s * (W2 - 4.6), CE - 2.4, z), "dark_metal", bevel=0.2))
        z += 16.0

# ================================================================ ВЕНТИЛЯТОРЫ
use_collection("Fans")


def fan(n, size=12.0):
    """Корпус + решётка + лопасти (отдельный объект FanBlades_n, ось — +Z, крутится в игре)."""
    h = size / 2
    out = []
    out.append(gbox("fan_frame", (size, size, 1.6), (0, 0, 0.8), "dark_metal", 0.1, 0.85, bevel=1.4, segs=3))
    out.append(ring("fan_rim", h * 0.82, h * 0.9, 1.9, [S("black", 0.0, 0.5)], segs=48))
    out[-1].location.y -= 0.2
    hub = gcyl("fan_hub", h * 0.22, 1.2, (0, 0, 0), "orange", axis="Z", segs=24, lo=0.25)
    blades = []
    for k in range(7):
        a = math.tau * k / 7
        # лопасть — плоская пластина поперёк оси вентилятора, с наклоном 25°
        b = gbox("blade", (h * 0.62, 0.25, h * 0.36), (0, 0, 0), "lilac", 0.2, 1.0, bevel=0.1)
        b.matrix_world = Matrix.Rotation(a, 4, 'Y') @ Matrix.Translation((h * 0.46, 0, 0)) @ \
            Matrix.Rotation(math.radians(115), 4, 'X')
        blades.append(b)
    bl = join(blades + [hub], "FanBlades_%d" % n)
    bl.location = P(0, 0, 2.2)
    # решётка спереди: кольца + 4 спицы
    grill = []
    for rr in (h * 0.3, h * 0.55, h * 0.8):
        grill.append(ring("grill", rr - 0.18, rr + 0.18, 0.3, [S("chrome", 0.3, 1.0)], segs=40))
        grill[-1].location.y -= 3.0
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 4
        grill.append(tube("spoke", [P(0, 0, 3.15), P(math.cos(a) * h * 0.85, math.sin(a) * h * 0.85, 3.15)], 0.18,
                          [S("chrome", 0.3, 1.0)], sides=6, caps='round'))
    out += grill
    out.append(bl)
    return out


for i, (s, z) in enumerate(FANS):
    objs = fan(i)
    place(objs, s * (W2 - 0.9), 14.0, z, 90 if s < 0 else -90)
    keep(objs)

# ======================================================== ДВЕРНЫЕ АРКИ С НЕОНОМ
use_collection("Doors")


def doorway():
    out = []
    w, h, d = 10.0, 14.5, 3.0
    # светящаяся «глубина коридора» прямо на стене, тамбур выступает в галерею
    out.append(gbox("door_back", (w, h, 0.3), (0, FL + h / 2, 0.15), "orange", mats=[M_DOOR], bevel=0.1))
    out.append(gbox("door_side", (0.7, h, d), (-w / 2, FL + h / 2, d / 2), "purple", 0.1, 0.6, bevel=0.2))
    out.append(gbox("door_side", (0.7, h, d), (w / 2, FL + h / 2, d / 2), "purple", 0.1, 0.6, bevel=0.2))
    out.append(gbox("door_top", (w, 0.7, d), (0, FL + h, d / 2), "purple", 0.1, 0.6, bevel=0.2))
    # толстая рамка
    t = 1.6
    fz = d + 0.9
    out.append(gbox("arch_l", (t, h + t, 1.8), (-w / 2 - t / 2, FL + (h + t) / 2, fz), "yellow", 0.05, 0.95, bevel=0.5))
    out.append(gbox("arch_r", (t, h + t, 1.8), (w / 2 + t / 2, FL + (h + t) / 2, fz), "yellow", 0.05, 0.95, bevel=0.5))
    out.append(gbox("arch_t", (w + 2 * t, t, 1.8), (0, FL + h + t / 2, fz), "orange", 0.1, 1.0, bevel=0.5))
    # неон по рамке
    out.append(gbox("neon_l", (0.45, h - 1.0, 0.45), (-w / 2 - t / 2, FL + h / 2 + 0.3, fz + 1.05), "orange", mats=[M_NEON_O], bevel=0.2))
    out.append(gbox("neon_r", (0.45, h - 1.0, 0.45), (w / 2 + t / 2, FL + h / 2 + 0.3, fz + 1.05), "orange", mats=[M_NEON_O], bevel=0.2))
    out.append(gbox("neon_t", (w + 1.4, 0.45, 0.45), (0, FL + h + t / 2, fz + 1.05), "orange", mats=[M_NEON_O], bevel=0.2))
    # порог с «зеброй»
    out.append(gbox("door_step", (w, 0.8, 2.4), (0, FL + 0.4, d + 1.2), "yellow", mats=[M_HAZ], bevel=0.3))
    return out


for s, z in DOORS:
    objs = doorway()
    place(objs, s * W2, 0, z, 90 if s < 0 else -90)
    keep(objs)
    light("omni", (s * (W2 - 3.0), FL + 8.0, z), (1.0, 0.55, 0.2), 3.0, 22.0, "door")

# ============================================================== ЛАМПЫ НА СТЕНАХ
use_collection("Lamps")


def wall_lamp():
    out = []
    out.append(gbox("lamp_mount", (2.2, 2.6, 0.8), (0, 0, 0.4), "dark_metal", bevel=0.3))
    out.append(tube("lamp_arm", fillet([P(0, 0.4, 0.6), P(0, 1.6, 2.4), P(0, 1.0, 4.4)], 0.8, 4), 0.28,
                    [S("dark_metal", 0.2, 0.9)], sides=8))
    sh = lathe("lamp_shade", [(0.6, 1.6), (1.2, 1.4), (2.3, 0.4), (2.5, 0.0), (2.2, 0.05), (1.0, 1.0), (0.5, 1.3)],
               [S("orange", 0.1, 1.0)], segs=24)
    sh.location = P(0, -0.6, 4.6)
    out.append(sh)
    bulb = lathe("lamp_bulb", [(0.0, -0.9), (0.6, -0.75), (0.9, -0.3), (0.7, 0.3), (0.0, 0.4)], [M_BULB], segs=16)
    bulb.location = P(0, -0.6, 4.6)
    out.append(bulb)
    return out


LAMPS = [(-1, 58.0), (1, 52.0), (-1, 4.0), (1, 14.0), (-1, -58.0), (1, -30.0), (1, 96.0), (-1, 100.0)]
for s, z in LAMPS:
    objs = wall_lamp()
    place(objs, s * (W2 - 0.9), 17.5, z, 90 if s < 0 else -90)
    keep(objs)
    light("omni", (s * (W2 - 5.5), 16.3, z), (1.0, 0.64, 0.34), 2.6, 30.0, "lamp")

# ===================================================== ТАБЛИЧКИ И ЗАПИСКИ НА СТЕНАХ
use_collection("Signs")


def sticky(text, strip="yellow", size=1.0, tilt=0.0):
    out = [gbox("note", (4.2, 4.2, 0.25), (0, 0, 0), strip, 0.55, 1.0, bevel=0.08)]
    t = gtext("note_t", text, 0.95 * size, [S("navy", 0.0, 0.3)], depth=0.08)
    t.location = P(0, 0, 0.16)
    out.append(t)
    pin = gcyl("pin", 0.32, 0.4, (0, 1.7, 0.3), "red", axis='Z', segs=10, lo=0.3)
    out.append(pin)
    bpy.context.view_layer.update()
    R = Matrix.Rotation(math.radians(tilt), 4, 'Y')
    for o in out:
        o.matrix_world = R @ o.matrix_world
    return out


NOTES = [(-1, 34.0, 11.5, "U = I·R", 4), (-1, 40.0, 7.0, "20 мА", -6), (1, 44.0, 11.0, "R = ?", 3),
         (1, 22.0, 6.5, "1,2 В", -4), (-1, -3.0, 11.0, "3 В!", 5), (1, -42.0, 11.0, "НЕ ТРОГАТЬ", -3),
         (-1, -62.0, 6.5, "ИК →", 4), (1, 64.0, 11.5, "Ом!", -5)]
for s, z, y, txt, tilt in NOTES:
    objs = sticky(txt, "yellow" if len(txt) < 8 else "pink", 0.8 if len(txt) > 6 else 1.0, tilt)
    place(objs, s * (W2 - 1.05), y, z, 90 if s < 0 else -90)
    keep(objs)


def sign_board(title, sub, strip="navy"):
    """Большая табличка цеха: тёмная плашка, светлые буквы, неоновая полоса."""
    out = [gbox("sign", (11.5, 7.0, 0.8), (0, 0, 0), strip, 0.2, 0.9, bevel=0.6, segs=3)]
    t = gtext("sign_t", title, 1.9, [S("yellow", 0.6, 1.0)], depth=0.2)
    t.location = P(0, 0.9, 0.5)
    out.append(t)
    t2 = gtext("sign_s", sub, 0.9, [S("lilac", 0.7, 1.0)], depth=0.15)
    t2.location = P(0, -1.6, 0.5)
    out.append(t2)
    out.append(gbox("sign_neon", (10.0, 0.35, 0.35), (0, -3.0, 0.55), "orange", mats=[M_NEON_C], bevel=0.15))
    return out


for (s, z), (a, b) in zip(SIGNS, (("ЦЕХ №1", "кнопки и ток"), ("КРОХИ", "ремонт пультов"))):
    objs = sign_board(a, b)
    place(objs, s * (W2 - 1.0), 11.0, z, 90 if s < 0 else -90)
    keep(objs)
    light("omni", (s * (W2 - 3.0), 8.0, z), (0.3, 0.85, 1.0), 1.0, 12.0, "sign")

# ========================================================= ГАЛЕРЕИ: РЕКВИЗИТ
use_collection("Props")
GX = (W2 + BW2) / 2      # середина галереи по |x|


def crate(strip="orange", sx=5.0, sy=4.0, sz=4.0):
    out = [gbox("crate", (sx, sy, sz), (0, sy / 2, 0), strip, 0.1, 1.0, bevel=0.55, segs=2)]
    # рёбра-ручки
    out.append(gbox("crate_h", (sx * 0.5, 0.6, 0.5), (0, sy * 0.7, sz / 2 + 0.1), "black", 0.0, 0.5, bevel=0.2))
    out.append(gbox("crate_h", (sx * 0.5, 0.6, 0.5), (0, sy * 0.7, -sz / 2 - 0.1), "black", 0.0, 0.5, bevel=0.2))
    return out


def battery_cell(r=2.8, h=10.0, body="navy", top="yellow"):
    """Запасная батарейка: тёмный корпус, жёлтая «шапка», «+», плюсовой контакт."""
    out = []
    out.append(lathe("cell", [(0.0, 0.0), (r - 0.4, 0.0), (r, 0.4), (r, h * 0.62)], [S(body, 0.05, 1.0)], segs=32))
    out.append(lathe("cell_top", [(r, h * 0.62), (r, h - 0.4), (r - 0.4, h), (0.0, h)], [S(top, 0.25, 1.0)], segs=32))
    out.append(lathe("cell_nub", [(0.0, h), (r * 0.36, h), (r * 0.36, h + 0.7), (0.0, h + 0.75)], [S("chrome", 0.3, 1.0)], segs=20))
    plus = gtext("plus", "+", 3.2, [S("white", 0.7, 1.0)], depth=0.2)
    plus.location = P(0, h * 0.8 - 1.1, r - 0.02)
    out.append(plus)
    return out


def glass_tube(r=2.2, h=9.0):
    """Колба-конденсатор: стекло, внутри светится молния, металлические торцы."""
    out = []
    out.append(gcyl("tube_base", r + 0.7, 1.4, (0, 0.7, 0), "yellow", segs=24, bevel=0.4))
    out.append(gcyl("tube_cap", r + 0.6, 1.2, (0, h + 1.4 + 0.6, 0), "yellow", segs=24, bevel=0.4))
    g = gcyl("tube_glass", r, h, (0, 1.4 + h / 2, 0), "sky", segs=28, bevel=0.0, mats=[M_GLASS])
    out.append(g)
    # молния — плоская ломаная, утолщённая трубкой
    zz = [(0.6, -0.2), (-0.5, 0.15), (0.3, 0.38), (-0.6, 0.62), (0.4, 0.85)]
    pts = [P(x * r * 0.9, 1.6 + t * (h - 0.4), 0) for x, t in [(-0.1, 0.0)] + zz + [(0.0, 1.0)]]
    out.append(tube("bolt", pts, 0.28, [M_BOLT], sides=6, caps='round'))
    out.append(gcyl("tube_core", 0.25, h, (0, 1.4 + h / 2, 0), "sky", segs=8, mats=[M_BOLT]))
    return out


def crt(screen_mat=M_SCREEN, w=12.0, h=10.0, d=9.0, strip="yellow"):
    """ЭЛТ-терминал крох: толстый корпус, экран-лицо, ручки, решётка."""
    out = []
    out.append(gbox("crt_body", (w, h, d), (0, h / 2, -d / 2), strip, 0.05, 1.0, bevel=1.5, segs=3))
    out.append(gbox("crt_back", (w * 0.7, h * 0.7, 4.0), (0, h / 2, -d - 1.5), "orange", 0.05, 0.9, bevel=1.0))
    out.append(gbox("crt_bezel", (w * 0.74, h * 0.72, 0.9), (-w * 0.09, h * 0.53, 0.15), "dark_metal", 0.1, 0.8, bevel=0.6))
    scr = gbox("crt_screen", (w * 0.62, h * 0.6, 0.5), (-w * 0.09, h * 0.53, 0.45), "navy", mats=[screen_mat], bevel=0.35, segs=3)
    out.append(scr)
    for k in range(3):
        out.append(gcyl("crt_knob", 0.55, 0.7, (w * 0.39, h * 0.72 - k * 1.7, 0.2), "dark_metal", axis='Z', segs=14, lo=0.3))
    for k in range(4):
        out.append(gbox("crt_slot", (1.8, 0.28, 0.3), (w * 0.39, h * 0.22 + k * 0.55, 0.05), "black", 0.0, 0.3, bevel=0.08))
    out.append(gcyl("crt_led", 0.3, 0.4, (w * 0.39, h * 0.1, 0.1), "red", axis='Z', segs=10, mats=[M_LED_G]))
    return out


def desk(w=14.0, d=8.0, h=5.0):
    out = [gbox("desk_top", (w, 0.9, d), (0, h, 0), "wood", 0.2, 1.0, bevel=0.35)]
    for sx in (-1, 1):
        for sz in (-1, 1):
            out.append(gbox("desk_leg", (0.9, h, 0.9), (sx * (w / 2 - 0.9), h / 2, sz * (d / 2 - 0.9)), "dark_metal", bevel=0.25))
    return out


def spool():
    out = [lathe("spool", [(0.0, 0.0), (3.2, 0.0), (3.2, 0.7), (1.4, 0.7), (1.4, 4.3), (3.2, 4.3), (3.2, 5.0), (0.0, 5.0)],
                 [S("wood", 0.15, 1.0)], segs=32)]
    out.append(lathe("spool_wire", [(1.4, 0.7), (2.6, 0.9), (2.7, 2.5), (2.6, 4.1), (1.4, 4.3)], [S("copper", 0.15, 1.0)], segs=32))
    for o in out:
        o.rotation_euler = (math.radians(90), 0, 0)
    return out


def ladder(h=16.0):
    out = []
    for sx in (-1, 1):
        out.append(gbox("lad_rail", (0.7, h, 0.7), (sx * 1.8, h / 2, 0), "yellow", 0.1, 1.0, bevel=0.25))
    for k in range(1, int(h / 2.2)):
        out.append(gcyl("lad_step", 0.28, 3.6, (0, k * 2.2, 0), "metal", axis='X', segs=10))
    return out


def barrier(w=8.0):
    out = [gbox("bar_beam", (w, 1.3, 0.8), (0, 3.2, 0), "yellow", mats=[M_HAZ], bevel=0.4)]
    for sx in (-1, 1):
        out.append(gbox("bar_leg", (0.8, 3.6, 0.8), (sx * (w / 2 - 0.8), 1.8, 0), "dark_metal", bevel=0.25))
        out.append(gbox("bar_foot", (2.2, 0.5, 2.2), (sx * (w / 2 - 0.8), 0.25, 0), "dark_metal", bevel=0.2))
    out.append(gcyl("bar_lamp", 0.5, 0.8, (w / 2 - 0.8, 4.4, 0), "orange", segs=12, mats=[M_LED_R]))
    return out


def chevron_sign(w=7.0, h=3.0, rev=False):
    out = [gbox("chev_board", (w + 1.0, h + 1.0, 0.8), (0, 0, -0.4), "navy", 0.1, 0.7, bevel=0.45)]
    out.append(gbox("chev_face", (w, h, 0.2), (0, 0, 0.08), "orange", mats=[M_CHEV_R if rev else M_CHEV], bevel=0.05))
    return out


def post_sign(w=7.0, h=3.0, post=6.0, rev=False):
    out = chevron_sign(w, h, rev)
    for o in out:
        o.location = o.location + P(0, post + h / 2, 0) - P(0, 0, 0)
    out.append(gbox("post", (0.8, post, 0.8), (0, post / 2, -0.6), "dark_metal", bevel=0.25))
    out.append(gbox("post_foot", (3.0, 0.6, 2.4), (0, 0.3, -0.6), "dark_metal", bevel=0.25))
    return out


def workbench():
    out = desk(16.0, 7.0, 4.6)
    # паяльная станция и ящик с инструментом
    out.append(gbox("station", (4.0, 2.6, 3.2), (-3.5, 4.6 + 1.75, 0), "blue", bevel=0.6))
    out.append(gcyl("station_knob", 0.7, 0.6, (-3.5, 4.6 + 2.2, 1.65), "yellow", axis='Z', segs=14))
    out.append(gbox("station_disp", (2.2, 0.9, 0.2), (-3.5, 4.6 + 1.0, 1.62), "navy", mats=[M_LED_R], bevel=0.1))
    out.append(gbox("toolbox", (5.0, 2.4, 3.0), (3.5, 4.6 + 1.65, 0.3), "red", bevel=0.6))
    out.append(gbox("toolbox_h", (2.6, 0.5, 0.6), (3.5, 4.6 + 3.2, 0.3), "dark_metal", bevel=0.2))
    return out


def glass_bank(n=3):
    out = []
    out.append(gbox("bank_base", (n * 5.6 + 1.0, 1.6, 6.0), (0, 0.8, 0), "dark_metal", 0.1, 0.9, bevel=0.5))
    for i in range(n):
        g = glass_tube(2.0, 8.0)
        for o in g:
            o.location = o.location + P((i - (n - 1) / 2) * 5.6, 1.6, 0)
        out += g
    out.append(gbox("bank_haz", (n * 5.6 + 1.0, 0.7, 0.4), (0, 1.0, 3.05), "yellow", mats=[M_HAZ], bevel=0.15))
    return out


GY = FL   # пол галерей
props = []
# --- левая галерея (x < 0), перед = +X (к плате) -> yaw +90
for objs, z, dx, yaw in [
    (glass_bank(3), 64.0, 0.0, 90),
    (crate("orange", 5.5, 4.5, 5.0) + [o for o in crate("yellow", 4.5, 3.6, 4.0)], 47.0, -2.0, 80),
    (battery_cell(3.0, 11.0), 31.0, -3.5, 120),
    (battery_cell(2.4, 8.5, "navy", "orange"), 27.0, 1.5, 70),
    (spool(), 10.0, -1.0, 90),
    (workbench(), -31.0, -2.0, 90),
    (crate("blue", 5.0, 4.0, 4.5), -50.0, 0.0, 95),
    (ladder(17.0), -56.5, -5.5, 90),
    (barrier(9.0), -68.0, 2.0, 90),
]:
    place(objs, -GX + dx, GY, z, yaw)
    props += objs
# второй ящик сверху стопки
top = crate("yellow", 4.0, 3.4, 3.6)
place(top, -GX - 2.2, GY + 4.5, 47.5, 72)
props += top

# --- правая галерея (x > 0), перед = -X -> yaw -90
TERM = (GX + 0.5, 58.0)
for objs, z, dx, yaw in [
    (desk(15.0, 9.0, 4.4), TERM[1], 0.5, -90),
    (crt(M_SCREEN), TERM[1], 0.5, -90),
    (battery_cell(3.2, 12.0), 19.0, 2.0, -110),
    (battery_cell(2.6, 9.0, "blue", "yellow"), 14.5, -1.5, -70),
    (crate("orange", 5.0, 4.0, 5.0), 0.0, 1.5, -95),
    (glass_tube(2.6, 11.0), -22.0, 0.0, -90),
    (crate("lilac", 6.0, 4.0, 5.0) + crate("orange", 4.5, 3.5, 4.0), -42.0, 0.0, -85),
    (crt(M_SCREEN2, 9.0, 7.5, 7.0, "orange"), -64.0, 1.0, -110),
]:
    place(objs, GX + dx, GY, z, yaw)
    props += objs
# ЭЛТ стоит на столе: поднять
for o in props:
    if o.name.startswith("crt") and abs(o.matrix_world.translation.y + TERM[1]) < 8 and o.matrix_world.translation.x > 0:
        o.matrix_world = Matrix.Translation((0, 0, 4.4 + 0.45)) @ o.matrix_world
keep(props)
light("omni", (GX - 3.0, GY + 12.0, TERM[1]), (0.35, 0.6, 1.0), 2.2, 20.0, "crt")
light("omni", (GX - 2.0, GY + 7.0, -64.0), (0.35, 0.6, 1.0), 1.4, 14.0, "crt2")
light("omni", (-GX + 1.0, GY + 7.0, 64.0), (0.3, 0.9, 1.0), 2.2, 18.0, "tubes")
light("omni", (GX - 1.0, GY + 8.0, -22.0), (0.3, 0.9, 1.0), 1.8, 16.0, "tube")

# стрелки-указатели на столбах в галереях (лицом к плате)
for s, z, yaw_extra in [(-1, 40.0, 0), (1, -8.0, 0), (-1, -46.0, 0)]:
    objs = post_sign(6.5, 2.6, 7.0, rev=s > 0)
    place(objs, s * (BW2 + 3.6), GY, z, 90 if s < 0 else -90)
    keep(objs)
    light("omni", (s * (BW2 + 1.5), 3.5, z), (1.0, 0.5, 0.15), 1.0, 10.0, "chev")

# ====================================================== ПЕРЕДНЯЯ СТЕНА: ИК-ВОРОТА
use_collection("Front")
gate = []
gw, gh = 17.0, 11.0
gy = 3.2
for sx in (-1, 1):
    gate.append(gbox("gate_post", (3.0, gh + 9.0, 2.6), (sx * (gw / 2 + 1.5), gy - 1.5 + (gh + 9.0) / 2 - 5.5, Z0 + 1.3),
                     "yellow", 0.05, 1.0, bevel=0.9, segs=3))
    gate.append(gbox("gate_neon", (0.5, gh + 5.0, 0.5), (sx * (gw / 2 + 1.5), gy + 0.5, Z0 + 2.7), "orange", mats=[M_NEON_O], bevel=0.2))
gate.append(gbox("gate_top", (gw + 8.0, 3.2, 2.8), (0, gy + gh / 2 + 3.0, Z0 + 1.4), "orange", 0.05, 1.0, bevel=1.0, segs=3))
gate.append(gbox("gate_neon_t", (gw + 3.0, 0.5, 0.5), (0, gy + gh / 2 + 1.25, Z0 + 2.8), "orange", mats=[M_NEON_O], bevel=0.2))
t = gtext("gate_t", "ИК  →  ТВ", 1.8, [S("navy", 0.0, 0.4)], depth=0.25)
t.location = P(0, gy + gh / 2 + 2.6, Z0 + 2.85)
gate.append(t)
for sx in (-1, 1):
    hz = gbox("gate_haz", (6.0, 9.0, 0.6), (sx * (gw / 2 + 7.0), 1.0, Z0 + 0.4), "yellow", mats=[M_HAZ], bevel=0.3)
    gate.append(hz)
    ch = chevron_sign(6.0, 2.4, rev=sx > 0)
    place(ch, sx * (gw / 2 + 7.0), 10.5, Z0 + 0.9, 0)
    gate += ch
keep(gate)
light("omni", (0, 5.0, Z0 + 4.0), (1.0, 0.55, 0.25), 3.5, 45.0, "gate")

# ====================================================== ЗАДНЯЯ СТЕНА: «+3V»
use_collection("Back")
back = []
plate = gbox("back_plate", (30.0, 12.0, 1.0), (0, 14.0, Z1 - 0.5), "navy", 0.1, 0.8, bevel=1.0, segs=3)
back.append(plate)
tt = gtext("back_t", "+3 В", 6.0, [M_NEON_C], depth=0.4)
tt.rotation_euler = (math.radians(90), 0, math.radians(180))
tt.location = P(0, 13.6, Z1 - 1.3)
back.append(tt)
for sx in (-1, 1):
    gb = glass_bank(2)
    place(gb, sx * 25.0, FL, Z1 - 6.0, 180)
    back += gb
    # толстые кабели от колб вверх под потолок и дальше в цех
    back.append(tube("bat_cable", fillet([P(sx * 25.0, 4.0, Z1 - 9.5), P(sx * 25.0, 12.0, Z1 - 11.0), P(sx * 26.0, CE - 4.5, Z1 - 16.0),
                                          P(sx * 27.0, CE - 4.5, 70.0)], 4.0, 6), 0.9, [S("red" if sx < 0 else "blue", 0.1, 0.9)],
                     sides=12))
keep(back)
light("omni", (0, 13.0, Z1 - 5.0), (0.3, 0.85, 1.0), 2.4, 30.0, "plus")
light("omni", (0, 10.0, 100.0), (1.0, 0.62, 0.34), 2.0, 34.0, "bay")

# ========================================================================= ЭКСПОРТ
palette.build_texture(os.path.join(ROOT, "game", "assets", "textures", "palette.png"))
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
fans = [o for o in meshes if o.name.startswith("FanBlades")]
static = [o for o in meshes if o not in fans]
pgkit.palettize(meshes)
# статику — в несколько больших мешей по коллекциям (меньше вызовов отрисовки)
groups = {}
for o in static:
    groups.setdefault(o.users_collection[0].name, []).append(o)
out = []
for name, objs in groups.items():
    use_collection(name)
    out.append(join(objs, "World_" + name))
kit.export_glb(OUT, out + fans + LIGHTS)
print("OK world:", len(out), "groups,", len(fans), "fans,", len(LIGHTS), "lights")
