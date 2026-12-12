"""Герой — Кроха-бесёнок (по 1-му референсу): чиби, голова с волосами ≈ 45 % роста,
волосы-пламя, рожки, острые уши с золотыми серьгами, красная бандана, рубашка-жилетка,
пояс с ромбом, оранжевые напульсники, бриджи, сапоги с отворотами, хвост с пикой.
Стиль — палитра-сетка (art/palette.py): каждая деталь сама по себе тёмная снизу и светлая сверху.

Иерархия для процедурной анимации (game/scripts/hero/hero_animator.gd):
  HeroModel / Body / { Head / {EyeL, EyeR, BrowL, BrowR, Mouth / {MouthSmile, MouthLaugh, MouthO}},
                       ArmL / ForearmL / HandL,  ArmR / ForearmR / HandR / {IronHand, IronTip},
                       Tail, IronHolster, CarryAnchor }
  HeroModel / LegL / ShinL,  LegR / ShinR
Строим в координатах Godot (y вверх, лицо смотрит в +Z).
Запуск: blender -b --factory-startup -P art/build_imp.py -> game/assets/models/hero.glb
"""
import sys
import os
import math

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
import bmesh
from mathutils import Vector, Matrix
import kit
from kit import g2b, mat, lathe, tube, mesh_obj, finish, join, empty, rounded_slab, use_collection, box
import palette
import pgkit
from pgkit import S

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "hero.glb")
TAU = math.tau
kit.reset_scene()
use_collection("Hero")

# ---------------------------------------------------------------- материалы
M_EYE = mat("hero_eye", (0.12, 0.05, 0.03), 0.15)
M_HL = mat("hero_eye_hl", (1, 1, 1), 0.1)
M_MOUTH = mat("hero_mouth", (0.35, 0.05, 0.08), 0.5)
M_TONGUE = mat("hero_tongue", (0.95, 0.4, 0.45), 0.4)
M_TIP = mat("iron_tip", (0.95, 0.5, 0.2), 0.3, 1)
SKIN_HEAD = S("skin", 0.5, 1.0)
SKIN = S("skin", 0.35, 1.0)
SKIN_IN = S("skin", 0.05, 0.45)
HAIR_CAP = S("hair_red", 0.05, 0.62)
BROW = S("hair_red", 0.12, 0.5)
HORN = S("horn", 0.05, 1.0)
BANDANA = S("red", 0.3, 0.95)
SHIRT = S("shirt", 0.25, 1.0)
VEST = S("brown", 0.3, 1.0)
TRIM = S("orange", 0.35, 1.0)
BELT = S("brown", 0.0, 0.5)
GOLD = S("gold", 0.35, 1.0)
PANTS = S("brown", 0.1, 0.72)
PANTS_CUFF = S("brown", 0.35, 0.95)
BOOT = S("brown", 0.05, 0.85)
SOLE = S("navy", 0.1, 0.7)
CUFF = S("orange", 0.25, 1.0)
TAIL = S("red", 0.2, 0.95)
CHEEK = S("orange", 0.55, 1.0)
FANG = S("white", 0.65, 1.0)
IRON_H = S("blue", 0.2, 1.0)
IRON_S = S("metal", 0.3, 1.0)
POUCH = S("brown", 0.15, 0.8)
PG = pgkit.pg_material()


def H(x, y, z):
    return g2b(x, y, z)


def par(child, p):
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = p
    child.matrix_world = mw


def ell(name, radii, center, m, segs=32, rings=18, rot=None):
    """Эллипсоид: radii = (x, y вверх, z вперёд) в Godot."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * radii[0], v.co.y * radii[2], v.co.z * radii[1]))
    o = mesh_obj(name, bm, [m])
    o.matrix_world = Matrix.Translation(H(*center)) @ (rot or Matrix.Identity(4))
    finish(o, None)
    return o


def tb(name, pts_g, r, m, sides=16, caps='round', radius_fn=None):
    return tube(name, [H(*p) for p in pts_g], r, [m], sides=sides, caps=caps, radius_fn=radius_fn)


def curve(ctrl, n=8):
    """Гладкая кривая Катмулла–Рома через контрольные точки (Godot)."""
    P = [Vector(ctrl[0])] + [Vector(c) for c in ctrl] + [Vector(ctrl[-1])]
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(Vector(ctrl[-1]))
    return [tuple(v) for v in out]


def ring_pts(cx, cy, cz, rx, rz, n=28, tilt=0.0):
    """Кольцо в горизонтальной плоскости (Godot), tilt — подъём к затылку."""
    return [(cx + math.sin(TAU * k / n) * rx, cy + tilt * (1 - math.cos(TAU * k / n)) * 0.5,
             cz + math.cos(TAU * k / n) * rz) for k in range(n + 1)]


def along_gradient(o, strip, lo, hi):
    """UV трубы: v — расстояние вдоль неё -> градиент полосы от основания к кончику; материал «pg»."""
    me = o.data
    uv = me.uv_layers.active
    vmax = max((d.uv[1] for d in uv.data), default=1.0) or 1.0
    uu = palette.u(strip)
    for d in uv.data:
        d.uv = (uu, lo + (hi - lo) * min(1.0, d.uv[1] / vmax))
    me.materials.clear()
    me.materials.append(PG)
    for p in me.polygons:
        p.material_index = 0
    return o


def grid_mesh(name, rows, m, wrap=False, inside=None, pole=None):
    """Поверхность из рядов точек (Godot): квады между соседними рядами.
    wrap — ряды замкнуты; inside — точка внутри (нормали наружу); pole — точка-макушка перед 1-м рядом."""
    bm = bmesh.new()
    vr = [[bm.verts.new(H(*q)) for q in row] for row in rows]
    for j in range(len(vr) - 1):
        a, b = vr[j], vr[j + 1]
        n = len(a)
        for i in range(n if wrap else n - 1):
            i2 = (i + 1) % n
            bm.faces.new([a[i], a[i2], b[i2], b[i]])
    if pole is not None:
        pv = bm.verts.new(H(*pole))
        a = vr[0]
        for i in range(len(a) if wrap else len(a) - 1):
            bm.faces.new([pv, a[i], a[(i + 1) % len(a)]])
    bm.normal_update()
    if inside is not None:
        c = H(*inside)
        for f in bm.faces:
            if f.normal.dot(f.calc_center_median() - c) < 0:
                f.normal_flip()
    bm.normal_update()
    o = mesh_obj(name, bm, [m])
    finish(o, None)
    return o


def squash_y(o, k, about=None):
    """Сплющить по глубине Godot (ось Y Блендера) вокруг средней линии."""
    me = o.data
    ys = [v.co.y for v in me.vertices]
    c = sum(ys) / len(ys) if about is None else about
    for v in me.vertices:
        v.co.y = c + (v.co.y - c) * k
    return o


# ================================================================== ноги
LEG_X, HIP_Y, KNEE_Y = 0.17, 0.72, 0.44
legs = {}
for side, s in (("L", 1), ("R", -1)):
    x = s * LEG_X
    kx = x * 1.04
    thigh = [tb("pants", curve([(x, HIP_Y + 0.06, 0.0), (x * 1.03, 0.6, 0.0), (kx, KNEE_Y + 0.02, 0.0)], 4),
                0.16, PANTS, 20, caps='round', radius_fn=lambda i, n: 0.152 + 0.024 * (i / (n - 1)) ** 1.5)]
    thigh.append(tb("pants_cuff", ring_pts(kx, KNEE_Y + 0.02, 0.0, 0.178, 0.178), 0.035, PANTS_CUFF, 10, caps=None))
    shin = []
    shin.append(tb("boot_shaft", [(kx, KNEE_Y - 0.01, 0.0), (kx, 0.14, 0.01)], 0.13, BOOT, 18, caps='flat'))
    cuff = lathe("boot_cuff", [(0.128, 0.0), (0.172, 0.005), (0.19, 0.045), (0.185, 0.1), (0.15, 0.115), (0.128, 0.11)],
                 [CUFF], segs=28)
    cuff.location = H(kx, 0.29, 0.0)
    shin.append(cuff)
    shin.append(ell("boot_foot", (0.165, 0.14, 0.255), (kx, 0.135, 0.075), BOOT, 28, 16))
    shin.append(ell("boot_toe", (0.14, 0.09, 0.1), (kx, 0.13, 0.25), BOOT, 20, 12))
    sole = rounded_slab("sole", 0.34, 0.58, 0.0, 0.065, [SOLE], corner=0.15, steps=6, bevel=0.015)
    sole.location = H(kx, 0.0, 0.08)
    shin.append(sole)
    legs[side] = (thigh, shin, (x, HIP_Y, 0.0), (kx, KNEE_Y, 0.0))

# ================================================================== туловище
Z_FLAT = 0.86
body = []
body.append(ell("hips", (0.285, 0.15, 0.235), (0, 0.775, -0.01), PANTS, 32, 16))
TORSO = [(0.0, 0.74), (0.262, 0.76), (0.285, 0.86), (0.29, 0.97), (0.278, 1.07), (0.24, 1.16), (0.17, 1.225),
         (0.1, 1.26), (0.0, 1.275)]


def torso_r(y):
    for (r0, y0), (r1, y1) in zip(TORSO, TORSO[1:]):
        if y0 <= y <= y1:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return 0.0


shirt = lathe("shirt", TORSO, [SHIRT], segs=40)
squash_y(shirt, Z_FLAT, about=0.0)
body.append(shirt)

# жилетка: оболочка поверх рубашки, спереди вырез «V»
def vest_half(y):
    return 0.18 + 0.55 * (y - 0.82) / 0.39     # полуугол выреза, шире к вороту


rows = []
for k in range(15):
    y = 0.82 + 0.39 * k / 14
    r, hf = torso_r(y) + 0.028, vest_half(y)
    rows.append([(r * math.sin(a), y, r * math.cos(a) * Z_FLAT)
                 for a in (hf + (TAU - 2 * hf) * i / 40 for i in range(41))])
vest = grid_mesh("vest", rows, VEST, inside=(0, 1.0, 0))
sol = vest.modifiers.new("solid", 'SOLIDIFY')
sol.thickness = 0.03
sol.offset = 1.0
body.append(vest)
# оранжевая окантовка по краям выреза и по подолу
for s in (1, -1):
    pts = []
    for k in range(9):
        y = 0.82 + 0.39 * k / 8
        half = vest_half(y)
        r = torso_r(y) + 0.045
        pts.append((s * r * math.sin(half), y, r * math.cos(half) * Z_FLAT))
    body.append(tb("trim", pts, 0.022, TRIM, 8))
hem = []
for k in range(33):
    a = 0.18 + (TAU - 0.36) * k / 32
    r = torso_r(0.82) + 0.045
    hem.append((r * math.sin(a), 0.82, r * math.cos(a) * Z_FLAT))
body.append(tb("hem", hem, 0.022, TRIM, 8))
# воротник рубашки и шея
body.append(tb("collar", ring_pts(0, 1.235, 0.0, 0.125, 0.112), 0.03, SHIRT, 10, caps=None))
body.append(tb("neck", [(0, 1.2, 0.0), (0, 1.34, 0.0)], 0.085, SKIN, 14, caps='flat'))
# пояс с золотым ромбом
body.append(tb("belt", ring_pts(0, 0.8, -0.005, 0.3, 0.3 * Z_FLAT + 0.01), 0.032, BELT, 10, caps=None))
bk = box("buckle", (0.12, 0.04, 0.12), H(0, 0.8, 0.3 * Z_FLAT + 0.035), [GOLD], bevel=0.02, segs=2)
bk.rotation_euler = (0, math.radians(45), 0)
body.append(bk)
body.append(ell("buckle_gem", (0.03, 0.03, 0.015), (0, 0.8, 0.3 * Z_FLAT + 0.06), CHEEK, 12, 8))
# сумочка с паяльником на поясе сзади справа
pouch = rounded_slab("pouch", 0.16, 0.09, -0.1, 0.08, [POUCH], corner=0.03, steps=4, bevel=0.01)
pouch.matrix_world = Matrix.Translation(H(-0.24, 0.8, -0.17)) @ Matrix.Rotation(math.radians(-40), 4, 'Z')
holster = [pouch, tb("holster_handle", [(-0.25, 0.86, -0.18), (-0.27, 1.0, -0.22)], 0.04, IRON_H, 12)]

# хвост с пикой (отдельный узел — виляет)
TAIL_BASE = (0.0, 0.8, -0.2)
tail_pts = curve([TAIL_BASE, (0.0, 0.7, -0.38), (0.06, 0.7, -0.58), (0.12, 0.86, -0.72), (0.15, 1.05, -0.75)], 6)
tail = [tb("tail", tail_pts, 0.035, TAIL, 10, radius_fn=lambda i, n: 0.038 - 0.012 * i / (n - 1))]
spade = lathe("spade", [(0.0, 0.0), (0.06, 0.02), (0.1, 0.07), (0.09, 0.12), (0.05, 0.17), (0.0, 0.24)], [TAIL], segs=16)
squash_y(spade, 0.35, about=0.0)
tip_dir = (Vector(tail_pts[-1]) - Vector(tail_pts[-3])).normalized()
q = Vector((0, 0, 1)).rotation_difference((H(*tip_dir) - H(0, 0, 0)).normalized())
spade.matrix_world = Matrix.Translation(H(*tail_pts[-1])) @ q.to_matrix().to_4x4() @ Matrix.Translation((0, 0, -0.05))
tail.append(spade)

# ================================================================== руки
arms = {}
for side, s in (("L", 1), ("R", -1)):
    SH = (s * 0.31, 1.13, 0.0)
    EL = (s * 0.37, 0.89, 0.0)
    WR = (s * 0.39, 0.7, 0.01)
    upper = [ell("sleeve", (0.125, 0.13, 0.12), (s * 0.34, 1.08, 0.0), SHIRT, 24, 14),
             tb("sleeve_rim", ring_pts(s * 0.355, 0.985, 0.0, 0.09, 0.088), 0.028, SHIRT, 8, caps=None),
             tb("upper_arm", [(s * 0.35, 1.02, 0.0), EL], 0.058, SKIN, 12)]
    fore = [ell("elbow", (0.062, 0.062, 0.062), EL, SKIN, 14, 10),
            tb("forearm", [EL, (s * 0.385, 0.745, 0.005)], 0.056, SKIN, 12)]
    band = lathe("wristband", [(0.06, 0.0), (0.078, 0.004), (0.084, 0.03), (0.08, 0.07), (0.062, 0.075)], [CUFF], segs=20)
    band.location = H(s * 0.385, 0.69, 0.006)
    fore.append(band)
    hand = [ell("palm", (0.07, 0.08, 0.062), (s * 0.395, 0.625, 0.016), SKIN, 18, 12),
            ell("fingers", (0.064, 0.045, 0.056), (s * 0.4, 0.56, 0.02), SKIN, 16, 10),
            ell("thumb", (0.03, 0.048, 0.03), (s * 0.355, 0.64, 0.065), SKIN, 12, 8,
                rot=Matrix.Rotation(math.radians(-25 * s), 4, 'Y'))]
    arms[side] = (upper, fore, hand, SH, EL, WR)

# паяльник в правой руке (виден только при пайке)
iron = [lathe("iron_handle", [(0, 0), (0.045, 0), (0.055, 0.04), (0.052, 0.26), (0.04, 0.3), (0, 0.31)], [IRON_H], segs=16),
        lathe("iron_shaft", [(0, 0.3), (0.02, 0.3), (0.018, 0.52), (0, 0.52)], [IRON_S], segs=12),
        lathe("iron_tip_m", [(0, 0.52), (0.016, 0.52), (0.01, 0.58), (0.003, 0.61), (0, 0.615)], [M_TIP], segs=12)]
IRON_O, IRON_D = Vector((-0.4, 0.6, 0.05)), Vector((0.05, -0.35, 1.0)).normalized()
q = Vector((0, 0, 1)).rotation_difference((H(*IRON_D) - H(0, 0, 0)).normalized())
for o in iron:
    o.matrix_world = Matrix.Translation(H(*IRON_O)) @ q.to_matrix().to_4x4()
iron_tip_point = IRON_O + IRON_D * 0.615

# ================================================================== голова
HC = Vector((0.0, 1.7, 0.02))
HR = (0.47, 0.44, 0.43)


def head_mesh():
    """Голова: эллипсоид, щёки шире книзу (чиби), затылок чуть больше."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=28, radius=1.0)
    for v in bm.verts:
        x, yb, z = v.co.x, v.co.y, v.co.z      # Блендер: y — назад/вперёд, z — вверх
        fwd = -yb
        k = 1.0 + 0.07 * max(0.0, -z) * (0.6 + 0.4 * max(0.0, fwd))   # щёки
        kb = 1.0 + 0.05 * max(0.0, -fwd) * max(0.0, z + 0.3)           # затылок
        v.co = Vector((x * HR[0] * k, yb * HR[2] * kb, z * HR[1]))
    o = mesh_obj("head", bm, [SKIN_HEAD])
    o.location = H(*HC)
    finish(o, None)
    return o


def surf_z(x, y):
    dx, dy = x / HR[0], (y - HC.y) / HR[1]
    return HC.z + HR[2] * math.sqrt(max(0.0, 1.0 - dx * dx - dy * dy))


head = [head_mesh()]
# нос и метки на щеках
head.append(ell("nose", (0.035, 0.028, 0.03), (0, 1.61, surf_z(0, 1.61) + 0.005), SKIN_HEAD, 14, 8))
for s in (1, -1):
    for k in range(2):
        cx, cy = s * (0.27 + k * 0.045), 1.57 - k * 0.01
        a, b = Vector((cx - s * 0.02, cy + 0.025, 0)), Vector((cx + s * 0.02, cy - 0.025, 0))
        pts = [(p.x, p.y, surf_z(p.x, p.y) + 0.004) for p in (a, b)]
        head.append(tb("cheek", pts, 0.013, CHEEK, 8))
# уши: длинные, острые, в стороны и чуть вверх; золотые кольца-серьги
for s in (1, -1):
    ctrl = [(s * 0.4, 1.66, -0.03), (s * 0.56, 1.71, -0.06), (s * 0.7, 1.79, -0.09), (s * 0.8, 1.88, -0.11)]
    ear = tb("ear", curve(ctrl, 4), 0.1, SKIN_HEAD, 14,
             radius_fn=lambda i, n: 0.105 * (1.0 - (i / (n - 1)) ** 1.6) + 0.006)
    squash_y(ear, 0.42)
    head.append(ear)
    inner = tb("ear_in", curve([(s * 0.46, 1.68, -0.0), (s * 0.6, 1.74, -0.03), (s * 0.72, 1.82, -0.06)], 4), 0.05,
               SKIN_IN, 10, radius_fn=lambda i, n: 0.052 * (1.0 - (i / (n - 1)) ** 1.4) + 0.004)
    squash_y(inner, 0.35)
    head.append(inner)
    hoop = [(s * 0.505, 1.585 + 0.055 * math.cos(TAU * k / 24), 0.0 + 0.055 * math.sin(TAU * k / 24)) for k in range(25)]
    head.append(tb("earring", hoop, 0.014, GOLD, 8, caps=None))
# бандана: скрученная лента вокруг лба, узел и два хвостика сзади, уголок спереди
CAP_K = (1.075, 1.07, 1.09)
CAP_R = (HR[0] * CAP_K[0], HR[1] * CAP_K[1], HR[2] * CAP_K[2])
BAND_Y, BAND_TILT = 1.945, 0.06


def band_y(th):
    return BAND_Y + BAND_TILT * (1.0 - math.cos(th)) * 0.5


def cap_r(th, y):
    """Горизонтальный радиус шапки волос (от оси головы) в направлении th на высоте y."""
    f = math.sqrt(max(0.02, 1.0 - ((y - HC.y) / CAP_R[1]) ** 2))
    az = CAP_R[2] * (1.04 if math.cos(th) < 0 else 1.0)
    return 1.0 / math.sqrt((math.sin(th) / (CAP_R[0] * f)) ** 2 + (math.cos(th) / (az * f)) ** 2)


band = []
for k in range(41):
    th = TAU * k / 40
    y = band_y(th)
    r = cap_r(th, y) + 0.03
    band.append((r * math.sin(th), y, HC.z + r * math.cos(th)))
head.append(tb("bandana", band, 0.045, BANDANA, 12, caps=None))
KN = (0.05, band_y(math.pi) - 0.01, HC.z - cap_r(math.pi, band_y(math.pi)) - 0.06)
head.append(ell("knot", (0.07, 0.06, 0.05), KN, BANDANA, 14, 10))
for s in (1, -1):
    tail_b = tb("band_tail", curve([(KN[0], KN[1], KN[2] - 0.01), (KN[0] + s * 0.08, KN[1] - 0.1, KN[2] - 0.1),
                                     (KN[0] + s * 0.13, KN[1] - 0.22, KN[2] - 0.13)], 4),
                0.04, BANDANA, 10, radius_fn=lambda i, n: 0.04 + 0.012 * i / (n - 1))
    squash_y(tail_b, 0.45)
    head.append(tail_b)
tip_f = tb("band_tip", [(0, 1.955, surf_z(0, 1.955) + 0.05), (0, 1.885, surf_z(0, 1.885) + 0.025)], 0.06, BANDANA, 12,
           radius_fn=lambda i, n: 0.07 - 0.055 * i / (n - 1))
squash_y(tip_f, 0.4)
head.append(tip_f)
# рожки: из волос спереди-сверху, загнуты вверх-наружу-назад
for s in (1, -1):
    ctrl = [(s * 0.29, 1.99, 0.11), (s * 0.41, 2.09, 0.16), (s * 0.51, 2.23, 0.15), (s * 0.55, 2.37, 0.08)]
    horn = tb("horn", curve(ctrl, 5), 0.08, HORN, 12, radius_fn=lambda i, n: 0.08 * (1.0 - i / (n - 1)) ** 0.85 + 0.008)
    head.append(horn)

# волосы: шапочка над банданой + языки пламени (градиент вдоль пряди: тёмный корень -> оранжевый кончик)
# шапка волос повторяет форму головы с запасом 7–9 % (без z-файтинга), спереди край под банданой,
# сзади волосы спускаются до затылка
def hairline(th):
    """Нижний край волос (нормированная высота): спереди и с боков — под банданой, сзади — до затылка, зубцами."""
    nz_band = (band_y(th) - HC.y) / CAP_R[1]
    back = max(0.0, -math.cos(th)) ** 1.2
    saw = abs(((th * 9 / TAU) % 1.0) - 0.5) * 2.0
    return nz_band - (nz_band + 0.36) * back - 0.13 * back * saw


NU, NV = 72, 16
rows = []
for j in range(1, NV + 1):
    row = []
    for i in range(NU):
        th = TAU * i / NU
        phi = math.acos(max(-0.95, min(0.95, hairline(th)))) * j / NV
        ux, uy, uz = math.sin(phi) * math.sin(th), math.cos(phi), math.sin(phi) * math.cos(th)
        kb = 1.0 + 0.05 * max(0.0, -uz) * max(0.0, uy + 0.3)
        row.append((ux * CAP_R[0], HC.y + uy * CAP_R[1], HC.z + uz * CAP_R[2] * kb))
    rows.append(row)
cap = grid_mesh("hair_cap", rows, HAIR_CAP, wrap=True, inside=tuple(HC), pole=(0, HC.y + CAP_R[1], HC.z))
head.append(cap)

FLAMES = [  # контрольные точки (Godot), радиус у корня
    ([(0.0, 2.05, 0.27), (0.02, 2.35, 0.27), (0.03, 2.66, 0.12), (-0.02, 2.84, -0.1)], 0.18),
    ([(0.19, 2.04, 0.2), (0.27, 2.3, 0.17), (0.35, 2.55, 0.04), (0.36, 2.67, -0.1)], 0.145),
    ([(-0.19, 2.04, 0.2), (-0.27, 2.3, 0.17), (-0.35, 2.55, 0.04), (-0.36, 2.67, -0.1)], 0.145),
    ([(0.36, 1.98, -0.02), (0.5, 2.15, -0.08), (0.62, 2.3, -0.2), (0.68, 2.36, -0.36)], 0.13),
    ([(-0.36, 1.98, -0.02), (-0.5, 2.15, -0.08), (-0.62, 2.3, -0.2), (-0.68, 2.36, -0.36)], 0.13),
    ([(0.0, 2.12, -0.1), (0.0, 2.45, -0.22), (0.02, 2.62, -0.44), (0.0, 2.66, -0.64)], 0.17),
    ([(0.22, 2.03, -0.28), (0.32, 2.24, -0.45), (0.4, 2.34, -0.62), (0.43, 2.36, -0.78)], 0.13),
    ([(-0.22, 2.03, -0.28), (-0.32, 2.24, -0.45), (-0.4, 2.34, -0.62), (-0.43, 2.36, -0.78)], 0.13),
    ([(0.0, 1.95, -0.38), (0.0, 2.06, -0.6), (0.02, 2.12, -0.78), (0.0, 2.12, -0.9)], 0.12),
    ([(0.11, 1.97, 0.35), (0.15, 2.08, 0.44), (0.15, 2.17, 0.44)], 0.065),
    ([(-0.11, 1.97, 0.35), (-0.15, 2.08, 0.44), (-0.15, 2.17, 0.44)], 0.065),
]
hair = []
for ctrl, r0 in FLAMES:
    pts = curve(ctrl, 6)
    fl = tb("flame", pts, r0, HAIR_CAP, 14,
            radius_fn=lambda i, n, r0=r0: r0 * (1.0 - (i / (n - 1)) ** 1.25) * (0.9 + 0.25 * math.sin(math.pi * i / (n - 1))) + 0.004)
    hair.append(along_gradient(fl, "hair_red", 0.08, 1.0))
head += hair

# ---- глаза (большие тёмно-карие, с бликами), брови, рот
eyes = {}
for side, s in (("L", 1), ("R", -1)):
    ex, ey = s * 0.165, 1.68
    ez = surf_z(ex, ey) - 0.032
    c = (ex, ey, ez)
    parts = [ell("eye", (0.085, 0.112, 0.05), c, M_EYE, 24, 16)]
    parts.append(ell("eye_hl", (0.03, 0.036, 0.012), (ex - s * 0.022, ey + 0.045, ez + 0.045), M_HL, 12, 8))
    parts.append(ell("eye_hl2", (0.014, 0.016, 0.008), (ex + s * 0.025, ey - 0.05, ez + 0.044), M_HL, 10, 6))
    eyes[side] = (parts, c)
brows = {}
for side, s in (("L", 1), ("R", -1)):
    pts = [(s * x, y, surf_z(s * x, y) + 0.012) for x, y in ((0.075, 1.828), (0.16, 1.852), (0.245, 1.838))]
    brows[side] = ([tb("brow", curve(pts, 3), 0.03, BROW, 10)], pts[1])

MZ = surf_z(0, 1.5)
mouths = {}
smile = [(x, 1.5 + 2.6 * x * x, surf_z(x, 1.5 + 2.6 * x * x) + 0.006) for x in (-0.11, -0.07, -0.035, 0.0, 0.035, 0.07, 0.11)]
fang = lathe("fang", [(0.0, 0.0), (0.016, 0.0), (0.0, -0.04)], [FANG], segs=8)
fang.location = H(0.045, 1.5 + 2.6 * 0.045 ** 2 - 0.005, surf_z(0.045, 1.5) + 0.008)
mouths["MouthSmile"] = [tb("smile", curve(smile, 3), 0.015, M_MOUTH, 8), fang]


def mouth_shape(name, pts2d, depth, m, z_off=0.004):
    """Плоская фигура рта (x, y — Godot), выдавленная внутрь лица и уложенная по его кривизне."""
    bm = bmesh.new()
    top = [bm.verts.new(H(x, y, surf_z(x, y) + z_off)) for x, y in pts2d]
    bot = [bm.verts.new(H(x, y, surf_z(x, y) + z_off - depth)) for x, y in pts2d]
    bm.faces.new(top)
    n = len(pts2d)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([top[i], top[j], bot[j], bot[i]])
    bm.normal_update()
    return mesh_obj(name, bm, [m])


laugh_pts = [(0.115 * math.cos(math.pi + math.pi * k / 16), 1.505 - 0.1 * math.sin(math.pi * k / 16)) for k in range(17)]
laugh_pts = [(x, y + (0.012 if abs(x) > 0.09 else 0.0)) for x, y in laugh_pts]
laugh = mouth_shape("laugh", laugh_pts, 0.03, M_MOUTH)
tongue = ell("tongue", (0.055, 0.03, 0.02), (0.0, 1.43, surf_z(0, 1.43) - 0.004), M_TONGUE, 14, 8)
teeth = tb("teeth", [(x, 1.497, surf_z(x, 1.497) + 0.002) for x in (-0.08, 0.0, 0.08)], 0.012, FANG, 8)
fang2 = lathe("fang2", [(0.0, 0.0), (0.018, 0.0), (0.0, -0.045)], [FANG], segs=8)
fang2.location = H(0.05, 1.49, surf_z(0.05, 1.49) + 0.006)
mouths["MouthLaugh"] = [laugh, tongue, teeth, fang2]
o_pts = [(0.042 * math.cos(TAU * k / 16), 1.48 + 0.055 * math.sin(TAU * k / 16)) for k in range(16)]
mouths["MouthO"] = [mouth_shape("o", o_pts, 0.03, M_MOUTH)]

# ================================================================== палитра + иерархия
palette.build_texture(os.path.join(ROOT, "game", "assets", "textures", "palette.png"))
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
pgkit.palettize(meshes)
# свой вариант материала палитры у героя (сильнее каёмка — силуэт читается на любом фоне)
hero_pg = PG.copy()
hero_pg.name = "pg_hero"
for o in bpy.context.scene.objects:
    if o.type == 'MESH':
        for i, m in enumerate(o.data.materials):
            if m == PG:
                o.data.materials[i] = hero_pg

root = empty("HeroModel", H(0, 0, 0))
pv_body = empty("Body", H(0, HIP_Y, 0))
par(pv_body, root)
par(join(body, "BodyMesh"), pv_body)
pv_tail = empty("Tail", H(*TAIL_BASE))
par(pv_tail, pv_body)
par(join(tail, "TailMesh"), pv_tail)
par(join(holster, "IronHolster"), pv_body)
pv_head = empty("Head", H(0, 1.27, 0))
par(pv_head, pv_body)
par(join(head, "HeadMesh"), pv_head)
for side, (parts, c) in eyes.items():
    pv = empty("Eye" + side, H(*c))
    par(pv, pv_head)
    par(join(parts, "Eye" + side + "Mesh"), pv)
for side, (parts, c) in brows.items():
    pv = empty("Brow" + side, H(*c))
    par(pv, pv_head)
    par(join(parts, "Brow" + side + "Mesh"), pv)
pv_mouth = empty("Mouth", H(0, 1.49, MZ))
par(pv_mouth, pv_head)
for name, parts in mouths.items():
    par(join(parts, name), pv_mouth)
for side, (upper, fore, hand, SH, EL, WR) in arms.items():
    pv = empty("Arm" + side, H(*SH))
    par(pv, pv_body)
    par(join(upper, "Arm" + side + "Mesh"), pv)
    pv_f = empty("Forearm" + side, H(*EL))
    par(pv_f, pv)
    par(join(fore, "Forearm" + side + "Mesh"), pv_f)
    pv_h = empty("Hand" + side, H(*WR))
    par(pv_h, pv_f)
    par(join(hand, "Hand" + side + "Mesh"), pv_h)
    if side == "R":
        par(join(iron, "IronHand"), pv_h)
        tip = empty("IronTip", H(*iron_tip_point))
        par(tip, pv_h)
for side, (thigh, shin, hip, knee) in legs.items():
    pv = empty("Leg" + side, H(*hip))
    par(pv, root)
    par(join(thigh, "Leg" + side + "Mesh"), pv)
    pv_s = empty("Shin" + side, H(*knee))
    par(pv_s, pv)
    par(join(shin, "Shin" + side + "Mesh"), pv_s)
anchor = empty("CarryAnchor", H(0, 1.35, 1.72))
par(anchor, pv_body)

kit.export_glb(OUT, [o for o in bpy.context.scene.objects])
faces = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == 'MESH')
print("OK imp hero, faces:", faces, "iron tip", tuple(round(v, 3) for v in iron_tip_point))
