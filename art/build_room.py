"""Ночная гостиная вокруг пульта (фон, обычно размыт «макро-объективом»).
Запуск: blender -b --factory-startup -P art/build_room.py -> game/assets/models/room.glb
Координаты Godot, мм: пульт в начале координат, верх платы y=0, стол y=-7.5."""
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
from kit import g2b, mat, box, cylinder, lathe, tube, fillet, mesh_obj, finish, join, use_collection, rounded_slab

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "room.glb")

kit.reset_scene()
random.seed(12)
FLOOR = -427.5
X0, X1, Z0, Z1 = -2600.0, 2600.0, -3100.0, 1900.0
CEIL = FLOOR + 2700.0

M = {k: mat(k, c, r, mt) for k, c, r, mt in [
    ("wood_floor", (0.16, 0.09, 0.05), 0.45, 0), ("wood_table", (0.30, 0.17, 0.09), 0.35, 0),
    ("wallpaper", (0.20, 0.17, 0.15), 0.9, 0), ("ceiling", (0.25, 0.25, 0.25), 0.95, 0),
    ("cabinet", (0.05, 0.045, 0.04), 0.4, 0), ("tv_bezel", (0.01, 0.01, 0.01), 0.25, 0),
    ("tv_screen", (0.0, 0.0, 0.0), 0.1, 0), ("window_frame", (0.85, 0.85, 0.83), 0.4, 0),
    ("glass", (0.9, 0.95, 1.0), 0.05, 0), ("night_sky", (0.02, 0.03, 0.08), 1.0, 0),
    ("moon", (1.0, 0.97, 0.9), 1.0, 0), ("roof_dark", (0.02, 0.025, 0.04), 0.8, 0),
    ("snow", (0.6, 0.65, 0.75), 0.9, 0), ("curtain", (0.20, 0.07, 0.06), 0.9, 0),
    ("tree_needles", (0.02, 0.12, 0.06), 0.8, 0), ("tree_trunk", (0.12, 0.07, 0.03), 0.9, 0),
    ("star_gold", (1.0, 0.8, 0.3), 0.3, 1), ("sofa_fabric", (0.12, 0.13, 0.18), 0.95, 0),
    ("blanket", (0.35, 0.12, 0.08), 0.95, 0), ("pillow", (0.7, 0.68, 0.62), 0.9, 0),
    ("kid_skin", (0.8, 0.55, 0.42), 0.6, 0), ("kid_hair", (0.25, 0.12, 0.05), 0.7, 0),
    ("plush", (0.45, 0.28, 0.14), 1.0, 0), ("lamp_shade", (1.0, 0.62, 0.3), 0.8, 0),
    ("lamp_metal", (0.7, 0.55, 0.3), 0.3, 1), ("rug", (0.22, 0.17, 0.22), 1.0, 0),
    ("picture_frame", (0.08, 0.06, 0.05), 0.5, 0), ("picture", (0.2, 0.25, 0.3), 0.7, 0),
    ("case_plastic", (0.035, 0.035, 0.04), 0.6, 0), ("rubber_keys", (0.35, 0.36, 0.38), 0.55, 0),
    ("screwdriver_handle", (0.7, 0.15, 0.02), 0.2, 0), ("steel", (0.62, 0.63, 0.66), 0.28, 1),
    ("hole", (0.02, 0.02, 0.02), 0.6, 0), ("garland_wire", (0.02, 0.05, 0.02), 0.5, 0),
    ("skirting", (0.8, 0.78, 0.74), 0.5, 0), ("mug", (0.85, 0.82, 0.78), 0.3, 0), ("tea", (0.2, 0.08, 0.02), 0.1, 0),
]}
BULBS = ["bulb_red", "bulb_yellow", "bulb_blue", "bulb_green", "bulb_pink", "bulb_warm"]
for b in BULBS:
    M[b] = mat(b, (1, 1, 1), 0.3, 0)
ORN = ["ornament_red", "ornament_gold", "ornament_blue"]
for o in ORN:
    M[o] = mat(o, (0.6, 0.1, 0.1), 0.15, 1)


def G(x, y, z):
    return g2b(x, y, z)


def bx(name, size_g, center_g, m, bevel=0.0):
    """Коробка в координатах Godot (size: x, y(вверх), z)."""
    return box(name, (size_g[0], size_g[2], size_g[1]), G(*center_g), [M[m]], bevel=bevel, segs=3)


use_collection("Room")
objs = []
# --- пол, стены, потолок
objs.append(bx("floor", (X1 - X0, 20, Z1 - Z0), ((X0 + X1) / 2, FLOOR - 10, (Z0 + Z1) / 2), "wood_floor"))
objs.append(bx("ceiling", (X1 - X0, 20, Z1 - Z0), ((X0 + X1) / 2, CEIL + 10, (Z0 + Z1) / 2), "ceiling"))
H = CEIL - FLOOR
WX0, WX1, WY0, WY1 = 900.0, 2100.0, FLOOR + 680.0, FLOOR + 2330.0
# дальняя стена с проёмом окна
objs.append(bx("wallF_a", (WX0 - X0, H, 40), ((X0 + WX0) / 2, FLOOR + H / 2, Z0 - 20), "wallpaper"))
objs.append(bx("wallF_b", (X1 - WX1, H, 40), ((WX1 + X1) / 2, FLOOR + H / 2, Z0 - 20), "wallpaper"))
objs.append(bx("wallF_c", (WX1 - WX0, WY0 - FLOOR, 40), ((WX0 + WX1) / 2, (FLOOR + WY0) / 2, Z0 - 20), "wallpaper"))
objs.append(bx("wallF_d", (WX1 - WX0, CEIL - WY1, 40), ((WX0 + WX1) / 2, (WY1 + CEIL) / 2, Z0 - 20), "wallpaper"))
objs.append(bx("wallL", (40, H, Z1 - Z0), (X0 - 20, FLOOR + H / 2, (Z0 + Z1) / 2), "wallpaper"))
objs.append(bx("wallR", (40, H, Z1 - Z0), (X1 + 20, FLOOR + H / 2, (Z0 + Z1) / 2), "wallpaper"))
objs.append(bx("wallB", (X1 - X0, H, 40), ((X0 + X1) / 2, FLOOR + H / 2, Z1 + 20), "wallpaper"))
for (sx, sz, cx, cz) in ((X1 - X0, 18, 0, Z0 + 9), (18, Z1 - Z0, X0 + 9, (Z0 + Z1) / 2), (18, Z1 - Z0, X1 - 9, (Z0 + Z1) / 2)):
    objs.append(bx("skirting", (sx, 90, sz), (cx, FLOOR + 45, cz), "skirting", bevel=3))
objs.append(bx("rug", (2600, 8, 1800), (200, FLOOR + 4, 200), "rug", bevel=3))

# --- журнальный столик (пульт лежит на нём)
TABLE_TOP = -7.5
objs.append(bx("table_top", (1100, 32, 600), (200, TABLE_TOP - 16, 60), "wood_table", bevel=6))
for sx in (-1, 1):
    for sz in (-1, 1):
        objs.append(bx("table_leg", (55, TABLE_TOP - 32 - FLOOR, 55), (200 + sx * 480, (TABLE_TOP - 32 + FLOOR) / 2, 60 + sz * 230),
                       "wood_table", bevel=4))
objs.append(bx("table_shelf", (1000, 20, 500), (200, FLOOR + 120, 60), "wood_table", bevel=4))
# кружка с чаем (папа пил, пока чинил)
mug = lathe("mug", [(0, 0), (40, 0), (42, 4), (43, 95), (40, 95), (39, 8), (0, 8)], [M["mug"]], segs=48)
mug.location = G(330, TABLE_TOP, -60)
objs.append(mug)
tea = cylinder("tea", 39.5, 2, G(330, TABLE_TOP + 80, -60), [M["tea"]], segs=40)
objs.append(tea)
handle = tube("mug_handle", [G(372, TABLE_TOP + 75, -60), G(395, TABLE_TOP + 70, -60), G(398, TABLE_TOP + 30, -60),
                             G(372, TABLE_TOP + 22, -60)], 6, [M["mug"]], sides=12)
objs.append(handle)

# --- снятая крышка пульта, резиновая клавиатура и отвёртка рядом
cover = rounded_slab("cover", 46.8, 207.8, 0, 9.0, [M["case_plastic"]], corner=5.3, bevel=1.5)
cover.matrix_world = Matrix.Translation(G(78, TABLE_TOP, 30)) @ Matrix.Rotation(math.radians(9), 4, 'Z')
objs.append(cover)
for i in range(12):
    cx = 66 + (i % 3) * 12
    cz = -20 + (i // 3) * 22
    objs.append(cylinder("cover_hole", 3.6, 0.4, G(cx + (cz - 30) * 0.16, TABLE_TOP + 9.05, cz), [M["hole"]], segs=20))
mat_k = rounded_slab("keymat", 40, 150, 0, 1.2, [M["rubber_keys"]], corner=4, bevel=0.4)
mat_k.matrix_world = Matrix.Translation(G(-62, TABLE_TOP, 60)) @ Matrix.Rotation(math.radians(-14), 4, 'Z')
objs.append(mat_k)
for i in range(12):
    lx = -12 + (i % 3) * 12
    lz = -40 + (i // 3) * 22
    p = Matrix.Rotation(math.radians(-14), 4, 'Z') @ Vector((lx, -lz, 0))
    d = lathe("key_dome", [(0, 0), (4.0, 0), (3.6, 2.2), (3.0, 3.2), (0, 3.3)], [M["rubber_keys"]], segs=24)
    d.location = G(-62 + p.x, TABLE_TOP + 1.2, 60 - p.y)
    objs.append(d)
# отвёртка
sd_dir = Vector((math.cos(math.radians(160)), math.sin(math.radians(160)), 0))
sd_base = G(-70, TABLE_TOP + 14, -150)
hd = lathe("sd_handle", [(0, 0), (11, 0), (14, 6), (14.5, 70), (13, 95), (9, 100), (0, 101)], [M["screwdriver_handle"]], segs=40)
rot = Matrix.Rotation(math.radians(90), 4, 'Y')
hd.matrix_world = Matrix.Translation(sd_base) @ Matrix.Rotation(math.radians(160), 4, 'Z') @ rot
objs.append(hd)
sh = cylinder("sd_shaft", 3.0, 110, (0, 0, 0), [M["steel"]], segs=20)
sh.matrix_world = Matrix.Translation(sd_base) @ Matrix.Rotation(math.radians(160), 4, 'Z') @ rot @ Matrix.Translation((0, 0, -55))
objs.append(sh)

# --- ТВ-тумба и телевизор
TV_X, TV_Z = -200.0, -2880.0
objs.append(bx("cabinet", (1800, 430, 420), (TV_X, FLOOR + 215, TV_Z), "cabinet", bevel=6))
for sx in (-1, 1):
    objs.append(bx("tv_foot", (60, 70, 260), (TV_X + sx * 560, FLOOR + 430 + 35, TV_Z), "tv_bezel", bevel=4))
TV_W, TV_H = 1440.0, 810.0
TV_CY = FLOOR + 430 + 70 + 20 + TV_H / 2
objs.append(bx("tv_body", (TV_W + 24, TV_H + 24, 40), (TV_X, TV_CY, TV_Z - 10), "tv_bezel", bevel=4))
objs.append(bx("tv_screen", (TV_W, TV_H, 2), (TV_X, TV_CY, TV_Z + 11), "tv_screen"))
objs.append(cylinder("tv_led", 4, 3, G(TV_X + TV_W / 2 - 40, TV_CY - TV_H / 2 - 4, TV_Z + 11), [M["bulb_red"]], segs=12, axis='Y'))

# --- окно: рама, стекло, ночь за окном
objs.append(bx("sill", (WX1 - WX0 + 160, 30, 260), ((WX0 + WX1) / 2, WY0 - 15, Z0 + 90), "window_frame", bevel=4))
fw = 60.0
for (sx, sy, cx, cy) in ((WX1 - WX0, fw, (WX0 + WX1) / 2, WY0 + fw / 2), (WX1 - WX0, fw, (WX0 + WX1) / 2, WY1 - fw / 2),
                         (fw, WY1 - WY0, WX0 + fw / 2, (WY0 + WY1) / 2), (fw, WY1 - WY0, WX1 - fw / 2, (WY0 + WY1) / 2),
                         (fw * 0.8, WY1 - WY0, (WX0 + WX1) / 2, (WY0 + WY1) / 2),
                         (WX1 - WX0, fw * 0.8, (WX0 + WX1) / 2, WY0 + (WY1 - WY0) * 0.68)):
    objs.append(bx("frame", (sx, sy, 70), (cx, cy, Z0 - 20), "window_frame", bevel=5))
objs.append(bx("glass", (WX1 - WX0, WY1 - WY0, 6), ((WX0 + WX1) / 2, (WY0 + WY1) / 2, Z0 - 30), "glass"))
objs.append(bx("sky", (9000, 5000, 20), (1500, 1200, -6500), "night_sky"))
moon_b = bmesh.new()
bmesh.ops.create_uvsphere(moon_b, u_segments=32, v_segments=16, radius=160)
moon = mesh_obj("moon", moon_b, [M["moon"]])
moon.location = G(2200, 2300, -6300)
objs.append(moon)
# крыши соседних домов со снегом
x = -1500
while x < 5000:
    w = random.uniform(500, 1100)
    h = random.uniform(300, 1300)
    zz = random.uniform(-5600, -4800)
    objs.append(bx("house", (w, h, 400), (x + w / 2, FLOOR - 300 + h / 2, zz), "roof_dark"))
    objs.append(bx("roof_snow", (w + 30, 40, 430), (x + w / 2, FLOOR - 300 + h + 20, zz), "snow"))
    if random.random() < 0.7:
        for k in range(random.randint(1, 4)):
            wy = FLOOR - 300 + random.uniform(0.3, 0.85) * h
            wxp = x + random.uniform(0.15, 0.85) * w
            objs.append(bx("house_window", (70, 90, 10), (wxp, wy, zz + 205), random.choice(["bulb_warm", "bulb_yellow"])))
    x += w + random.uniform(60, 400)
# шторы со складками
for (xa, xb) in ((WX0 - 330, WX0 + 60), (WX1 - 60, WX1 + 330)):
    bm = bmesh.new()
    cols, rows = 40, 2
    top_y, bot_y = CEIL - 120, FLOOR + 60
    verts = []
    for r in range(rows):
        yy = top_y if r == 0 else bot_y
        row = []
        for c in range(cols + 1):
            t = c / cols
            xx = xa + (xb - xa) * t
            zz = Z0 + 120 + math.sin(t * math.pi * 9) * 28
            row.append(bm.verts.new(G(xx, yy, zz)))
        verts.append(row)
    for c in range(cols):
        bm.faces.new([verts[0][c], verts[0][c + 1], verts[1][c + 1], verts[1][c]])
    cur = mesh_obj("curtain", bm, [M["curtain"]])
    finish(cur, None)
    sol = cur.modifiers.new("Solid", 'SOLIDIFY')
    sol.thickness = 6
    objs.append(cur)
objs.append(tube("curtain_rod", [G(WX0 - 400, CEIL - 110, Z0 + 120), G(WX1 + 400, CEIL - 110, Z0 + 120)], 14, [M["lamp_metal"]], sides=16))

# --- гирлянда на окне (огоньки — для красивого боке)
garland = []
wire_pts = []
N = 64
for i in range(N + 1):
    t = i / N
    xx = WX0 - 120 + (WX1 - WX0 + 240) * t
    yy = WY1 + 20 - abs(math.sin(t * math.pi * 3)) * 140
    wire_pts.append(G(xx, yy, Z0 + 70))
objs.append(tube("garland_wire", wire_pts, 2.5, [M["garland_wire"]], sides=8))
for i in range(1, N, 2):
    p = wire_pts[i]
    b = bmesh.new()
    bmesh.ops.create_uvsphere(b, u_segments=12, v_segments=8, radius=10)
    for v in b.verts:
        v.co.z *= 1.5
    o = mesh_obj("bulb", b, [M[BULBS[(i // 2) % 5]]])
    o.location = p - Vector((0, 0, 14))
    objs.append(o)

# --- ёлка с огоньками и шарами
TREE = (-1850.0, -2400.0)
objs.append(bx("tree_pot", (380, 330, 380), (TREE[0], FLOOR + 165, TREE[1]), "picture_frame", bevel=10))
objs.append(cylinder("tree_trunk", 45, 600, G(TREE[0], FLOOR + 450, TREE[1]), [M["tree_trunk"]], segs=16))
layers = 7
for k in range(layers):
    t = k / layers
    r0 = 700 * (1 - t) + 90
    y0 = FLOOR + 380 + k * 230
    cone = lathe("tree_layer", [(0, 0), (r0, 0), (r0 * 0.94, 30), (r0 * 0.25, 420), (0, 470)], [M["tree_needles"]], segs=40)
    cone.location = G(TREE[0], y0, TREE[1])
    cone.rotation_euler = (0, 0, random.random() * 6.28)
    objs.append(cone)
star = lathe("tree_star", [(0, 0), (55, 40), (0, 120)], [M["star_gold"]], segs=5)
star.location = G(TREE[0], FLOOR + 380 + 7 * 230 + 120, TREE[1])
objs.append(star)
for i in range(110):
    h = random.random() ** 0.85
    y = FLOOR + 400 + h * 1550
    r = (700 * (1 - h) + 90) * random.uniform(0.75, 0.95)
    a = random.random() * math.tau
    b = bmesh.new()
    rad = 13 if i % 3 else 30
    bmesh.ops.create_uvsphere(b, u_segments=12, v_segments=8, radius=rad)
    mname = BULBS[i % 6] if i % 3 else ORN[i % 3]
    o = mesh_obj("tree_bulb", b, [M[mname]])
    o.location = G(TREE[0] + math.cos(a) * r, y, TREE[1] + math.sin(a) * r)
    objs.append(o)

# --- диван со спящим малышом (сзади, +Z)
SOFA_Z = 1350.0
objs.append(bx("sofa_base", (2300, 300, 900), (0, FLOOR + 150 + 60, SOFA_Z), "sofa_fabric", bevel=40))
for i in range(3):
    objs.append(bx("sofa_seat", (740, 160, 820), (-760 + i * 760, FLOOR + 360 + 80, SOFA_Z - 20), "sofa_fabric", bevel=55))
objs.append(bx("sofa_back", (2300, 520, 260), (0, FLOOR + 560, SOFA_Z + 370), "sofa_fabric", bevel=70))
for sx in (-1, 1):
    objs.append(bx("sofa_arm", (220, 380, 900), (sx * 1200, FLOOR + 400, SOFA_Z), "sofa_fabric", bevel=70))
b = bmesh.new()
bmesh.ops.create_uvsphere(b, u_segments=32, v_segments=16, radius=1.0)
for v in b.verts:
    v.co = Vector((v.co.x * 620, v.co.y * 260, v.co.z * 150 * (1 if v.co.z > 0 else 0.4)))
blanket = mesh_obj("blanket", b, [M["blanket"]])
blanket.location = G(120, FLOOR + 520, SOFA_Z - 40)
finish(blanket, None)
objs.append(blanket)
objs.append(bx("pillow", (420, 120, 300), (-830, FLOOR + 560, SOFA_Z + 40), "pillow", bevel=55))
b = bmesh.new()
bmesh.ops.create_uvsphere(b, u_segments=32, v_segments=16, radius=95)
head = mesh_obj("kid_head", b, [M["kid_skin"]])
head.location = G(-700, FLOOR + 700, SOFA_Z + 20)
finish(head, None)
objs.append(head)
b = bmesh.new()
bmesh.ops.create_uvsphere(b, u_segments=32, v_segments=16, radius=101)
for v in b.verts:
    if v.co.x > 30:
        v.co.x = 30 + (v.co.x - 30) * 0.3
hair = mesh_obj("kid_hair", b, [M["kid_hair"]])
hair.location = G(-712, FLOOR + 708, SOFA_Z + 25)
finish(hair, None)
objs.append(hair)
for (dx, dy, dz, r) in ((-420, 640, -170, 85), (-420, 750, -170, 62), (-470, 790, -170, 22), (-370, 790, -170, 22)):
    b = bmesh.new()
    bmesh.ops.create_uvsphere(b, u_segments=20, v_segments=12, radius=r)
    o = mesh_obj("plush", b, [M["plush"]])
    o.location = G(dx, FLOOR + dy, SOFA_Z + dz)
    finish(o, None)
    objs.append(o)

# --- торшер
LAMP = (-2150.0, 1250.0)
objs.append(cylinder("lamp_base", 160, 25, G(LAMP[0], FLOOR + 12, LAMP[1]), [M["lamp_metal"]], segs=32))
objs.append(cylinder("lamp_pole", 12, 1300, G(LAMP[0], FLOOR + 650, LAMP[1]), [M["lamp_metal"]], segs=16))
shade = lathe("lamp_shade", [(220, 0), (150, 300)], [M["lamp_shade"]], segs=48)
shade.location = G(LAMP[0], FLOOR + 1180, LAMP[1])
sol = shade.modifiers.new("Solid", 'SOLIDIFY')
sol.thickness = 4
objs.append(shade)

# --- картины на левой стене
for (z, w, h) in ((-1500, 500, 650), (-700, 420, 420)):
    objs.append(bx("frame", (30, h, w), (X0 + 15, FLOOR + 1500, z), "picture_frame", bevel=5))
    objs.append(bx("picture", (34, h - 70, w - 70), (X0 + 15, FLOOR + 1500, z), "picture"))

join(objs, "Room")
kit.export_glb(OUT, [o for o in bpy.context.scene.objects if o.type == 'MESH'])
layout_room = {"tv": [TV_X, TV_CY, TV_Z + 12], "tv_size": [TV_W, TV_H], "window": [(WX0 + WX1) / 2, (WY0 + WY1) / 2, Z0],
               "lamp": [LAMP[0], FLOOR + 1300, LAMP[1]], "tree": [TREE[0], FLOOR + 1000, TREE[1]]}
import json
with open(os.path.join(ROOT, "game", "data", "room.json"), "w") as f:
    json.dump(layout_room, f, indent=1)
print("OK room")
