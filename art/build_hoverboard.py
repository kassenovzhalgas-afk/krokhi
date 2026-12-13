"""Ховерборд крохи -> game/assets/models/hoverboard.glb
Доска из старой платы на магнитной подушке: дека с загнутыми носом и хвостом,
светодиодный кант по всему краю, две площадки с резиновыми рёбрами, окошко-ядро,
снизу две магнитные «турбины» с медными катушками (катушки — отдельные объекты,
в игре они вращаются), батарейка АА в хомутах и два сопла турбо сзади.

Масштаб детской: 1 = 1 см, кроха ростом 2,3. Начало координат — центр верха деки
(туда встают ступни). Нос доски смотрит в +Z Godot (−Y Блендера).
Материалы подменяет game/scripts/gameplay/hoverboard.gd по имени (hb_*).
Запуск: blender -b --factory-startup -P art/build_hoverboard.py [-- --render <png>]"""
import sys
import os
import math

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
import bmesh
from mathutils import Vector, Matrix
import kit
from kit import mat, use_collection, lathe, tube, join, TAU

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "hoverboard.glb")

L = 2.3          # длина деки
W = 0.82         # ширина
T = 0.11         # толщина
CAP_F = 0.56     # длина скругления носа
CAP_R = 0.44     # длина скругления хвоста
KICK_F = 0.17    # подъём носа
KICK_R = 0.13    # подъём хвоста
KICK_L = 0.56    # длина загиба
POD_Z = 0.62     # турбины: ± по длине (Godot Z)

kit.reset_scene()
use_collection("Hoverboard")

M = {
    "top": mat("hb_top", (0.09, 0.06, 0.16), 0.35),
    "rim": mat("hb_rim", (0.55, 0.12, 0.2), 0.25),
    "led": mat("hb_led", (1.0, 0.6, 0.2), 0.3, emit=(1.0, 0.6, 0.2, 4.0)),
    "bottom": mat("hb_bottom", (0.05, 0.05, 0.07), 0.5),
    "grip": mat("hb_grip", (0.04, 0.04, 0.05), 0.9),
    "core": mat("hb_core", (0.4, 0.9, 1.0), 0.1, emit=(0.4, 0.9, 1.0, 3.0)),
    "metal": mat("hb_metal", (0.18, 0.18, 0.21), 0.35, 0.9),
    "chrome": mat("hb_chrome", (0.8, 0.8, 0.82), 0.15, 1.0),
    "copper": mat("hb_copper", (0.85, 0.45, 0.22), 0.3, 1.0),
    "emit": mat("hb_emit", (0.5, 0.9, 1.0), 0.2, emit=(0.5, 0.9, 1.0, 6.0)),
    "batt": mat("hb_batt", (0.9, 0.35, 0.1), 0.3),
    "band": mat("hb_batt_band", (0.03, 0.03, 0.04), 0.4),
    "head": mat("hb_head", (1.0, 0.95, 0.8), 0.1, emit=(1.0, 0.95, 0.8, 8.0)),
    "tail": mat("hb_tail", (1.0, 0.15, 0.2), 0.1, emit=(1.0, 0.15, 0.2, 6.0)),
}


def smooth01(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


# ---------------------------------------------------------------- силуэт деки
# t — положение вдоль доски в координатах Блендера (Y): −L/2 нос, +L/2 хвост.

def half_width(t):
    nose = -L / 2 + CAP_F
    tail = L / 2 - CAP_R
    if t < nose:
        d = (nose - t) / CAP_F
        return W / 2 * math.sqrt(max(0.0, 1.0 - d * d))
    if t > tail:
        d = (t - tail) / CAP_R
        return W / 2 * math.sqrt(max(0.0, 1.0 - d * d))
    # лёгкая «талия» посередине — доска выглядит стремительнее
    m = (t - (nose + tail) * 0.5) / ((tail - nose) * 0.5)
    return W / 2 * (0.93 + 0.07 * m * m)


def kick(t):
    if t < 0:
        k = smooth01((-t - (L / 2 - KICK_L)) / KICK_L)
        return KICK_F * k * k
    k = smooth01((t - (L / 2 - KICK_L)) / KICK_L)
    return KICK_R * k * k


def stations():
    # гуще к концам, где меняются ширина и подъём
    out = []
    n = 72
    for i in range(n + 1):
        u = i / n
        s = 0.5 - 0.5 * math.cos(math.pi * u)        # сгущение к краям
        s = 0.55 * s + 0.45 * u
        out.append(-L / 2 + 0.004 + (L - 0.008) * s)
    return out


NT = 9    # точек по верху/низу
NB = 12   # сегментов на скруглённой кромке


def section(t):
    """Кольцо сечения: [(x, z, зона)], зона — материал грани после точки."""
    hw = half_width(t)
    r = min(T / 2, max(hw, 0.0015))
    th = r                       # у кончиков сечение сужается и по толщине
    c = max(hw - r, 0.0)
    z0 = kick(t)
    pts = []
    for i in range(NT):          # верх: слева направо
        x = -c + 2 * c * i / (NT - 1)
        pts.append((x, z0 + th, "top"))
    for k in range(1, NB):       # правая кромка: сверху вниз
        a = math.pi / 2 - math.pi * k / NB
        z = math.sin(a)
        zone = "led" if abs(z) < 0.36 else "rim"
        pts.append((c + r * math.cos(a), z0 + th * z, zone))
    for i in range(NT):          # низ: справа налево
        x = c - 2 * c * i / (NT - 1)
        pts.append((x, z0 - th, "bottom"))
    for k in range(1, NB):       # левая кромка: снизу вверх
        a = -math.pi / 2 - math.pi * k / NB
        z = math.sin(a)
        zone = "led" if abs(z) < 0.36 else "rim"
        pts.append((c + r * math.cos(a) - 2 * c, z0 + th * z, zone))
    return pts


def build_deck():
    order = ["top", "rim", "led", "bottom"]
    mats = [M[k] for k in order]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    sts = stations()
    rings = []
    secs = []
    for t in sts:
        sec = section(t)
        secs.append(sec)
        rings.append([bm.verts.new((x, t, z)) for (x, z, _) in sec])
    n = len(rings[0])
    half = NT + NB - 1           # первая точка нижней части
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for j in range(n):
            j1 = (j + 1) % n
            side = 0                                  # 0 — верх/низ, 1 — правая кромка, −1 — левая
            if j < NT - 1:
                zone = "top"
            elif j < half:
                side, k = 1, j - (NT - 1)
            elif j < half + NT - 1:
                zone = "bottom"
            else:
                side, k = -1, j - (half + NT - 1)
            if side != 0:
                zm = math.sin(math.pi / 2 - math.pi * (k + 0.5) / NB)
                zone = "led" if abs(zm) < 0.3 else "rim"
            quad = [a[j], b[j], b[j1], a[j1]]
            f = bm.faces.new(quad)
            f.material_index = order.index(zone)
            for l, v in zip(f.loops, quad):
                tt = v.co.y
                vv = (tt + L / 2) / L
                if side == 0:
                    l[uv].uv = (v.co.x / W + 0.5, vv)
                else:
                    # периметр: правый борт нос→хвост 0…0.5, левый хвост→нос 0.5…1
                    p = vv * 0.5 if side > 0 else 1.0 - vv * 0.5
                    l[uv].uv = (p, (v.co.z - kick(tt)) / T + 0.5)
    # торцы-кончики: веер к центру
    for end, ring in ((0, rings[0]), (1, rings[-1])):
        c = sum((v.co for v in ring), Vector()) / len(ring)
        tip = bm.verts.new(c + Vector((0, -0.004 if end == 0 else 0.004, 0)))
        for j in range(n):
            j1 = (j + 1) % n
            vs = [ring[j1], ring[j], tip] if end == 0 else [ring[j], ring[j1], tip]
            f = bm.faces.new(vs)
            f.material_index = order.index("rim")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = kit.mesh_obj("Deck", bm, mats)
    kit.finish(o, 50.0)
    return o


def surface_z(t):
    return kick(t) + T / 2


# ---------------------------------------------------------------- верх: площадки и ядро

def grip_pad(name, t0, size_x, size_t):
    z = surface_z(t0)
    pad = kit.rounded_slab(name, size_x, size_t, z - 0.004, z + 0.012, [M["grip"]], corner=0.09, steps=5)
    pad.location = (0, t0, 0)
    kit.apply_transform(pad)
    parts = [pad]
    for k in range(5):           # резиновые рёбра
        tt = t0 + (k - 2) * size_t / 5.6
        rib = kit.rounded_slab(name + "_r%d" % k, size_x - 0.12, 0.026, z + 0.010, z + 0.024,
                               [M["grip"]], corner=0.012, steps=3)
        rib.location = (0, tt, 0)
        kit.apply_transform(rib)
        parts.append(rib)
    return parts


def core_window():
    z = surface_z(0.0)
    frame = kit.rounded_slab("CoreFrame", 0.34, 0.2, z - 0.004, z + 0.016, [M["metal"]], corner=0.07, steps=6)
    glass = kit.rounded_slab("CoreGlass", 0.27, 0.13, z + 0.006, z + 0.022, [M["core"]], corner=0.05, steps=6)
    return [frame, glass]


# ---------------------------------------------------------------- низ: турбины, катушки, батарейка

def pod(name, t0):
    zb = -T / 2
    prof = [(0.0, zb - 0.27), (0.12, zb - 0.27), (0.17, zb - 0.262), (0.205, zb - 0.245),
            (0.24, zb - 0.245), (0.285, zb - 0.225), (0.30, zb - 0.19), (0.30, zb - 0.15),
            (0.28, zb - 0.12), (0.2, zb - 0.1), (0.12, zb - 0.07), (0.1, zb - 0.02), (0.1, zb + 0.02)]

    def mo(i):
        return 1 if i < 2 else 0          # линза снизу — свечение
    o = lathe(name, prof, [M["metal"], M["emit"]], segs=48, mat_of=mo, smooth_angle=40.0)
    o.location = (0, t0, 0)
    kit.apply_transform(o)
    # тёмное кольцо-радиатор с прорезями между корпусом и катушкой
    fins = []
    for k in range(12):
        a = TAU * k / 12
        f = kit.box(name + "_fin%d" % k, (0.018, 0.07, 0.055), (0, 0, 0), [M["metal"]])
        f.rotation_euler = (0, 0, a)
        f.location = (math.cos(a) * 0.29, t0 + math.sin(a) * 0.29, zb - 0.17)
        kit.apply_transform(f)
        fins.append(f)
    return [o] + fins


def coil(name, t0):
    """Медная катушка вокруг турбины: проволока навита на тёмный тор.
    Начало координат объекта — центр турбины (в игре катушка вращается)."""
    zc = -T / 2 - 0.17
    R = 0.315
    rh = 0.036
    core = lathe(name + "_core", [(R - 0.024, -0.024), (R - 0.031, 0.0), (R - 0.024, 0.024), (R, 0.033),
                                   (R + 0.024, 0.024), (R + 0.031, 0.0), (R + 0.024, -0.024), (R, -0.033),
                                   (R - 0.024, -0.024)], [M["metal"]], segs=64, smooth_angle=80.0)
    turns = 44
    n = turns * 12
    pts = []
    for i in range(n + 1):
        a = TAU * i / n
        ph = turns * a
        radial = Vector((math.cos(a), math.sin(a), 0))
        p = radial * R + (radial * math.cos(ph) + Vector((0, 0, 1)) * math.sin(ph)) * rh
        pts.append(p)
    wire = tube(name + "_wire", pts, 0.0085, [M["copper"]], sides=7, caps=None)
    o = join([core, wire], name)
    o.location = (0, t0, zc)
    return o


def battery():
    zc = -T / 2 - 0.1
    h = 0.27
    prof = [(0.0, -h), (0.09, -h), (0.097, -h + 0.008), (0.097, -h + 0.02), (0.1, -h + 0.03),
            (0.1, h - 0.16), (0.1, h - 0.03), (0.096, h - 0.012), (0.05, h - 0.008), (0.04, h),
            (0.038, h + 0.028), (0.0, h + 0.03)]

    def mo(i):
        if i <= 3 or i >= 7:
            return 2                       # торцы — блестящий металл
        return 1 if i == 5 else 0          # тёмная полоса у «плюса»
    b = lathe("Battery", prof, [M["batt"], M["band"], M["chrome"]], segs=40, mat_of=mo, smooth_angle=45.0)
    # лежит вдоль доски, «плюс» к носу
    b.rotation_euler = (math.pi / 2, 0, 0)
    b.location = (0, 0, zc)
    kit.apply_transform(b)
    straps = []
    for tt in (-0.14, 0.14):
        pts = []
        for k in range(17):
            a = math.pi * k / 16
            pts.append(Vector((math.cos(a) * 0.112, tt, zc - math.sin(a) * 0.112)))
        pts = [Vector((0.15, tt, -T / 2 + 0.01))] + pts + [Vector((-0.15, tt, -T / 2 + 0.01))]
        straps.append(tube("Strap", pts, 0.012, [M["chrome"]], sides=8, caps='round'))
    return [b] + straps


def nozzles():
    out = []
    for sx in (-1, 1):
        prof = [(0.0, -0.01), (0.03, -0.012), (0.045, 0.0), (0.06, 0.02), (0.065, 0.12), (0.075, 0.2),
                (0.068, 0.205), (0.05, 0.2), (0.045, 0.19)]

        def mo(i):
            return 1 if i >= 6 else 0
        n = lathe("Nozzle", prof, [M["metal"], M["emit"]], segs=28, mat_of=mo, smooth_angle=40.0)
        # ось сопла — назад (+Y Блендера), чуть вниз
        t0 = L / 2 - 0.27
        zc = kick(t0 + 0.1) - T / 2 - 0.05
        n.rotation_euler = (-math.pi / 2 + 0.12, 0, 0)
        n.location = (sx * 0.17, t0, zc)
        kit.apply_transform(n)
        out.append(n)
        mount = kit.box("NozzleMount", (0.045, 0.14, 0.06), (sx * 0.17, t0 + 0.08, zc + 0.04), [M["metal"]], bevel=0.008)
        mount.rotation_euler = (0.12, 0, 0)
        kit.apply_transform(mount)
        out.append(mount)
    return out


def lamps():
    out = []
    for sx in (-1, 1):
        # фары на скруглённом носу, по направлению «наружу» кромки
        th = math.radians(36)
        t = -(L / 2 - CAP_F) - CAP_F * math.cos(th) + 0.01
        x = W / 2 * math.sin(th) * sx * 0.97
        z = kick(t)
        h = lathe("Head", [(0.0, -0.03), (0.045, -0.03), (0.05, -0.01), (0.045, 0.012), (0.03, 0.022), (0.0, 0.026)],
                  [M["head"]], segs=20)
        h.scale = (1.0, 0.7, 1.0)
        h.rotation_euler = (math.pi / 2, 0, -sx * th)
        h.location = (x, t, z)
        kit.apply_transform(h)
        out.append(h)
        # задние огни — полоски на хвосте
        th2 = math.radians(42)
        tt = (L / 2 - CAP_R) + CAP_R * math.cos(th2) - 0.008
        xt = W / 2 * math.sin(th2) * sx * 0.97
        tl = lathe("Tail", [(0.0, -0.03), (0.04, -0.03), (0.045, -0.01), (0.04, 0.008), (0.026, 0.02), (0.0, 0.025)],
                   [M["tail"]], segs=20)
        tl.scale = (1.0, 0.55, 1.0)
        tl.rotation_euler = (-math.pi / 2, 0, sx * th2)
        tl.location = (xt, tt, kick(tt))
        kit.apply_transform(tl)
        out.append(tl)
    return out


deck = build_deck()
parts = [deck]
parts += grip_pad("PadF", -0.42, 0.56, 0.44)
parts += grip_pad("PadR", 0.42, 0.56, 0.44)
parts += core_window()
parts += pod("PodF", -POD_Z)
parts += pod("PodR", POD_Z)
parts += battery()
parts += nozzles()
parts += lamps()
board = join(parts, "Board")
coil_f = coil("CoilF", -POD_Z)
coil_r = coil("CoilR", POD_Z)

kit.export_glb(OUT, [board, coil_f, coil_r])
print("hoverboard ->", OUT)
for o in (board, coil_f, coil_r):
    print("  %-8s %6d verts  %s" % (o.name, len(o.data.vertices), [m.name for m in o.data.materials]))

# быстрый предпросмотр (Workbench): -- --render path.png
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--render" in argv:
    png = argv[argv.index("--render") + 1]
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.show_cavity = True
    sc.render.resolution_x = 1400
    sc.render.resolution_y = 900
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    shots = [((2.2, -2.6, 1.5), "a"), ((2.4, 1.2, -1.1), "b")]
    for pos, tag in shots:
        cam.location = pos
        d = Vector((0, 0, -0.05)) - Vector(pos)
        cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = png.replace(".png", "_%s.png" % tag)
        bpy.ops.render.render(write_still=True)
