"""Кит детской (открытый мир «КРОХИ»): помощники в координатах Godot.

Масштаб комнаты: 1 единица = 1 см (герой ростом 2,3 см — игрушечная фигурка).
Оси Godot: x — вправо, y — вверх, z — к камере. В Блендер переводит kit.g2b.

Группы:
  STATIC  — всё статичное (красится палитрой, сливается по коллекциям),
  DYN     — подвижные детали «DYN_<имя>» (крышки, поезд, машинки, экскаватор…),
  COLS    — коллизии «<имя>-colonly» (Godot делает из них StaticBody3D),
  LIGHTS  — пустышки-лампы «L_…», MARKS — точки геймплея (пишутся в playroom.json).
"""
import math
import random

import bpy
import bmesh
from mathutils import Vector, Matrix

import kit
from kit import g2b, mat, mesh_obj, finish, _rounded_rect
from pgkit import S

TAU = math.tau
COLS = []
LIGHTS = []
MARKS = {}
DYN = []
PATHS = {}


def P(x, y, z):
    return g2b(x, y, z)


def mats_of(strip, lo=0.05, hi=1.0, mats=None):
    if mats is not None:
        return mats if isinstance(mats, (list, tuple)) else [mats]
    return [S(strip, lo, hi)]


def M(loc=(0, 0, 0), yaw=0.0, pitch=0.0, roll=0.0):
    """Матрица в мир: перенос + поворот (углы Godot, градусы: yaw вокруг Y, pitch вокруг X, roll вокруг Z)."""
    return (Matrix.Translation(P(*loc)) @ Matrix.Rotation(math.radians(yaw), 4, 'Z')
            @ Matrix.Rotation(math.radians(pitch), 4, 'X') @ Matrix.Rotation(math.radians(-roll), 4, 'Y'))


def xform(objs, loc=(0, 0, 0), yaw=0.0, pitch=0.0, roll=0.0):
    """Группа, собранная вокруг начала координат (перед = +Z), — в мир."""
    bpy.context.view_layer.update()
    T = M(loc, yaw, pitch, roll)
    out = []
    for o in _flat(objs):
        o.matrix_world = T @ o.matrix_world
        out.append(o)
    bpy.context.view_layer.update()
    return out


def _flat(objs):
    out = []
    if objs is None:
        return out
    if not isinstance(objs, (list, tuple)):
        return [objs]
    for o in objs:
        out.extend(_flat(o))
    return out


# ------------------------------------------------------------------ примитивы

def gbox(name, size, center, strip="plastic", lo=0.05, hi=1.0, bevel=None, segs=2, mats=None,
         yaw=0.0, pitch=0.0, roll=0.0):
    sx, sy, sz = size
    b = bevel if bevel is not None else max(0.02, min(sx, sy, sz) * 0.16)
    b = min(b, min(sx, sy, sz) * 0.45)
    o = kit.box(name, (sx, sz, sy), (0, 0, 0), mats_of(strip, lo, hi, mats), bevel=b, segs=segs)
    o.matrix_world = M(center, yaw, pitch, roll)
    return o


def gcyl(name, r, h, center, strip="plastic", lo=0.05, hi=1.0, axis='Y', segs=24, bevel=None, mats=None,
         yaw=0.0, pitch=0.0, roll=0.0):
    ax = {'Y': 'Z', 'X': 'X', 'Z': 'Y'}[axis]
    b = bevel if bevel is not None else min(r, h) * 0.18
    b = min(b, r * 0.45, h * 0.45)
    o = kit.cylinder(name, r, h, (0, 0, 0), mats_of(strip, lo, hi, mats), segs=segs, bevel=b, bsegs=2, axis=ax)
    o.matrix_world = M(center, yaw, pitch, roll)
    return o


def glathe(name, profile, center=(0, 0, 0), strip="plastic", lo=0.05, hi=1.0, mats=None, segs=32,
           mat_of=None, smooth=50.0, yaw=0.0, pitch=0.0, roll=0.0):
    """Тело вращения вокруг оси Y Godot: profile [(r, y)] снизу вверх."""
    o = kit.lathe(name, profile, mats_of(strip, lo, hi, mats), segs=segs, mat_of=mat_of, smooth_angle=smooth)
    o.matrix_world = M(center, yaw, pitch, roll)
    return o


def gtube(name, pts, radius, strip="plastic", lo=0.05, hi=1.0, mats=None, sides=12, caps='round',
          radius_fn=None, smooth=None):
    pts_b = [P(*p) for p in pts]
    if smooth:
        pts_b = kit.fillet(pts_b, smooth, 6)
    return kit.tube(name, pts_b, radius, mats_of(strip, lo, hi, mats), sides=sides, caps=caps, radius_fn=radius_fn)


def gslab(name, sx, sz, y0, y1, center_xz, strip="plastic", lo=0.05, hi=1.0, mats=None, corner=1.0,
          bevel=0.0, yaw=0.0, steps=6):
    """Скруглённая плита в плоскости XZ Godot (столешница, коврик)."""
    o = kit.rounded_slab(name, sx, sz, y0, y1, mats_of(strip, lo, hi, mats), corner=corner, steps=steps, bevel=bevel)
    o.matrix_world = M((center_xz[0], 0, center_xz[1]), yaw)
    return o


def gdisk(name, r, y0, y1, center_xz, strip="plastic", lo=0.05, hi=1.0, mats=None, segs=48, hole=0.0, bevel=0.0):
    o = kit.disk(name, r, y0, y1, (0, 0), mats_of(strip, lo, hi, mats), segs=segs, hole=hole, bevel=bevel)
    o.matrix_world = M((center_xz[0], 0, center_xz[1]))
    return o


def puffy(name, size, center, strip="pillow", lo=0.1, hi=1.0, mats=None, puff=0.35, cuts=6, yaw=0.0,
          pitch=0.0, roll=0.0, squash=1.0):
    """Подушка/пуфик: куб с подразделением, выпуклый к центру граней."""
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z            # Блендер: z — вверх
        # «надуть»: смесь куба и сферы
        n = Vector((x, y, z))
        sph = n.normalized() * 1.25
        k = puff
        q = n.lerp(sph, k)
        # шов по периметру острее, верх и низ мягче
        q.z *= (0.85 + 0.15 * (1.0 - abs(z))) * squash
        v.co = Vector((q.x * sx * 0.5, q.y * sz * 0.5, q.z * sy * 0.5))
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x, l.vert.co.z)
    o = mesh_obj(name, bm, mats_of(strip, lo, hi, mats))
    finish(o, 70.0)
    o.matrix_world = M(center, yaw, pitch, roll)
    return o


def grid_mesh(name, nx, nz, fn, mats, solid=0.0):
    """Сетка (ткань, одеяло, шторы): fn(u, v) -> точка Godot; u, v ∈ [0, 1].
    solid > 0 — сделать толщину (низ — копия, сдвинутая вниз по Y)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    top = [[bm.verts.new(P(*fn(i / nx, j / nz))) for j in range(nz + 1)] for i in range(nx + 1)]
    for i in range(nx):
        for j in range(nz):
            # порядок против часовой при взгляде сверху (u — по x, v — по z Godot): нормаль вверх
            f = bm.faces.new([top[i][j], top[i][j + 1], top[i + 1][j + 1], top[i + 1][j]])
            for l, (a, b) in zip(f.loops, [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]):
                l[uv].uv = (a / nx, b / nz)
    if solid > 0:
        bot = [[bm.verts.new(top[i][j].co - Vector((0, 0, solid))) for j in range(nz + 1)] for i in range(nx + 1)]
        for i in range(nx):
            for j in range(nz):
                bm.faces.new([bot[i][j + 1], bot[i + 1][j + 1], bot[i + 1][j], bot[i][j]])
        for i in range(nx):
            for j in (0, nz):
                a, b = top[i][j], top[i + 1][j]
                c, d = bot[i + 1][j], bot[i][j]
                bm.faces.new([a, d, c, b] if j == 0 else [a, b, c, d])
        for j in range(nz):
            for i in (0, nx):
                a, b = top[i][j], top[i][j + 1]
                c, d = bot[i][j + 1], bot[i][j]
                bm.faces.new([a, b, c, d] if i == 0 else [a, d, c, b])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    finish(o, 80.0)
    return o


def star_shape(r_out, r_in, n=5):
    pts = []
    for k in range(n * 2):
        a = math.pi / 2 + math.pi * k / n
        r = r_out if k % 2 == 0 else r_in
        pts.append((r * math.cos(a), r * math.sin(a)))
    return pts


def prism(name, pts2d, depth, mats, bevel=0.0):
    """Призма из 2D-контура в плоскости XY Блендера, толщина по Z Блендера (вверх в Godot)."""
    bm = bmesh.new()
    top = [bm.verts.new((p[0], p[1], depth)) for p in pts2d]
    bot = [bm.verts.new((p[0], p[1], 0.0)) for p in pts2d]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    k = len(pts2d)
    for i in range(k):
        i1 = (i + 1) % k
        bm.faces.new([bot[i], bot[i1], top[i1], top[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (l.vert.co.x, l.vert.co.y)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    finish(o, 40.0, bevel, 2)
    return o


def gstar(name, r_out, r_in, depth, center, mats, n=5, facing="up", yaw=0.0, bevel=0.0):
    """Звезда-призма. facing: 'up' (лежит), '+z' / '-z' / '+x' / '-x' (на стене лицом туда)."""
    o = prism(name, star_shape(r_out, r_in, n), depth, mats, bevel)
    rot = {"up": (0, 0), "+z": (90, 0), "-z": (-90, 0), "+x": (90, 90), "-x": (90, -90), "down": (180, 0)}[facing]
    o.matrix_world = M(center, yaw + rot[1]) @ Matrix.Rotation(math.radians(rot[0]), 4, 'X')
    return o


_font_cache = {}


def gtext(name, body, size, center, mats, fnt=None, facing="+z", yaw=0.0, depth=0.12, align='CENTER'):
    """Текст. facing: 'up' — лежит лицом вверх; '+z'/'-z'/'+x'/'-x' — стоит лицом в эту сторону."""
    t = kit.text_mesh(name, body, size, (0, 0, 0), mats if isinstance(mats, (list, tuple)) else [mats],
                      fnt=fnt, height=depth, align=align)
    t.location = (0, 0, 0)
    base = {"up": Matrix.Identity(4),
            "+z": Matrix.Rotation(math.radians(90), 4, 'X'),
            "-z": Matrix.Rotation(math.radians(180), 4, 'Z') @ Matrix.Rotation(math.radians(90), 4, 'X'),
            "+x": Matrix.Rotation(math.radians(90), 4, 'Z') @ Matrix.Rotation(math.radians(90), 4, 'X'),
            "-x": Matrix.Rotation(math.radians(-90), 4, 'Z') @ Matrix.Rotation(math.radians(90), 4, 'X')}[facing]
    t.matrix_world = M(center, yaw) @ base
    return t


# ------------------------------------------------------------------ служебное

def col_box(name, size, center, yaw=0.0, pitch=0.0, roll=0.0):
    sx, sy, sz = size
    o = kit.box(name + "-colonly", (sx, sz, sy), (0, 0, 0), [mat("collider", (1, 0, 1), 1.0)], bevel=0.0)
    o.modifiers.clear()
    o.matrix_world = M(center, yaw, pitch, roll)
    COLS.append(o)
    return o


def col_cyl(name, r, h, center, segs=16):
    o = kit.cylinder(name + "-colonly", r, h, (0, 0, 0), [mat("collider", (1, 0, 1), 1.0)], segs=segs)
    o.modifiers.clear()
    o.matrix_world = M(center)
    COLS.append(o)
    return o


def ramp_frame(p0, p1, width):
    """Центр, yaw, pitch и длина наклонной доски, верх которой идёт из p0 в p1 (точки Godot)."""
    a, b = Vector(p0), Vector(p1)
    d = b - a
    horiz = math.hypot(d.x, d.z)
    length = d.length
    yaw = math.degrees(math.atan2(d.x, d.z))
    pitch = -math.degrees(math.atan2(d.y, horiz))
    mid = (a + b) * 0.5
    return mid, yaw, pitch, length


def col_ramp(name, p0, p1, width, thick=1.0):
    mid, yaw, pitch, length = ramp_frame(p0, p1, width)
    # сдвинуть вниз на половину толщины по нормали доски
    n = M((0, 0, 0), yaw, pitch).to_3x3() @ Vector((0, 0, 1))   # «вверх» доски в Блендере
    c = Vector(mid) - Vector((n.x, n.z, -n.y)) * (thick * 0.5)
    return col_box(name, (width, thick, length), (c.x, c.y, c.z), yaw, pitch)


def light(kind, pos, color, energy, rng, tag=""):
    """Пустышка-лампа: L_<вид>_<r>_<g>_<b>_<энергия*100>_<радиус*10>_<тег>."""
    n = "L_%s_%d_%d_%d_%d_%d_%s" % (kind, color[0] * 100, color[1] * 100, color[2] * 100, energy * 100, rng * 10, tag)
    e = bpy.data.objects.new(n, None)
    e.location = P(*pos)
    kit.link(e)
    LIGHTS.append(e)
    return e


def mark(name, pos, yaw=0.0, **extra):
    """Точка геймплея: пишется в playroom.json (позиция в см, yaw в градусах)."""
    MARKS[name] = dict({"pos": [round(pos[0], 3), round(pos[1], 3), round(pos[2], 3)], "yaw": yaw}, **extra)


def dyn(name, objs, pivot=(0, 0, 0)):
    """Слить детали в подвижный объект DYN_<name> с началом координат в pivot (Godot)."""
    objs = _flat(objs)
    o = kit.join(objs, "DYN_" + name)
    piv = P(*pivot)
    o.data.transform(Matrix.Translation(-piv))
    o.location = piv
    DYN.append(o)
    return o


def rnd(a, b):
    return random.uniform(a, b)


def sweep(name, path, profile, mats, closed=False, caps=True, up_hint=(0, 1, 0), v_scale=1.0, mat_of=None):
    """Протяжка 2D-профиля [(вбок, вверх)] по пути [точки Godot] (рельсы, горка, трасса).
    closed — путь замкнут (кольцо дороги). Профиль — замкнутый контур против часовой."""
    pts = [Vector(p) for p in path]
    n = len(pts)
    up0 = Vector(up_hint)
    frames = []
    for i in range(n):
        if closed:
            a, b = pts[(i - 1) % n], pts[(i + 1) % n]
        else:
            a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        t = (b - a).normalized()
        side = t.cross(up0)
        if side.length < 1e-6:
            side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(t).normalized()
        frames.append((t, side, up))
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    k = len(profile)
    rings = []
    for i, p in enumerate(pts):
        t, s, u = frames[i]
        rings.append([bm.verts.new(P(*(p + s * q[0] + u * q[1]))) for q in profile])
    dist = [0.0]
    for i in range(1, n):
        dist.append(dist[-1] + (pts[i] - pts[i - 1]).length)
    if closed:
        dist.append(dist[-1] + (pts[0] - pts[-1]).length)
    segs = n if closed else n - 1
    for i in range(segs):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for j in range(k):
            j1 = (j + 1) % k
            f = bm.faces.new([r0[j], r0[j1], r1[j1], r1[j]])
            if mat_of:
                f.material_index = mat_of(j)
            for l, (uu, vv) in zip(f.loops, [(j / k, dist[i]), ((j + 1) / k, dist[i]),
                                             ((j + 1) / k, dist[i + 1]), (j / k, dist[i + 1])]):
                l[uv].uv = (uu, vv / v_scale)
    if caps and not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    finish(o, 35.0)
    return o


def oval_path(cx, cz, half_len, radius, y, step=2.0):
    """Овал «стадион»: прямые вдоль X длиной 2*half_len, полукруги радиуса radius (против часовой сверху)."""
    pts = []
    L = 2 * half_len
    nstr = max(2, int(L / step))
    narc = max(6, int(math.pi * radius / step))
    # нижняя прямая (z = cz + radius), слева направо
    for i in range(nstr):
        pts.append((cx - half_len + L * i / nstr, y, cz + radius))
    for i in range(narc):
        a = math.pi / 2 - math.pi * i / narc
        pts.append((cx + half_len + radius * math.cos(a), y, cz + radius * math.sin(a)))
    for i in range(nstr):
        pts.append((cx + half_len - L * i / nstr, y, cz - radius))
    for i in range(narc):
        a = -math.pi / 2 - math.pi * i / narc
        pts.append((cx - half_len + radius * math.cos(a), y, cz + radius * math.sin(a)))
    return pts


def col_sweep(name, path, profile, closed=False):
    o = sweep(name + "-colonly", path, profile, [mat("collider", (1, 0, 1), 1.0)], closed=closed)
    o.modifiers.clear()
    COLS.append(o)
    return o


def helix(name, center, r, pitch, turns, wire_r, mats, axis_dir=(1, 0, 0), bend=0.0, sides=8, steps_per_turn=24):
    """Пружинка-«слинки»: спираль вдоль оси axis_dir (Godot), можно изогнуть дугой (bend — радиус дуги)."""
    ax = Vector(axis_dir).normalized()
    side = ax.cross(Vector((0, 1, 0)))
    if side.length < 1e-6:
        side = Vector((1, 0, 0))
    side.normalize()
    up = side.cross(ax).normalized()
    pts = []
    N = int(turns * steps_per_turn)
    length = pitch * turns
    for i in range(N + 1):
        t = i / N
        a = TAU * turns * t
        s = (t - 0.5) * length
        c = Vector(center) + ax * s
        if bend > 0:
            # изгиб дугой вверх: точка на окружности радиуса bend
            ang = s / bend
            c = Vector(center) + ax * (bend * math.sin(ang)) + up * (bend * (1 - math.cos(ang)))
            axl = (ax * math.cos(ang) + up * math.sin(ang)).normalized()
            upl = axl.cross(side).normalized() * -1
        else:
            upl = up
        p = c + side * (r * math.cos(a)) + upl * (r * math.sin(a))
        pts.append((p.x, p.y, p.z))
    return gtube(name, pts, wire_r, mats=mats, sides=sides, caps='round')
