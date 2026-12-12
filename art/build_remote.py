"""Уровень «Пульт»: плата, детали, корпус, батарейки.
Запуск:  blender -b --factory-startup -P art/build_remote.py
Пишет game/assets/models/remote_level.glb и game/data/layout.json.
Координаты макета задаются в системе Godot (x, z на плате, y вверх)."""
import sys
import os
import json
import math

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy
import bmesh
from mathutils import Vector, Matrix
import kit
from kit import (g2b, mat, box, cylinder, disk, rect_pad, ribbon, rounded_slab, text_mesh, join,
                 tube, fillet, lathe, font, use_collection, mesh_obj, finish, _rounded_rect)
import parts as P

ROOT = os.path.dirname(HERE)
OUT_GLB = os.path.join(ROOT, "game", "assets", "models", "remote_level.glb")
OUT_JSON = os.path.join(ROOT, "game", "data", "layout.json")
FONT = "C:/Program Files/Blender Foundation/Blender 5.1/5.1/datafiles/fonts/DejaVuSansMono.woff2"

BOARD_W, BOARD_L, BOARD_T = 42.0, 150.0, 1.6

kit.reset_scene()
m = P.M()
m["pcb_mask"] = mat("pcb_mask", (0.03, 0.22, 0.11), 0.3)
m["pcb_edge"] = mat("pcb_edge", (0.55, 0.52, 0.32), 0.6)
m["pcb_trace"] = mat("pcb_trace", (0.10, 0.36, 0.16), 0.25)
m["trace_vbat"] = mat("trace_vbat", (0.10, 0.36, 0.16), 0.25)
m["trace_led"] = mat("trace_led", (0.10, 0.36, 0.16), 0.25)
m["case_plastic"] = mat("case_plastic", (0.035, 0.035, 0.04), 0.6)
m["ir_window"] = mat("ir_window", (0.12, 0.0, 0.03), 0.1, alpha=0.6)
m["plastic_clear"] = mat("plastic_clear", (0.85, 0.9, 0.95), 0.08, alpha=0.2)
m["card"] = mat("color_card", (0.95, 0.93, 0.88), 0.8)
m["hair"] = mat("hair", (0.06, 0.035, 0.02), 0.45)
m["collider"] = mat("collider", (1, 0, 1), 1.0)
F = font(FONT)

layout = {"units": "1 = 1 mm, Godot coords", "board": {"w": BOARD_W, "len": BOARD_L, "t": BOARD_T}}


def place(objs, gx, gz, rot=0.0, gy=0.0):
    """Поставить детали (построенные в начале координат) в точку макета Godot."""
    T = Matrix.Translation(g2b(gx, gy, gz)) @ Matrix.Rotation(math.radians(rot), 4, 'Z')
    for o in objs:
        o.matrix_world = T @ o.matrix_world
    return objs


def B(x, z):
    """2D точка платы Godot (x, z) -> плоскость XY Блендера."""
    return (x, -z)


# ================================================================== ПЛАТА
use_collection("Board")
board = rounded_slab("Board", BOARD_W, BOARD_L, -BOARD_T, 0.0, [m["pcb_mask"], m["pcb_edge"]], corner=2.0)
board.data.uv_layers.active.name = "UVMap"

copper, silk, carbon_objs, solder_objs, holes = [], [], [], [], []
vbat, ledn = [], []


def pad(name, x, z, r=0.9, hole=0.42):
    objs = P.th_pad(name, *B(x, z), m, r=r, hole=hole)
    copper.append(objs[0])
    if len(objs) > 1:
        holes.append(objs[1])


def joint(name, x, z, pad_r=0.9, lead_r=0.3, h=1.0):
    solder_objs.append(P.solder_joint(name, *B(x, z), m, pad_r=pad_r, lead_r=lead_r, height=h))


def trace(name, pts, w=0.5, net=None):
    o = ribbon(name, [B(x, z) for x, z in pts], w, 0.0, 0.045,
               [m["trace_vbat"] if net == "vbat" else m["trace_led"] if net == "led" else m["pcb_trace"]])
    (vbat if net == "vbat" else ledn if net == "led" else copper).append(o)


def via(x, z):
    o = kit.disk("via", 0.42, 0.0, 0.06, B(x, z), [m["tin"]], segs=16, hole=0.2)
    copper.append(o)
    holes.append(kit.disk("via_h", 0.2, -1.0, 0.04, B(x, z), [m["hole"]], segs=12))


def label(text, x, z, size=1.2, rot=0.0):
    silk.append(text_mesh("silk_t", text, size, (x, -z, 0.0), [m["silk"]], fnt=F, rot_z=math.radians(rot), height=0.025))


def silk_poly(pts, w=0.16, closed=True):
    pp = list(pts) + ([pts[0], pts[1]] if closed else [])
    silk.append(ribbon("silk_l", [B(x, z) for x, z in pp], w, 0.0, 0.03, [m["silk"]]))


def silk_rect(cx, cz, sx, sz, w=0.16):
    hx, hz = sx / 2, sz / 2
    silk_poly([(cx - hx, cz - hz), (cx + hx, cz - hz), (cx + hx, cz + hz), (cx - hx, cz + hz)], w)


def silk_circle(cx, cz, r, w=0.16, a0=0, a1=360, n=48):
    pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)),
            cz + r * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]
    silk.append(ribbon("silk_c", [B(x, z) for x, z in pts], w, 0.0, 0.03, [m["silk"]]))


# --- батарейный край
BATP = (-6.0, 69.5)
BATN = (6.0, 69.5)
for nm, (x, z) in (("BATP", BATP), ("BATN", BATN)):
    copper.append(rect_pad("pad_" + nm, 3.6, 4.4, 0.0, 0.07, B(x, z), [m["tin"]], corner=0.4))
label("+3V", -6.0, 65.0, 1.5)
label("GND", 6.0, 65.0, 1.5)
label("BAT+", -6.0, 73.4, 1.0)
label("BAT-", 6.0, 73.4, 1.0)
layout["pads"] = {"bat_plus": [BATP[0], 0.07, BATP[1]], "bat_minus": [BATN[0], 0.07, BATN[1]]}

# --- монтажные отверстия
for (x, z) in ((-17.5, 71.5), (17.5, 71.5), (-17.5, -71.5), (17.5, -71.5)):
    pad("mount", x, z, r=1.6, hole=1.05)

# --- контакты кнопок (углеродные гребёнки)
KEYS = {"S1": (-13, 40), "S2": (0, 40), "S3": (-13, 30), "S4": (0, 30), "S5": (13, 30),
        "S6": (-13, 20), "S7": (0, 20), "S8": (13, 20), "S9": (-13, 10),
        "S10": (-13, -16), "S11": (-13, -27), "S12": (-13, -38), "S13": (14.5, -40), "S14": (14.5, -53),
        "POWER": (-12, -56)}
KEY_LABELS = {"S1": "1", "S2": "2", "S3": "4", "S4": "5", "S5": "6", "S6": "7", "S7": "8", "S8": "9",
              "S9": "0", "S10": "VOL+", "S11": "VOL-", "S12": "MUTE", "S13": "CH+", "S14": "CH-", "POWER": "POWER"}
KEY_R = 3.6
for k, (x, z) in KEYS.items():
    objs = P.carbon_contact("key_" + k, KEY_R, m)
    for o in objs:
        o.location = (o.location.x + x, o.location.y - z, o.location.z)
    carbon_objs.extend(objs)
    silk_circle(x, z, KEY_R + 0.55, 0.14)
    label(KEY_LABELS[k], x, z + KEY_R + 1.7, 1.25 if len(KEY_LABELS[k]) <= 2 else 1.0)
    label(k, x + KEY_R + 0.6, z - KEY_R - 0.4, 0.7) if k != "POWER" else None
layout["power_pad"] = [KEYS["POWER"][0], 0.035, KEYS["POWER"][1]]

# --- дорожки (сеть питания VBAT светится в игре, когда пойдёт ток)
trace("vbat_main", [(-6, 67.0), (-6, 62.5), (-9.5, 59), (-19, 59), (-19, -40), (-13, -46), (-5.6, -46)], 1.0, "vbat")
trace("vbat_c1", [(-19, -2), (-15.25, -2)], 0.7, "vbat")
trace("vbat_u1", [(-19, 47.0), (-16.0, 44.0), (-8.0, 44.0), (-5.0, 47.0), (4.0, 47.0)], 0.5, "vbat")
trace("led_a", [(5.4, -46), (9, -49.6), (9, -58.5), (5.0, -62.4), (1.6, -62.4)], 0.6, "led")
trace("led_k", [(-1.6, -62.4), (-3.2, -60.8), (-3.2, -34), (0.46, -30.3)], 0.5)
trace("q1_b", [(3, -30), (3, -24), (4.92, -22.1), (4.92, -20)], 0.4)
trace("r2_u1", [(15.08, -20), (15.08, -10.7), (11.31, -6.89)], 0.4)
trace("gnd_main", [(19.2, -66), (19.2, 64.5), (14.7, 69.0), (7.6, 69.0)], 1.2)
trace("gnd_q1", [(5.54, -30), (8.5, -33), (19.2, -33)], 0.6)
trace("c1_k", [(-12.75, -2), (-12.75, 2.2)], 0.5)
# матрица клавиш
for (a, b) in ((( -13, 36.4), (-13, 33.6)), ((-13, 26.4), (-13, 23.6)), ((-13, 16.4), (-13, 13.6)),
               ((0, 36.4), (0, 33.6)), ((0, 26.4), (0, 23.6)), ((13, 26.4), (13, 23.6)),
               ((-9.4, 30), (-3.6, 30)), ((3.6, 30), (9.4, 30)), ((-9.4, 20), (-3.6, 20)), ((3.6, 20), (9.4, 20)),
               ((-9.4, 40), (-3.6, 40)), ((-13, -19.6), (-13, -23.4)), ((-13, -30.6), (-13, -34.4))):
    trace("key", [a, b], 0.45)
trace("k_s7", [(0, 16.4), (0, 13.6), (2.4, 11.2), (3.69, 10.89)], 0.45)
trace("k_s8", [(13, 16.4), (13, 13.6), (11.31, 11.9), (11.31, 10.89)], 0.45)
trace("k_s10", [(-13, -12.4), (-10, -12.4), (-7.5, -14.9), (1.5, -14.9), (3.69, -12.7), (3.69, -6.89)], 0.45)
trace("k_s13", [(14.5, -36.4), (14.5, -27), (12.5, -25), (12.5, -23.5)], 0.45)
trace("k_s14", [(14.5, -49.4), (14.5, -45.8), (17.0, -43.3)], 0.45)
trace("k_pwr", [(-8.4, -56), (-6.0, -56), (-6.0, -51.5)], 0.45)
trace("k_s9", [(-9.4, 10), (-7.5, 10), (-6.2, 8.7)], 0.45)
for (x, z) in ((-12.75, 2.2), (12.5, -23.5), (-6.0, -51.5), (17.0, -43.3), (-6.2, 8.7), (4.0, 47.0),
               (-19, 30), (-19, 8), (-19, -24), (19.2, 44), (19.2, 12), (19.2, -12), (19.2, -50), (-9.5, 59),
               (8.5, -33), (-3.2, -40), (9, -54), (15.08, -14)):
    via(x, z)

# ================================================================ ДЕТАЛИ
use_collection("Parts")
statics = {}

# U1 — DIP-16 вдоль Z
u1 = place(P.dip16("U1", m), 7.5, 2.0, rot=0)
statics["U1"] = u1
for side in (-1, 1):
    for i in range(8):
        x = 7.5 + side * 3.81
        z = 2.0 - (i - 3.5) * 2.54
        pad("u1p", x, z, r=0.85, hole=0.4)
        joint("u1j", x, z, 0.85, 0.2, 0.85)
silk_rect(7.5, 2.0, 7.4, 20.4)
silk_circle(7.5, -8.2, 1.0, 0.16, 0, 180, 16)
label("U1", 7.5, 13.6, 1.3)
layout["U1"] = [7.5, 3.8, 2.0]

# X1 — керамический резонатор
statics["X1"] = place(P.resonator("X1", m), -3.0, 6.0)
for s in (-1, 1):
    pad("x1p", -3 + s * 2.5, 6.0)
    joint("x1j", -3 + s * 2.5, 6.0, 0.9, 0.26, 0.9)
silk_rect(-3.0, 6.0, 8.0, 4.2)
label("X1", -3.0, 9.4, 1.2)

# C1 — электролит 100 мкФ (повернут: плюс к VBAT слева)
statics["C1"] = place(P.electrolytic("C1", m), -14.0, -2.0, rot=180)
for s in (-1, 1):
    pad("c1p", -14 + s * 1.25, -2.0)
    joint("c1j", -14 + s * 1.25, -2.0)
silk_circle(-14.0, -2.0, 3.65, 0.16)
label("C1", -14.0, 3.0, 1.2)
label("+", -18.6, -4.6, 1.4)

# C2 — керамика 0,1 мкФ
statics["C2"] = place(P.ceramic_disc("C2", m), -3.0, -7.0)
for s in (-1, 1):
    pad("c2p", -3 + s * 2.54, -7.0)
    joint("c2j", -3 + s * 2.54, -7.0, 0.9, 0.25, 0.85)
silk_rect(-3.0, -7.0, 6.2, 2.8)
label("C2", -3.0, -9.8, 1.2)

# R2 — исправный резистор 1 кОм (пример «живого» резистора)
statics["R2"] = place(P.resistor("R2", ["brown", "black", "red", "gold"], m), 10.0, -20.0)
for s in (-1, 1):
    pad("r2p", 10 + s * 5.08, -20.0)
    joint("r2j", 10 + s * 5.08, -20.0)
silk_rect(10.0, -20.0, 7.4, 2.9)
label("R2", 10.0, -22.6, 1.2)

# Q1 — транзистор TO-92
statics["Q1"] = place(P.to92("Q1", m), 3.0, -30.0)
for dx in (-2.54, 0.0, 2.54):
    pad("q1p", 3 + dx, -30.0, r=0.8, hole=0.38)
    joint("q1j", 3 + dx, -30.0, 0.8, 0.22, 0.85)
silk_circle(3.0, -30.6, 2.9, 0.16, -15, 195, 24)
silk_poly([(3 - 2.8, -31.35), (3 + 2.8, -31.35)], 0.16, closed=False)
label("Q1", 3.0, -26.2, 1.2)
label("ECB", 3.0, -35.0, 0.8)

# R1 — сгоревший резистор ставит игра; здесь только площадки с отверстиями
R1 = (0.0, -46.0)
for s in (-1, 1):
    pad("r1p", R1[0] + s * 5.08, R1[1], r=0.95, hole=0.45)
silk_rect(R1[0], R1[1], 7.4, 2.9)
label("R1", R1[0], R1[1] - 3.0, 1.3)
label("100", R1[0], R1[1] + 2.7, 0.9)
layout["R1"] = {"center": [R1[0], 0.0, R1[1]], "holes": [[R1[0] - 5.08, 0.0, R1[1]], [R1[0] + 5.08, 0.0, R1[1]]],
                "body_h": 1.6}

# D1 — ИК-светодиод, лежит, куполом к телевизору
LED_Z = -66.6
statics["D1"] = place(P.ir_led("D1", m), 0.0, LED_Z)
for s in (-1, 1):
    pad("d1p", s * 1.27, LED_Z + 4.2, r=0.8, hole=0.38)
    joint("d1j", s * 1.27, LED_Z + 4.2, 0.8, 0.24, 0.8)
silk_rect(0.0, LED_Z - 3.9, 6.6, 9.0)
label("D1", 4.8, LED_Z - 1.0, 1.2)
label("IR", 4.8, LED_Z - 3.2, 1.0)
layout["LED"] = {"die": [-0.55 * 0 + 0.0, 3.2, LED_Z - 4.5], "tip": [0.0, 3.2, LED_Z - 8.4], "axis_h": 3.2}

# Надписи платы
label("KROHA RC-21", -5.0, 51.5, 1.8)
label("REV 1.3   2026-11", -5.0, 48.8, 0.9)
label("94V-0", 16.5, -62.5, 0.9)
label("SN 000417", 15.0, 40.5, 0.8)
label("IR>", 0.0, -73.3, 1.0)
label("кроха была здесь", 9.0, -70.0, 0.55)

# ============================================================ КОРПУС ПУЛЬТА
use_collection("Case")
CASE_Z0, CASE_Z1 = -76.6, 124.8          # внутренняя длина по Z (Godot)
# Игрушечный мир: корпус шире платы — по бокам нижние галереи с реквизитом
# (art/build_world.py), стены поднимаются до потолка-крышки пульта.
IN_W = 76.0
CASE_IN_L = CASE_Z1 - CASE_Z0
CASE_CZ = (CASE_Z0 + CASE_Z1) / 2
WALL = 1.8
FLOOR_Y, RIM_Y, BOTTOM_Y = -6.0, 24.0, -7.5


def case_shell():
    bm = bmesh.new()
    steps = 8
    outer = _rounded_rect(IN_W + 2 * WALL, CASE_IN_L + 2 * WALL, 5.3, steps)
    inner = _rounded_rect(IN_W, CASE_IN_L, 3.5, steps)
    ob = [bm.verts.new((p[0], p[1], BOTTOM_Y)) for p in outer]
    ot = [bm.verts.new((p[0], p[1], RIM_Y)) for p in outer]
    it = [bm.verts.new((p[0], p[1], RIM_Y)) for p in inner]
    ib = [bm.verts.new((p[0], p[1], FLOOR_Y)) for p in inner]
    n = len(outer)
    bm.faces.new(list(reversed(ob)))
    bm.faces.new(ib)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([ob[i], ob[j], ot[j], ot[i]])
        bm.faces.new([ot[i], ot[j], it[j], it[i]])
        bm.faces.new([it[i], it[j], ib[j], ib[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    kit._box_uv(bm, (50, 210, 15))
    o = mesh_obj("Case", bm, [m["case_plastic"]])
    o.location = g2b(0, 0, CASE_CZ)
    finish(o, 30.0, 0.35, 3)
    return o


shell = case_shell()
# окно ИК-фильтра в передней стенке
cut = box("ir_cut", (16.0, 4.0, 10.0), g2b(0, 3.2, CASE_Z0 - 0.9), [m["case_plastic"]])
bmod = shell.modifiers.new("IRWindow", 'BOOLEAN')
bmod.operation = 'DIFFERENCE'
bmod.solver = 'EXACT'
bmod.object = cut
cut.hide_set(True)
cut.hide_render = True
shell.modifiers.move(len(shell.modifiers) - 1, 0)
irw = box("IRWindow", (16.4, 0.9, 10.4), g2b(0, 3.2, CASE_Z0 - 0.75), [m["ir_window"]], bevel=0.12)
layout["ir_window"] = [0.0, 3.2, CASE_Z0 - 1.2]
layout["case"] = {"in_w": IN_W, "z0": CASE_Z0, "z1": CASE_Z1, "floor": FLOOR_Y, "ceil": RIM_Y, "wall": WALL,
                  "board_w": BOARD_W, "board_l": BOARD_L, "keys": {k: list(v) for k, v in KEYS.items()}}

# стойки под плату, ребро перед батарейным отсеком
bosses = []
for (x, z) in ((-17.5, 71.5), (17.5, 71.5), (-17.5, -71.5), (17.5, -71.5), (-17.5, 0), (17.5, 0)):
    bosses.append(cylinder("boss", 1.9, -FLOOR_Y - BOARD_T, g2b(x, (FLOOR_Y - BOARD_T) / 2, z), [m["case_plastic"]], segs=24))
rib = box("rib", (IN_W, 0.8, 5.4), g2b(0, FLOOR_Y + 2.7, 76.2), [m["case_plastic"]], bevel=0.1)
for (x, z) in ((-17.5, 100), (17.5, 100)):
    bosses.append(cylinder("boss_b", 1.9, 4.0, g2b(x, FLOOR_Y + 2.0, z), [m["case_plastic"]], segs=24))
case_parts = join([shell, rib] + bosses, "Case")

# ============================================================ БАТАРЕЙКИ
use_collection("Battery")
cells = []
A_X, B_X = -5.45, 5.45
cy = FLOOR_Y + 5.25
cA = P.battery_aaa("CellA", m)[0]
cA.matrix_world = Matrix.Translation(g2b(A_X, cy, 122.0)) @ Matrix.Rotation(math.radians(-90), 4, 'X')
cB = P.battery_aaa("CellB", m)[0]
cB.matrix_world = Matrix.Translation(g2b(B_X, cy, 79.6)) @ Matrix.Rotation(math.radians(90), 4, 'X')
cells = [cA, cB]
contacts = []
pa = P.contact_plate("plateA", m)
place(pa, A_X, 76.75, rot=0, gy=FLOOR_Y)
contacts += pa
pb = P.contact_plate("plateB", m)
place(pb, B_X, 76.75, rot=0, gy=FLOOR_Y)
contacts += pb
sB = P.spring("springB", m, r0=3.3, r1=1.7, length=2.4, turns=4.0)[0]
sB.matrix_world = Matrix.Translation(g2b(B_X, cy, 77.0)) @ Matrix.Rotation(math.radians(90), 4, 'X') @ sB.matrix_world
sA = P.spring("springA", m, r0=3.3, r1=1.7, length=2.8, turns=4.0)[0]
sA.matrix_world = Matrix.Translation(g2b(A_X, cy, 124.5)) @ Matrix.Rotation(math.radians(-90), 4, 'X') @ sA.matrix_world
contacts += [sA, sB]
bridge = box("bridge", (37.2, 0.3, 7.5), g2b(0, FLOOR_Y + 3.75, 124.6), [m["nickel"]], bevel=0.08)
pB2 = P.contact_plate("plateB2", m)
place(pB2, B_X, 124.6, rot=180, gy=FLOOR_Y)
contacts += pB2 + [bridge]
# лепестки для пайки проводов (торчат над платой)
tabs = []
for x in (A_X, B_X):
    tabs.append(box("tab", (2.4, 0.3, 2.6), g2b(x, FLOOR_Y + 8.5 + 1.1, 76.75), [m["nickel"]], bevel=0.08))
    tabs.append(cylinder("tab_hole", 0.45, 0.4, g2b(x, FLOOR_Y + 8.5 + 1.6, 76.75), [m["hole"]], segs=16, axis='Y'))
contacts += tabs
layout["wire_anchor_red"] = [A_X, FLOOR_Y + 8.5 + 1.6, 76.4]
layout["wire_anchor_black"] = [B_X, FLOOR_Y + 8.5 + 1.6, 76.4]
battery = join(cells, "Batteries")
contacts_j = join(contacts, "BatteryContacts")

# чёрный провод: припаян к GND
use_collection("Wires")
TAB_Y = FLOOR_Y + 8.5 + 1.6
bw = P.wire_tube("WireBlack", [g2b(B_X, TAB_Y, 76.75), g2b(B_X, TAB_Y + 1.6, 75.9), g2b(5.9, 2.6, 73.5),
                               g2b(6.0, 0.8, 71.6), g2b(6.0, 0.62, 68.4)], m, "pvc_black", r=0.65, strip=1.6)
solder_objs.append(lathe("bat_n_blob", [(0.0, 0.07), (1.5, 0.07), (1.3, 0.35), (0.9, 0.75), (0.45, 0.95), (0.0, 1.0)],
                         [m["solder"]], segs=28, center=g2b(6.0, 0.0, 68.9)))
red_stub = P.wire_tube("WireRedStub", [g2b(A_X, TAB_Y, 76.75), g2b(A_X, TAB_Y + 1.1, 76.2), g2b(A_X, TAB_Y + 1.3, 75.6)],
                       m, "pvc_red", r=0.65, strip=0.0)
layout["wire_red_start"] = [A_X, TAB_Y + 1.3, 75.6]
layout["wire_red_free_end"] = [-13.5, 0.65, 52.0]
layout["wire_red_length"] = 30.0
layout["wire_radius"] = 0.65

# ============================================================ ДЕКОР
use_collection("Decor")
decor = []
scr, cutter = P.screw("Screw", m)
for o in scr:
    o.matrix_world = Matrix.Translation(g2b(5.8, 2.25, 36.0)) @ Matrix.Rotation(math.radians(28), 4, 'Z') @ \
        Matrix.Rotation(math.radians(-83), 4, 'Y') @ o.matrix_world
cutter.matrix_world = Matrix.Translation(g2b(5.8, 2.25, 36.0)) @ Matrix.Rotation(math.radians(28), 4, 'Z') @ \
    Matrix.Rotation(math.radians(-83), 4, 'Y') @ cutter.matrix_world
decor += scr
# брызги припоя у батарейных площадок (папа пытался паять)
import random
random.seed(7)
for i in range(11):
    x = random.uniform(-11, 2)
    z = random.uniform(64.5, 73.5)
    r = random.uniform(0.12, 0.32)
    s = lathe("splash", [(0.0, 0.0), (r, 0.0), (r * 0.95, r * 0.45), (r * 0.6, r * 0.8), (0.0, r * 0.9)], [m["solder"]], segs=16)
    s.location = g2b(x, 0.0, z)
    decor.append(s)
# волос поперёк платы
hp = []
for k in range(40):
    t = k / 39
    x = -20.5 + 41 * t
    z = 4 + 10 * t + 2.2 * math.sin(t * 5.0)
    hp.append(g2b(x, 0.07, z))
decor.append(tube("hair", hp, 0.06, [m["hair"]], sides=6, caps='round'))

# ============================================================ ЯЩИЧЕК С ЗАПЧАСТЯМИ
use_collection("Tray")
TRAY = (13.0, 52.0)
tw, tl, th = 13.0, 15.0, 3.2
tray_objs = []
tray_objs.append(box("tray_floor", (tw, tl, 0.45), g2b(TRAY[0], 0.225, TRAY[1]), [m["plastic_clear"]], bevel=0.12))
for sx in (-1, 1):
    tray_objs.append(box("tray_wx", (0.45, tl, th), g2b(TRAY[0] + sx * (tw / 2 - 0.225), th / 2, TRAY[1]), [m["plastic_clear"]], bevel=0.1))
for k in range(4):
    z = TRAY[1] - tl / 2 + 0.225 + k * (tl - 0.45) / 3
    tray_objs.append(box("tray_wz", (tw, 0.45, th if k in (0, 3) else th * 0.8), g2b(TRAY[0], (th if k in (0, 3) else th * 0.8) / 2, z),
                         [m["plastic_clear"]], bevel=0.1))
# крышка откинута назад и стоит почти вертикально
lid = box("tray_lid", (tw, tl * 0.92, 0.45), (0, 0, 0), [m["plastic_clear"]], bevel=0.12)
lid.matrix_world = Matrix.Translation(g2b(TRAY[0], th + 0.1, TRAY[1] + tl / 2 + 0.1)) @ \
    Matrix.Rotation(math.radians(-100), 4, 'X') @ Matrix.Translation((0, tl * 0.46, 0))
card = box("tray_card", (tw * 0.86, tl * 0.8, 0.12), (0, 0, 0), [m["card"]])
card.matrix_world = Matrix.Translation(g2b(TRAY[0], th + 0.1, TRAY[1] + tl / 2 + 0.1)) @ \
    Matrix.Rotation(math.radians(-100), 4, 'X') @ Matrix.Translation((0, tl * 0.46, -0.3))
tray = join(tray_objs + [lid], "Tray")
layout["tray"] = {"center": [TRAY[0], 0.0, TRAY[1]],
                  "slots": [[TRAY[0], 0.45, TRAY[1] - tl / 3], [TRAY[0], 0.45, TRAY[1]], [TRAY[0], 0.45, TRAY[1] + tl / 3]],
                  "card": [TRAY[0], th + 3.5, TRAY[1] + tl / 2 + 0.5]}

# ============================================================ КОЛЛИЗИИ
use_collection("Colliders")
cols = []


def col_box(name, size, center_g):
    o = box(name + "-convcolonly", size, g2b(*center_g), [m["collider"]])
    cols.append(o)


col_box("board", (BOARD_W, BOARD_L, BOARD_T), (0, -BOARD_T / 2, 0))
col_box("floor", (IN_W, CASE_IN_L, 1.5), (0, FLOOR_Y - 0.75, CASE_CZ))
col_box("wallL", (2.0, CASE_IN_L, 34), (-IN_W / 2 - 1.0, 9, CASE_CZ))
col_box("wallR", (2.0, CASE_IN_L, 34), (IN_W / 2 + 1.0, 9, CASE_CZ))
col_box("wallF", (IN_W, 2.0, 34), (0, 9, CASE_Z0 - 1.0))
col_box("wallB", (IN_W, 2.0, 34), (0, 9, CASE_Z1 + 1.0))
col_box("ceil", (IN_W, CASE_IN_L, 2.0), (0, RIM_Y + 1.0, CASE_CZ))
# невидимые бортики по краям платы: не упасть в боковые галереи
col_box("stopLeft", (1.0, BOARD_L + 4, 14.0), (-BOARD_W / 2 - 0.6, 6.0, 0))
col_box("stopRight", (1.0, BOARD_L + 4, 14.0), (BOARD_W / 2 + 0.6, 6.0, 0))
col_box("stopBack", (BOARD_W + 2, 1.0, 14.0), (0, 6.0, 75.6))   # не упасть в батарейный отсек
col_box("stopFront", (BOARD_W + 2, 1.0, 14.0), (0, 6.0, -75.8))
col_box("U1", (7.0, 19.4, 3.8), (7.5, 1.9, 2.0))
col_box("X1", (7.4, 3.6, 8.4), (-3.0, 4.2, 6.0))
col_box("C2", (5.0, 2.4, 6.0), (-3.0, 3.0, -7.0))
col_box("R2", (7.0, 2.6, 2.6), (10.0, 1.4, -20.0))
col_box("Q1", (5.0, 4.2, 7.6), (3.0, 3.8, -30.4))
col_box("D1", (5.9, 9.0, 6.2), (0.0, 3.1, LED_Z - 3.8))
col_box("tray", (tw, tl, th), (TRAY[0], th / 2, TRAY[1]))
col_box("tray_lid", (tw, 1.2, 14.0), (TRAY[0], 7.0, TRAY[1] + tl / 2 + 0.8))
col_box("screw", (3.2, 9.5, 4.4), (5.8, 2.2, 36.0))
c1c = cylinder("C1-convcolonly", 3.15, 11.0, g2b(-14.0, 5.5, -2.0), [m["collider"]], segs=16)
cols.append(c1c)

# ============================================================ СБОРКА
use_collection("Board")
copper_j = join(copper, "Copper")
holes_j = join(holes, "Holes")
silk_j = join(silk, "Silk")
carbon_j = join(carbon_objs, "Carbon")
solder_j = join(solder_objs, "Solder")
vbat_j = join(vbat, "TraceVBAT")
led_j = join(ledn, "TraceLED")
for k, objs in statics.items():
    join(objs, k)
join(decor, "Decor")
cutter.hide_set(True)

for o in list(bpy.context.scene.objects):
    if o.name.startswith("ir_cut") or o.name.startswith("Screw_cutter"):
        o.select_set(False)

os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
# экспорт всего, кроме вспомогательных резаков
export_objs = [o for o in bpy.context.scene.objects
               if o.type == 'MESH' and not o.name.startswith("ir_cut") and not o.name.startswith("Screw_cutter")]
# игрушечный стиль: всё, кроме спецматериалов, — на палитру-сетку
import palette
import pgkit
palette.build_texture(os.path.join(ROOT, "game", "assets", "textures", "palette.png"))
pgkit.palettize([o for o in export_objs if "convcolonly" not in o.name])
kit.export_glb(OUT_GLB, export_objs)
with open(OUT_JSON, "w", encoding="utf-8") as f:
    json.dump(layout, f, ensure_ascii=False, indent=1)
print("OK remote_level:", len(export_objs), "objects")
