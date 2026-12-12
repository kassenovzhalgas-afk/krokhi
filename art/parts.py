"""Детали платы в реальных размерах (мм). Каждая функция строит деталь
в начале координат Блендера (плата — плоскость z=0, деталь стоит на ней)
и возвращает список объектов."""
import math
import bmesh
from mathutils import Vector, Matrix
from kit import (mat, lathe, tube, box, cylinder, disk, rect_pad, fillet, mesh_obj,
                 finish, join, text_mesh, TAU, _rounded_rect)

PAD_Z0, PAD_Z1 = 0.0, 0.07

BANDS = {
    "black": (0.02, 0.02, 0.022), "brown": (0.28, 0.12, 0.045), "red": (0.62, 0.05, 0.035),
    "orange": (0.85, 0.32, 0.03), "yellow": (0.88, 0.68, 0.05), "green": (0.05, 0.36, 0.1),
    "blue": (0.03, 0.12, 0.6), "violet": (0.32, 0.08, 0.5), "gray": (0.32, 0.32, 0.34),
    "white": (0.85, 0.85, 0.82), "gold": (0.83, 0.62, 0.22), "silver": (0.75, 0.76, 0.78),
}


def M():
    """Общие материалы (имена — ключи для библиотеки материалов в Godot)."""
    return {
        "tin": mat("tin", (0.80, 0.80, 0.82), 0.2, 1.0),
        "solder": mat("solder", (0.84, 0.84, 0.86), 0.12, 1.0),
        "lead": mat("lead", (0.78, 0.78, 0.80), 0.22, 1.0),
        "hole": mat("hole", (0.02, 0.02, 0.02), 0.6, 0.0),
        "res_body": mat("res_body", (0.72, 0.58, 0.40), 0.32),
        "res_burnt": mat("res_burnt", (0.025, 0.022, 0.02), 0.9),
        "epoxy_black": mat("epoxy_black", (0.025, 0.025, 0.028), 0.55),
        "cap_sleeve": mat("cap_sleeve", (0.06, 0.10, 0.30), 0.3),
        "cap_top": mat("cap_top", (0.80, 0.81, 0.83), 0.35, 1.0),
        "cap_rubber": mat("cap_rubber", (0.05, 0.05, 0.05), 0.8),
        "ceramic_orange": mat("ceramic_orange", (0.70, 0.30, 0.07), 0.35),
        "resonator": mat("resonator", (0.80, 0.52, 0.12), 0.4),
        "led_epoxy": mat("led_epoxy", (0.75, 0.78, 0.95), 0.03, 0.0, alpha=0.25),
        "led_frame": mat("led_frame", (0.80, 0.80, 0.82), 0.18, 1.0),
        "led_die": mat("led_die", (0.12, 0.05, 0.10), 0.3, 0.0),
        "gold_wire": mat("gold_wire", (1.0, 0.78, 0.34), 0.2, 1.0),
        "steel": mat("steel", (0.62, 0.63, 0.66), 0.28, 1.0),
        "nickel": mat("nickel", (0.72, 0.72, 0.70), 0.18, 1.0),
        "copper": mat("copper", (0.95, 0.60, 0.45), 0.25, 1.0),
        "pvc_red": mat("pvc_red", (0.60, 0.03, 0.02), 0.32),
        "pvc_black": mat("pvc_black", (0.02, 0.02, 0.022), 0.35),
        "battery_wrap": mat("battery_wrap", (0.1, 0.1, 0.1), 0.3),
        "rubber_red": mat("rubber_red", (0.70, 0.06, 0.05), 0.5),
        "carbon": mat("carbon", (0.03, 0.03, 0.03), 0.85),
        "silk": mat("silk", (0.92, 0.92, 0.88), 0.7),
        "print_white": mat("print_white", (0.92, 0.92, 0.9), 0.6),
    }


# ----------------------------------------------------------- пайка и площадки

def th_pad(name, x, y, m, r=0.9, hole=0.42, with_hole=True):
    """Сквозная площадка (лужёное кольцо) + тёмный канал отверстия."""
    objs = [disk(name, r, PAD_Z0, PAD_Z1, (x, y), [m["tin"]], segs=28, hole=hole if with_hole else 0.0)]
    if with_hole:
        objs.append(disk(name + "_h", hole, -1.2, PAD_Z1 - 0.02, (x, y), [m["hole"]], segs=20))
    return objs


def solder_joint(name, x, y, m, pad_r=0.9, lead_r=0.3, height=1.0):
    prof = [(pad_r * 0.98, PAD_Z1 - 0.01), (pad_r * 0.94, PAD_Z1 + 0.05), (pad_r * 0.80, 0.16),
            (pad_r * 0.62, 0.27), (lead_r * 1.9, 0.45), (lead_r * 1.45, 0.68),
            (lead_r * 1.18, height * 0.9), (lead_r * 1.02, height), (lead_r * 0.6, height + 0.03), (0.0, height + 0.04)]
    o = lathe(name, prof, [m["solder"]], segs=28)
    o.location = (x, y, 0)
    return o


# ----------------------------------------------------------------- резистор

def _res_profile():
    L = 6.3
    h = L / 2
    pts = [(0.0, -h - 0.05), (0.32, -h - 0.04), (0.78, -h + 0.04), (1.08, -h + 0.25), (1.2, -h + 0.55),
           (1.2, -h + 0.95), (1.1, -h + 1.35), (1.0, -h + 1.75), (1.0, h - 1.75), (1.1, h - 1.35),
           (1.2, h - 0.95), (1.2, h - 0.55), (1.08, h - 0.25), (0.78, h - 0.04), (0.32, h + 0.04), (0.0, h + 0.05)]
    # дополнительные кольца на границах полос
    cuts = [-2.25, -1.8, -1.35, -0.95, -0.55, -0.15, 1.6, 2.05]
    out = []
    for i in range(len(pts) - 1):
        (r0, z0), (r1, z1) = pts[i], pts[i + 1]
        out.append(pts[i])
        for c in cuts:
            if z0 < c < z1:
                t = (c - z0) / (z1 - z0)
                out.append((r0 + (r1 - r0) * t, c))
    out.append(pts[-1])
    return out


BAND_SPANS = [(-2.25, -1.8), (-1.35, -0.95), (-0.55, -0.15), (1.6, 2.05)]


def resistor(name, bands, m, burnt=False, pitch=10.16, body_h=1.6):
    """Выводной резистор 0,25 Вт, выводы загнуты вниз под шаг pitch.
    Начало координат — середина между отверстиями на уровне платы."""
    prof = _res_profile()
    body_mat = m["res_burnt"] if burnt else m["res_body"]
    mats = [body_mat]
    band_mats = []
    for b in bands:
        bm_ = mat("band_" + b, BANDS[b], 0.3, 1.0 if b in ("gold", "silver") else 0.0)
        band_mats.append(bm_)
    if not burnt:
        mats += band_mats

    def mat_of(i):
        if burnt:
            return 0
        zc = (prof[i][1] + prof[i + 1][1]) * 0.5
        for k, (a, b) in enumerate(BAND_SPANS):
            if a < zc < b:
                return 1 + k
        return 0

    body = lathe(name + "_body", prof, mats, segs=40, mat_of=mat_of)
    # тело лежит вдоль X
    body.rotation_euler = (0, math.radians(90), 0)
    body.location = (0, 0, body_h)
    objs = [body]
    hw = pitch / 2
    for s in (-1, 1):
        pts = fillet([(s * 3.1, 0, body_h), (s * (hw), 0, body_h), (s * hw, 0, -1.0)], 0.55, 5)
        objs.append(tube(name + ("_legL" if s < 0 else "_legR"), pts, 0.3, [m["lead"]], sides=12, caps='flat'))
    return objs


# ---------------------------------------------------------------- конденсаторы

def electrolytic(name, m, d=6.3, h=11.0, pitch=2.5):
    r = d / 2
    prof = [(0.0, 0.25), (r - 0.5, 0.25), (r - 0.15, 0.32), (r, 0.6), (r, h - 1.9), (r - 0.22, h - 1.65),
            (r - 0.22, h - 1.35), (r, h - 1.1), (r, h - 0.3), (r - 0.12, h - 0.06), (r - 0.4, h),
            (r - 0.45, h - 0.05), (0.0, h - 0.05)]

    def mat_of(i):
        z = (prof[i][1] + prof[i + 1][1]) * 0.5
        rr = (prof[i][0] + prof[i + 1][0]) * 0.5
        if z > h - 0.2 and rr < r - 0.35:
            return 1
        if z < 0.3:
            return 2
        return 0

    o = lathe(name, prof, [m["cap_sleeve"], m["cap_top"], m["cap_rubber"]], segs=56, mat_of=mat_of)
    # UV по высоте корпуса для принта
    me = o.data
    uv = me.uv_layers.active
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            u = (math.atan2(v.y, v.x) / TAU) % 1.0
            uv.data[li].uv = (uv.data[li].uv[0], (v.z - 0.25) / (h - 0.25))
    # насечка клапана на крышке (буква K)
    vent = []
    for a in (90, 210, 330):
        rad = math.radians(a)
        p0 = Vector((0, 0, h - 0.04))
        p1 = Vector((math.cos(rad) * (r - 0.8), math.sin(rad) * (r - 0.8), h - 0.04))
        vent.append(tube(name + f"_vent{a}", [p0, p1], 0.09, [m["epoxy_black"]], sides=8, caps='round'))
    legs = []
    for s in (-1, 1):
        legs.append(tube(name + ("_legA" if s > 0 else "_legK"), [(s * pitch / 2, 0, 0.3), (s * pitch / 2, 0, -1.0)],
                         0.3, [m["lead"]], sides=12, caps='flat'))
    return [o] + vent + legs


def ceramic_disc(name, m, pitch=5.08):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=20, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 2.4, v.co.y * 1.05, v.co.z * 2.25))
    o = mesh_obj(name, bm, [m["ceramic_orange"]])
    o.location = (0, 0, 3.6)
    finish(o, None)
    objs = [o]
    for s in (-1, 1):
        pts = fillet([(s * 1.0, 0, 2.0), (s * 1.3, 0, 1.2), (s * pitch / 2, 0, 0.6), (s * pitch / 2, 0, -1.0)], 0.4, 4)
        objs.append(tube(name + ("_legL" if s < 0 else "_legR"), pts, 0.25, [m["lead"]], sides=10, caps='flat'))
    # «капля» смолы на выводах
    for s in (-1, 1):
        drip = lathe(name + ("_dripL" if s < 0 else "_dripR"), [(0.0, 1.4), (0.35, 1.45), (0.45, 1.75), (0.3, 2.1), (0.0, 2.2)],
                     [m["ceramic_orange"]], segs=16)
        drip.location = (s * 1.05, 0, 0)
    return objs


# ---------------------------------------------------------------- светодиод

def ir_led(name, m, axis_h=3.2, leg_back=4.2):
    """5-мм ИК-светодиод лёжа: купол смотрит вдоль −Y Блендера... см. build: повернём."""
    r = 2.5
    prof = [(0.0, 0.0), (2.9, 0.0), (2.95, 0.08), (2.95, 0.95), (2.9, 1.0), (r, 1.0), (r, 5.9)]
    for k in range(1, 9):
        a = (math.pi / 2) * k / 8
        prof.append((r * math.cos(a), 5.9 + r * math.sin(a)))
    prof[-1] = (0.0, 5.9 + r)
    shell = lathe(name + "_epoxy", prof, [m["led_epoxy"]], segs=48)
    # рамка внутри: катод-«наковальня» с чашкой и анод-«стойка»
    inner = []
    inner.append(box(name + "_anvil", (1.7, 0.42, 3.6), (-0.55, 0, 2.6), [m["led_frame"]], bevel=0.05))
    inner.append(lathe(name + "_cup", [(0.0, 4.3), (0.55, 4.3), (0.75, 4.75), (0.62, 4.75), (0.42, 4.45), (0.0, 4.45)],
                       [m["led_frame"]], segs=24, center=(-0.55, 0, 0)))
    inner.append(box(name + "_die", (0.32, 0.32, 0.12), (-0.55, 0, 4.5), [m["led_die"]]))
    inner.append(box(name + "_post", (0.6, 0.42, 3.9), (0.85, 0, 2.75), [m["led_frame"]], bevel=0.05))
    bw = [Vector((-0.55, 0, 4.58)), Vector((-0.2, 0, 5.15)), Vector((0.45, 0, 5.2)), Vector((0.85, 0, 4.72))]
    inner.append(tube(name + "_bond", fillet(bw, 0.3, 4), 0.025, [m["gold_wire"]], sides=6, caps=None))
    parts = [shell] + inner
    # положить на бок: ось Z детали -> +Y Блендера (в Godot это −Z — к телевизору)
    rot = Matrix.Rotation(math.radians(-90), 4, 'X')
    for o in parts:
        o.matrix_world = Matrix.Translation((0, 0, axis_h)) @ rot @ o.matrix_world
    # ножки: из основания назад (−Y Блендера), загиб вниз в отверстия
    legs = []
    for s, nm, x_in in ((-1, "_legK", -0.55), (1, "_legA", 0.85)):
        x = s * 1.27
        pts = fillet([(x_in, 1.0, axis_h), (x_in, -0.7, axis_h), (x, -1.7, axis_h), (x, -leg_back, axis_h),
                      (x, -leg_back, -1.0)], 0.5, 5)
        legs.append(tube(name + nm, pts, 0.24, [m["lead"]], sides=10, caps='flat'))
    return parts + legs


# ---------------------------------------------------------------- микросхема

def dip16(name, m, rows=7.62, pitch=2.54, n=8, body=(6.35, 19.3, 3.3), stand=0.5):
    w, l, h = body
    objs = [box(name + "_body", (w, l, h), (0, 0, stand + h / 2), [m["epoxy_black"]], bevel=0.18, segs=3)]
    # ключ: полукруглая выемка и точка у 1-й ножки
    objs.append(cylinder(name + "_notch", 0.75, 0.2, (0, l / 2 - 0.02, stand + h - 0.05), [m["hole"]], segs=24))
    objs.append(cylinder(name + "_dot", 0.45, 0.06, (-w / 2 + 1.2, l / 2 - 1.6, stand + h + 0.0), [m["hole"]], segs=20))
    for side in (-1, 1):
        for i in range(n):
            y = (i - (n - 1) / 2) * pitch
            x0 = side * w / 2
            objs.append(box(f"{name}_tab{side}_{i}", (0.9, 1.5, 0.25), (x0 + side * 0.4, y, stand + 1.0), [m["lead"]], bevel=0.05))
            objs.append(box(f"{name}_pin{side}_{i}", (0.25, 0.5, 2.2), (side * rows / 2, y, stand + 0.0), [m["lead"]], bevel=0.04))
            objs.append(box(f"{name}_sh{side}_{i}", (0.25, 1.2, 0.5), (side * rows / 2, y, stand + 0.95), [m["lead"]], bevel=0.04))
    return objs


def to92(name, m, h_body=4.6, stand=3.0):
    bm = bmesh.new()
    r = 2.4
    pts = []
    for k in range(25):
        a = math.radians(-20 + 220 * k / 24)
        pts.append((r * math.cos(a), r * math.sin(a)))
    pts.append((r * math.cos(math.radians(-20)), -0.9))
    pts = [(p[0], min(p[1], 2.4)) for p in pts]
    pts = [(p[0], p[1]) for p in pts]
    # D-профиль: плоская грань вдоль −Y
    pts = []
    for k in range(25):
        a = math.radians(-15 + 210 * k / 24)
        pts.append((r * math.cos(a), r * math.sin(a)))
    top = [bm.verts.new((p[0], p[1] + 0.6, stand + h_body)) for p in pts]
    bot = [bm.verts.new((p[0], p[1] + 0.6, stand)) for p in pts]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    k = len(pts)
    for i in range(k):
        i1 = (i + 1) % k
        bm.faces.new([bot[i], bot[i1], top[i1], top[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mesh_obj(name + "_body", bm, [m["epoxy_black"]])
    finish(o, 35.0, 0.12, 2)
    objs = [o]
    for i, x in enumerate((-2.54, 0.0, 2.54)):
        pts = fillet([(x * 0.5, 0, stand + 0.2), (x * 0.5, 0, stand - 0.8), (x, 0, stand - 1.8), (x, 0, -1.0)], 0.5, 4)
        objs.append(tube(f"{name}_leg{i}", pts, 0.22, [m["lead"]], sides=10, caps='flat'))
    return objs


def resonator(name, m, size=(7.2, 3.4, 7.6), stand=0.8):
    sx, sy, sz = size
    o = box(name + "_body", (sx, sy, sz), (0, 0, stand + sz / 2), [m["resonator"]], bevel=1.1, segs=4)
    objs = [o]
    for s in (-1, 1):
        objs.append(tube(name + ("_legL" if s < 0 else "_legR"), [(s * 2.5, 0, stand + 0.4), (s * 2.5, 0, -1.0)], 0.26,
                         [m["lead"]], sides=10, caps='flat'))
    return objs


# ---------------------------------------------------------- контакты кнопок

def carbon_contact(name, r, m, finger=0.5, gap=0.38, rail=0.6):
    """Гребёнка из углеродной пасты под кнопкой (две встречные «расчёски»)."""
    from kit import ribbon
    objs = []
    z0, z1 = 0.0, 0.035
    for side in (-1, 1):
        arc = []
        for k in range(17):
            a = math.radians(100 + 160 * k / 16)
            arc.append((side * -r * math.cos(a) * -1 if side > 0 else r * math.cos(a), r * math.sin(a)))
        arc = []
        for k in range(17):
            a = math.radians(105 + 150 * k / 16)
            x = r * math.cos(a)
            y = r * math.sin(a)
            arc.append((x * side * -1, y))
        objs.append(ribbon(f"{name}_rail{side}", arc, rail, z0, z1, [m["carbon"]]))
    step = finger + gap
    count = int((2 * r - 2 * rail) / step)
    for i in range(count):
        y = -r + rail + gap + finger / 2 + i * step
        if abs(y) > r - rail:
            continue
        side = -1 if i % 2 == 0 else 1
        xr = math.sqrt(max(r * r - y * y, 0.0))
        x_start = side * (xr - rail * 0.6)
        x_end = -side * (xr - rail - gap - 0.15)
        objs.append(ribbon(f"{name}_f{i}", [(x_start, y), (x_end, y)], finger, z0, z1 - 0.004, [m["carbon"]]))
    return objs


# ---------------------------------------------------------------- батарейка

def battery_aaa(name, m, d=10.5, length=44.5):
    """Лежит вдоль оси Z (строим вертикально, плюс — сверху)."""
    r = d / 2
    prof = [(0.0, 0.0), (r - 1.6, 0.0), (r - 1.1, 0.05), (r - 0.4, 0.1), (r - 0.06, 0.35), (r, 0.7),
            (r, length - 1.7), (r - 0.08, length - 1.35), (r - 0.55, length - 1.08), (r - 1.4, length - 1.0),
            (2.2, length - 1.0), (1.95, length - 0.95), (1.9, length - 0.25), (1.75, length - 0.02), (0.0, length)]

    def mat_of(i):
        z = (prof[i][1] + prof[i + 1][1]) * 0.5
        rr = max(prof[i][0], prof[i + 1][0])
        if z < 0.12 or z > length - 1.05:
            return 1
        if rr > r - 0.2:
            return 0
        return 1

    o = lathe(name, prof, [m["battery_wrap"], m["nickel"]], segs=64, mat_of=mat_of)
    me = o.data
    uv = me.uv_layers.active
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (uv.data[li].uv[0], v.z / length)
    return [o]


def spring(name, m, r0=3.3, r1=2.0, length=7.0, turns=5.5, wire=0.28):
    pts = []
    steps = int(turns * 24)
    for k in range(steps + 1):
        t = k / steps
        a = TAU * turns * t
        rr = r0 + (r1 - r0) * t
        pts.append((rr * math.cos(a), rr * math.sin(a), wire + t * length))
    return [tube(name, pts, wire, [m["steel"]], sides=10, caps='round')]


def contact_plate(name, m, w=8.0, h=8.5, t=0.3):
    objs = [box(name, (w, t, h), (0, 0, h / 2), [m["nickel"]], bevel=0.08)]
    # выпуклость для контакта
    bump = lathe(name + "_bump", [(0.0, 0.0), (1.6, 0.0), (1.2, 0.45), (0.0, 0.6)], [m["nickel"]], segs=24)
    bump.rotation_euler = (math.radians(90), 0, 0)
    bump.location = (0, -t / 2, h * 0.55)
    objs.append(bump)
    return objs


# ---------------------------------------------------------------- прочее

def screw(name, m, head_d=4.5, head_h=1.7, length=8.0, rr=1.25):
    hr = head_d / 2
    prof = [(0.0, 0.0), (hr - 0.15, 0.0), (hr, 0.12), (hr, 0.55)]
    for k in range(1, 8):
        a = (math.pi / 2) * k / 8
        prof.append((hr * math.cos(a) * 1.0, 0.55 + (head_h - 0.55) * math.sin(a)))
    prof.append((0.0, head_h))
    head = lathe(name + "_head", prof, [m["steel"]], segs=48)
    # шлиц-крест (настоящий вырез)
    import bpy
    cutters = []
    for ang in (0, 90):
        c = box(name + f"_cut{ang}", (3.0, 0.62, 1.6), (0, 0, head_h + 0.35), [m["steel"]])
        c.rotation_euler = (0, 0, math.radians(ang))
        cutters.append(c)
    cut = join(cutters, name + "_cutter")
    mod = head.modifiers.new("Cross", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.solver = 'EXACT'
    mod.object = cut
    cut.hide_render = True
    cut.hide_set(True)
    shank = cylinder(name + "_shank", rr - 0.18, length, (0, 0, -length / 2 + 0.05), [m["steel"]], segs=24)
    thread = []
    turns = length / 0.45
    steps = int(turns * 16)
    for k in range(steps + 1):
        t = k / steps
        a = TAU * turns * t
        thread.append((rr * 0.93 * math.cos(a), rr * 0.93 * math.sin(a), -t * (length - 0.6) - 0.2))
    th = tube(name + "_thread", thread, 0.16, [m["steel"]], sides=6, caps='round')
    return [head, shank, th], cut


def wire_tube(name, pts, m, color="pvc_red", r=0.7, strip=1.3, bend=1.5):
    """Провод в изоляции + зачищенный лужёный конец на последних strip мм."""
    pts = fillet(pts, bend, 6)
    # длина и точка начала зачистки с конца
    total = sum((Vector(pts[i]) - Vector(pts[i - 1])).length for i in range(1, len(pts)))
    target = total - strip
    acc = 0.0
    ins = [Vector(pts[0])]
    bare = []
    for i in range(1, len(pts)):
        a, b = Vector(pts[i - 1]), Vector(pts[i])
        seg = (b - a).length
        if acc + seg < target:
            ins.append(b)
        else:
            if not bare:
                t = (target - acc) / max(seg, 1e-6)
                mid = a.lerp(b, max(0.0, min(1.0, t)))
                ins.append(mid)
                bare.append(mid)
            bare.append(b)
        acc += seg
    objs = [tube(name + "_ins", ins, r, [m[color]], sides=18, caps='flat')]
    if len(bare) >= 2:
        objs.append(tube(name + "_core", bare, r * 0.55, [m["solder"]], sides=12, caps='round'))
    return objs
