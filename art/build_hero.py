"""Искра — крошечный мастер (≈2,4 мм). Мультяшный герой из гладких форм.
Запуск: blender -b --factory-startup -P art/build_hero.py -> game/assets/models/hero.glb
Строим в координатах Godot (y вверх, лицо смотрит в +Z), переводим в Блендер через g2b.
Иерархия узлов для процедурной анимации в Godot:
  HeroModel / Body / {Head / {EyeL, EyeR, Lamp}, ArmL|R / {SkinL|R, HandL|R / (IronHand, IronTip)}, IronHolster, CarryAnchor}
  HeroModel / LegL, LegR"""
import sys
import os
import math

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
import bmesh
from mathutils import Vector, Matrix
import kit
from kit import g2b, mat, lathe, tube, fillet, mesh_obj, finish, join, empty, rounded_slab, use_collection

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "hero.glb")
TAU = math.tau
kit.reset_scene()
use_collection("Hero")

M = {k: mat(k, c, r, mt) for k, c, r, mt in [
    ("hero_skin", (0.96, 0.70, 0.56), 0.55, 0), ("hero_hair", (1.0, 0.42, 0.06), 0.45, 0),
    ("hero_hair_tip", (1.0, 0.78, 0.22), 0.4, 0), ("hero_overalls", (0.12, 0.25, 0.58), 0.8, 0),
    ("hero_overalls_light", (0.22, 0.38, 0.72), 0.8, 0), ("hero_shirt", (0.88, 0.22, 0.10), 0.75, 0),
    ("hero_glove", (1.0, 0.76, 0.08), 0.3, 0), ("hero_boot", (0.07, 0.09, 0.15), 0.45, 0),
    ("hero_sole", (1.0, 0.75, 0.1), 0.5, 0), ("hero_eye_white", (0.96, 0.96, 0.95), 0.15, 0),
    ("hero_iris", (0.55, 0.28, 0.07), 0.2, 0), ("hero_iris_ring", (0.13, 0.06, 0.02), 0.2, 0),
    ("hero_pupil", (0.01, 0.01, 0.01), 0.1, 0), ("hero_eye_hl", (1, 1, 1), 0.1, 0),
    ("hero_brow", (0.55, 0.18, 0.04), 0.7, 0), ("hero_mouth", (0.35, 0.05, 0.05), 0.5, 0),
    ("hero_blush", (0.98, 0.55, 0.48), 0.6, 0), ("hero_freckle", (0.65, 0.33, 0.16), 0.7, 0),
    ("hero_belt", (0.32, 0.17, 0.07), 0.55, 0), ("hero_metal", (0.78, 0.78, 0.8), 0.25, 1),
    ("hero_patch", (1.0, 0.82, 0.15), 0.6, 0), ("hero_lamp_band", (0.08, 0.08, 0.09), 0.7, 0),
    ("hero_lamp_body", (1.0, 0.76, 0.1), 0.35, 0), ("hero_lamp_lens", (1.0, 0.95, 0.85), 0.05, 0),
    ("hero_iron_handle", (0.1, 0.35, 0.85), 0.35, 0), ("iron_tip", (0.95, 0.5, 0.2), 0.3, 1),
    ("hero_pouch", (0.35, 0.2, 0.1), 0.7, 0),
]}


def H(x, y, z):
    return g2b(x, y, z)


def par(child, p):
    """Привязать к родителю, сохранив мировое положение (матрицы обновляем заранее)."""
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = p
    child.matrix_world = mw


def ell(name, radii, center, m, segs=32, rings=18, rot=None):
    """Эллипсоид: radii = (x, y вверх, z глубина) в Godot."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * radii[0], v.co.y * radii[2], v.co.z * radii[1]))
    o = mesh_obj(name, bm, [M[m]])
    o.matrix_world = Matrix.Translation(H(*center)) @ (rot or Matrix.Identity(4))
    finish(o, None)
    return o


def sph_cap(name, R, ang_deg, center, axis_g, m, segs=40, rings=8):
    """Сферическая «шапочка» радиуса R вокруг оси axis_g (радужка, зрачок)."""
    bm = bmesh.new()
    a = math.radians(ang_deg)
    prev = [bm.verts.new((0.0, 0.0, R))]
    for k in range(1, rings + 1):
        th = a * k / rings
        ring = [bm.verts.new((R * math.sin(th) * math.cos(TAU * j / segs),
                              R * math.sin(th) * math.sin(TAU * j / segs), R * math.cos(th))) for j in range(segs)]
        for j in range(segs):
            j1 = (j + 1) % segs
            if len(prev) == 1:
                bm.faces.new([prev[0], ring[j], ring[j1]])
            else:
                bm.faces.new([prev[j], ring[j], ring[j1], prev[j1]])
        prev = ring
    o = mesh_obj(name, bm, [M[m]])
    d = (H(*axis_g) - H(0, 0, 0)).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    o.matrix_world = Matrix.Translation(H(*center)) @ q.to_matrix().to_4x4()
    finish(o, None)
    return o


def tb(name, pts_g, r, m, sides=16, caps='round', radius_fn=None, smooth=0.0):
    pts = [H(*p) for p in pts_g]
    if smooth > 0:
        pts = fillet(pts, smooth, 6)
    return tube(name, pts, r, [M[m]], sides=sides, caps=caps, radius_fn=radius_fn)


def ring_xy(r, n=32):
    """Кольцо в плоскости XY Блендера (ось +Z) — затем orient()."""
    return [(math.cos(TAU * k / n) * r, 0.0, -math.sin(TAU * k / n) * r) for k in range(n + 1)]


def orient(o, origin_g, dir_g):
    """Объект, построенный вдоль +Z Блендера, направить вдоль dir (Godot)."""
    d = (H(*dir_g) - H(0, 0, 0)).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d)
    o.matrix_world = Matrix.Translation(H(*origin_g)) @ q.to_matrix().to_4x4() @ o.matrix_world


def yaw_to(nx, nz):
    """Поворот вокруг вертикали, чтобы «перед» (+Z Godot) смотрел в (nx, nz)."""
    return Matrix.Rotation(math.atan2(nx, nz), 4, 'Z')


def catmull(ctrl, n=4):
    pts = [ctrl[0]] + list(ctrl) + [ctrl[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(tuple(ctrl[-1]))
    out = [(max(r, 0.0), y) for r, y in out]
    out[0] = (0.0, out[0][1])
    out[-1] = (0.0, out[-1][1])
    return out


# ============================================================ туловище
K = 0.86      # туловище чуть сплюснуто спереди назад
PROF = catmull([(0.0, 0.62), (0.30, 0.63), (0.43, 0.70), (0.475, 0.84), (0.47, 0.98), (0.43, 1.14),
                (0.36, 1.29), (0.25, 1.42), (0.12, 1.50), (0.0, 1.52)], 5)


def r_of(y):
    for (r0, y0), (r1, y1) in zip(PROF, PROF[1:]):
        if min(y0, y1) <= y <= max(y0, y1) and abs(y1 - y0) > 1e-9:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return 0.0


def tz(x, y):
    r = r_of(y)
    return K * math.sqrt(max(r * r - x * x, 1e-6))


def tilt(y):
    e = 0.04
    return math.atan((tz(0, y + e) - tz(0, y - e)) / (2 * e))


def torso_mat(i):
    yc = (PROF[i][1] + PROF[i + 1][1]) * 0.5
    return 0 if yc < 1.02 else 1


def shell_patch(name, x0, x1, y0, y1, off, thick, m, back=False, nx=16, ny=12):
    """Накладка, повторяющая поверхность туловища (нагрудник, карманы)."""
    bm = bmesh.new()
    sgn = -1.0 if back else 1.0
    grid = []
    for j in range(ny + 1):
        y = y0 + (y1 - y0) * j / ny
        row = []
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            row.append(bm.verts.new(H(x, y, sgn * (tz(x, y) + off))))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            q = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
            bm.faces.new(q if not back else list(reversed(q)))
    o = mesh_obj(name, bm, [M[m]])
    sol = o.modifiers.new("Solid", 'SOLIDIFY')
    sol.thickness = thick
    sol.offset = 1.0
    sol.use_even_offset = True
    bev = o.modifiers.new("Bevel", 'BEVEL')
    bev.width = min(thick * 0.35, 0.01)
    bev.segments = 2
    bev.limit_method = 'ANGLE'
    finish(o, 40.0)
    return o


def on_surface(x, y, off, back=False):
    s = -1.0 if back else 1.0
    return (x, y, s * (tz(x, y) + off))


torso = lathe("torso", PROF, [M["hero_overalls"], M["hero_shirt"]], segs=56, mat_of=torso_mat)
torso.scale = (1.0, K, 1.0)
body = [torso]
BIB_OFF, BIB_T = 0.004, 0.032
body.append(shell_patch("bib", -0.22, 0.22, 0.93, 1.33, BIB_OFF, BIB_T, "hero_overalls"))
PK_OFF = BIB_OFF + BIB_T + 0.002
body.append(shell_patch("pocket", -0.12, 0.12, 1.04, 1.2, PK_OFF, 0.014, "hero_overalls_light"))
for xa, xb in ((0.07, 0.27), (-0.27, -0.07)):
    body.append(shell_patch("back_pocket", xa, xb, 0.7, 0.86, 0.004, 0.016, "hero_overalls_light", back=True))

# молния-нашивка на кармашке
bolt = [(0.03, 0.065), (-0.03, -0.004), (0.0, -0.004), (-0.022, -0.065), (0.036, 0.01), (0.006, 0.01)]
bm = bmesh.new()
top = [bm.verts.new((x, 0.0, y)) for x, y in bolt]
bot = [bm.verts.new((x, 0.012, y)) for x, y in bolt]
bm.faces.new(top)
bm.faces.new(list(reversed(bot)))
for i in range(len(top)):
    j = (i + 1) % len(top)
    bm.faces.new([top[i], top[j], bot[j], bot[i]])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
patch = mesh_obj("patch", bm, [M["hero_patch"]])
py = 1.12
patch.matrix_world = Matrix.Translation(H(0, py, tz(0, py) + PK_OFF + 0.014 + 0.009)) @ Matrix.Rotation(tilt(py), 4, 'X')
body.append(patch)

# лямки: от углов нагрудника через плечи, сзади крест-накрест
for s in (-1, 1):
    x = s * 0.165
    off = 0.026 if s > 0 else 0.036
    pts = [on_surface(x, y, 0.026) for y in (1.30, 1.36, 1.42, 1.46)]
    pts.append((x, 1.505, 0.0))
    pts += [on_surface(x * (1.0 - 1.8 * k / 5), y, off, back=True) for k, y in enumerate((1.46, 1.42, 1.34, 1.2, 1.05, 0.92))]
    body.append(tb("strap", pts, 0.03, "hero_overalls", 10, smooth=0.05))
    bx, by = s * 0.165, 1.3
    body.append(ell("button", (0.042, 0.042, 0.016), (bx, by, tz(bx, by) + BIB_OFF + BIB_T + 0.008), "hero_metal", 18, 8))
    body.append(ell("button_b", (0.034, 0.034, 0.014), on_surface(-x * 0.8, 0.93, off + 0.02, back=True), "hero_metal", 14, 8))

# ремень с пряжкой
rb = r_of(0.9)
belt = [(math.sin(TAU * k / 64) * (rb + 0.012), 0.9, math.cos(TAU * k / 64) * (K * rb + 0.012)) for k in range(65)]
body.append(tb("belt", belt, 0.042, "hero_belt", 10, caps=None))
buckle = rounded_slab("buckle", 0.15, 0.035, -0.055, 0.055, [M["hero_metal"]], corner=0.022, steps=3, bevel=0.008)
buckle.location = H(0, 0.9, K * rb + 0.055)
body.append(buckle)

# сумочка на поясе сзади справа (там живёт паяльник)
az = math.radians(-145)
px, pz = math.sin(az) * rb, math.cos(az) * K * rb
nrm = Vector((px / rb ** 2, pz / (K * rb) ** 2)).normalized()
pc = (px + nrm.x * 0.07, 0.8, pz + nrm.y * 0.07)
pouch = rounded_slab("pouch", 0.2, 0.11, -0.12, 0.1, [M["hero_pouch"]], corner=0.035, steps=4, bevel=0.012)
pouch.matrix_world = Matrix.Translation(H(*pc)) @ yaw_to(nrm.x, nrm.y)
body.append(pouch)
flap = rounded_slab("flap", 0.21, 0.12, 0.09, 0.115, [M["hero_belt"]], corner=0.035, steps=4, bevel=0.008)
flap.matrix_world = Matrix.Translation(H(*pc)) @ yaw_to(nrm.x, nrm.y)
body.append(flap)

holster = []
hb = Vector(pc) + Vector((0, 0.08, 0))
holster.append(lathe("holster_handle", [(0, 0), (0.042, 0), (0.05, 0.04), (0.048, 0.24), (0.035, 0.27), (0, 0.28)],
                     [M["hero_iron_handle"]], segs=20))
orient(holster[0], (hb.x, hb.y, hb.z), (nrm.x * 0.25, 1.0, nrm.y * 0.25 - 0.1))
holster.append(tb("holster_cord", [(hb.x, hb.y + 0.26, hb.z), (hb.x - 0.04, hb.y + 0.34, hb.z - 0.08),
                                   (hb.x - 0.02, hb.y + 0.2, hb.z - 0.16)], 0.014, "hero_lamp_band", 8, smooth=0.04))

# ============================================================ голова
HC = Vector((0.0, 1.98, 0.02))
HR = (0.56, 0.53, 0.52)


def surf_z(x, y):
    dy = (y - HC.y) / HR[1]
    dx = x / HR[0]
    return HC.z + HR[2] * math.sqrt(max(1.0 - dy * dy - dx * dx, 0.0))


head = [ell("head", HR, HC, "hero_skin", 56, 32)]
for s in (-1, 1):
    head.append(ell("ear", (0.075, 0.12, 0.10), (s * 0.545, 1.93, 0.0), "hero_skin", 24, 14))
    head.append(ell("ear_in", (0.03, 0.07, 0.05), (s * 0.605, 1.93, 0.02), "hero_blush", 16, 10))
    bx, by = s * 0.33, 1.8
    head.append(ell("blush", (0.085, 0.045, 0.02), (bx, by, surf_z(bx, by) - 0.006), "hero_blush", 24, 12))
    for fx, fy in ((0.27, 1.815), (0.31, 1.79), (0.35, 1.82), (0.385, 1.795)):
        head.append(ell("freckle", (0.013, 0.013, 0.008), (s * fx, fy, surf_z(fx, fy) + 0.01), "hero_freckle", 8, 6))
    brow = []
    for k in range(9):
        t = k / 8
        x = s * (0.08 + 0.25 * t)
        y = 2.175 + 0.03 * math.sin(t * math.pi) - 0.012 * t
        brow.append((x, y, surf_z(x, y) + 0.016))
    head.append(tb("brow", brow, 0.03, "hero_brow", 10,
                   radius_fn=lambda i, n: 0.016 + 0.014 * math.sin(math.pi * i / (n - 1))))
head.append(ell("nose", (0.065, 0.055, 0.055), (0, 1.875, surf_z(0, 1.875) + 0.025), "hero_skin", 24, 14))
mouth = []
for k in range(11):
    t = k / 10
    x = -0.1 + 0.2 * t
    y = 1.76 - 0.035 * math.sin(t * math.pi)
    mouth.append((x, y, surf_z(x, y) + 0.006))
head.append(tb("mouth", mouth, 0.02, "hero_mouth", 10, radius_fn=lambda i, n: 0.011 + 0.01 * math.sin(math.pi * i / (n - 1))))

# волосы: шапочка с линией роста (спереди её прячет резинка фонарика) + пряди-искры
CAP_C = HC + Vector((0, 0.03, -0.03))


def hairline(a):
    a = abs(math.degrees(a))
    if a <= 90:
        return 0.16 + 0.08 * math.cos(math.radians(a))
    t = (a - 90) / 90
    t = t * t * (3 - 2 * t)
    return 0.16 - 0.44 * t


bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=56, v_segments=32, radius=1.0)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.585, v.co.y * 0.56, v.co.z * 0.56))
kill = [v for v in bm.verts if v.co.z < hairline(math.atan2(v.co.x, -v.co.y))]
bmesh.ops.delete(bm, geom=kill, context='VERTS')
cap = mesh_obj("hair_cap", bm, [M["hero_hair"]])
cap.location = H(*CAP_C)
sol = cap.modifiers.new("Solid", 'SOLIDIFY')
sol.thickness = 0.03
sol.offset = -1.0
finish(cap, None)
head.append(cap)

# пряди: плоские сужающиеся жгуты вдоль головы, концы отрываются и загибаются вверх,
# как язычки пламени (Искра же!). Кончики жёлтые и чуть светятся.
CAP_R = Vector((0.585, 0.56, 0.56))


def sph(az_d, el_d):
    a, e = math.radians(az_d), math.radians(el_d)
    return Vector((math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)))


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def lock(u0, u1, w, th, lift, curl, out=0.0, n=26, sides=14, tip_frac=0.26):
    u0, u1 = u0.normalized(), u1.normalized()
    om = math.acos(max(-1.0, min(1.0, u0.dot(u1))))
    pts, ups = [], []
    for k in range(n + 1):
        t = k / n
        u = u0 if om < 1e-4 else (u0 * math.sin((1 - t) * om) + u1 * math.sin(t * om)) / math.sin(om)
        R = 0.96 + 0.09 * smooth(0.0, 0.25, t) + lift * smooth(0.3, 1.0, t) ** 1.5
        p = CAP_C + Vector((u.x * CAP_R.x, u.y * CAP_R.y, u.z * CAP_R.z)) * R
        p += Vector((0.0, curl * t ** 3, 0.0)) + u * out * t * t
        pts.append(H(p.x, p.y, p.z))
        up = Vector((u.x / CAP_R.x, u.y / CAP_R.y, u.z / CAP_R.z)).normalized()
        ups.append(H(up.x, up.y, up.z) - H(0, 0, 0))
    bm = bmesh.new()
    rings = []
    for k, p in enumerate(pts):
        t = k / n
        T = (pts[min(k + 1, n)] - pts[max(k - 1, 0)]).normalized()
        Nn = (ups[k] - T * ups[k].dot(T)).normalized()
        Bn = T.cross(Nn).normalized()
        wk = w * (0.7 + 0.3 * smooth(0.0, 0.2, t)) * (1.0 - t) ** 0.9 + 0.004
        hk = th * (1.0 - t) ** 0.8 + 0.004
        rings.append([bm.verts.new(p + Nn * hk * math.cos(TAU * j / sides) + Bn * wk * math.sin(TAU * j / sides))
                      for j in range(sides)])
    for k in range(n):
        mi = 1 if (k + 0.5) / n > 1.0 - tip_frac else 0
        for j in range(sides):
            j1 = (j + 1) % sides
            f = bm.faces.new([rings[k][j], rings[k][j1], rings[k + 1][j1], rings[k + 1][j]])
            f.material_index = mi
    T = (pts[n] - pts[n - 1]).normalized()
    tip = bm.verts.new(pts[n] + T * 0.012)
    for j in range(sides):
        f = bm.faces.new([rings[n][j], rings[n][(j + 1) % sides], tip])
        f.material_index = 1
    o = mesh_obj("lock", bm, [M["hero_hair"], M["hero_hair_tip"]])
    finish(o, None)
    return o


# (откуда, куда, ширина, толщина, отрыв, загиб вверх, наружу)
LOCKS = [
    (sph(0, 48), sph(180, 62), 0.2, 0.085, 0.35, 0.25, 0.0),
    (sph(28, 46), sph(155, 58), 0.19, 0.08, 0.32, 0.22, 0.0),
    (sph(-28, 46), sph(-155, 58), 0.19, 0.08, 0.32, 0.22, 0.0),
    (sph(55, 40), sph(130, 50), 0.18, 0.08, 0.3, 0.2, 0.02),
    (sph(-55, 40), sph(-130, 50), 0.18, 0.08, 0.3, 0.2, 0.02),
    (sph(85, 22), sph(140, 28), 0.16, 0.075, 0.28, 0.1, 0.05),
    (sph(-85, 22), sph(-140, 28), 0.16, 0.075, 0.28, 0.1, 0.05),
    (sph(100, 2), sph(150, 2), 0.13, 0.065, 0.25, 0.03, 0.06),
    (sph(-100, 2), sph(-150, 2), 0.13, 0.065, 0.25, 0.03, 0.06),
    (sph(180, 70), sph(180, 5), 0.2, 0.085, 0.3, 0.08, 0.0),
    (sph(150, 62), sph(158, 0), 0.18, 0.08, 0.3, 0.08, 0.02),
    (sph(-150, 62), sph(-158, 0), 0.18, 0.08, 0.3, 0.08, 0.02),
    (sph(122, 50), sph(135, -2), 0.16, 0.075, 0.28, 0.06, 0.03),
    (sph(-122, 50), sph(-135, -2), 0.16, 0.075, 0.28, 0.06, 0.03),
    (sph(0, 75), sph(180, 80), 0.17, 0.08, 0.45, 0.35, 0.0),
    (sph(40, 70), sph(140, 75), 0.16, 0.075, 0.4, 0.3, 0.0),
    (sph(-40, 70), sph(-140, 75), 0.16, 0.075, 0.4, 0.3, 0.0),
]
for u0, u1, w, th, lift, curl, out in LOCKS:
    head.append(lock(u0, u1, w, th, lift, curl, out))


# налобный фонарик на резинке
def band_y(t):
    return HC.y + 0.2 + 0.09 * math.cos(t)


band = []
for k in range(73):
    t = TAU * k / 72
    yy = band_y(t)
    dy = (yy - HC.y) / HR[1]
    kk = math.sqrt(max(1 - dy * dy, 0.0) / (math.sin(t) ** 2 / HR[0] ** 2 + math.cos(t) ** 2 / HR[2] ** 2))
    band.append((math.sin(t) * (kk + 0.045), yy, HC.z + math.cos(t) * (kk + 0.045)))
head.append(tb("lamp_band", band, 0.034, "hero_lamp_band", 10, caps=None))
LY = band_y(0.0)
LDIR = Vector((0.0, -0.25, 1.0)).normalized()
LZ = surf_z(0, LY) + 0.045 + 0.034 + 0.05
lamp_body = rounded_slab("lamp_body", 0.24, 0.16, -0.05, 0.05, [M["hero_lamp_body"]], corner=0.055, steps=5, bevel=0.016)
lamp_body.matrix_world = Matrix.Translation(H(0, LY, LZ)) @ Matrix.Rotation(math.radians(90 + 14), 4, 'X')
head.append(lamp_body)
lens_o = Vector((0, LY, LZ)) + LDIR * 0.04
lens = lathe("lamp_lens", [(0, 0), (0.062, 0), (0.062, 0.018), (0.05, 0.032), (0, 0.038)], [M["hero_lamp_lens"]], segs=28)
orient(lens, tuple(lens_o), tuple(LDIR))
head.append(lens)
rim = tb("lamp_rim", ring_xy(0.066), 0.012, "hero_metal", 8, caps=None)
orient(rim, tuple(lens_o + LDIR * 0.012), tuple(LDIR))
head.append(rim)
lamp_point = lens_o + LDIR * 0.05

# глаза: белок + шапочки радужки, зрачка и блики (поворачиваются вокруг центра)
eyes = {}
for side, s in (("L", 1), ("R", -1)):
    ex, ey = s * 0.2, 2.0
    ez = surf_z(ex, ey) - 0.075
    c = (ex, ey, ez)
    parts = [ell("eye_white", (0.15, 0.15, 0.15), c, "hero_eye_white", 36, 22)]
    fwd = (0.0, -0.03, 1.0)
    parts.append(sph_cap("iris_ring", 0.1512, 41, c, fwd, "hero_iris_ring"))
    parts.append(sph_cap("iris", 0.1524, 36, c, fwd, "hero_iris"))
    parts.append(sph_cap("pupil", 0.1536, 19, c, fwd, "hero_pupil"))
    for dv, rr in (((0.38, 0.42, 0.82), 0.03), ((-0.28, -0.33, 0.9), 0.013)):
        dd = Vector(dv).normalized()
        hp = Vector(c) + dd * (0.152 - rr * 0.35)
        parts.append(ell("eye_hl", (rr, rr, rr * 0.55), tuple(hp), "hero_eye_hl", 12, 8))
    eyes[side] = (parts, c)

# ============================================================ руки
# Рука = плечо (рукав) + «кожа» (тянется при переноске, мультяшно) + кисть (едет вдоль руки)
arms = {}
for side, s in (("L", 1), ("R", -1)):
    sleeve = [ell("sleeve", (0.155, 0.15, 0.145), (s * 0.43, 1.27, 0.0), "hero_shirt", 28, 16),
              tb("sleeve_rim", [(s * 0.43 + math.cos(TAU * k / 24) * 0.115, 1.15, math.sin(TAU * k / 24) * 0.11)
                                for k in range(25)], 0.028, "hero_shirt", 8, caps=None)]
    skin = [tb("arm", [(s * 0.44, 1.2, 0.0), (s * 0.47, 1.05, 0.02), (s * 0.5, 0.93, 0.03)], 0.075, "hero_skin", 14)]
    hand = [tb("cuff", [(s * 0.5, 0.98, 0.03), (s * 0.505, 0.87, 0.035)], 0.11, "hero_glove", 18, caps='flat',
               radius_fn=lambda i, n: 0.09 + 0.028 * i / (n - 1)),
            ell("hand", (0.105, 0.13, 0.11), (s * 0.515, 0.78, 0.04), "hero_glove", 24, 14),
            ell("thumb", (0.045, 0.07, 0.045), (s * 0.455, 0.81, 0.12), "hero_glove", 14, 10,
                rot=Matrix.Rotation(math.radians(25 * s), 4, 'Y'))]
    arms[side] = (sleeve, skin, hand, (s * 0.40, 1.32, 0.0), (s * 0.44, 1.2, 0.0), (s * 0.5, 0.98, 0.03))

# паяльник в правой руке (виден только во время пайки)
iron = [lathe("iron_handle", [(0, 0), (0.05, 0), (0.06, 0.05), (0.058, 0.3), (0.045, 0.34), (0.03, 0.36), (0, 0.37)],
              [M["hero_iron_handle"]], segs=20),
        lathe("iron_shaft", [(0, 0.36), (0.022, 0.36), (0.02, 0.6), (0, 0.6)], [M["hero_metal"]], segs=16),
        lathe("iron_tip_m", [(0, 0.6), (0.017, 0.6), (0.011, 0.67), (0.003, 0.705), (0, 0.712)], [M["iron_tip"]], segs=16)]
IRON_O, IRON_D = (-0.515, 0.76, -0.02), (0.05, -0.35, 1.0)
for o in iron:
    orient(o, IRON_O, IRON_D)
iron_tip_point = Vector(IRON_O) + Vector(IRON_D).normalized() * 0.71

# ============================================================ ноги
legs = {}
for side, s in (("L", 1), ("R", -1)):
    p = [tb("pant", [(s * 0.19, 0.78, 0.0), (s * 0.2, 0.37, 0.0)], 0.17, "hero_overalls", 20, caps='flat',
            radius_fn=lambda i, n: 0.17 - 0.012 * i / (n - 1))]
    ring = [(s * 0.2 + math.sin(TAU * k / 28) * 0.165, 0.385, math.cos(TAU * k / 28) * 0.165) for k in range(29)]
    p.append(tb("cuff_roll", ring, 0.04, "hero_overalls_light", 10, caps=None))
    p.append(tb("boot_shaft", [(s * 0.2, 0.37, 0.0), (s * 0.2, 0.1, 0.0)], 0.155, "hero_boot", 22, caps='flat'))
    p.append(ell("boot_toe", (0.168, 0.135, 0.21), (s * 0.2, 0.13, 0.085), "hero_boot", 28, 16))
    sole = rounded_slab("sole", 0.34, 0.5, 0.0, 0.07, [M["hero_sole"]], corner=0.14, steps=6, bevel=0.012)
    sole.location = H(s * 0.2, 0.0, 0.06)
    p.append(sole)
    p.append(tb("boot_strap", [(s * 0.2 - 0.16, 0.24, 0.05), (s * 0.2, 0.26, 0.2), (s * 0.2 + 0.16, 0.24, 0.05)],
                0.028, "hero_sole", 8, smooth=0.06))
    legs[side] = (p, (s * 0.19, 0.72, 0.0))

# ============================================================ иерархия
root = empty("HeroModel", H(0, 0, 0))
pv_body = empty("Body", H(0, 0.7, 0))
par(pv_body, root)
pv_head = empty("Head", H(0, 1.5, 0))
par(pv_head, pv_body)
par(join(body, "BodyMesh"), pv_body)
par(join(head, "HeadMesh"), pv_head)
for side, (parts, c) in eyes.items():
    pv = empty("Eye" + side, H(*c))
    par(pv, pv_head)
    par(join(parts, "Eye" + side + "Mesh"), pv)
lamp = empty("Lamp", H(*lamp_point))
par(lamp, pv_head)
for side, (sleeve, skin, hand, sh, el, wr) in arms.items():
    pv = empty("Arm" + side, H(*sh))
    par(pv, pv_body)
    par(join(sleeve, "Arm" + side + "Mesh"), pv)
    pv_skin = empty("Skin" + side, H(*el))
    par(pv_skin, pv)
    par(join(skin, "Skin" + side + "Mesh"), pv_skin)
    pv_hand = empty("Hand" + side, H(*wr))
    par(pv_hand, pv)
    par(join(hand, "Hand" + side + "Mesh"), pv_hand)
    if side == "R":
        par(join(iron, "IronHand"), pv_hand)
        tip = empty("IronTip", H(*iron_tip_point))
        par(tip, pv_hand)
par(join(holster, "IronHolster"), pv_body)
for side, (parts, hip) in legs.items():
    pv = empty("Leg" + side, H(*hip))
    par(pv, root)
    par(join(parts, "Leg" + side + "Mesh"), pv)
anchor = empty("CarryAnchor", H(0, 2.62, 0.0))
par(anchor, pv_body)

kit.export_glb(OUT, [o for o in bpy.context.scene.objects])
faces = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == 'MESH')
print("OK hero, faces:", faces, "lamp", tuple(round(v, 3) for v in lamp_point), "iron tip",
      tuple(round(v, 3) for v in iron_tip_point))
