"""Блендер-кит для «КРОХИ»: генераторы реалистичной геометрии.

Единицы: 1 Blender unit = 1 мм = 1 единица Godot.
Оси: Blender (x, y, z) -> Godot (x, z->up, -y). Функция g2b() переводит
координаты макета (Godot: x, y(вверх), z) в Blender.
"""
import bpy
import bmesh
import math
from mathutils import Vector, Matrix

TAU = math.tau


def g2b(x, y, z):
    """Godot -> Blender."""
    return Vector((x, -z, y))


# ---------------------------------------------------------------- сцена

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = 'NONE'
    return sc


def collection(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c


_current_coll = None


def use_collection(name):
    global _current_coll
    _current_coll = collection(name)
    return _current_coll


def link(obj):
    coll = _current_coll or bpy.context.scene.collection
    coll.objects.link(obj)
    return obj


# ------------------------------------------------------------- материалы

def mat(name, color=(0.8, 0.8, 0.8), rough=0.5, metal=0.0, emit=None, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    col = (color[0], color[1], color[2], 1.0)
    m.diffuse_color = col
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if alpha < 1.0:
            bsdf.inputs["Alpha"].default_value = alpha
        if emit is not None:
            bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
            bsdf.inputs["Emission Strength"].default_value = emit[3] if len(emit) > 3 else 1.0
    return m


def set_mats(obj, mats):
    # В Blender 4+ materials.clear() удаляет атрибут material_index у граней,
    # поэтому индексы запоминаем и возвращаем после смены слотов.
    me = obj.data
    idx = [p.material_index for p in me.polygons]
    if len(me.materials):
        me.materials.clear()
    for m in mats:
        me.materials.append(m)
    if any(idx):
        me.polygons.foreach_set("material_index", idx)


# ------------------------------------------------------------ финализация

def finish(obj, smooth_angle=35.0, bevel=0.0, bevel_segs=2, harden=True):
    """Гладкие нормали + острые рёбра по углу (+ фаска модификатором)."""
    me = obj.data
    me.shade_smooth()
    if smooth_angle is not None:
        me.set_sharp_from_angle(angle=math.radians(smooth_angle))
    if bevel > 0.0:
        b = obj.modifiers.new("Bevel", 'BEVEL')
        b.width = bevel
        b.segments = bevel_segs
        b.limit_method = 'ANGLE'
        b.angle_limit = math.radians(40)
        b.harden_normals = harden
        b.miter_outer = 'MITER_ARC'
    return obj


def mesh_obj(name, bm, mats, loc=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    # Слоты материалов — ДО to_mesh: без слотов Blender обрезает индексы граней до 0,
    # и у многоцветных деталей (полоски резисторов, торцы конденсаторов) оставался один цвет.
    for m in mats:
        me.materials.append(m)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    return link(obj)


def apply_transform(obj):
    me = obj.data
    me.transform(obj.matrix_basis)
    obj.matrix_basis = Matrix.Identity(4)


# ---------------------------------------------------------------- примитивы

def box(name, size, center, mats, bevel=0.0, segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    _box_uv(bm, size)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    o.location = center
    finish(o, 30.0, bevel, segs)
    return o


def _box_uv(bm, size):
    # у только что созданных граней нормаль ещё нулевая — без этого UV вырождались
    # (весь верх платы получал одну координату V, и шум шейдера тянулся полосами)
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][ax]
        for l in f.loops:
            l[uv].uv = (l.vert.co[a] + 0.5 * size[a], l.vert.co[b] + 0.5 * size[b])


def cylinder(name, r, h, center, mats, segs=32, bevel=0.0, bsegs=2, axis='Z'):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                          radius1=r, radius2=r, depth=h)
    if axis != 'Z':
        rot = Matrix.Rotation(math.radians(90), 4, 'Y' if axis == 'X' else 'X')
        bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    o.location = center
    finish(o, 40.0, bevel, bsegs)
    return o


def lathe(name, profile, mats=None, segs=48, mat_of=None, center=(0, 0, 0),
          v_scale=None, smooth_angle=50.0):
    """Тело вращения вокруг оси Z. profile: [(r, z), ...] снизу вверх.
    mat_of(i) -> индекс материала для пояса между точками i и i+1.
    UV: u — по окружности, v — по длине профиля (в мм / v_scale)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    rings = []
    for (r, z) in profile:
        if r < 1e-6:
            rings.append([bm.verts.new((0.0, 0.0, z))])
        else:
            rings.append([bm.verts.new((r * math.cos(TAU * j / segs), r * math.sin(TAU * j / segs), z))
                          for j in range(segs)])
    # длины для v
    acc = [0.0]
    for i in range(1, len(profile)):
        (r0, z0), (r1, z1) = profile[i - 1], profile[i]
        acc.append(acc[-1] + math.hypot(r1 - r0, z1 - z0))
    total = acc[-1] if v_scale is None else v_scale
    total = total or 1.0
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        mi = mat_of(i) if mat_of else 0
        va, vb = acc[i] / total, acc[i + 1] / total
        for j in range(segs):
            j1 = (j + 1) % segs
            u0, u1 = j / segs, (j + 1) / segs
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                verts = [a[0], b[j1], b[j]]
                uvs = [((u0 + u1) * 0.5, va), (u1, vb), (u0, vb)]
            elif len(b) == 1:
                verts = [a[j], a[j1], b[0]]
                uvs = [(u0, va), (u1, va), ((u0 + u1) * 0.5, vb)]
            else:
                verts = [a[j], a[j1], b[j1], b[j]]
                uvs = [(u0, va), (u1, va), (u1, vb), (u0, vb)]
            try:
                f = bm.faces.new(verts)
            except ValueError:
                continue
            f.material_index = mi
            for l, t in zip(f.loops, uvs):
                l[uv].uv = t
    o = mesh_obj(name, bm, mats or [mat("default")])
    o.location = center
    finish(o, smooth_angle)
    return o


def _frames(pts):
    """Параллельный перенос рамок вдоль ломаной (без скручивания)."""
    tans = []
    n = len(pts)
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = (pts[i + 1] - pts[i]).normalized() + (pts[i] - pts[i - 1]).normalized()
        tans.append(t.normalized())
    up = Vector((0, 0, 1)) if abs(tans[0].z) < 0.9 else Vector((1, 0, 0))
    nrm = tans[0].cross(up).normalized()
    frames = []
    for i in range(n):
        if i > 0:
            axis = tans[i - 1].cross(tans[i])
            if axis.length > 1e-8:
                ang = tans[i - 1].angle(tans[i])
                nrm = Matrix.Rotation(ang, 3, axis.normalized()) @ nrm
        nrm = (nrm - tans[i] * nrm.dot(tans[i])).normalized()
        frames.append((tans[i], nrm, tans[i].cross(nrm).normalized()))
    return frames


def fillet(pts, radius, steps=6):
    """Скругление углов 3D-ломаной дугами (гнутые ножки, провода)."""
    if len(pts) < 3 or radius <= 0:
        return [Vector(p) for p in pts]
    pts = [Vector(p) for p in pts]
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        p0, p1, p2 = pts[i - 1], pts[i], pts[i + 1]
        d0 = (p0 - p1)
        d2 = (p2 - p1)
        l0, l2 = d0.length, d2.length
        if l0 < 1e-6 or l2 < 1e-6:
            continue
        d0.normalize()
        d2.normalize()
        ang = d0.angle(d2)
        if ang > math.pi - 1e-3:
            out.append(p1)
            continue
        t = min(radius / math.tan(ang / 2), l0 * 0.49, l2 * 0.49)
        a = p1 + d0 * t
        b = p1 + d2 * t
        for k in range(steps + 1):
            s = k / steps
            q0 = a.lerp(p1, s)
            q1 = p1.lerp(b, s)
            out.append(q0.lerp(q1, s))
    out.append(pts[-1])
    return out


def tube(name, pts, radius, mats, sides=16, caps='round', v_scale=1.0, radius_fn=None):
    """Труба по 3D-ломаной (провода, ножки деталей, пружины).
    caps: 'round' | 'flat' | None. UV: u по окружности, v = длина/v_scale."""
    pts = [Vector(p) for p in pts]
    frames = _frames(pts)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    rings = []
    dist = [0.0]
    for i in range(1, len(pts)):
        dist.append(dist[-1] + (pts[i] - pts[i - 1]).length)
    for i, p in enumerate(pts):
        t, n, b = frames[i]
        r = radius_fn(i, len(pts)) if radius_fn else radius
        ring = []
        for j in range(sides):
            a = TAU * j / sides
            ring.append(bm.verts.new(p + (n * math.cos(a) + b * math.sin(a)) * r))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for j in range(sides):
            j1 = (j + 1) % sides
            f = bm.faces.new([rings[i][j], rings[i][j1], rings[i + 1][j1], rings[i + 1][j]])
            for l, (uu, vv) in zip(f.loops, [(j / sides, dist[i]), ((j + 1) / sides, dist[i]),
                                             ((j + 1) / sides, dist[i + 1]), (j / sides, dist[i + 1])]):
                l[uv].uv = (uu, vv / v_scale)
    if caps:
        for end in (0, -1):
            ring = rings[end]
            t = frames[end][0] * (-1 if end == 0 else 1)
            if caps == 'round':
                r = radius_fn(0 if end == 0 else len(pts) - 1, len(pts)) if radius_fn else radius
                prev = ring
                c = pts[end]
                for k in range(1, 4):
                    ang = (math.pi / 2) * k / 4
                    nr = []
                    for v in ring:
                        off = (v.co - c)
                        nr.append(bm.verts.new(c + off * math.cos(ang) + t * r * math.sin(ang)))
                    for j in range(sides):
                        j1 = (j + 1) % sides
                        if end == 0:
                            bm.faces.new([prev[j1], prev[j], nr[j], nr[j1]])
                        else:
                            bm.faces.new([prev[j], prev[j1], nr[j1], nr[j]])
                    prev = nr
                tip = bm.verts.new(c + t * r)
                for j in range(sides):
                    j1 = (j + 1) % sides
                    if end == 0:
                        bm.faces.new([prev[j1], prev[j], tip])
                    else:
                        bm.faces.new([prev[j], prev[j1], tip])
            else:
                if end == 0:
                    bm.faces.new(list(reversed(ring)))
                else:
                    bm.faces.new(ring)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    finish(o, 70.0)
    return o


def ribbon(name, pts2d, width, z0, z1, mats, round_ends=False):
    """Плоская дорожка (медь под маской) по 2D-ломаной в плоскости XY Блендера.
    UV.x = расстояние вдоль дорожки (для «бегущего тока» в шейдере), UV.y = поперёк."""
    pts = [Vector((p[0], p[1])) for p in pts2d]
    n = len(pts)
    hw = width * 0.5
    left, right = [], []
    for i in range(n):
        if i == 0:
            d = (pts[1] - pts[0]).normalized()
            nrm = Vector((-d.y, d.x))
            m = 1.0
        elif i == n - 1:
            d = (pts[-1] - pts[-2]).normalized()
            nrm = Vector((-d.y, d.x))
            m = 1.0
        else:
            d0 = (pts[i] - pts[i - 1]).normalized()
            d1 = (pts[i + 1] - pts[i]).normalized()
            n0 = Vector((-d0.y, d0.x))
            n1 = Vector((-d1.y, d1.x))
            nrm = (n0 + n1)
            if nrm.length < 1e-6:
                nrm = n0
            nrm.normalize()
            m = 1.0 / max(0.3, nrm.dot(n0))
        left.append(pts[i] + nrm * hw * m)
        right.append(pts[i] - nrm * hw * m)
    dist = [0.0]
    for i in range(1, n):
        dist.append(dist[-1] + (pts[i] - pts[i - 1]).length)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    TL = [bm.verts.new((p.x, p.y, z1)) for p in left]
    TR = [bm.verts.new((p.x, p.y, z1)) for p in right]
    BL = [bm.verts.new((p.x, p.y, z0)) for p in left]
    BR = [bm.verts.new((p.x, p.y, z0)) for p in right]
    for i in range(n - 1):
        f = bm.faces.new([TR[i], TR[i + 1], TL[i + 1], TL[i]])
        for l, t in zip(f.loops, [(dist[i], 0), (dist[i + 1], 0), (dist[i + 1], 1), (dist[i], 1)]):
            l[uv].uv = t
        f = bm.faces.new([TL[i], TL[i + 1], BL[i + 1], BL[i]])
        for l, t in zip(f.loops, [(dist[i], 1), (dist[i + 1], 1), (dist[i + 1], 1), (dist[i], 1)]):
            l[uv].uv = t
        f = bm.faces.new([BR[i], BR[i + 1], TR[i + 1], TR[i]])
        for l, t in zip(f.loops, [(dist[i], 0), (dist[i + 1], 0), (dist[i + 1], 0), (dist[i], 0)]):
            l[uv].uv = t
    bm.faces.new([TL[0], BL[0], BR[0], TR[0]])
    bm.faces.new([TR[-1], BR[-1], BL[-1], TL[-1]])
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    finish(o, 30.0)
    return o


def disk(name, r, z0, z1, center_xy, mats, segs=32, hole=0.0, bevel=0.0):
    """Круглая площадка (с отверстием или без)."""
    bm = bmesh.new()
    if hole <= 0:
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=r, radius2=r, depth=z1 - z0)
        bmesh.ops.translate(bm, vec=(0, 0, (z0 + z1) * 0.5), verts=bm.verts)
    else:
        outer_t, outer_b, inner_t, inner_b = [], [], [], []
        for j in range(segs):
            a = TAU * j / segs
            c, s = math.cos(a), math.sin(a)
            outer_t.append(bm.verts.new((r * c, r * s, z1)))
            outer_b.append(bm.verts.new((r * c, r * s, z0)))
            inner_t.append(bm.verts.new((hole * c, hole * s, z1)))
            inner_b.append(bm.verts.new((hole * c, hole * s, z0)))
        for j in range(segs):
            j1 = (j + 1) % segs
            bm.faces.new([outer_t[j], outer_t[j1], inner_t[j1], inner_t[j]])
            bm.faces.new([outer_b[j], outer_b[j1], outer_t[j1], outer_t[j]])
            bm.faces.new([inner_t[j], inner_t[j1], inner_b[j1], inner_b[j]])
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    o.location = (center_xy[0], center_xy[1], 0)
    finish(o, 40.0, bevel, 2)
    return o


def rect_pad(name, sx, sy, z0, z1, center_xy, mats, corner=0.25):
    bm = bmesh.new()
    pts = _rounded_rect(sx, sy, corner, 4)
    top = [bm.verts.new((p[0], p[1], z1)) for p in pts]
    bot = [bm.verts.new((p[0], p[1], z0)) for p in pts]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    k = len(pts)
    for i in range(k):
        i1 = (i + 1) % k
        bm.faces.new([bot[i], bot[i1], top[i1], top[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    o.location = (center_xy[0], center_xy[1], 0)
    finish(o, 40.0)
    return o


def _rounded_rect(sx, sy, r, steps):
    r = min(r, sx * 0.5 - 1e-4, sy * 0.5 - 1e-4)
    pts = []
    corners = [(sx / 2 - r, sy / 2 - r, 0), (-sx / 2 + r, sy / 2 - r, 90),
               (-sx / 2 + r, -sy / 2 + r, 180), (sx / 2 - r, -sy / 2 + r, 270)]
    for cx, cy, a0 in corners:
        for k in range(steps + 1):
            a = math.radians(a0 + 90 * k / steps)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def rounded_slab(name, sx, sy, z0, z1, mats, corner=1.0, steps=6, bevel=0.0):
    bm = bmesh.new()
    pts = _rounded_rect(sx, sy, corner, steps)
    top = [bm.verts.new((p[0], p[1], z1)) for p in pts]
    bot = [bm.verts.new((p[0], p[1], z0)) for p in pts]
    ft = bm.faces.new(top)
    fb = bm.faces.new(list(reversed(bot)))
    k = len(pts)
    sides = []
    for i in range(k):
        i1 = (i + 1) % k
        sides.append(bm.faces.new([bot[i], bot[i1], top[i1], top[i]]))
    _box_uv(bm, (sx, sy, z1 - z0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if isinstance(mats, (list, tuple)) and len(mats) > 1:
        for f in sides:
            f.material_index = 1
    o = mesh_obj(name, bm, mats if isinstance(mats, (list, tuple)) else [mats])
    finish(o, 30.0, bevel, 2)
    return o


# ------------------------------------------------------------------- текст

_fonts = {}


def font(path):
    if path not in _fonts:
        _fonts[path] = bpy.data.fonts.load(path)
    return _fonts[path]


def text_mesh(name, body, size, loc, mats, fnt=None, rot_z=0.0, height=0.02,
              align='CENTER', valign='CENTER', spacing=1.0):
    cu = bpy.data.curves.new(name + "_c", type='FONT')
    cu.body = body
    if fnt:
        cu.font = fnt
    cu.size = size
    cu.align_x = align
    cu.align_y = valign
    cu.extrude = height * 0.5
    cu.space_character = spacing
    cu.resolution_u = 4
    tmp = bpy.data.objects.new(name + "_tmp", cu)
    bpy.context.scene.collection.objects.link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    bpy.data.objects.remove(tmp)
    bpy.data.curves.remove(cu)
    me.name = name
    o = bpy.data.objects.new(name, me)
    set_mats(o, mats if isinstance(mats, (list, tuple)) else [mats])
    o.location = Vector(loc) + Vector((0, 0, height * 0.5))
    o.rotation_euler = (0, 0, rot_z)
    link(o)
    me.shade_flat()
    return o


# ------------------------------------------------------------------ сборка

def join(objs, name):
    """Слить объекты (с применением модификаторов) в один меш."""
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    mats = []
    for o in objs:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
        # ровно одна UV-карта с общим именем: иначе при слиянии UV разных деталей
        # расходятся по слоям «UVMap» / «UVMap.001» и палитра у части деталей ломается
        while len(me.uv_layers) > 1:
            me.uv_layers.remove(me.uv_layers[-1])
        if len(me.uv_layers) == 0:
            me.uv_layers.new(name="UVMap")
        me.uv_layers[0].name = "UVMap"
        me.transform(o.matrix_world)
        # переназначить индексы материалов в общий список
        remap = []
        for m in me.materials:
            if m not in mats:
                mats.append(m)
            remap.append(mats.index(m))
        for p in me.polygons:
            if remap:
                p.material_index = remap[p.material_index]
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    out = bpy.data.meshes.new(name)
    bm.to_mesh(out)
    bm.free()
    obj = bpy.data.objects.new(name, out)
    for m in mats:
        out.materials.append(m)
    link(obj)
    return obj


def empty(name, loc, rot=(0, 0, 0), size=1.0):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    e.location = loc
    e.rotation_euler = rot
    return link(e)


def parent(child, par):
    mw = child.matrix_world.copy()
    child.parent = par
    child.matrix_world = mw


def export_glb(path, objects=None):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    if objects:
        for o in objects:
            o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB',
                              use_selection=bool(objects), export_apply=True,
                              export_yup=True, export_texcoords=True, export_normals=True,
                              export_materials='EXPORT', export_extras=True,
                              export_cameras=False, export_lights=False)
