"""Отсек для починок (все устройства, кроме пульта) и набор деталей -> game/assets/models/devkit.glb

Масштаб как у пульта: 1 = 1 мм, кроха ростом 2,3 мм. Координаты макета — Godot (x, y вверх, z к камере).
Корни в файле:
  BAY_Board, BAY_Walls, BAY_Ceiling, BAY_Decor — общий отсек 128 x 128 мм
      (материалы «dk_mask» — маска платы, «dk_shell» — корпус: Godot перекрашивает их под устройство)
  *-colonly — пол, стенки и потолок отсека
  K_<деталь> — детали в начале координат: основание на y = 0, «лицо» к +z.
      Godot копирует их и расставляет по устройствам (scripts/levels/device_level.gd).
Запуск: blender -b --factory-startup -P art/build_devkit.py
"""
import sys
import os
import math
import random

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy
import bmesh
from mathutils import Vector, Matrix
import kit
from kit import mat, use_collection, font, join, lathe, tube, fillet, ribbon
import parts as PT
import rk
from rk import P, gbox, gcyl, glathe, gtube, gtext, col_box, xform

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "devkit.glb")

kit.reset_scene()
random.seed(77)
FONT = font(os.path.join(ROOT, "game", "assets", "fonts", "Montserrat-Black.ttf"))
TAU = math.tau

m = PT.M()


def mm(name, col, rough=0.5, metal=0.0, emit=None, alpha=1.0):
    m[name] = mat(name, col, rough, metal, emit=emit, alpha=alpha)
    return m[name]


mm("dk_mask", (0.03, 0.2, 0.1), 0.3)
mm("dk_shell", (0.2, 0.22, 0.3), 0.55)
mm("dk_shell_dark", (0.07, 0.075, 0.09), 0.6)
mm("dk_copper_trace", (0.85, 0.6, 0.3), 0.3, 1.0)
mm("dk_black", (0.03, 0.03, 0.035), 0.45)
mm("dk_black_gloss", (0.025, 0.025, 0.03), 0.15)
mm("dk_white", (0.88, 0.88, 0.85), 0.45)
mm("dk_red", (0.85, 0.08, 0.06), 0.25)
mm("dk_yellow", (0.98, 0.72, 0.08), 0.35)
mm("dk_brass", (0.85, 0.66, 0.3), 0.22, 1.0)
mm("dk_chrome", (0.96, 0.96, 0.98), 0.05, 1.0)
mm("dk_alu", (0.78, 0.8, 0.84), 0.32, 1.0)
mm("dk_glass", (0.85, 0.92, 1.0), 0.03, 0.0, alpha=0.3)
mm("dk_graphite", (0.13, 0.13, 0.14), 0.35, 0.7)
mm("dk_plastic_yellow", (1.0, 0.82, 0.18), 0.25, alpha=0.8)
mm("dk_rubber", (0.04, 0.04, 0.045), 0.85)
mm("dk_cone", (0.11, 0.11, 0.12), 0.9)
mm("dk_magnet", (0.17, 0.17, 0.19), 0.4, 0.6)
mm("dk_enamel", (0.78, 0.33, 0.1), 0.2, 1.0)
mm("dk_lamination", (0.33, 0.36, 0.42), 0.4, 0.8)
mm("dk_term_green", (0.1, 0.55, 0.25), 0.4)
mm("dk_nylon", (0.93, 0.92, 0.86), 0.4)
mm("dk_rim", (0.98, 0.7, 0.1), 0.3)
mm("dk_substrate", (0.12, 0.3, 0.2), 0.4)
mm("dk_lcd_glass", (0.62, 0.68, 0.6), 0.08, alpha=0.95)
mm("dk_zebra", (0.85, 0.5, 0.6), 0.6)
mm("dk_bulb_glass", (1.0, 0.97, 0.9), 0.02, alpha=0.25)
mm("dk_filament", (0.3, 0.25, 0.2), 0.4, 1.0)
mm("dk_dome", (0.9, 0.85, 1.0), 0.2, alpha=0.6)
mm("dk_led_core", (1.0, 1.0, 1.0), 0.5)
mm("dk_soot", (0.06, 0.05, 0.045), 0.95)
mm("dk_bat_blue", (0.1, 0.25, 0.75), 0.3)
mm("dk_bat_orange", (0.95, 0.45, 0.08), 0.3)
mm("dk_bat_green", (0.2, 0.65, 0.3), 0.3)


def K(name, objs):
    """Деталь: слить в один корневой меш K_<name>."""
    return join(rk._flat(objs), "K_" + name)


def rotx(objs, deg):
    """Повернуть уже собранные детали вокруг оси X Godot."""
    return xform(objs, (0, 0, 0), 0.0, deg)


# ========================================================================= ОТСЕК
use_collection("Bay")
HB = 64.0         # половина стороны платы
WALL_H = 58.0
CEIL_Y = 62.0
board = []
board.append(gbox("bay_pcb", (128, 1.6, 128), (0, -0.8, 0), mats=[m["dk_mask"]], bevel=0.25))
# лужёная кромка и крепёжные отверстия
for sx in (-1, 1):
    for sz in (-1, 1):
        c = (sx * (HB - 7), 0, sz * (HB - 7))
        board.append(gcyl("bay_mount", 4.2, 0.12, (c[0], 0.06, c[2]), mats=[m["tin"]], segs=40, bevel=0.0))
        board.append(gcyl("bay_mount_h", 2.2, 0.2, (c[0], 0.1, c[2]), mats=[m["hole"]], segs=32, bevel=0.0))


def trace_g(pts, w=0.7):
    """Медная дорожка под маской: ломаная в Godot (x, z) на высоте платы."""
    pts2 = [(p[0], -p[1]) for p in pts]
    return ribbon("bay_trace", pts2, w, 0.0, 0.05, [m["dk_copper_trace"]], round_ends=True)


def via_g(x, z):
    out = [kit.disk("bay_via", 0.75, 0.0, 0.07, (x, -z), [m["tin"]], segs=20, hole=0.35)]
    out.append(kit.disk("bay_via_h", 0.35, -0.5, 0.05, (x, -z), [m["hole"]], segs=12))
    return out


random.seed(5)
for k in range(46):
    # дорожки бегут вдоль краёв, центр (место головоломки) свободен
    side = random.choice(["n", "s", "w", "e"])
    a = random.uniform(-54, 54)
    d0 = random.uniform(46, 58)
    d1 = random.uniform(30, 44)
    b = a + random.choice([-1, 1]) * random.uniform(6, 18)
    if side == "n":
        pts = [(a, -d0), (a, -d1), (b, -d1 + random.uniform(-4, 0))]
    elif side == "s":
        pts = [(a, d0), (a, d1), (b, d1 + random.uniform(0, 4))]
    elif side == "w":
        pts = [(-d0, a), (-d1, a), (-d1 + random.uniform(-4, 0), b)]
    else:
        pts = [(d0, a), (d1, a), (d1 + random.uniform(0, 4), b)]
    board.append(trace_g(pts, random.choice([0.5, 0.7, 0.9, 1.3])))
    board += via_g(*pts[-1])
# шина питания по периметру
ring = [(-52, -52), (52, -52), (52, 52), (-52, 52), (-52, -52)]
board.append(trace_g(ring, 2.2))
for k in range(28):
    t = k / 28.0
    if t < 0.25:
        p = (-52 + 104 * t * 4, -52)
    elif t < 0.5:
        p = (52, -52 + 104 * (t - 0.25) * 4)
    elif t < 0.75:
        p = (52 - 104 * (t - 0.5) * 4, 52)
    else:
        p = (-52, 52 - 104 * (t - 0.75) * 4)
    board += via_g(*p)
# шелкография: надписи и рамки
silk = m["silk"]
board.append(gtext("bay_silk1", "KROKHI REPAIR BAY  rev.3", 2.6, (0, 0.02, 47.5), [silk], fnt=FONT, facing="up", depth=0.04))
board.append(gtext("bay_silk2", "DO NOT TOUCH  ~  HOT", 2.0, (0, 0.02, -47.5), [silk], fnt=FONT, facing="up", depth=0.04, yaw=180))
for (cx, cz, sx, sz) in [(-44, -30, 10, 7), (44, 30, 9, 12), (-40, 34, 14, 6), (40, -36, 8, 8)]:
    for (a, b) in [((-sx, -sz), (sx, -sz)), ((sx, -sz), (sx, sz)), ((sx, sz), (-sx, sz)), ((-sx, sz), (-sx, -sz))]:
        board.append(gtube("bay_silkbox", [(cx + a[0] / 2, 0.03, cz + a[1] / 2), (cx + b[0] / 2, 0.03, cz + b[1] / 2)],
                           0.12, mats=[silk], sides=4, caps='flat'))
join(rk._flat(board), "BAY_Board")
col_box("bay_floor", (140, 4, 140), (0, -2, 0))

# --- корпус: стенки с рёбрами, стойки с винтами, литые надписи
walls = []
SH = m["dk_shell"]
for (cx, cz, sx, sz) in [(0, -HB - 4, 136, 6), (0, HB + 4, 136, 6), (-HB - 4, 0, 6, 136), (HB + 4, 0, 6, 136)]:
    walls.append(gbox("bay_wall", (sx, WALL_H + 6, sz), (cx, WALL_H / 2 - 3, cz), mats=[SH], bevel=1.2))
    col_box("bay_wall", (sx + 4, WALL_H + 20, sz + 4), (cx, WALL_H / 2, cz))
# рёбра жёсткости
for k in range(-3, 4):
    t = k * 17.0
    for (cx, cz, sx, sz) in [(t, -HB - 0.5, 1.6, 4), (t, HB + 0.5, 1.6, 4), (-HB - 0.5, t, 4, 1.6), (HB + 0.5, t, 4, 1.6)]:
        if abs(t) > 50:
            continue
        walls.append(gbox("bay_rib", (sx, WALL_H - 4, sz), (cx, WALL_H / 2 - 1, cz), mats=[SH], bevel=0.6))
# стойки в углах с винтами
for sx in (-1, 1):
    for sz in (-1, 1):
        c = (sx * (HB - 4.5), 0, sz * (HB - 4.5))
        walls.append(gcyl("bay_boss", 6.0, WALL_H, (c[0], WALL_H / 2, c[2]), mats=[SH], segs=40, bevel=1.0))
        walls.append(gcyl("bay_boss_top", 6.6, 2.0, (c[0], 4.0, c[2]), mats=[SH], segs=40, bevel=0.6))
        sc, cutter = PT.screw("bay_screw", m, head_d=8.0, head_h=2.6, length=6.0, rr=2.0)
        sc_j = join(sc, "bay_screw_j")
        bpy.data.objects.remove(cutter, do_unlink=True)
        sc_j.matrix_world = rk.M((c[0], 5.0, c[2]), random.uniform(0, 90))
        walls.append(sc_j)
# литые надписи и значки на стенах
walls.append(gtext("bay_logo", "KROKHI", 9.0, (0, 34, -HB - 0.6), [m["dk_shell_dark"]], fnt=FONT, facing="+z", depth=0.8))
walls.append(gtext("bay_made", "MADE IN DETSKAYA  *  2026", 2.6, (0, 26, -HB - 0.6), [m["dk_shell_dark"]], fnt=FONT, facing="+z", depth=0.5))
walls.append(gtext("bay_volt", "12V = 2A", 4.0, (-HB - 0.6, 30, 0), [m["dk_shell_dark"]], fnt=FONT, facing="+x", depth=0.6))
walls.append(gtext("bay_warn", "! HOT", 4.0, (HB + 0.6, 30, 0), [m["dk_shell_dark"]], fnt=FONT, facing="-x", depth=0.6))
join(rk._flat(walls), "BAY_Walls")

ceil = [gbox("bay_ceil", (136, 4, 136), (0, CEIL_Y + 2, 0), mats=[SH], bevel=1.0)]
for k in range(-3, 4):
    ceil.append(gbox("bay_ceil_rib", (128, 3, 1.4), (0, CEIL_Y - 1.4, k * 17), mats=[SH], bevel=0.5))
    ceil.append(gbox("bay_ceil_rib2", (1.4, 3, 128), (k * 17, CEIL_Y - 1.4, 0), mats=[SH], bevel=0.5))
join(rk._flat(ceil), "BAY_Ceiling")
col_box("bay_ceiling", (140, 6, 140), (0, CEIL_Y + 3, 0))

# --- мелочь по краям платы (центр свободен для головоломки)
decor = []


def smd_res(x, z, yaw):
    o = [gbox("smd_r", (2.0, 0.55, 1.25), (0, 0.3, 0), mats=[m["dk_black"]], bevel=0.08)]
    for s in (-1, 1):
        o.append(gbox("smd_r_end", (0.4, 0.6, 1.3), (s * 0.85, 0.31, 0), mats=[m["tin"]], bevel=0.08))
    return xform(o, (x, 0, z), yaw)


def chip_qfp(x, z, yaw, s=7.0):
    o = [gbox("qfp", (s, 1.2, s), (0, 0.75, 0), mats=[m["epoxy_black"]], bevel=0.25)]
    n = 9
    for k in range(n):
        t = -s / 2 + 0.9 + k * (s - 1.8) / (n - 1)
        for (dx, dz, sx, sz) in [(t, s / 2 + 0.5, 0.3, 1.2), (t, -s / 2 - 0.5, 0.3, 1.2), (s / 2 + 0.5, t, 1.2, 0.3), (-s / 2 - 0.5, t, 1.2, 0.3)]:
            o.append(gbox("qfp_leg", (sx, 0.25, sz), (dx, 0.3, dz), mats=[m["lead"]], bevel=0.05))
    o.append(gcyl("qfp_dot", 0.4, 0.05, (-s / 2 + 1.2, 1.36, -s / 2 + 1.2), mats=[m["silk"]], segs=12, bevel=0.0))
    return xform(o, (x, 0, z), yaw)


def elec(x, z, d, h, sleeve):
    old = m["cap_sleeve"]
    m["cap_sleeve"] = m[sleeve]
    objs = PT.electrolytic("bay_cap", m, d=d, h=h)
    m["cap_sleeve"] = old
    for o in objs:
        o.location = Vector(o.location) + P(x, 0, z)
    return objs


random.seed(11)
for k in range(70):
    side = random.choice(["n", "s", "w", "e"])
    a = random.uniform(-56, 56)
    d = random.uniform(40, 58)
    x, z = {"n": (a, -d), "s": (a, d), "w": (-d, a), "e": (d, a)}[side]
    decor.append(smd_res(x, z, random.choice([0, 90])))
for (x, z, yaw) in [(-44, -30, 10), (40, -36, 0), (44, 30, 45)]:
    decor.append(chip_qfp(x, z, yaw, random.choice([6.0, 7.5, 9.0])))
for (x, z, d, h, sl) in [(-55, 10, 8, 13, "cap_sleeve"), (-55, 20, 8, 13, "cap_sleeve"), (54, -12, 6.3, 11, "dk_black"),
                         (54, -4, 6.3, 11, "dk_black"), (-20, -55, 10, 16, "cap_sleeve"), (25, 55, 8, 12, "dk_black")]:
    decor += elec(x, z, d, h, sl)
# пучок проводов вдоль южной стены
for k, col in enumerate(["pvc_red", "pvc_black", "dk_yellow", "dk_bat_blue"]):
    off = k * 1.7
    pts = [(-58, 0.9, 58 - off), (-20, 0.9, 59 - off), (10, 0.9, 58.5 - off), (58, 0.9, 57 - off)]
    decor.append(gtube("bay_cable", pts, 0.8, mats=[m[col]], sides=10, smooth=6))
join(rk._flat(decor), "BAY_Decor")

# ========================================================================= ДЕТАЛИ
use_collection("Kit")

# --- кнопка TEST (общая): основание, жёлтое кольцо, красный купол
o = [gbox("btn_base", (7, 1.4, 7), (0, 0.7, 0), mats=[m["dk_black"]], bevel=0.5)]
o.append(glathe("btn_ring", [(2.55, 1.35), (3.05, 1.35), (3.1, 1.6), (3.0, 1.85), (2.55, 1.85)], mats=[m["dk_yellow"]], segs=48))
o.append(glathe("btn_dome", [(0, 1.5), (2.4, 1.5), (2.45, 1.95), (2.25, 2.45), (1.5, 2.85), (0.0, 2.98)], mats=[m["dk_red"]], segs=48))
o.append(gtext("btn_txt", "TEST", 0.95, (0, 0.7, 3.52), [m["dk_white"]], fnt=FONT, facing="+z", depth=0.08))
K("button", o)

# --- подставка под запчасть
o = [gcyl("ped", 3.4, 0.35, (0, 0.175, 0), mats=[m["dk_black"]], segs=40, bevel=0.12)]
o.append(gcyl("ped_top", 2.9, 0.08, (0, 0.38, 0), mats=[m["dk_yellow"]], segs=40, bevel=0.0))
o.append(gcyl("ped_mat", 2.5, 0.1, (0, 0.4, 0), mats=[m["dk_rubber"]], segs=40, bevel=0.0))
K("pedestal", o)

# --- ведро для лома
prof = [(0.0, 0.0), (4.4, 0.0), (4.6, 0.2), (5.0, 6.4), (5.3, 6.6), (5.3, 7.0), (4.9, 7.0), (4.55, 0.6), (0.0, 0.6)]
o = [glathe("bin", prof, mats=[m["dk_alu"]], segs=48)]
for k in range(12):
    a = TAU * k / 12
    o.append(gtube("bin_rib", [(math.cos(a) * 4.62, 0.6, math.sin(a) * 4.62), (math.cos(a) * 5.02, 6.4, math.sin(a) * 5.02)],
                   0.12, mats=[m["steel"]], sides=6, caps='flat'))
o.append(gtext("bin_txt", "LOM", 1.6, (0, 3.6, 4.95), [m["dk_red"]], fnt=FONT, facing="+z", depth=0.1))
K("bin", o)

# --- ФОНАРИК: образцы-проводники (лежат вдоль X, длина 8,5)
K("copper", [gbox("cu", (8.5, 0.45, 2.3), (0, 0.23, 0), mats=[m["copper"]], bevel=0.12)] +
  [gcyl("cu_hole", 0.45, 0.5, (s * 3.3, 0.25, 0), mats=[m["hole"]], segs=16, bevel=0.0) for s in (-1, 1)])
K("graphite", [gcyl("gr", 0.75, 8.5, (0, 0.75, 0), mats=[m["dk_graphite"]], axis='X', segs=6, bevel=0.1)])
o = [gbox("ruler", (8.5, 0.55, 2.6), (0, 0.28, 0), mats=[m["dk_plastic_yellow"]], bevel=0.15)]
for k in range(17):
    ln = 1.0 if k % 2 == 0 else 0.6
    o.append(gbox("ruler_tick", (0.1, 0.04, ln), (-4.0 + k * 0.5, 0.57, -1.3 + ln / 2), mats=[m["dk_black"]], bevel=0.0))
K("plastic", o)
K("glass", [gcyl("glass_rod", 0.85, 8.5, (0, 0.85, 0), mats=[m["dk_glass"]], axis='X', segs=24, bevel=0.3)])

# --- контакты выключателя: две латунные пружинные пластины, между ними щель 8 мм
o = []
for s in (-1, 1):
    o.append(gbox("sw_block", (3.0, 3.2, 5.0), (s * 6.2, 1.6, 0), mats=[m["dk_black"]], bevel=0.3))
    pts = [(s * 5.2, 3.2, 0), (s * 4.6, 3.6, 0), (s * 3.6, 2.4, 0), (s * 3.0, 1.7, 0)]
    for dz in (-1.3, 0.0, 1.3):
        o.append(gtube("sw_leaf", [(p[0], p[1], dz) for p in pts], 0.35, mats=[m["dk_brass"]], sides=8, smooth=0.8))
    o.append(gcyl("sw_rivet", 0.7, 0.3, (s * 6.2, 3.3, 0), mats=[m["dk_brass"]], segs=16, bevel=0.1))
K("switch_contacts", o)

# --- рефлектор с лампочкой: парабола раскрывается к +z, ось на высоте 22
prof = []
for k in range(15):
    r = 3.0 + 19.0 * k / 14
    prof.append((r, r * r / 44.0))
inner = [(r - 0.0, y + 0.6) for (r, y) in reversed(prof)]
refl = glathe("refl", prof + [(22.6, prof[-1][1] + 0.3)] + inner, mats=[m["dk_chrome"]], segs=64)
neck = glathe("refl_neck", [(0.0, -4.0), (3.4, -4.0), (3.4, 0.4), (3.0, 0.6), (0, 0.6)], mats=[m["dk_black"]], segs=32)
# лампочка стоит нитью в фокусе параболы (y = 11)
bulb_g = glathe("bulb_glass", [(0.0, 2.0), (1.8, 2.2), (2.6, 4.0), (3.4, 8.0), (3.6, 11.0), (3.2, 13.0), (1.8, 14.4), (0.0, 14.8)],
                mats=[m["dk_bulb_glass"]], segs=40)
bulb_base = glathe("bulb_base", [(0.0, -0.2), (2.4, -0.2), (2.6, 0.4), (2.3, 0.8), (2.6, 1.2), (2.3, 1.6), (2.6, 2.0), (2.0, 2.4), (0.0, 2.4)],
                   mats=[m["nickel"]], segs=32)
fil = []
for k in range(49):
    t = k / 48
    a = TAU * 5 * t
    fil.append((math.cos(a) * 0.35 + (t - 0.5) * 2.4, 11.0 + math.sin(a) * 0.35, 0.0))
fil_o = tube("bulb_fil", [P(*p) for p in fil], 0.09, [m["dk_filament"]], sides=6, caps='round')
posts = [gtube("bulb_post", [(s * 1.2, 2.2, 0), (s * 1.2, 11.0, 0)], 0.1, mats=[m["dk_filament"]], sides=6, caps='flat') for s in (-1, 1)]
core = gcyl("bulb_core", 0.55, 2.6, (0, 11.0, 0), mats=[m["dk_led_core"]], axis='X', segs=12, bevel=0.2)
grp = [refl, neck, bulb_g, bulb_base, fil_o, core] + posts
rotx(grp, 90)       # ось Y -> +Z: парабола смотрит на героя
xform(grp, (0, 22.6, 0))
foot = [gbox("refl_foot", (10, 8, 6), (0, 4, -2), mats=[m["dk_black"]], bevel=0.8),
        gcyl("refl_ring", 23.2, 1.4, (0, 22.6, 12.0), mats=[m["dk_chrome"]], axis='Z', segs=64, bevel=0.4)]
K("reflector", grp + foot)

# --- батарейка D (декор фонарика), лежит вдоль X
def battery(d, length, label, name):
    objs = PT.battery_aaa(name, m, d=d, length=length)
    r = d / 2
    objs.append(kit.cylinder(name + "_lbl", r + 0.05, length * 0.62, (0, 0, length * 0.42), [m[label]], segs=64))
    objs.append(kit.text_mesh(name + "_plus", "+", d * 0.4, (0, -r - 0.06, length * 0.86), [m["dk_white"]], fnt=FONT, height=0.1))
    objs[-1].rotation_euler = (math.radians(90), 0, 0)
    j = join(objs, name + "_j")
    j.rotation_euler = (0, math.radians(90), 0)       # плюс -> +X Блендера (= +X Godot)
    j.location = (-length / 2, 0, r)
    return j


K("dcell", [battery(30.0, 56.0, "dk_bat_orange", "dcell")])
K("aa", [battery(14.5, 50.5, "dk_bat_blue", "aa")])

# --- держатель на 3 батарейки АА: гнёзда вдоль X, «+» чередуется (последовательно)
o = [gbox("hold_base", (58, 2.0, 52), (0, 1.0, 0), mats=[m["dk_black"]], bevel=0.6)]
for k in range(4):
    o.append(gbox("hold_wall", (58, 8.0, 1.6), (0, 4.0, -24.5 + k * 16.33), mats=[m["dk_black"]], bevel=0.5))
for k in range(3):
    z = -16.33 + k * 16.33
    plus_x = 1 if k % 2 == 0 else -1
    for s in (-1, 1):
        o.append(gbox("hold_end", (2.4, 16.0, 14.0), (s * 28.2, 8.0, z), mats=[m["dk_black"]], bevel=0.5))
    # плюс — плоская пластина, минус — пружина
    cp = join(PT.contact_plate("hold_plate", m, w=9.0, h=9.0), "hold_plate_j")
    cp.matrix_world = Matrix.Translation(P(plus_x * 26.7, 2.0, z)) @ Matrix.Rotation(math.radians(90), 4, 'Z')
    o.append(cp)
    sp = PT.spring("hold_spring", m, r0=3.4, r1=2.0, length=6.0)
    for s_ in sp:
        s_.rotation_euler = (0, math.radians(90 * plus_x), 0)
        s_.location = P(-plus_x * 27.0, 9.25, z)
    o += sp
    # литые «+» и «−» на торцах снаружи (видно, стоя у держателя)
    for s in (-1, 1):
        sign = "+" if s == plus_x else "-"
        o.append(gtext("hold_sign", sign, 7.0, (s * 29.45, 10.5, z), [m["dk_white"]], fnt=FONT,
                       facing="+x" if s > 0 else "-x", depth=0.12))
K("holder3", o)

# --- купол проектора звёзд (Godot накладывает шейдер со звёздами) и большой светодиод
dome = [(math.sin(a) * 24.0, math.cos(a) * 24.0) for a in [math.radians(90 - 90 * k / 16) for k in range(17)]]
dome = [(r, y) for (r, y) in dome]
inner = [(max(r - 0.6, 0.0), max(y - 0.6, 0.0)) for (r, y) in reversed(dome)]
o = [glathe("dome", dome + inner, mats=[m["dk_dome"]], segs=64)]
o.append(glathe("dome_ring", [(23.2, -0.2), (25.6, -0.2), (25.8, 1.6), (23.6, 1.8)], mats=[m["dk_white"]], segs=64))
xform(o, (0, 6.0, 0))
K("dome", o)

o = [glathe("led_flange", [(0, 0), (6.0, 0), (6.1, 1.2), (5.2, 1.3)], mats=[m["led_epoxy"]], segs=40)]
o.append(glathe("led_body", [(5.2, 1.3), (5.2, 10.0)] + [(5.2 * math.cos(a), 10.0 + 5.2 * math.sin(a)) for a in [math.radians(9 * k) for k in range(1, 11)]],
                mats=[m["led_epoxy"]], segs=40))
o.append(gcyl("led_core", 1.6, 2.2, (0, 6.0, 0), mats=[m["dk_led_core"]], segs=20, bevel=0.5))
o.append(gcyl("led_cup", 2.4, 1.4, (0, 4.4, 0), mats=[m["led_frame"]], segs=20, bevel=0.3))
for s in (-1, 1):
    o.append(gtube("led_leg", [(s * 1.6, 1.0, 0), (s * 1.6, -1.0, 0)], 0.35, mats=[m["lead"]], sides=8, caps='flat'))
K("led_big", o)

# --- ЛАМПА: трансформатор, держатель предохранителя, предохранители, клавиша
o = []
for k in range(26):
    o.append(gbox("lam", (30, 0.9, 22), (0, 0.45 + k * 0.96, 0), mats=[m["dk_lamination"]], bevel=0.12))
for s in (-1, 1):
    o.append(gbox("coil", (9.0, 21.0, 26.0), (s * 6.4, 13.0, 0), mats=[m["dk_enamel"]], bevel=3.0))
    o.append(gbox("coil_tape", (9.4, 3.0, 26.4), (s * 6.4, 13.0, 0), mats=[m["dk_yellow"]], bevel=1.0))
o.append(gbox("tr_bracket", (34, 1.2, 24), (0, 25.6, 0), mats=[m["steel"]], bevel=0.3))
for s in (-1, 1):
    o.append(gbox("tr_foot", (4, 1.2, 28), (s * 16, 0.6, 0), mats=[m["steel"]], bevel=0.3))
for k, col in enumerate(["pvc_red", "pvc_black", "dk_yellow", "dk_bat_blue"]):
    x = -6 + k * 4
    o.append(gtube("tr_wire", [(x, 18, 13), (x, 18, 18), (x * 1.3, 2, 24), (x * 1.6, 0.8, 34)], 0.7, mats=[m[col]], sides=10, smooth=2.0))
K("transformer", o)

o = [gbox("fh_body", (16, 7.5, 8), (0, 3.75, 0), mats=[m["dk_black"]], bevel=0.6)]
for s in (-1, 1):
    o.append(gbox("fh_slot", (3.4, 0.4, 1.2), (s * 3.4, 7.55, 0), mats=[m["hole"]], bevel=0.0))
    o.append(gbox("fh_clip", (3.8, 2.4, 0.5), (s * 3.4, 6.3, 0.9), mats=[m["tin"]], bevel=0.1))
    o.append(gtube("fh_wire", [(s * 9.5, 3, 0), (s * 14, 1, 0), (s * 22, 0.8, 3)], 0.8, mats=[m["pvc_red" if s < 0 else "pvc_black"]], sides=10, smooth=2.0))
K("fuse_holder", o)


def blade_fuse(name, col, alpha, label, burnt=False):
    body = mat("dk_fuse_" + name, col, 0.15, 0.0, alpha=alpha)
    o = [gbox("fz_body", (10.9, 9.5, 3.6), (0, 10.75, 0), mats=[body], bevel=0.5)]
    o.append(gbox("fz_top", (11.4, 2.2, 4.0), (0, 16.4, 0), mats=[body], bevel=0.6))
    for s in (-1, 1):
        o.append(gbox("fz_blade", (2.8, 6.6, 0.64), (s * 3.4, 3.5, 0), mats=[m["tin"]], bevel=0.1))
    # плавкая перемычка внутри корпуса
    if burnt:
        o.append(gtube("fz_link", [(-3.4, 7.5, 0), (-1.8, 11.5, 0), (-0.6, 12.4, 0)], 0.32, mats=[m["tin"]], sides=6))
        o.append(gtube("fz_link2", [(0.7, 12.3, 0), (1.8, 11.5, 0), (3.4, 7.5, 0)], 0.32, mats=[m["tin"]], sides=6))
        o.append(gbox("fz_soot", (8.0, 6.0, 0.4), (0, 12.0, 1.3), mats=[m["dk_soot"]], bevel=0.2))
    else:
        o.append(gtube("fz_link", [(-3.4, 7.5, 0), (-1.8, 11.5, 0), (0, 12.6, 0), (1.8, 11.5, 0), (3.4, 7.5, 0)], 0.32, mats=[m["tin"]], sides=6, smooth=0.8))
    o.append(gtext("fz_num", label, 2.6, (0, 16.4, 2.02), [m["dk_white"]], fnt=FONT, facing="+z", depth=0.1))
    return K(name, o)


blade_fuse("fuse_1", (0.05, 0.05, 0.06), 0.9, "1")
blade_fuse("fuse_3", (0.55, 0.22, 0.85), 0.75, "3")
blade_fuse("fuse_15", (0.12, 0.38, 0.95), 0.75, "15")
blade_fuse("fuse_burnt", (0.5, 0.5, 0.52), 0.8, "2", burnt=True)

o = [gbox("rk_body", (11, 5.0, 8), (0, 2.5, 0), mats=[m["dk_black"]], bevel=0.8)]
rocker = gbox("rk_key", (8.6, 2.2, 6.0), (0, 5.4, 0), mats=[m["dk_red"]], bevel=0.8)
rocker.matrix_world = rk.M((0, 5.4, 0), 0, 0, 9)
o.append(rocker)
o.append(gtext("rk_i", "I", 1.6, (-2.2, 6.75, 0), [m["dk_white"]], fnt=FONT, facing="up", depth=0.05))
o.append(gtext("rk_o", "O", 1.6, (2.2, 6.1, 0), [m["dk_white"]], fnt=FONT, facing="up", depth=0.05))
K("rocker", o)

# --- КОЛОНКА: динамик (корзина + отдельный диффузор), усилитель, клеммник, перемычки
o = []
o.append(glathe("spk_frame", [(18.0, 0.0), (25.0, 0.0), (25.0, 1.2), (24.0, 1.4), (19.0, 1.4), (18.0, 1.2)], mats=[m["steel"]], segs=64))
for k in range(4):
    a = TAU * k / 4 + TAU / 8
    o.append(gtube("spk_arm", [(math.cos(a) * 21.0, 0.6, math.sin(a) * 21.0), (math.cos(a) * 10.0, -9.0, math.sin(a) * 10.0)],
                   1.1, mats=[m["steel"]], sides=8, caps='flat'))
o.append(glathe("spk_magnet", [(0.0, -18.0), (12.0, -18.0), (12.5, -17.2), (12.5, -11.0), (11.0, -10.0), (0.0, -10.0)], mats=[m["dk_magnet"]], segs=48))
o.append(glathe("spk_plate", [(0.0, -10.0), (13.0, -10.0), (13.0, -9.0), (0.0, -9.0)], mats=[m["steel"]], segs=48))
grp = o
rotx(grp, 90)
xform(grp, (0, 26.0, 0))
K("speaker_frame", grp)
cone = [glathe("spk_cone", [(5.5, -8.2), (19.0, -0.4), (19.6, 0.0)], mats=[m["dk_cone"]], segs=64),
        glathe("spk_surround", [(19.0, -0.4), (20.2, 0.9), (21.6, 1.0), (22.4, 0.2), (23.6, 0.6)], mats=[m["dk_rubber"]], segs=64),
        glathe("spk_cap", [(0.0, -4.0), (3.0, -4.4), (5.0, -5.6), (5.7, -7.6)], mats=[m["dk_black_gloss"]], segs=48)]
# у диффузора своё начало координат — центр крепления, ход вдоль +z
rotx(cone, 90)
K("speaker_cone", cone)

o = [gbox("amp_pcb", (30, 1.6, 22), (0, 0.8, 0), mats=[m["dk_mask"]], bevel=0.2)]
o.append(gbox("amp_chip", (8, 4, 2.5), (0, 3.6, -4), mats=[m["epoxy_black"]], bevel=0.3))
for k in range(9):
    o.append(gbox("amp_fin", (12, 9, 0.6), (0, 7.8, -6.2 + k * 0.0), mats=[m["dk_alu"]], bevel=0.1) if k == 0 else
             gbox("amp_fin", (0.6, 9, 6), (-5.6 + k * 1.4, 7.8, -7.5), mats=[m["dk_alu"]], bevel=0.1))
for x in (-10, 10):
    o += [ob for ob in elec(x, 6, 6.3, 9, "dk_black")]
o.append(gcyl("amp_pot", 3.2, 3.0, (0, 3.1, 6), mats=[m["dk_alu"]], segs=32, bevel=0.4))
K("amp", o)

o = [gbox("term_body", (18, 7.0, 8), (0, 3.5, 0), mats=[m["dk_term_green"]], bevel=0.5)]
for k in range(4):
    x = -6.75 + k * 4.5
    o.append(gcyl("term_screw", 1.4, 0.8, (x, 7.3, -1.8), mats=[m["steel"]], segs=20, bevel=0.2))
    o.append(gbox("term_slot", (0.4, 0.3, 2.0), (x, 7.75, -1.8), mats=[m["hole"]], bevel=0.0))
    o.append(gbox("term_hole", (2.6, 2.6, 0.3), (x, 3.0, 4.05), mats=[m["hole"]], bevel=0.0))
    o.append(gbox("term_sock", (2.0, 0.3, 1.4), (x, 7.05, 1.8), mats=[m["hole"]], bevel=0.0))
K("terminal", o)


def jumper(name, bars):
    """Перемычка-вставка: белая плашка с 4 штырями снизу и медными шинами сверху."""
    o = [gbox("jp_plate", (18, 2.0, 6), (0, 1.0 + 1.4, 0), mats=[m["dk_white"]], bevel=0.5)]
    for k in range(4):
        x = -6.75 + k * 4.5
        o.append(gbox("jp_pin", (1.0, 1.6, 0.6), (x, 0.8, 0), mats=[m["tin"]], bevel=0.1))
        o.append(gcyl("jp_dot", 0.8, 0.3, (x, 3.55, 0), mats=[m["tin"]], segs=16, bevel=0.1))
    for (a, b, lift) in bars:
        xa, xb = -6.75 + a * 4.5, -6.75 + b * 4.5
        y = 3.7 + lift
        pts = [(xa, 3.5, 0), (xa, y, 0), (xb, y, 0), (xb, 3.5, 0)] if lift > 0 else [(xa, 3.6, 0), (xb, 3.6, 0)]
        o.append(gtube("jp_bar", pts, 0.42, mats=[m["copper"]], sides=8, smooth=0.5 if lift > 0 else None))
    return K(name, o)


jumper("jumper_series", [(1, 2, 0)])
jumper("jumper_parallel", [(0, 2, 1.4), (1, 3, 0)])
jumper("jumper_short", [(0, 3, 0)])

# --- МАШИНКА: мотор, шестерня, колесо, батарейные блоки
o = [glathe("mot_can", [(0, 0), (9.6, 0), (10.0, 0.5), (10.0, 24.0), (9.4, 25.0), (0, 25.0)], mats=[m["steel"]], segs=48)]
o.append(glathe("mot_cap", [(0, 24.6), (9.3, 24.6), (9.3, 28.5), (8.6, 29.2), (0, 29.2)], mats=[m["dk_white"]], segs=48))
o.append(gcyl("mot_shaft", 1.0, 9.0, (0, -4.0, 0), mats=[m["steel"]], segs=16, bevel=0.2))
o.append(gcyl("mot_bush", 2.6, 1.2, (0, -0.4, 0), mats=[m["dk_brass"]], segs=24, bevel=0.2))
for k in range(10):
    a = TAU * k / 10
    o.append(gbox("pin_tooth", (1.2, 4.0, 1.0), (math.cos(a) * 3.2, -6.5, math.sin(a) * 3.2), mats=[m["dk_brass"]], bevel=0.15, yaw=-math.degrees(a)))
o.append(gcyl("pin_core", 3.0, 4.0, (0, -6.5, 0), mats=[m["dk_brass"]], segs=24, bevel=0.2))
for s in (-1, 1):
    o.append(gbox("mot_tab", (1.6, 4.0, 0.4), (s * 4.5, 30.6, 0), mats=[m["dk_brass"]], bevel=0.1))
    o.append(gcyl("mot_tab_h", 0.5, 0.6, (s * 4.5, 31.4, 0), mats=[m["hole"]], axis='Z', segs=12, bevel=0.0))
o.append(gtext("mot_plus", "+", 2.4, (-4.5, 28.4, 8.0), [m["dk_red"]], fnt=FONT, facing="+z", depth=0.1))
grp = o
xform(grp, (0, 0, 0), 0, 0, 90)          # ось мотора: Y -> -X (вал смотрит на -x)
xform(grp, (0, 10.4, 0))
o2 = [gbox("mot_clip", (20, 4.4, 22), (-14, 2.2, 0), mats=[m["dk_black"]], bevel=0.8)]
K("motor", grp + o2)

o = []
N = 30
R = 16.0
o.append(gcyl("gear_disk", R - 1.0, 3.0, (0, 0, 0), mats=[m["dk_nylon"]], axis='X', segs=60, bevel=0.3))
for k in range(N):
    a = TAU * k / N
    o.append(gbox("gear_tooth", (3.0, 2.2, 1.6), (0, math.sin(a) * R, math.cos(a) * R), mats=[m["dk_nylon"]], bevel=0.3, pitch=-math.degrees(a)))
o.append(gcyl("gear_hub", 4.0, 6.0, (0, 0, 0), mats=[m["dk_nylon"]], axis='X', segs=32, bevel=0.6))
for k in range(5):
    a = TAU * k / 5
    o.append(gcyl("gear_hole", 2.2, 3.2, (0, math.sin(a) * 9.0, math.cos(a) * 9.0), mats=[m["hole"]], axis='X', segs=20, bevel=0.0))
K("gear", o)

o = []
tire = []
for k in range(25):
    a = math.radians(-90 + 180 * k / 24)
    tire.append((24.0 - 5.0 + math.cos(a) * 5.0, math.sin(a) * 7.0))
tire_o = glathe("tire", [(18.0, -7.0)] + tire + [(18.0, 7.0)], mats=[m["dk_rubber"]], segs=72)
rotx([tire_o], 90)                    # ось шины Y -> Z, как у диска
o.append(tire_o)
for k in range(36):
    a = TAU * k / 36
    tr = gbox("tread", (2.2, 1.2, 12.0), (0, 0, 0), mats=[m["dk_rubber"]], bevel=0.3)
    tr.matrix_world = Matrix.Translation(P(math.cos(a) * 24.1, math.sin(a) * 24.1, 0)) @ Matrix.Rotation(math.radians(90) - a, 4, 'Y')
    o.append(tr)
o.append(gcyl("rim", 18.2, 10.0, (0, 0, 0), mats=[m["dk_rim"]], axis='Z', segs=64, bevel=1.0))
o.append(gcyl("rim_cap", 6.0, 12.0, (0, 0, 0), mats=[m["steel"]], axis='Z', segs=32, bevel=1.0))
for k in range(5):
    a = TAU * k / 5
    o.append(gcyl("rim_hole", 3.4, 10.4, (math.cos(a) * 11.5, math.sin(a) * 11.5, 0), mats=[m["dk_black"]], axis='Z', segs=24, bevel=0.0))
xform(o, (0, 0, 0), 90)              # ось колеса -> X
K("tyre", o)       # не «_wheel»: Godot сделает из такого узла VehicleWheel3D


def pack(n):
    w = n * 9.6 + 3.0
    o = [gbox("pk_box", (w, 5.0, 36), (0, 2.5, 0), mats=[m["dk_black"]], bevel=0.8)]
    for k in range(n):
        x = -w / 2 + 1.5 + 4.8 + k * 9.6
        cell = PT.battery_aaa("pk_cell", m, d=9.0, length=32.0)
        cj = join(cell, "pk_cell_j")
        cj.rotation_euler = (math.radians(90 if k % 2 == 0 else -90), 0, 0)
        cj.location = P(x, 7.0, -16.0 if k % 2 == 0 else 16.0)
        o.append(cj)
        o.append(kit.cylinder("pk_lbl", 4.55, 20, P(x, 7.0, 0), [m["dk_bat_green"]], segs=40, axis='Y'))
    for s, col in ((-1, "pvc_red"), (1, "pvc_black")):
        o.append(gtube("pk_wire", [(s * 2.0, 3.0, 18.0), (s * 2.5, 2.0, 24.0), (s * 3.0, 0.8, 30.0)], 0.75, mats=[m[col]], sides=10, smooth=2.0))
    return K("pack_%d" % n, o)


for n in (2, 4, 6):
    pack(n)

# --- ПРИСТАВКА: процессор с радиатором, вентилятор (лопасти отдельно), резисторы, стабилизатор
o = [gbox("cpu_sub", (26, 1.2, 26), (0, 0.6, 0), mats=[m["dk_substrate"]], bevel=0.3),
     gbox("cpu_ihs", (20, 1.4, 20), (0, 1.9, 0), mats=[m["nickel"]], bevel=0.5),
     gbox("hs_base", (24, 2.0, 24), (0, 3.6, 0), mats=[m["dk_alu"]], bevel=0.4)]
for k in range(11):
    o.append(gbox("hs_fin", (0.9, 10.0, 24), (-11.0 + k * 2.2, 9.6, 0), mats=[m["dk_alu"]], bevel=0.15))
for (cx, cz, sx, sz) in [(0, -11.5, 26, 3), (0, 11.5, 26, 3), (-11.5, 0, 3, 20), (11.5, 0, 3, 20)]:
    o.append(gbox("fan_frame", (sx, 7.0, sz), (cx, 18.1, cz), mats=[m["dk_black"]], bevel=0.8))
for k in range(4):
    a = TAU * k / 4 + TAU / 8
    o.append(gbox("fan_strut", (16, 1.0, 1.4), (math.cos(a) * 6.0, 15.2, math.sin(a) * 6.0), mats=[m["dk_black"]], bevel=0.3,
                  yaw=-math.degrees(a)))
o.append(gcyl("fan_motor", 4.2, 1.6, (0, 15.4, 0), mats=[m["dk_black"]], segs=32, bevel=0.4))
K("cpu", o)
o = [gcyl("fan_hub", 5.0, 3.0, (0, 0, 0), mats=[m["dk_black_gloss"]], segs=40, bevel=0.6)]
for k in range(7):
    a = TAU * k / 7
    bl = gbox("fan_blade", (9.5, 0.7, 5.0), (math.cos(a) * 8.0, 0, math.sin(a) * 8.0), mats=[m["dk_black_gloss"]], bevel=0.3)
    bl.matrix_world = Matrix.Rotation(-a, 4, 'Z') @ Matrix.Translation(P(8.0, 0, 0)) @ Matrix.Rotation(math.radians(28), 4, 'X')
    o.append(bl)
o.append(gtext("fan_logo", "K", 3.0, (0, 1.52, 0), [m["dk_yellow"]], fnt=FONT, facing="up", depth=0.08))
K("fan_blades", o)

RES = {"res_1k": ["brown", "black", "red", "gold"], "res_7k": ["violet", "black", "red", "gold"],
       "res_12k": ["brown", "red", "orange", "gold"], "res_5k": ["green", "black", "red", "gold"]}
for name, bands in RES.items():
    K(name, PT.resistor(name, bands, m))
K("res_burnt", PT.resistor("res_burnt", ["brown", "black", "red", "gold"], m, burnt=True))
o = [gbox("reg_body", (10, 9, 4.5), (0, 7.5, 0), mats=[m["epoxy_black"]], bevel=0.4),
     gbox("reg_tab", (10, 7, 1.3), (0, 15.0, -1.6), mats=[m["dk_alu"]], bevel=0.3),
     gcyl("reg_hole", 1.8, 1.5, (0, 16.0, -1.6), mats=[m["hole"]], axis='Z', segs=20, bevel=0.0)]
for x in (-2.54, 0, 2.54):
    o.append(gtube("reg_leg", [(x, 3.0, 0), (x, -1.0, 0)], 0.4, mats=[m["lead"]], sides=8, caps='flat'))
K("regulator", o)

# --- ГИРЛЯНДА: 5-мм светодиоды стоя (красный / синий / сгоревший), перемычка, блок 12 В
def led5(name, epoxy, dead=False):
    r = 2.5
    prof = [(0.0, 3.0), (2.9, 3.0), (2.95, 3.1), (2.95, 4.0), (r, 4.0), (r, 8.9)]
    for k in range(1, 9):
        a = (math.pi / 2) * k / 8
        prof.append((r * math.cos(a), 8.9 + r * math.sin(a)))
    prof[-1] = (0.0, 8.9 + r)
    o = [glathe(name + "_ep", prof, mats=[epoxy], segs=40)]
    o.append(gcyl(name + "_cup", 1.0, 1.4, (0.7, 6.4, 0), mats=[m["led_frame"]], segs=16, bevel=0.2))
    o.append(gbox(name + "_post", (0.5, 3.6, 0.5), (-0.7, 5.4, 0), mats=[m["led_frame"]], bevel=0.05))
    o.append(gcyl(name + "_core", 0.55, 0.5, (0.7, 7.2, 0), mats=[m["dk_soot"] if dead else m["dk_led_core"]], segs=12, bevel=0.1))
    if dead:
        o.append(gtube(name + "_crack", [(-1.8, 9.5, 2.0), (-0.6, 10.6, 2.2), (0.3, 10.0, 2.4), (1.4, 11.2, 1.6)], 0.12, mats=[m["dk_soot"]], sides=5))
    for x, top in ((-1.27, 3.0), (1.27, 3.0)):
        o.append(gtube(name + "_leg", [(x, top, 0), (x, 0.0, 0)], 0.25, mats=[m["lead"]], sides=8, caps='flat'))
    return K(name, o)


led5("led5_red", mat("dk_led_red", (1.0, 0.25, 0.25), 0.05, alpha=0.6))
led5("led5_blue", mat("dk_led_blue", (0.3, 0.5, 1.0), 0.05, alpha=0.6))
led5("led5_dead", mat("dk_led_smoke", (0.35, 0.2, 0.2), 0.1, alpha=0.75), dead=True)
K("wire_bridge", [gtube("wb", [(-5.0, 0.0, 0), (-5.0, 3.5, 0), (5.0, 3.5, 0), (5.0, 0.0, 0)], 0.55, mats=[m["pvc_red"]], sides=10, smooth=0.9)])
o = [gbox("psu", (22, 14, 16), (0, 7, 0), mats=[m["dk_white"]], bevel=2.0),
     gbox("psu_vent", (14, 0.4, 8), (0, 14.1, 0), mats=[m["dk_black"]], bevel=0.1),
     gcyl("psu_led", 0.8, 0.4, (7, 10, 8.05), mats=[m["dk_led_core"]], axis='Z', segs=12, bevel=0.0)]
o.append(gtext("psu_txt", "12V", 4.0, (0, 6.0, 8.05), [m["dk_black"]], fnt=FONT, facing="+z", depth=0.1))
K("psu", o)

# --- БУДИЛЬНИК: конденсаторы 1/10/100 мкФ, ЖК-табло, таймер 555, пищалка, кварц
for name, d, h, sl in (("cap_1", 4.0, 7.0, "dk_black"), ("cap_10", 5.0, 11.0, "cap_sleeve"), ("cap_100", 8.0, 11.5, "dk_bat_green")):
    old = m["cap_sleeve"]
    m["cap_sleeve"] = m[sl]
    K(name, PT.electrolytic(name, m, d=d, h=h))
    m["cap_sleeve"] = old
o = [gbox("lcd_frame", (74, 36, 5), (0, 18, 0), mats=[m["dk_black"]], bevel=1.5),
     gbox("lcd_glass", (68, 28, 1.0), (0, 19, 2.3), mats=[m["dk_lcd_glass"]], bevel=0.3),
     gbox("lcd_zebra", (60, 2.0, 2.0), (0, 3.2, 2.2), mats=[m["dk_zebra"]], bevel=0.2),
     gbox("lcd_foot", (40, 3.0, 14), (0, 1.5, 0), mats=[m["dk_black"]], bevel=0.8)]
K("lcd", o)
o = [gbox("dip_body", (10.0, 3.3, 6.4), (0, 2.15, 0), mats=[m["epoxy_black"]], bevel=0.3)]
for k in range(4):
    x = -3.81 + k * 2.54
    for s in (-1, 1):
        o.append(gtube("dip_leg", [(x, 1.8, s * 3.2), (x, 1.5, s * 3.9), (x, -1.0, s * 3.9)], 0.25, mats=[m["lead"]], sides=6, caps='flat'))
o.append(gcyl("dip_notch", 0.7, 0.2, (-5.0, 3.8, 0), mats=[m["dk_black_gloss"]], segs=16, bevel=0.0))
K("chip555", o)
o = [gcyl("buz", 6.0, 5.0, (0, 2.5, 0), mats=[m["dk_black"]], segs=48, bevel=0.6),
     gcyl("buz_hole", 1.2, 0.4, (0, 5.0, 0), mats=[m["hole"]], segs=20, bevel=0.0)]
o.append(gtext("buz_plus", "+", 2.0, (3.0, 5.05, 0), [m["dk_white"]], fnt=FONT, facing="up", depth=0.05))
K("buzzer", o)
o = [gbox("xtal", (11, 3.6, 4.6), (0, 2.6, 0), mats=[m["nickel"]], bevel=1.6)]
for s in (-1, 1):
    o.append(gtube("xtal_leg", [(s * 2.44, 0.9, 0), (s * 2.44, -1.0, 0)], 0.25, mats=[m["lead"]], sides=6, caps='flat'))
K("crystal", o)

# ========================================================================= ЭКСПОРТ
import palette
import pgkit
for i, o in enumerate(rk.COLS):
    o.name = "%s_%d-colonly" % (o.name.split("-colonly")[0], i)
objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
pgkit.palettize([o for o in objs if o not in set(rk.COLS)])
kit.export_glb(OUT, [o for o in bpy.context.scene.objects if o.type == 'MESH'])
print("OK devkit:", len([o for o in objs if o.name.startswith("K_")]), "parts")
