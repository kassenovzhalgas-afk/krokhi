"""Детская: ковёр и железная дорога, лагерь крох, сломанные устройства (с крышками),
аттракционы (экскаватор, канатки, барабаны-батуты, горка, машинки, ксилофон, домино),
телефон и компьютер, мелочи на полу. Координаты Godot, 1 = 1 см."""
import math
import random

import bpy
from mathutils import Vector, Matrix
import kit
from kit import mat, use_collection
from pgkit import S
import rk
from rk import P, gbox, gcyl, glathe, gtube, gslab, gdisk, puffy, grid_mesh, gstar, gtext, col_box, col_cyl, col_ramp, \
    light, mark, dyn, xform, rnd, sweep, col_sweep, oval_path, helix, prism

B = None
RY = 0.4   # верх ковра


def dev_mark(dev_id, pos, yaw, stand, top, lid=None, **extra):
    """Устройство-задание: центр, куда встать, где висит метка, крышка и как она открывается."""
    d = dict(stand=[round(v, 3) for v in stand], top=[round(v, 3) for v in top])
    if lid:
        d["lid"] = lid
    d.update(extra)
    mark("dev_" + dev_id, pos, yaw, **d)


def local_to_world(p, origin, yaw):
    a = math.radians(yaw)
    x, y, z = p
    return (origin[0] + x * math.cos(a) + z * math.sin(a), origin[1] + y, origin[2] - x * math.sin(a) + z * math.cos(a))


def dir_to_world(d, yaw):
    a = math.radians(yaw)
    x, y, z = d
    return (x * math.cos(a) + z * math.sin(a), y, -x * math.sin(a) + z * math.cos(a))


def ramp_vis(name, a, b, width, thick, strip, lo=0.2, hi=1.0):
    """Наклонная доска: верх идёт из a в b (как col_ramp)."""
    mid, yaw, pitch, length = rk.ramp_frame(a, b, width)
    o = gbox(name, (width, thick, length), (0, -thick / 2, 0), strip, lo, hi, bevel=min(0.3, thick * 0.4))
    return xform([o], tuple(mid), yaw, pitch)


def rug_y(x, z):
    return RY if (x - 5.0) ** 2 + (z - 5.0) ** 2 < 95.0 ** 2 else 0.0


# =============================================================================== КОВЁР

def rug(keep):
    use_collection("Rug")
    c = (5.0, 5.0)
    keep(gdisk("rug", 95, 0.0, RY, c, "rug", 0.25, 0.6, segs=96, bevel=0.15))
    keep(gdisk("rug_ring", 84, RY - 0.05, RY + 0.03, c, "mustard", 0.3, 0.9, segs=96, hole=78))
    keep(gdisk("rug_ring2", 34, RY - 0.05, RY + 0.03, c, "coral", 0.3, 0.9, segs=72, hole=30))
    keep(gdisk("rug_ring3", 60, RY - 0.05, RY + 0.02, c, "rug", 0.4, 0.76, segs=80, hole=57))
    keep(gdisk("rug_center", 12, RY - 0.05, RY + 0.03, c, "mustard", 0.3, 0.9, segs=48))
    for i in range(180):
        a = math.tau * i / 180
        r = 96.4
        keep(gbox("tassel", (0.6, 0.18, 2.6), (c[0] + r * math.cos(a), 0.09, c[1] + r * math.sin(a)), "pillow", 0.3, 0.9,
                  bevel=0.05, yaw=math.degrees(-a) + 90))


# ====================================================================== ЖЕЛЕЗНАЯ ДОРОГА

TRACK_C = (7.5, 5.0)
TRACK_HALF = 37.5
TRACK_R = 45.0


def railway(keep):
    use_collection("Railway")
    path = oval_path(TRACK_C[0], TRACK_C[1], TRACK_HALF, TRACK_R, RY, step=1.5)
    prof = [(-2.3, 0), (2.3, 0), (2.3, 1.0), (2.15, 1.2), (1.35, 1.2), (1.35, 0.75), (0.85, 0.75), (0.85, 1.2),
            (-0.85, 1.2), (-0.85, 0.75), (-1.35, 0.75), (-1.35, 1.2), (-2.15, 1.2), (-2.3, 1.0)]
    keep(sweep("track", path, prof, [S("oak", 0.35, 1.0)], closed=True))
    col_sweep("track", path, [(-3.8, 0), (3.8, 0), (2.2, 1.2), (-2.2, 1.2)], closed=True)
    # стыки «пазлом» каждые ~18 см
    total = 0.0
    nxt = 9.0
    for i in range(len(path)):
        a, b = Vector(path[i]), Vector(path[(i + 1) % len(path)])
        seg = (b - a).length
        if total + seg >= nxt:
            t = (b - a).normalized()
            p = a + t * (nxt - total)
            yaw = math.degrees(math.atan2(t.x, t.z))
            keep(gbox("track_joint", (4.7, 0.12, 0.35), (p.x, RY + 1.17, p.z), "oak", 0.0, 0.3, bevel=0.02, yaw=yaw))
            nxt += 18.0
        total += seg
    rk.PATHS["train"] = [[round(p[0], 2), round(RY + 1.2, 2), round(p[2], 2)] for p in path]

    # станция «Кроховка» у северной прямой
    st = []
    pz0, pz1 = TRACK_C[1] - TRACK_R - 11.0, TRACK_C[1] - TRACK_R - 4.0
    px0, px1 = -15.0, 30.0
    pcz = (pz0 + pz1) / 2
    st.append(gbox("platform", (px1 - px0, 3.0, pz1 - pz0), ((px0 + px1) / 2, RY + 1.5, pcz), "paper", 0.25, 0.95, bevel=0.4))
    st.append(gbox("platform_edge", (px1 - px0, 0.25, 0.7), ((px0 + px1) / 2, RY + 3.05, pz1 - 0.5), "mustard", 0.5, 1.0, bevel=0.05))
    col_box("platform", (px1 - px0, 3.0, pz1 - pz0), ((px0 + px1) / 2, RY + 1.5, pcz))
    for (x, sgn) in [(px0, -1), (px1, 1)]:
        st += ramp_vis("platform_ramp", (x + sgn * 6.2, RY, pcz), (x, RY + 3.0, pcz), pz1 - pz0, 0.8, "paper", 0.25, 0.9)
        col_ramp("platform_ramp", (x + sgn * 6.2, RY, pcz), (x, RY + 3.0, pcz), pz1 - pz0, 0.8)
    # навес, вывеска, скамейка, фонарь
    roof_y = RY + 3.0 + 13.0
    for x in (px0 + 6, px1 - 6):
        for z in (pz0 + 1.2,):
            st.append(gcyl("canopy_post", 0.45, 13.0, (x, RY + 3.0 + 6.5, z), "coral", 0.3, 1.0, segs=12))
    st.append(gbox("canopy_roof", (px1 - px0 - 6, 0.9, 8.0), ((px0 + px1) / 2, roof_y, pcz + 0.5), "coral", 0.2, 1.0, bevel=0.35,
                   pitch=6))
    st.append(gbox("canopy_trim", (px1 - px0 - 5, 0.9, 0.9), ((px0 + px1) / 2, roof_y - 0.6, pz1 + 1.4), "mustard", 0.3, 1.0, bevel=0.3))
    st.append(gbox("sign_board", (16, 3.6, 0.6), ((px0 + px1) / 2, roof_y + 3.0, pz0 + 1.5), "navy", 0.2, 0.9, bevel=0.3))
    st.append(gtext("sign_t", "КРОХОВКА", 1.9, ((px0 + px1) / 2, roof_y + 2.4, pz0 + 1.85), [S("mustard", 0.6, 1.0)],
                    fnt=B.FONT, facing="+z", depth=0.12))
    for x in ((px0 + px1) / 2 - 7, (px0 + px1) / 2 + 7):
        st.append(gcyl("sign_post", 0.25, 2.2, (x, roof_y + 1.0, pz0 + 1.5), "coral", segs=8))
    bench = [gbox("bench_seat", (8, 0.5, 2.2), (0, 2.2, 0), "oak", 0.3, 1.0, bevel=0.15),
             gbox("bench_back", (8, 2.0, 0.4), (0, 3.6, -1.0), "oak", 0.3, 1.0, bevel=0.12)]
    for sx in (-3.4, 3.4):
        bench.append(gbox("bench_leg", (0.5, 2.2, 2.0), (sx, 1.1, -0.1), "ink", bevel=0.1))
    st += xform(bench, (px0 + 12, RY + 3.0, pz0 + 1.8), 0)
    lamp = [gcyl("lamp_post", 0.3, 12, (0, 6, 0), "ink", segs=10),
            glathe("lamp_head", [(0, 0), (1.3, 0), (1.6, 1.0), (0.9, 2.2), (0.2, 2.6), (0, 2.6)], (0, 12, 0), "ink", 0.2, 0.8, segs=12),
            glathe("lamp_glass", [(0, 0), (1.0, 0), (1.2, 1.4), (0, 1.6)], (0, 10.6, 0), mats=[mat("pr_lamp_bulb", (1, 0.8, 0.5), 0.4)], segs=12)]
    st += xform(lamp, (px1 - 3, RY + 3.0, pcz - 1.0), 0)
    light("omni", (px1 - 3, RY + 3.0 + 11.0, pcz - 1.0), (1.0, 0.7, 0.4), 0.9, 34.0, "station")
    # станционные часы на навесе
    st.append(gcyl("st_clock", 1.6, 0.5, ((px0 + px1) / 2, roof_y - 2.6, pz1 + 1.4), "paper", 0.6, 1.0, axis='Z', segs=20))
    keep(st)
    mark("station", ((px0 + px1) / 2, RY + 3.0, pcz), 0, stop_x=(px0 + px1) / 2)

    # тоннель-«гора» над восточным полукругом
    arc = []
    for i in range(25):
        a = math.radians(-38 + 76 * i / 24)
        arc.append((TRACK_C[0] + TRACK_HALF + TRACK_R * math.cos(a), RY, TRACK_C[1] - TRACK_R * math.sin(a)))
    tprof = [(-10, 0), (-4.2, 0), (-4.2, 6.5), (-3.0, 9.2), (0, 10.4), (3.0, 9.2), (4.2, 6.5), (4.2, 0), (10, 0),
             (9.0, 6.0), (6.5, 11.5), (3.0, 15.0), (0, 16.2), (-3.5, 15.2), (-7.0, 11.0), (-9.2, 5.5)]
    keep(sweep("tunnel", arc, tprof, [S("green", 0.05, 1.0)], closed=False))
    col_sweep("tunnel", arc, tprof, closed=False)
    for (ia, s) in [(4, 1), (12, -1), (20, 1)]:
        p = arc[ia]
        tree = [glathe("tree_cone", [(0, 0), (3.0, 0), (2.0, 3.5), (2.6, 3.5), (1.4, 6.5), (1.8, 6.5), (0, 9.5)], (0, 0, 0),
                       "green", 0.2, 1.0, segs=10),
                gcyl("tree_trunk", 0.6, 2.0, (0, -0.8, 0), "brown", segs=8)]
        keep(xform(tree, (p[0] + s * 3.0, 15.0, p[2]), rnd(0, 90)))
    for (ia, sgn) in [(0, -1), (24, 1)]:
        p = arc[ia]
        keep(gbox("tunnel_portal", (1.2, 12.5, 10.5), (p[0], RY + 5.5, p[2] + sgn * 0.6), "plastic", 0.2, 0.9, bevel=0.5,
                  yaw=-38 if sgn < 0 else 38))

    # поезд: паровоз + вагон-«корыто» (в нём катаемся) + цистерна
    use_collection("Train")
    loco = []
    loco.append(gbox("loco_chassis", (5.2, 1.4, 14.0), (0, 1.9, 0), "ink", 0.2, 0.9, bevel=0.4))
    loco.append(gbox("loco_cab", (5.6, 6.2, 5.0), (0, 5.5, -3.6), "red", 0.15, 1.0, bevel=0.6))
    loco.append(gbox("loco_roof", (6.4, 0.8, 6.0), (0, 8.9, -3.6), "mustard", 0.3, 1.0, bevel=0.35))
    for sx in (-1, 1):
        loco.append(gbox("loco_window", (0.3, 2.2, 2.4), (sx * 2.85, 6.6, -3.6), "sky", 0.5, 1.0, bevel=0.2))
    loco.append(gcyl("loco_boiler", 2.3, 8.0, (0, 4.6, 3.0), "blue", 0.15, 1.0, axis='Z', segs=24))
    loco.append(gcyl("loco_boiler_ring", 2.45, 0.5, (0, 4.6, 1.2), "mustard", 0.3, 1.0, axis='Z', segs=24))
    loco.append(gcyl("loco_boiler_ring2", 2.45, 0.5, (0, 4.6, 5.0), "mustard", 0.3, 1.0, axis='Z', segs=24))
    loco.append(gcyl("loco_front", 2.0, 0.6, (0, 4.6, 7.1), "ink", 0.2, 0.8, axis='Z', segs=24))
    loco.append(glathe("loco_chimney", [(0, 0), (1.0, 0), (0.8, 2.0), (1.5, 3.4), (1.5, 3.9), (0, 3.9)], (0, 6.6, 5.0), "ink", 0.2, 0.9, segs=16))
    loco.append(glathe("loco_dome", [(0, 0), (1.1, 0), (1.0, 0.8), (0.5, 1.4), (0, 1.5)], (0, 6.7, 2.0), "mustard", 0.3, 1.0, segs=16))
    loco.append(glathe("loco_lamp", [(0, 0), (0.8, 0), (0.9, 0.9), (0, 1.0)], (0, 4.6, 7.4), mats=[mat("pr_lamp_bulb", (1, 0.8, 0.5), 0.4)],
                       segs=14, pitch=90))
    loco.append(gbox("loco_cowcatcher", (4.6, 1.6, 1.6), (0, 1.3, 7.6), "red", 0.2, 1.0, bevel=0.3, pitch=-28))
    for z in (-4.5, 0.0, 4.5):
        for sx in (-1, 1):
            loco.append(gcyl("loco_wheel", 1.5, 0.7, (sx * 2.75, 1.5, z), "mustard" if z else "red", 0.2, 1.0, axis='X', segs=18))
            loco.append(gcyl("loco_hub", 0.5, 0.8, (sx * 2.9, 1.5, z), "chrome", 0.3, 1.0, axis='X', segs=10))
    loco.append(gtube("loco_rod_l", [(-3.2, 1.6, -4.5), (-3.2, 1.6, 4.5)], 0.22, "chrome", sides=6))
    loco.append(gtube("loco_rod_r", [(3.2, 1.6, -4.5), (3.2, 1.6, 4.5)], 0.22, "chrome", sides=6))
    loco.append(gcyl("loco_hook", 0.4, 1.4, (0, 1.8, -7.6), "ink", axis='Z', segs=8))
    dyn("TRAIN_LOCO", loco, (0, 0, 0))
    w1 = []
    w1.append(gbox("w1_chassis", (5.0, 1.2, 11.0), (0, 1.8, 0), "ink", 0.2, 0.9, bevel=0.35))
    w1.append(gbox("w1_floor", (5.4, 0.8, 10.4), (0, 2.8, 0), "green", 0.2, 0.8, bevel=0.3))
    for sx in (-1, 1):
        w1.append(gbox("w1_side", (0.6, 3.0, 10.4), (sx * 2.4, 4.7, 0), "green", 0.15, 1.0, bevel=0.25))
    for sz in (-1, 1):
        w1.append(gbox("w1_end", (5.4, 3.0, 0.6), (0, 4.7, sz * 4.9), "green", 0.15, 1.0, bevel=0.25))
    w1.append(gbox("w1_rim", (5.8, 0.5, 11.0), (0, 6.3, 0), "mustard", 0.3, 1.0, bevel=0.2))
    w1.append(gbox("w1_rim_in", (4.2, 0.55, 9.4), (0, 6.3, 0), "green", 0.0, 0.4, bevel=0.1))
    w1.append(gbox("w1_seat", (4.0, 0.8, 2.5), (0, 3.6, -2.5), "oak", 0.3, 1.0, bevel=0.25))
    for z in (-3.4, 3.4):
        for sx in (-1, 1):
            w1.append(gcyl("w1_wheel", 1.3, 0.6, (sx * 2.6, 1.3, z), "mustard", 0.2, 1.0, axis='X', segs=16))
    w1.append(gcyl("w1_hook", 0.4, 1.2, (0, 1.8, 6.0), "ink", axis='Z', segs=8))
    dyn("TRAIN_W1", w1, (0, 0, 0))
    w2 = []
    w2.append(gbox("w2_chassis", (5.0, 1.2, 11.0), (0, 1.8, 0), "ink", 0.2, 0.9, bevel=0.35))
    w2.append(gcyl("w2_tank", 2.5, 9.6, (0, 5.0, 0), "coral", 0.15, 1.0, axis='Z', segs=24))
    for z in (-4.0, 0.0, 4.0):
        w2.append(gcyl("w2_band", 2.62, 0.5, (0, 5.0, z), "paper", 0.4, 1.0, axis='Z', segs=24))
    w2.append(glathe("w2_cap", [(0, 0), (0.9, 0), (0.8, 0.9), (0, 1.0)], (0, 7.4, 0), "mustard", 0.3, 1.0, segs=12))
    for z in (-3.4, 3.4):
        for sx in (-1, 1):
            w2.append(gcyl("w2_wheel", 1.3, 0.6, (sx * 2.6, 1.3, z), "mustard", 0.2, 1.0, axis='X', segs=16))
    w2.append(gcyl("w2_hook", 0.4, 1.2, (0, 1.8, 6.0), "ink", axis='Z', segs=8))
    dyn("TRAIN_W2", w2, (0, 0, 0))
    mark("train", (0, 0, 0), 0, loco_len=14.0, w1_len=11.0, w2_len=11.0, gap=1.4, seat_w1=[0, 3.9, 1.0])


# ===================================================================== ЛАГЕРЬ КРОХ (спавн)

def camp(keep):
    use_collection("Camp")
    C = (-36.0, RY, 97.0)
    cp = []
    # спичечный коробок-кровать: ящик выдвинут, внутри одеяльце и подушка
    mbx = [gbox("mb_sleeve", (5.6, 1.8, 3.8), (0, 0.9, 0), "red", 0.2, 1.0, bevel=0.15),
           gbox("mb_label", (3.6, 0.06, 2.4), (0, 1.83, 0), "paper", 0.6, 1.0, bevel=0.02),
           gbox("mb_tray", (5.2, 1.4, 3.5), (3.4, 0.75, 0), "oak", 0.3, 1.0, bevel=0.1),
           puffy("mb_blanket", (3.6, 0.6, 3.0), (3.8, 1.3, 0), "blanket", 0.3, 1.0, puff=0.5, cuts=4),
           puffy("mb_pillow", (1.2, 0.7, 2.0), (1.6, 1.4, 0), "pillow", 0.3, 1.0, puff=0.6, cuts=4)]
    mbx.append(gtext("mb_t", "СПИЧКИ", 0.55, (0, 1.9, 0), [S("navy", 0.3, 0.8)], fnt=B.FONT, facing="up", depth=0.03))
    cp += xform(mbx, (C[0] - 6, C[1], C[2] + 4), 30)
    col_box("matchbox", (5.6, 1.8, 3.8), (C[0] - 6, C[1] + 0.9, C[2] + 4), yaw=30)
    # катушка-стол, напёрстки-табуретки
    spool = glathe("spool", [(0, 0), (2.2, 0), (2.2, 0.35), (1.3, 0.45), (1.3, 2.25), (2.2, 2.35), (2.2, 2.7), (0, 2.7)],
                   (C[0] + 2, C[1], C[2] - 1), "oak", 0.3, 1.0, segs=28)
    thread = gcyl("spool_thread", 1.55, 1.75, (C[0] + 2, C[1] + 1.35, C[2] - 1), "teal", 0.3, 1.0, segs=28, bevel=0.3)
    cp += [spool, thread]
    col_cyl("spool", 2.2, 2.7, (C[0] + 2, C[1] + 1.35, C[2] - 1))
    cap = glathe("bottle_cap", [(0, 0), (1.3, 0), (1.45, 0.6), (1.3, 0.62), (0, 0.62)], (C[0] + 2, C[1] + 2.7, C[2] - 1), "red", 0.3, 1.0, segs=21)
    cp.append(cap)
    for (dx, dz) in [(5.0, -0.5), (-0.6, -4.2)]:
        cp.append(glathe("thimble", [(0, 1.7), (0.95, 1.7), (1.1, 1.2), (1.15, 0), (0, 0)], (C[0] + 2 + dx, C[1], C[2] - 1 + dz),
                         "chrome", 0.2, 1.0, segs=20))
    # «костёр»: оранжевый светодиод в кольце гаек
    fire_c = (C[0] + 8.0, C[1], C[2] + 6.0)
    for k in range(6):
        a = math.tau * k / 6
        nut = gcyl("nut", 0.7, 0.5, (fire_c[0] + 1.8 * math.cos(a), fire_c[1] + 0.25, fire_c[2] + 1.8 * math.sin(a)), "chrome", 0.2, 1.0,
                   segs=6, yaw=rnd(0, 60))
        cp.append(nut)
    cp.append(glathe("fire_led", [(0, 0), (0.55, 0), (0.6, 0.7), (0.45, 1.1), (0, 1.25)], fire_c, mats=[mat("pr_camp_fire", (1, 0.5, 0.15), 0.3)], segs=14))
    for sx in (-0.25, 0.25):
        cp.append(gtube("fire_leg", [(fire_c[0] + sx, fire_c[1] + 0.1, fire_c[2]), (fire_c[0] + sx, fire_c[1] - 0.4, fire_c[2])],
                        0.06, "chrome", sides=4))
    light("omni", (fire_c[0], fire_c[1] + 2.2, fire_c[2]), (1.0, 0.52, 0.2), 1.3, 26.0, "campfire")
    # палатка из игральной карты
    tent = []
    for s in (-1, 1):
        tent.append(gbox("card", (5.6, 0.08, 4.0), (0, 1.6, s * 1.1), "paper", 0.6, 1.0, bevel=0.02, pitch=s * 54))
    tent.append(gstar("card_mark", 0.8, 0.35, 0.05, (0, 1.6, -1.2), [S("red", 0.4, 1.0)], facing="-z"))
    cp += xform(tent, (C[0] - 9, C[1], C[2] - 6), 70)
    # флажок «КРОХИ»
    cp.append(gcyl("toothpick", 0.1, 7.5, (C[0] - 2, C[1] + 3.75, C[2] + 9), "oak", segs=6))
    flag = [gbox("flag", (3.8, 2.2, 0.05), (1.95, 6.3, 0), "coral", 0.4, 1.0, bevel=0.01),
            gtext("flag_t", "КРОХИ", 0.6, (1.95, 6.1, 0.04), [S("paper", 0.8, 1.0)], fnt=B.FONT, facing="+z", depth=0.02)]
    cp += xform(flag, (C[0] - 2, C[1], C[2] + 9), 20)
    keep(cp)
    mark("spawn", (-22.0, RY, 90.0), 180.0)
    mark("camp", C, 0)
    mark("npc_a", (C[0] + 3.5, C[1], C[2] + 3.2), 160.0)
    mark("npc_b", (C[0] - 3.5, C[1], C[2] - 0.5), 120.0)


# =============================================================================== УСТРОЙСТВА

def remote(keep):
    use_collection("Devices")
    O, YAW = (-10.0, RY, 78.0), 188.0       # ИК-глазок смотрит на телевизор (+Z)
    body = [gbox("rm_bottom", (5.0, 1.0, 18.0), (0, 0.5, 0), "ink", 0.1, 0.8, bevel=0.45),
            gbox("rm_pcb", (4.3, 0.15, 16.6), (0, 1.0, 0), "pcb", 0.4, 1.0, bevel=0.05)]
    for (x, z, sx, sz) in [(0.6, -3.0, 1.3, 1.3), (-1.0, 2.5, 0.8, 1.6), (1.2, 4.6, 0.6, 0.9)]:
        body.append(gbox("rm_chip", (sx, 0.3, sz), (x, 1.2, z), "black", 0.2, 0.8, bevel=0.05))
    for k in range(2):
        body.append(gcyl("rm_bat", 0.68, 5.0, (-1.05 + 2.1 * k, 1.75, 5.8), "navy", 0.2, 1.0, axis='Z', segs=16))
        body.append(gcyl("rm_bat_top", 0.7, 0.8, (-1.05 + 2.1 * k, 1.75, 3.6 if k else 8.0), "mustard", 0.3, 1.0, axis='Z', segs=16))
    body.append(glathe("rm_led", [(0, 0), (0.3, 0), (0.32, 0.5), (0, 0.75)], (0, 1.1, -9.0), mats=[B.M_GLASS_C], segs=10, pitch=-90))
    keep(xform(body, O, YAW))
    col_box("remote", (5.0, 2.2, 18.0), (O[0], O[1] + 1.1, O[2]), yaw=YAW)
    lid = [gbox("rm_top", (5.0, 1.1, 18.0), (0, 1.6, 0), "ink", 0.25, 0.95, bevel=0.45),
           gcyl("rm_power", 0.5, 0.3, (1.2, 2.25, -7.0), "red", 0.3, 1.0, segs=14)]
    for r in range(4):
        for c in range(3):
            lid.append(gbox("rm_num", (0.9, 0.25, 0.7), (-1.2 + 1.2 * c, 2.2, 1.6 + r * 1.15), "plastic", 0.4, 1.0, bevel=0.12))
    lid.append(glathe("rm_dpad", [(0.8, 0), (1.5, 0), (1.5, 0.25), (0.8, 0.25)], (0, 2.15, -3.0), "plastic", 0.3, 1.0, segs=24))
    lid.append(gcyl("rm_ok", 0.55, 0.3, (0, 2.25, -3.0), "mustard", 0.3, 1.0, segs=16))
    for sx in (-1, 1):
        lid.append(gbox("rm_vol", (0.8, 0.28, 2.4), (sx * 1.6, 2.2, -0.2), "plastic", 0.3, 0.9, bevel=0.15))
    lid.append(gtext("rm_brand", "КРОХА", 0.5, (0, 2.16, 7.6), [S("plastic", 0.4, 0.9)], fnt=B.FONT, facing="up", depth=0.03, yaw=180))
    lid = xform(lid, O, YAW)
    hinge = local_to_world((2.5, 1.1, 0), O, YAW)
    dyn("LID_remote", lid, hinge)
    stand = local_to_world((-5.5, 0, 2.0), O, YAW)
    dev_mark("remote", O, YAW, stand, (O[0], O[1] + 6, O[2]), lid="DYN_LID_remote", open="hinge",
             axis=list(dir_to_world((0, 0, 1), YAW)), angle=-118.0, dive=list(local_to_world((0, 2.5, 2.0), O, YAW)),
             ir=list(local_to_world((0, 1.1, -9.2), O, YAW)))


def flashlight(keep):
    use_collection("Devices")
    O, YAW = (-93.0, 0.0, -10.0), 0.0
    cy = 2.1
    fl = []
    fl.append(gcyl("fl_body", 1.6, 12.0, (0, cy, 0), "red", 0.15, 1.0, axis='X', segs=24, bevel=0.3))
    for k in range(5):
        fl.append(gcyl("fl_grip", 1.68, 0.35, (2.0 + k * 0.8, cy, 0), "ink", 0.2, 0.8, axis='X', segs=24, bevel=0.1))
    fl.append(glathe("fl_head", [(0, -6.0), (1.6, -6.0), (2.4, -9.0), (2.5, -10.5), (2.2, -10.6), (0, -10.6)], (0, cy, 0), "chrome", 0.2, 1.0,
                     segs=28, roll=90))
    fl.append(gcyl("fl_lens", 2.15, 0.2, (-10.55, cy, 0), mats=[mat("pr_flash_lens", (1.0, 0.95, 0.8), 0.1)], axis='X', segs=28, bevel=0.0))
    fl.append(gbox("fl_button", (1.4, 0.6, 1.0), (-2.0, cy + 1.55, 0), "ink", 0.2, 0.8, bevel=0.25))
    keep(xform(fl, O, YAW))
    col_box("flashlight", (17.0, 4.8, 4.8), (O[0] - 2.5, 2.4, O[2]))
    cap = [glathe("fl_cap", [(0, 6.0), (1.75, 6.0), (1.8, 6.4), (1.8, 7.8), (1.5, 8.2), (0, 8.2)], (0, cy, 0), "chrome", 0.2, 1.0,
                  segs=24, roll=-90)]
    for k in range(8):
        a = math.tau * k / 8
        cap.append(gbox("fl_knurl", (1.6, 0.18, 0.18), (6.9, cy + 1.8 * math.cos(a), 1.8 * math.sin(a)), "chrome", 0.4, 1.0, bevel=0.03))
    cap.append(gtube("fl_loop", [(8.2, cy, 0), (9.6, cy + 1.2, 0), (10.6, cy, 0), (9.6, cy - 1.2, 0), (8.2, cy, 0)], 0.15, "ink", sides=6,
                     smooth=0.6))
    cap = xform(cap, O, YAW)
    dyn("LID_flashlight", cap, local_to_world((7.0, cy, 0), O, YAW))
    dev_mark("flashlight", O, YAW, local_to_world((13.0, 0, 0), O, YAW), (O[0] + 6, 9.0, O[2]), lid="DYN_LID_flashlight",
             open="unscrew", axis=list(dir_to_world((1, 0, 0), YAW)), slide=5.0,
             dive=list(local_to_world((6.0, cy, 0), O, YAW)), beam=list(local_to_world((-10.6, cy, 0), O, YAW)),
             beam_dir=list(dir_to_world((-1, 0, 0), YAW)))


def nightlight(keep):
    use_collection("Devices")
    O, YAW = (-63.0, 47.8, -124.0), 0.0
    base = [glathe("nl_base", [(0, 0), (5.6, 0), (5.8, 0.6), (5.4, 3.0), (5.0, 3.2), (0, 3.2)], (0, 0, 0), "lilac", 0.15, 1.0, segs=40),
            gbox("nl_switch", (1.8, 0.8, 0.6), (0, 1.7, 5.45), "mustard", 0.3, 1.0, bevel=0.2),
            gcyl("nl_pcb", 4.6, 0.25, (0, 3.1, 0), "pcb", 0.4, 1.0, segs=32),
            glathe("nl_bulb", [(0, 0), (0.8, 0), (1.0, 1.2), (0.6, 2.0), (0, 2.2)], (0, 3.2, 0), mats=[mat("pr_proj_led", (1, 1, 0.9), 0.3)], segs=14)]
    for k in range(3):
        a = math.tau * k / 3 + 0.5
        base.append(gcyl("nl_cell", 0.9, 0.55, (2.8 * math.cos(a), 3.5, 2.8 * math.sin(a)), "chrome", 0.2, 1.0, segs=16))
    keep(xform(base, O, YAW))
    col_cyl("nightlight", 5.8, 3.2, (O[0], O[1] + 1.6, O[2]))
    dome = [glathe("nl_dome", [(5.0, 0), (5.0, 0.4), (4.7, 2.0), (3.9, 3.6), (2.6, 4.7), (1.2, 5.2), (0, 5.35)], (0, 3.2, 0),
                   "navy", 0.25, 1.0, segs=40)]
    star_m = mat("pr_proj_star", (1.0, 0.9, 0.6), 0.3)
    for k in range(16):
        th = rnd(0.25, 1.25)
        ph = rnd(0, math.tau)
        r = 5.15
        p = (r * math.sin(th) * math.cos(ph), 3.2 + r * math.cos(th) * 0.98, r * math.sin(th) * math.sin(ph))
        n = Vector((math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)))
        s = gstar("nl_star", rnd(0.35, 0.6), 0.18, 0.08, (0, 0, 0), [star_m], facing="up")
        q = n.to_track_quat('Z', 'Y')
        rot = Matrix.Rotation(math.radians(0), 4, 'Z')
        nb = P(n.x, n.y, n.z)
        s.matrix_world = Matrix.Translation(P(*p)) @ (nb.to_track_quat('Z', 'Y').to_matrix().to_4x4())
        dome.append(s)
    moon_pts = [(0.9 * math.cos(math.radians(a)), 0.9 * math.sin(math.radians(a))) for a in range(-120, 121, 12)] + \
               [(0.35 + 0.7 * math.cos(math.radians(a)), 0.7 * math.sin(math.radians(a))) for a in range(110, -111, -12)]
    mm = prism("nl_moon", moon_pts, 0.35, [S("mustard", 0.4, 1.0)])
    mm.matrix_world = rk.M((0, 9.0, 0), 0) @ Matrix.Rotation(math.radians(90), 4, 'X')
    dome.append(mm)
    dome.append(gcyl("nl_moon_stick", 0.12, 1.0, (0, 8.1, 0), "chrome", segs=6))
    dome = xform(dome, O, YAW)
    dyn("LID_nightlight", dome, local_to_world((0, 3.2, -5.0), O, YAW))
    dev_mark("nightlight", O, YAW, local_to_world((0, 0, 9.5), O, YAW), (O[0], O[1] + 13, O[2]), lid="DYN_LID_nightlight",
             open="hinge", axis=list(dir_to_world((1, 0, 0), YAW)), angle=-105.0, dive=list(local_to_world((0, 4.0, 0), O, YAW)),
             proj=list(local_to_world((0, 6.0, 0), O, YAW)))


def desklamp(keep):
    use_collection("Devices")
    O, YAW = (158.0, 75.0, -132.0), -125.0
    lp = [glathe("dl_base", [(0, 0), (7.0, 0), (7.2, 0.8), (6.6, 2.4), (0, 2.6)], (0, 0, 0), "coral", 0.15, 1.0, segs=40),
          gbox("dl_button", (1.6, 0.6, 1.0), (0, 2.6, 5.2), "mustard", 0.3, 1.0, bevel=0.2)]
    j0, j1, j2 = (0, 3.0, -2.0), (0, 28.0, -7.0), (0, 40.0, 9.0)
    lp.append(gcyl("dl_joint0", 1.3, 2.6, j0, "ink", axis='X', segs=16))
    lp.append(gtube("dl_arm1", [j0, j1], 0.75, "chrome", 0.2, 1.0, sides=12))
    lp.append(gtube("dl_arm1b", [(0.9, j0[1], j0[2]), (0.9, j1[1], j1[2])], 0.3, "chrome", 0.2, 1.0, sides=8))
    lp.append(gcyl("dl_joint1", 1.2, 2.6, j1, "ink", axis='X', segs=16))
    lp.append(gtube("dl_arm2", [j1, j2], 0.7, "chrome", 0.2, 1.0, sides=12))
    lp.append(helix("dl_spring", (1.3, 14.0, -4.4), 0.45, 0.35, 16, 0.08, [S("chrome", 0.3, 1.0)], axis_dir=(0, 0.98, -0.2)))
    lp.append(gcyl("dl_joint2", 1.1, 2.4, j2, "ink", axis='X', segs=16))
    shade = [glathe("dl_shade", [(1.6, 0), (2.4, 0.8), (5.6, 6.0), (6.2, 7.2), (5.8, 7.3), (2.0, 1.0), (1.4, 0.4)], (0, 0, 0), "coral", 0.15, 1.0,
                    segs=36),
             glathe("dl_bulb", [(0, 2.0), (1.2, 2.4), (1.8, 3.8), (1.4, 5.2), (0, 5.6)], (0, 0, 0), mats=[mat("pr_lamp_glow", (1, 0.85, 0.6), 0.3)],
                    segs=20)]
    shade = xform(shade, (0, 0, 0), 0, 140)
    lp += xform(shade, (0, j2[1] + 1.0, j2[2] + 1.0))
    keep(xform(lp, O, YAW))
    col_cyl("desklamp", 7.2, 2.6, (O[0], O[1] + 1.3, O[2]))
    lid = [gcyl("dl_plate", 3.4, 0.4, (0, 2.75, 0), "chrome", 0.3, 1.0, segs=28)]
    for a in (0, 180):
        ra = math.radians(a)
        lid.append(gcyl("dl_screw", 0.4, 0.3, (2.6 * math.cos(ra), 3.0, 2.6 * math.sin(ra)), "ink", segs=10))
    lid = xform(lid, O, YAW)
    dyn("LID_lamp", lid, local_to_world((0, 2.75, 0), O, YAW))
    head = local_to_world((0, j2[1] - 2.0, j2[2] + 4.0), O, YAW)
    light("spot", head, (1.0, 0.78, 0.5), 0.0, 120.0, "desklamp")
    dev_mark("lamp", O, YAW, local_to_world((0, 0, 9.5), O, YAW), (O[0], O[1] + 50, O[2]), lid="DYN_LID_lamp", open="unscrew_up",
             axis=[0, 1, 0], slide=3.5, dive=list(local_to_world((0, 3.0, 0), O, YAW)), head=list(head))


def speaker(keep):
    use_collection("Devices")
    O, YAW = (-158.0, 36.0, 128.0), 90.0    # лицом в +X (в комнату)
    sp = [gbox("sp_body", (16.0, 9.0, 8.5), (0, 4.6, 0), "mint", 0.12, 1.0, bevel=2.0, segs=3),
          gbox("sp_grille", (14.4, 6.6, 0.4), (0, 4.3, 4.15), mats=[mat("pr_speaker_grille", (0.1, 0.12, 0.2), 0.8)], bevel=0.3),
          gbox("sp_logo", (3.2, 0.7, 0.2), (0, 1.0, 4.3), "paper", 0.5, 1.0, bevel=0.1)]
    for sx in (-5.5, 5.5):
        sp.append(gcyl("sp_foot", 1.0, 0.4, (sx, 0.2, 0), "ink", segs=12))
    sp.append(gtext("sp_t", "БУМ", 0.6, (0, 1.0, 4.42), [S("navy", 0.3, 0.8)], fnt=B.FONT, facing="+z", depth=0.04))
    keep(xform(sp, O, YAW))
    col_box("speaker", (16.0, 9.2, 8.5), (O[0], O[1] + 4.6, O[2]), yaw=YAW)
    lid = [gbox("sp_top", (14.0, 0.7, 6.0), (0, 9.15, 0), "mint", 0.35, 1.0, bevel=0.3)]
    for k, s in enumerate(["mustard", "coral", "coral", "sky"]):
        lid.append(gcyl("sp_btn", 0.7, 0.35, (-4.5 + k * 3.0, 9.6, 0), s, 0.3, 1.0, segs=14))
    lid.append(gcyl("sp_led", 0.25, 0.2, (5.6, 9.55, 1.8), mats=[B.M_LED_R], segs=8))
    lid = xform(lid, O, YAW)
    dyn("LID_speaker", lid, local_to_world((0, 9.15, -3.0), O, YAW))
    dev_mark("speaker", O, YAW, local_to_world((0, 0, 9.0), O, YAW), (O[0] + 4, O[1] + 16, O[2]), lid="DYN_LID_speaker",
             open="hinge", axis=list(dir_to_world((1, 0, 0), YAW)), angle=-120.0, dive=list(local_to_world((0, 9.0, 0), O, YAW)))


def rc_car(keep):
    use_collection("Devices")
    O, YAW = (128.0, 0.25, 92.0), 90.0
    car = [gbox("rc_chassis", (8.0, 2.0, 17.0), (0, 4.0, 0), "ink", 0.2, 0.9, bevel=0.6),
           gbox("rc_body", (10.5, 4.4, 15.0), (0, 7.2, -0.5), "lime", 0.12, 1.0, bevel=1.6, segs=3),
           gbox("rc_cab", (8.0, 3.4, 6.0), (0, 10.4, -0.6), "lime", 0.3, 1.0, bevel=1.1),
           gbox("rc_glass", (8.2, 2.2, 4.8), (0, 10.5, -0.4), mats=[B.M_GLASS_C], bevel=0.6),
           gbox("rc_bumper", (11.0, 1.4, 1.4), (0, 4.6, -8.6), "ink", 0.2, 0.9, bevel=0.5),
           gbox("rc_bumper2", (11.0, 1.4, 1.4), (0, 4.6, 8.0), "ink", 0.2, 0.9, bevel=0.5)]
    for (z, s) in [(-4.5, 1), (2.5, -1)]:
        car.append(gtube("rc_flame", [(-5.3, 6.4, z), (-5.35, 7.6, z + s * 1.5), (-5.3, 6.9, z + s * 3.0), (-5.35, 8.3, z + s * 4.2)],
                         0.35, "orange", 0.4, 1.0, sides=6, smooth=0.6))
        car.append(gtube("rc_flame_r", [(5.3, 6.4, z), (5.35, 7.6, z + s * 1.5), (5.3, 6.9, z + s * 3.0), (5.35, 8.3, z + s * 4.2)],
                         0.35, "orange", 0.4, 1.0, sides=6, smooth=0.6))
    car.append(gtube("rc_antenna", [(3.6, 9.0, 6.8), (3.9, 18.0, 7.4)], 0.12, "ink", sides=6))
    car.append(puffy("rc_ant_tip", (0.7, 0.7, 0.7), (3.9, 18.3, 7.4), "red", 0.3, 1.0, puff=1.0, cuts=3))
    for sx in (-1, 1):
        car.append(gbox("rc_light", (1.6, 0.8, 0.3), (sx * 3.4, 7.8, -8.0), mats=[mat("pr_lamp_bulb", (1, 0.8, 0.5), 0.4)], bevel=0.1))
    for k in range(4):
        car.append(gbox("rc_vent", (5.0, 0.3, 0.35), (0, 9.45, -6.6 + k * 0.9), "ink", 0.2, 0.6, bevel=0.08))
    car = xform(car, O, YAW)
    wheels = []
    for (sx, z) in [(-1, -5.8), (1, -5.8), (-1, 5.6), (1, 5.6)]:
        w = [glathe("rc_tire", [(2.0, -1.8), (3.9, -1.8), (4.3, -1.2), (4.3, 1.2), (3.9, 1.8), (2.0, 1.8)], (0, 0, 0), "ink", 0.2, 0.75, segs=24, roll=90),
             gcyl("rc_hub", 2.1, 3.0, (0, 0, 0), "chrome", 0.3, 1.0, axis='X', segs=16)]
        for k in range(10):
            a = math.tau * k / 10
            w.append(gbox("rc_tread", (3.7, 0.6, 0.9), (0, 4.2 * math.cos(a), 4.2 * math.sin(a)), "ink", 0.1, 0.5, bevel=0.15, pitch=math.degrees(a)))
        w = xform(w, local_to_world((sx * 6.2, 4.3, z), O, YAW), YAW)
        wheels.append(w)
    body = dyn("RC", car, O)
    for i, w in enumerate(wheels):
        wo = dyn("RC_W%d" % i, w, (w[0].matrix_world.translation.x, w[0].matrix_world.translation.z, -w[0].matrix_world.translation.y))
        kit.parent(wo, body)
    lid = [gbox("rc_hatch", (6.0, 0.6, 3.0), (0, 9.7, 5.0), "lime", 0.4, 1.0, bevel=0.25),
           gbox("rc_hatch_grip", (2.0, 0.4, 0.6), (0, 10.1, 6.0), "ink", bevel=0.15)]
    lid = xform(lid, O, YAW)
    lo = dyn("LID_rc", lid, local_to_world((0, 9.7, 3.5), O, YAW))
    kit.parent(lo, body)
    col_box("rc", (11, 12, 18), (O[0], 6.0, O[2]), yaw=YAW)
    dev_mark("rc", O, YAW, local_to_world((0, 0, 13.0), O, YAW), (O[0], 22.0, O[2]), lid="DYN_LID_rc", open="hinge",
             axis=list(dir_to_world((1, 0, 0), YAW)), angle=110.0, dive=list(local_to_world((0, 10.0, 5.0), O, YAW)))
    # трасса-кольцо, по которой RC поедет после починки (по ковру-дорожке)
    rk.PATHS["rc"] = [[round(128 + 24 * math.sin(math.tau * i / 64), 2), 0.25, round(72 + 20 * math.cos(math.tau * i / 64), 2)] for i in range(64)]


def console(keep):
    use_collection("Devices")
    O, YAW = (22.0, 1.6, 128.0), 180.0   # лицом к −Z (к комнате)
    cs = [gbox("con_body", (24.0, 4.2, 17.0), (0, 2.1, 0), "paper", 0.2, 1.0, bevel=0.8),
          gbox("con_black", (24.2, 1.5, 17.2), (0, 0.8, 0), "ink", 0.1, 0.8, bevel=0.5),
          gbox("con_strip", (16.0, 0.35, 0.3), (0, 2.6, 8.55), mats=[mat("pr_console_strip", (0.2, 0.6, 1.0), 0.3)], bevel=0.05),
          gbox("con_slot", (9.0, 0.25, 0.3), (-4.0, 3.5, 8.55), "ink", bevel=0.05)]
    for k in range(9):
        cs.append(gbox("con_vent", (0.35, 0.25, 12.0), (-8 + k * 2.0, 4.2, 0), "plastic", 0.1, 0.5, bevel=0.05))
    cs.append(gcyl("con_power", 0.55, 0.3, (9.5, 3.3, 8.6), "plastic", 0.3, 1.0, axis='Z', segs=14))
    keep(xform(cs, O, YAW))
    col_box("console", (24.2, 4.4, 17.2), (O[0], O[1] + 2.2, O[2]), yaw=YAW)
    lid = [gbox("con_lid", (23.0, 0.5, 15.5), (0, 4.45, -0.4), "paper", 0.35, 1.0, bevel=0.3),
           gtext("con_logo", "КРОХА БОКС", 0.75, (0, 4.72, 3.5), [S("plastic", 0.3, 0.8)], fnt=B.FONT, facing="up", depth=0.03, yaw=180)]
    lid = xform(lid, O, YAW)
    dyn("LID_console", lid, local_to_world((0, 4.45, -0.4), O, YAW))
    # геймпад на полу с проводом
    gp_o = (-4.0, RY, 104.0)
    gp = [puffy("pad_body", (6.4, 1.5, 3.4), (0, 0.9, 0), "ink", 0.2, 0.9, puff=0.5, cuts=5),
          puffy("pad_grip_l", (2.0, 1.4, 3.0), (-2.6, 0.8, 1.2), "ink", 0.2, 0.9, puff=0.6, cuts=4, yaw=-15),
          puffy("pad_grip_r", (2.0, 1.4, 3.0), (2.6, 0.8, 1.2), "ink", 0.2, 0.9, puff=0.6, cuts=4, yaw=15),
          gcyl("pad_stick_l", 0.5, 0.6, (-1.4, 1.75, -0.2), "plastic", segs=12),
          gcyl("pad_stick_r", 0.5, 0.6, (1.0, 1.75, 0.6), "plastic", segs=12)]
    for (dx, dz, s) in [(2.2, -0.6, "lime"), (2.8, -0.1, "red"), (2.2, 0.4, "sky"), (1.6, -0.1, "mustard")]:
        gp.append(gcyl("pad_btn", 0.25, 0.3, (dx, 1.7, dz), s, 0.4, 1.0, segs=10))
    keep(xform(gp, gp_o, 160))
    keep(gtube("pad_cable", [(gp_o[0] + 1, RY + 0.3, gp_o[2] + 2), (gp_o[0] + 6, RY + 0.3, 108.0), (14.0, 0.3, 111.0), (16.0, 3.4, 119.0)],
               0.22, "ink", 0.2, 0.7, sides=6, smooth=3.0))
    dev_mark("console", O, YAW, local_to_world((0, 0, 14.0), O, YAW), (O[0], 30.0, O[2] - 14.0), lid="DYN_LID_console", open="slide",
             offset=list(dir_to_world((0, 1.0, -9.0), YAW)), dive=list(local_to_world((0, 4.5, 0), O, YAW)))


def garland(keep):
    use_collection("Garland")
    W = B.WIN
    x0, x1 = W["x0"] - 2, W["x1"] + 2
    ytop = W["y1"] + 3
    z = B.Z0 + 2.2
    pts = []
    n_sw = 4
    for i in range(n_sw * 12 + 1):
        t = i / (n_sw * 12)
        x = x0 + (x1 - x0) * t
        y = ytop - 9.0 * abs(math.sin(t * math.pi * n_sw))
        pts.append((x, y, z))
    side = [(x1, ytop, z), (x1 + 1.5, ytop - 40, z + 0.5), (x1 + 1.0, 130, z + 1.0), (x1 - 4.0, B.SILL_Y + 0.4, -140.0),
            (75.0, B.SILL_Y + 0.4, -140.0)]
    wire = gtube("gar_wire", pts, 0.25, "ink", 0.2, 0.6, sides=6)
    wire2 = gtube("gar_wire2", side, 0.25, "ink", 0.2, 0.6, sides=6, smooth=6.0)
    keep(wire, wire2)
    cols = ["pr_garland_r", "pr_garland_y", "pr_garland_g", "pr_garland_b", "pr_garland_p"]
    bulbs = []
    for i in range(1, len(pts) - 1, 3):
        p = pts[i]
        m = mat(cols[(i // 3) % len(cols)], (1, 1, 1), 0.3)
        bulbs.append(glathe("gar_socket", [(0, 0), (0.55, 0), (0.55, 0.9), (0, 0.9)], (p[0], p[1] - 0.9, p[2]), "ink", 0.2, 0.8, segs=10))
        bulbs.append(glathe("gar_bulb", [(0, 0), (0.6, 0.2), (0.95, 1.2), (0.75, 2.2), (0.45, 2.7), (0, 2.8)], (p[0], p[1] - 0.9, p[2]),
                            mats=[m], segs=14, pitch=180))
    keep(bulbs)
    O, YAW = (78.0, B.SILL_Y, -141.0), 0.0
    box = [gbox("gar_box", (7.0, 3.4, 5.0), (0, 1.7, 0), "ink", 0.15, 0.85, bevel=0.6),
           gcyl("gar_btn", 0.7, 0.4, (-1.5, 3.4, 0.8), "red", 0.3, 1.0, segs=14),
           gcyl("gar_led", 0.3, 0.25, (2.0, 3.4, 1.2), mats=[B.M_LED_R], segs=10)]
    keep(xform(box, O, YAW))
    col_box("garland_box", (7.0, 3.4, 5.0), (O[0], O[1] + 1.7, O[2]))
    lid = [gbox("gar_lid", (6.4, 0.4, 4.4), (0, 3.6, 0), "ink", 0.35, 1.0, bevel=0.2)]
    lid = xform(lid, O, YAW)
    dyn("LID_garland", lid, local_to_world((0, 3.6, -2.2), O, YAW))
    dev_mark("garland", O, YAW, local_to_world((-6.0, 0, 5.0), O, YAW), (O[0], O[1] + 10, O[2]), lid="DYN_LID_garland",
             open="hinge", axis=[1, 0, 0], angle=-110.0, dive=list(local_to_world((0, 3.6, 0), O, YAW)))


def alarmclock(keep):
    use_collection("Devices")
    O, YAW = (-160.0, 100.0, 122.0), 90.0
    ac = [gbox("ac_body", (14.0, 7.5, 6.5), (0, 3.9, 0), "coral", 0.12, 1.0, bevel=1.6, segs=3),
          gbox("ac_lcd_frame", (11.0, 4.6, 0.4), (0, 4.0, 3.2), "ink", 0.1, 0.6, bevel=0.3),
          gbox("ac_lcd", (10.0, 3.8, 0.2), (0, 4.0, 3.38), mats=[mat("pr_lcd_clock", (0.1, 0.05, 0.05), 0.3)], bevel=0.05),
          gbox("ac_snooze", (8.0, 0.8, 3.0), (0, 7.9, 0), "mustard", 0.3, 1.0, bevel=0.35)]
    for sx in (-5.0, 5.0):
        ac.append(gcyl("ac_foot", 0.9, 0.5, (sx, 0.25, 0), "ink", segs=10))
    for k in range(2):
        ac.append(gcyl("ac_btn", 0.6, 0.4, (-5.5 + k * 1.6, 7.75, -2.2), "paper", 0.4, 1.0, segs=12))
    keep(xform(ac, O, YAW))
    col_box("alarmclock", (14.0, 8.2, 6.5), (O[0], O[1] + 4.1, O[2]), yaw=YAW)
    lid = [gbox("ac_back", (11.5, 5.5, 0.5), (0, 3.9, -3.35), "coral", 0.3, 0.9, bevel=0.3),
           gbox("ac_back_grip", (3.0, 0.5, 0.4), (0, 5.6, -3.7), "ink", bevel=0.12)]
    lid = xform(lid, O, YAW)
    dyn("LID_clock", lid, local_to_world((0, 3.9, -3.35), O, YAW))
    dev_mark("clock", O, YAW, local_to_world((0, 0, -8.5), O, YAW), (O[0], O[1] + 15, O[2]), lid="DYN_LID_clock", open="slide",
             offset=list(dir_to_world((0, -1.0, -5.0), YAW)), dive=list(local_to_world((0, 4.0, -3.0), O, YAW)),
             lcd=list(local_to_world((0, 4.0, 3.5), O, YAW)))


# =========================================================================== ЭКСКАВАТОР

def excavator(keep):
    use_collection("Excavator")
    O = (78.0, 0.0, -50.0)      # смотрит в +X (к столу)
    ex = []
    for s in (-1, 1):
        tz = s * 8.5
        ex.append(gbox("exc_track", (30.0, 6.0, 6.0), (0, 3.0, tz), "ink", 0.2, 0.8, bevel=2.4, segs=3))
        for k in range(13):
            x = -12 + k * 2.0
            ex.append(gbox("exc_tread", (1.0, 0.5, 6.2), (x, 6.1, tz), "ink", 0.1, 0.5, bevel=0.12))
        for x in (-10.5, -3.5, 3.5, 10.5):
            ex.append(gcyl("exc_roller", 1.8, 6.4, (x, 3.0, tz), "mustard", 0.3, 1.0, axis='Z', segs=16))
    ex.append(gbox("exc_frame", (16.0, 3.0, 12.0), (0, 6.6, 0), "ink", 0.2, 0.9, bevel=0.8))
    ex.append(gcyl("exc_turntable", 8.0, 1.6, (0, 8.6, 0), "plastic", 0.2, 0.9, segs=32))
    ex.append(gbox("exc_house", (24.0, 9.0, 18.0), (-2.0, 13.8, 0), "mustard", 0.12, 1.0, bevel=2.0, segs=3))
    ex.append(gbox("exc_weight", (5.0, 7.5, 17.0), (-13.0, 12.8, 0), "ink", 0.15, 0.8, bevel=1.8))
    ex.append(gbox("exc_cab", (10.0, 12.0, 8.0), (4.0, 23.6, -4.0), "mustard", 0.2, 1.0, bevel=1.4))
    ex.append(gbox("exc_cab_roof", (11.0, 1.0, 9.0), (4.0, 30.0, -4.0), "ink", 0.2, 0.9, bevel=0.4))
    for (sx, sz, w, d) in [(9.1, -4.0, 0.3, 6.0), (4.0, -8.1, 8.0, 0.3), (4.0, 0.1, 8.0, 0.3)]:
        ex.append(gbox("exc_glass", (w if w > 0.5 else 0.3, 6.5, d if d > 0.5 else 0.3), (sx, 25.2, sz), "sky", 0.4, 1.0, bevel=0.2))
    ex.append(gbox("exc_haz", (22.0, 1.6, 0.4), (-2.0, 10.6, 9.05), mats=[mat("pr_hazard", (1, 0.8, 0.1), 0.5)], bevel=0.1))
    ex.append(gbox("exc_haz2", (22.0, 1.6, 0.4), (-2.0, 10.6, -9.05), mats=[mat("pr_hazard", (1, 0.8, 0.1), 0.5)], bevel=0.1))
    ex.append(gcyl("exc_exhaust", 0.7, 7.0, (-8.0, 21.0, 5.0), "chrome", 0.2, 1.0, segs=12))
    ex.append(glathe("exc_beacon", [(0, 0), (1.2, 0), (1.1, 1.4), (0, 1.8)], (4.0, 30.5, -4.0), mats=[mat("pr_beacon_orange", (1, 0.5, 0.1), 0.3)], segs=14))
    ex.append(gtext("exc_t", "КРОХА-СТРОЙ", 1.3, (-2.0, 13.8, 9.1), [S("ink", 0.2, 0.6)], fnt=B.FONT, facing="+z", depth=0.06))
    keep(xform(ex, O, 0))
    col_box("excavator", (30.0, 30.0, 23.0), (O[0], 15.0, O[2]))
    # стрела / рукоять / ковш — отдельные узлы, Godot двигает их по IK (опоры — в марке)
    piv_boom = (O[0] + 9.5, 16.0, O[2] + 3.0)
    boom = [gbox("boom", (40.0, 4.6, 3.6), (20.0, 0, 0), "mustard", 0.15, 1.0, bevel=1.2),
            gbox("boom_stripe", (30.0, 0.9, 3.7), (22.0, 1.4, 0), "ink", 0.2, 0.7, bevel=0.2),
            gcyl("boom_pin", 1.6, 5.0, (0, 0, 0), "ink", axis='Z', segs=14),
            gtube("boom_ram", [(4.0, -3.0, 0), (24.0, -2.2, 0)], 0.7, "chrome", 0.3, 1.0, sides=10),
            gcyl("boom_ram_body", 1.2, 10.0, (8.0, -2.9, 0), "ink", axis='X', segs=12)]
    dyn("EXC_BOOM", xform(boom, piv_boom, 0), piv_boom)
    stick = [gbox("stick", (34.0, 3.6, 3.0), (17.0, 0, 0), "mustard", 0.15, 1.0, bevel=1.0),
             gcyl("stick_pin", 1.4, 4.4, (0, 0, 0), "ink", axis='Z', segs=14),
             gtube("stick_ram", [(3.0, 2.8, 0), (28.0, 2.6, 0)], 0.55, "chrome", 0.3, 1.0, sides=8)]
    dyn("EXC_STICK", xform(stick, (0, 0, 0), 0), (0, 0, 0))
    bucket = [gbox("bk_floor", (9.0, 0.8, 11.0), (4.5, -0.4, 0), "ink", 0.2, 0.8, bevel=0.3),
              gbox("bk_back", (0.8, 6.0, 11.0), (0.0, 2.6, 0), "mustard", 0.2, 1.0, bevel=0.3),
              gbox("bk_lip", (1.0, 1.4, 11.4), (9.2, 0.2, 0), "chrome", 0.3, 1.0, bevel=0.3)]
    for s in (-1, 1):
        bucket.append(gbox("bk_side", (9.0, 4.0, 0.7), (4.5, 1.6, s * 5.4), "mustard", 0.2, 1.0, bevel=0.25))
    for k in range(5):
        bucket.append(gbox("bk_tooth", (1.6, 0.6, 1.2), (10.2, -0.1, -4.4 + k * 2.2), "chrome", 0.3, 1.0, bevel=0.2))
    bucket.append(gcyl("bk_pin", 1.2, 6.0, (0, 5.4, 0), "ink", axis='Z', segs=12))
    for s in (-1, 1):
        bucket.append(gbox("bk_ear", (2.4, 3.6, 0.6), (0.6, 4.4, s * 3.4), "mustard", 0.2, 1.0, bevel=0.2))
    dyn("EXC_BUCKET", bucket, (0, 5.4, 0))
    # pin — где палец ковша; пол ковша на 5.4 ниже, его середина на +4.5 по x
    mark("excavator", O, 0, boom_pivot=list(piv_boom), boom_len=40.0, stick_len=34.0,
         down=[O[0] + 18.0, 5.8, O[2] + 3.0], up=[O[0] + 18.0, 85.0, O[2] + 3.0], drop=[O[0] + 38.0, 83.0, O[2] + 3.0],
         seat=[4.5, -5.0, 0.0])


# =========================================================================== КАНАТКИ

def zipline(keep, zid, a_pole, a_h, b_pole, b_h, strip):
    use_collection("Zip")
    a = (a_pole[0], a_pole[1] + a_h, a_pole[2])
    b = (b_pole[0], b_pole[1] + b_h, b_pole[2])
    zp = []
    for (p, h) in [(a_pole, a_h + 4), (b_pole, b_h + 4)]:
        zp.append(gcyl("zip_pole", 0.55, h, (p[0], p[1] + h / 2, p[2]), "oak", 0.2, 1.0, segs=10))
        zp.append(puffy("zip_base", (5, 2.2, 5), (p[0], p[1] + 1.0, p[2]), strip, 0.2, 1.0, puff=0.7, cuts=4))
        zp.append(puffy("zip_knob", (1.6, 1.6, 1.6), (p[0], p[1] + h + 0.4, p[2]), "red", 0.3, 1.0, puff=1.0, cuts=3))
        zp.append(gstar("zip_flag", 1.2, 0.5, 0.15, (p[0] + 1.5, p[1] + h - 1.5, p[2]), [S("mustard", 0.4, 1.0)], facing="+z"))
        col_cyl("zip_pole", 0.9, h, (p[0], p[1] + h / 2, p[2]))
    # трос с небольшим провисом
    pts = []
    for i in range(41):
        t = i / 40
        p = Vector(a).lerp(Vector(b), t)
        p.y -= 6.0 * math.sin(t * math.pi) * (Vector(a) - Vector(b)).length / 300.0
        pts.append((p.x, p.y, p.z))
    zp.append(gtube("zip_cable", pts, 0.18, "chrome", 0.3, 1.0, sides=6))
    keep(zp)
    rk.PATHS["zip_" + zid] = [[round(v, 2) for v in p] for p in pts]
    # ролик-«прищепка» с ручкой (переезжает по тросу, ставится в начало)
    tr = [gbox("tr_body", (1.6, 1.4, 2.2), (0, -0.6, 0), strip, 0.2, 1.0, bevel=0.4),
          gcyl("tr_wheel", 0.7, 0.6, (0, 0.1, 0), "chrome", 0.3, 1.0, axis='X', segs=12),
          gtube("tr_rope", [(0, -1.2, 0), (0, -3.0, 0)], 0.12, "ink", sides=5),
          gtube("tr_handle", [(-1.4, -3.0, 0), (1.4, -3.0, 0)], 0.32, "red", 0.3, 1.0, sides=8)]
    dyn("ZIP_" + zid, tr, (0, 0, 0))
    d = (Vector(b) - Vector(a))
    mark("zip_" + zid, a, math.degrees(math.atan2(d.x, d.z)), end=list(b), grab=[a[0] + d.normalized().x * 3.0, a_pole[1],
                                                                                a[2] + d.normalized().z * 3.0])


# ======================================================================= БАРАБАНЫ-БАТУТЫ

def drum(keep, did, pos, r, h, strip, target):
    use_collection("Drums")
    dr = [glathe("drum_body", [(0, 0), (r, 0), (r, h), (0, h)], (0, 0, 0), strip, 0.1, 1.0, segs=36),
          gcyl("drum_rim_t", r + 0.4, 0.8, (0, h - 0.2, 0), "mustard", 0.3, 1.0, segs=36),
          gcyl("drum_rim_b", r + 0.4, 0.8, (0, 0.4, 0), "mustard", 0.3, 1.0, segs=36),
          puffy("drum_skin", (2 * r - 0.4, 1.0, 2 * r - 0.4), (0, h + 0.2, 0), "paper", 0.4, 1.0, puff=0.5, cuts=6)]
    zz = []
    for k in range(13):
        a = math.tau * k / 12
        y = h - 1.0 if k % 2 == 0 else 1.0
        zz.append((r * 1.04 * math.cos(a), y, r * 1.04 * math.sin(a)))
    dr.append(gtube("drum_cord", zz, 0.22, "paper", 0.5, 1.0, sides=6))
    o = dyn("DRUM_" + did, xform(dr, pos, 0), pos)
    col_cyl("drum", r + 0.3, h + 0.5, (pos[0], pos[1] + (h + 0.5) / 2, pos[2]))
    mark("drum_" + did, pos, 0, top=h + 0.7, target=list(target), r=r)


# ================================================================== ГОРКА И ПАНДУСЫ

def slide_and_ramps(keep):
    use_collection("Ramps")
    # горка с кровати на пол
    path = [(-97.0, 45.3, -104.0), (-90.0, 45.1, -104.0), (-84.0, 42.0, -104.2), (-76.0, 35.0, -104.6), (-66.0, 25.0, -105.0),
            (-56.0, 15.5, -104.8), (-47.0, 8.0, -104.3), (-39.0, 2.8, -103.7), (-31.0, 0.6, -103.2), (-24.0, 0.0, -103.0)]
    prof = [(-4.2, 0.0), (4.2, 0.0), (4.2, 2.6), (3.6, 2.6), (3.6, 0.7), (-3.6, 0.7), (-3.6, 2.6), (-4.2, 2.6)]
    keep(sweep("slide", path, prof, [S("mustard", 0.2, 1.0)], closed=False))
    col_sweep("slide", path, prof, closed=False)
    for p in (path[3], path[5]):
        h = p[1]
        keep(gcyl("slide_leg", 0.8, h, (p[0], h / 2, p[2] - 3.6), "coral", 0.2, 1.0, segs=10))
        keep(gcyl("slide_leg", 0.8, h, (p[0], h / 2, p[2] + 3.6), "coral", 0.2, 1.0, segs=10))
        keep(gtube("slide_brace", [(p[0], h * 0.5, p[2] - 3.6), (p[0], h * 0.5, p[2] + 3.6)], 0.4, "coral", 0.2, 1.0, sides=8))
    rk.PATHS["slide"] = [list(p) for p in path]
    # оранжевая трасса для машинок — пандус с пола на кровать
    a, b = (-60.0, 0.0, 80.0), (-87.0, 46.6, 26.0)
    mid, yaw, pitch, length = rk.ramp_frame(a, b, 7.0)
    tr = [gbox("ramp_track", (7.0, 0.6, length), (0, -0.3, 0), "orange", 0.3, 1.0, bevel=0.2)]
    for s in (-1, 1):
        tr.append(gbox("ramp_rail", (0.6, 1.4, length), (s * 3.2, 0.5, 0), "orange", 0.3, 1.0, bevel=0.2))
    keep(xform(tr, tuple(mid), yaw, pitch))
    col_ramp("bed_ramp", a, b, 7.0, 1.0)
    for s in (-1, 1):
        side_a = (a[0] + s * 3.5 * math.cos(math.radians(yaw)), a[1] + 1.4, a[2] - s * 3.5 * math.sin(math.radians(yaw)))
        side_b = (b[0] + s * 3.5 * math.cos(math.radians(yaw)), b[1] + 1.4, b[2] - s * 3.5 * math.sin(math.radians(yaw)))
        col_ramp("bed_ramp_rail", side_a, side_b, 0.6, 2.0)
    # опора из книг под серединой пандуса
    mp = Vector(a).lerp(Vector(b), 0.45)
    hgt = 0.0
    for i in range(7):
        th = rnd(2.6, 3.6)
        if hgt + th > mp.y - 0.8:
            break
        keep(gbox("ramp_book", (rnd(16, 20), th, rnd(12, 15)), (mp.x, hgt + th / 2, mp.z), random.choice(["red", "blue", "teal", "mustard", "coral"]),
                  0.15, 1.0, bevel=0.35, yaw=yaw + rnd(-8, 8)))
        hgt += th
    # линейка: со стола на подоконник
    a2, b2 = (115.0, 75.0, -139.0), (96.0, 92.0, -139.0)
    mid, yaw, pitch, length = rk.ramp_frame(a2, b2, 4.0)
    ru = [gbox("ruler", (4.4, 0.4, length + 4), (0, -0.2, 0), "paper", 0.5, 1.0, bevel=0.1)]
    for k in range(int(length + 4)):
        ru.append(gbox("ruler_tick", (1.2 if k % 5 else 2.0, 0.05, 0.12), (-1.6 if k % 5 else -1.2, 0.02, -length / 2 - 2 + k), "ink", bevel=0.01))
    keep(xform(ru, tuple(mid), yaw, pitch))
    col_ramp("ruler", a2, b2, 4.4, 0.4)
    # ступеньки из кубиков от лагеря к ТВ-тумбе (вход в нишу с приставкой — сам по полу)


# =================================================================== МАШИНКИ И КОВРИК-ДОРОГА

def cars(keep):
    use_collection("Cars")
    mat_road = mat("pr_road_mat", (0.3, 0.3, 0.35), 0.8)
    keep(gslab("road_mat", 76, 92, 0.0, 0.25, (138.0, 61.0), mats=[mat_road], corner=4.0))
    styles = [("red", "SPORT"), ("mustard", "BUGGY"), ("sky", "RETRO")]
    for i, (strip, kind) in enumerate(styles):
        O = (112.0 + i * 12.0, 0.25, 22.0)
        body = []
        if kind == "SPORT":
            body.append(gbox("car_body", (5.6, 2.0, 12.0), (0, 2.0, 0), strip, 0.15, 1.0, bevel=0.8))
            body.append(gbox("car_nose", (5.4, 1.2, 3.6), (0, 2.6, 4.6), strip, 0.25, 1.0, bevel=0.6, pitch=8))
            body.append(gbox("car_spoiler", (5.8, 0.3, 1.4), (0, 4.4, -5.4), "ink", bevel=0.1))
            for sx in (-2.2, 2.2):
                body.append(gbox("car_fin", (0.3, 1.4, 0.6), (sx, 3.7, -5.4), "ink", bevel=0.08))
            body.append(gtext("car_num", "7", 1.6, (0, 3.06, 2.6), [S("paper", 0.7, 1.0)], fnt=B.FONT, facing="up", depth=0.04))
        elif kind == "BUGGY":
            body.append(gbox("car_body", (5.2, 1.6, 11.0), (0, 1.9, 0), strip, 0.15, 1.0, bevel=0.7))
            body.append(gtube("car_cage", [(-2.4, 2.6, -2.5), (-2.2, 5.6, -1.6), (2.2, 5.6, -1.6), (2.4, 2.6, -2.5)], 0.25, "ink", sides=6, smooth=0.6))
            body.append(gtube("car_cage2", [(-2.4, 2.6, 1.6), (-2.2, 5.0, 0.6), (2.2, 5.0, 0.6), (2.4, 2.6, 1.6)], 0.22, "ink", sides=6, smooth=0.6))
            body.append(gbox("car_engine", (2.6, 1.6, 2.4), (0, 3.2, -4.2), "chrome", 0.3, 1.0, bevel=0.3))
        else:
            body.append(puffy("car_body", (5.8, 3.0, 11.6), (0, 2.4, 0), strip, 0.15, 1.0, puff=0.55, cuts=6))
            for (sx, sz) in [(-2.7, 3.8), (2.7, 3.8), (-2.7, -3.8), (2.7, -3.8)]:
                body.append(puffy("car_fender", (1.8, 2.2, 3.6), (sx, 2.2, sz), strip, 0.25, 1.0, puff=0.7, cuts=4))
            body.append(gbox("car_chrome", (5.0, 0.5, 0.5), (0, 1.5, 5.9), "chrome", 0.3, 1.0, bevel=0.2))
        body.append(puffy("car_seat", (3.2, 1.2, 2.6), (0, 3.1, -1.2), "ink", 0.2, 0.9, puff=0.5, cuts=3))
        body.append(gbox("car_seatback", (3.0, 2.2, 0.7), (0, 4.0, -2.6), "ink", 0.2, 0.9, bevel=0.3))
        body.append(gcyl("car_wheel_s", 0.9, 0.2, (0, 4.2, 0.8), "ink", axis='Z', segs=16, pitch=-30))
        body.append(gbox("car_wind", (4.6, 1.4, 0.2), (0, 3.8, 1.7), mats=[B.M_GLASS_C], bevel=0.1, pitch=-25))
        for sx in (-1.8, 1.8):
            body.append(gbox("car_lamp", (1.0, 0.6, 0.2), (sx, 2.4, 6.0 if kind != "BUGGY" else 5.5), mats=[mat("pr_lamp_bulb", (1, 0.8, 0.5), 0.4)], bevel=0.1))
            body.append(gbox("car_tail", (1.0, 0.5, 0.2), (sx, 2.4, -6.0 if kind != "BUGGY" else -5.5), mats=[B.M_LED_R], bevel=0.1))
        bo = dyn("CAR_%d" % i, xform(body, O, 0), O)
        rw = 1.9 if kind == "BUGGY" else 1.5
        for k, (sx, sz) in enumerate([(-1, 1), (1, 1), (-1, -1), (1, -1)]):
            wpos = (O[0] + sx * 3.0, O[1] + rw, O[2] + sz * (3.6 if kind != "BUGGY" else 3.4))
            w = [glathe("tire", [(rw * 0.55, -0.6), (rw, -0.6), (rw * 1.05, 0), (rw, 0.6), (rw * 0.55, 0.6)], (0, 0, 0), "ink", 0.2, 0.7,
                        segs=18, roll=90),
                 gcyl("hub", rw * 0.55, 1.3, (0, 0, 0), "chrome" if kind != "RETRO" else "paper", 0.3, 1.0, axis='X', segs=12)]
            wo = dyn("CAR_%d_W%d" % (i, k), xform(w, wpos, 0), wpos)
            kit.parent(wo, bo)
        mark("car_%d" % i, O, 0, seat=[0, 3.3, -1.0], wheel_r=rw, kind=kind)
    # трамплин для прыжков
    a, b = (164.0, 0.25, 48.0), (164.0, 6.5, 62.0)
    mid, yaw, pitch, length = rk.ramp_frame(a, b, 12.0)
    jr = [gbox("jump_ramp", (12.0, 0.8, length), (0, -0.4, 0), "orange", 0.3, 1.0, bevel=0.3)]
    for s in (-1, 1):
        jr.append(gbox("jump_side", (0.8, 3.0, length * 0.9), (s * 6.0, -1.4, -0.3), "orange", 0.15, 0.9, bevel=0.3))
    keep(xform(jr, tuple(mid), yaw, pitch))
    col_ramp("jump_ramp", a, b, 12.0, 0.8)
    for k in range(4):
        keep(glathe("cone", [(0, 0), (1.6, 0), (1.6, 0.4), (0.9, 0.4), (0.2, 4.0), (0, 4.0)], (110.0 + k * 8.0, 0.25, 104.0), "orange", 0.3, 1.0, segs=14))
        keep(gcyl("cone_band", 0.62, 0.6, (110.0 + k * 8.0, 2.45, 104.0), "paper", 0.6, 1.0, segs=14))


# ======================================================================== ТЕЛЕФОН И КОМП

def phone(keep):
    use_collection("Phone")
    O, YAW = (-140.0, 46.6, -2.0), 18.0
    ph = [gslab("phone_body", 7.6, 15.6, 0.0, 0.85, (0, 0), "ink", 0.2, 0.8, corner=1.2),
          gslab("phone_screen", 7.0, 14.9, 0.85, 0.88, (0, 0), mats=[mat("pr_phone_screen", (0.05, 0.06, 0.1), 0.3)], corner=1.0)]
    for z in (-3.5, -1.5):
        ph.append(gbox("phone_btn", (0.3, 0.35, 1.4), (3.85, 0.45, z), "plastic", 0.3, 1.0, bevel=0.1))
    ph.append(gcyl("phone_cam", 0.3, 0.1, (0, 0.89, -6.8), "ink", segs=10))
    keep(xform(ph, O, YAW))
    col_box("phone", (7.6, 0.9, 15.6), (O[0], O[1] + 0.45, O[2]), yaw=YAW)
    mark("phone", (O[0], O[1] + 0.88, O[2]), YAW, size=[7.0, 14.9])
    # провод зарядки через одеяло к розетке у тумбочки
    tip = local_to_world((0, 0.4, -7.9), O, YAW)
    keep(gtube("phone_cable", [tip, (tip[0] - 1.0, 46.9, tip[2] - 8), (-128.0, 47.0, -40.0), (-112.0, 47.1, -88.0), (-96.0, 46.3, -108.0),
                               (-87.0, 44.0, -110.0), (-86.6, 10.0, -110.5), (-70.0, 0.25, -111.0), (-42.0, 0.25, -112.0), (-38.0, 0.25, -146.0),
                               (-37.0, 15.0, -148.6), (-37.0, 17.6, -148.8)],
               0.22, "paper", 0.5, 1.0, sides=6, smooth=4.0))


KEY_ROWS = ["1234567890", "ЙЦУКЕНГШЩЗХ", "ФЫВАПРОЛДЖЭ", "ЯЧСМИТЬБЮ"]


def computer(keep):
    use_collection("Computer")
    # монитор лицом к −X (в комнату)
    MO, MYAW = (167.0, 75.0, -88.0), -90.0
    mon = [gslab("mon_foot", 22, 12, 0.0, 1.2, (0, 0), "ink", 0.2, 0.85, corner=3.0),
           gbox("mon_neck", (4.0, 16.0, 2.4), (0, 9.0, -1.5), "ink", 0.2, 0.85, bevel=0.8),
           gbox("mon_body", (55.0, 32.6, 2.2), (0, 31.0, 0), "ink", 0.12, 0.7, bevel=0.9),
           gbox("mon_screen", (52.6, 29.6, 0.2), (0, 31.4, 1.12), mats=[mat("pr_pc_screen", (0.1, 0.2, 0.4), 0.3)], bevel=0.0),
           gbox("mon_cam", (3.0, 1.2, 1.4), (0, 47.8, 0.4), "ink", bevel=0.3),
           gcyl("mon_cam_lens", 0.35, 0.2, (0, 47.8, 1.15), "sky", axis='Z', segs=10),
           gbox("mon_led", (0.7, 0.35, 0.2), (24.5, 15.1, 1.12), mats=[B.M_LED_G], bevel=0.05)]
    for (sx, sy, txt, s) in [(-22.0, 42.8, "КРОХИ!", "yellow"), (-15.5, 43.6, "I = U/R", "pink")]:
        mon.append(gbox("sticky", (5.4, 5.4, 0.1), (sx, sy, 1.18), s, 0.6, 1.0, bevel=0.02, roll=rnd(-6, 6)))
        mon.append(gtext("sticky_t", txt, 0.75, (sx, sy, 1.25), [S("ink", 0.2, 0.6)], fnt=B.FONT, facing="+z", depth=0.03))
    keep(xform(mon, MO, MYAW))
    col_box("monitor", (2.4, 34, 55), (MO[0] + 0.0, MO[1] + 31.0, MO[2]))
    col_box("monitor_foot", (12, 2.0, 22), (MO[0] + 1.5, MO[1] + 1.0, MO[2]))
    scr_c = local_to_world((0, 31.4, 1.25), MO, MYAW)
    mark("pc_screen", scr_c, MYAW, size=[52.6, 29.6], normal=list(dir_to_world((0, 0, 1), MYAW)))
    # клавиатура: ряды вдоль Z, пользователь сидит со стороны −X
    KO, KYAW = (133.0, 75.0, -88.0), -90.0
    base = [gbox("kb_base", (46.0, 1.4, 16.5), (0, 0.7, 0), "ink", 0.15, 0.8, bevel=0.6),
            gbox("kb_led", (0.6, 0.2, 0.3), (20.5, 1.45, -7.4), mats=[B.M_LED_G], bevel=0.05)]
    keep(xform(base, KO, KYAW))
    col_box("keyboard", (16.5, 2.2, 46.0), (KO[0], KO[1] + 1.1, KO[2]))
    keys = []
    pitch_ = 1.95
    idx = 0
    rows = [(KEY_ROWS[0], -6.0, -9.75), (KEY_ROWS[1], -3.6, -10.75), (KEY_ROWS[2], -1.2, -10.25), (KEY_ROWS[3], 1.2, -9.25)]
    for (chars, zz, x0) in rows:
        for j, ch in enumerate(chars):
            lx = x0 + j * pitch_ + (0.6 if zz > 0 else 0.0)
            keys.append((ch, lx, zz, 1.7))
    keys.append(("⌫", 11.6, -6.0, 3.0))
    keys.append(("ВВОД", 12.1, -2.4, 3.2))
    keys.append(("ПРОБЕЛ", 0.0, 3.8, 12.0))
    key_marks = []
    for (ch, lx, zz, w) in keys:
        kk = [gbox("key", (w, 1.0, 1.7), (0, 0.5, 0), "plastic" if len(ch) == 1 else "mustard", 0.35, 1.0, bevel=0.3)]
        label = ch if len(ch) == 1 else {"⌫": "<-", "ВВОД": "ВВОД", "ПРОБЕЛ": ""}[ch]
        if label:
            kk.append(gtext("key_t", label, 0.95 if len(label) == 1 else 0.55, (0, 1.02, 0.05), [S("ink", 0.1, 0.5)], fnt=B.FONT,
                            facing="up", depth=0.03, yaw=0))
        wp = local_to_world((lx, 1.4, zz), KO, KYAW)
        kk = xform(kk, wp, KYAW)
        dyn("KEY_%02d" % idx, kk, wp)
        key_marks.append({"node": "DYN_KEY_%02d" % idx, "ch": ch, "pos": [round(v, 2) for v in wp], "w": w})
        idx += 1
    mark("keyboard", KO, KYAW, keys=key_marks, key_size=[1.7, 1.0])
    # мышь и коврик, провода
    keep(gslab("mousepad", 16, 19, 75.0, 75.3, (135.0, -56.0), "navy", 0.3, 0.9, corner=2.0))
    keep(puffy("mouse", (3.6, 2.0, 6.0), (135.0, 76.3, -57.0), "plastic", 0.25, 1.0, puff=0.65, cuts=5, yaw=-80))
    keep(gtube("kb_cable", [local_to_world((0, 0.8, -8.4), KO, KYAW), (151.0, 75.4, -86.0), (166.0, 75.4, -80.0), (176.5, 74.0, -78.0),
                            (177.0, 40.0, -80.0), (160.0, 0.3, -98.0)], 0.22, "ink", 0.2, 0.7, sides=6, smooth=3.0))


# ======================================================================== ВСЯКОЕ НА СТОЛЕ

def desk_items(keep):
    use_collection("DeskItems")
    # стаканчик с карандашами
    pc = (172.0, 75.0, -138.0)
    keep(glathe("pencil_cup", [(0, 0), (3.6, 0), (3.8, 9.5), (3.4, 9.6), (3.2, 0.6), (0, 0.6)], pc, "teal", 0.2, 1.0, segs=28))
    for k, s in enumerate(["red", "mustard", "blue", "lime", "coral"]):
        a = math.tau * k / 5
        base = (pc[0] + 1.6 * math.cos(a), pc[1] + 1.0, pc[2] + 1.6 * math.sin(a))
        top = (pc[0] + 3.0 * math.cos(a), pc[1] + 17.5 - k * 0.6, pc[2] + 3.0 * math.sin(a))
        keep(gtube("pencil", [base, top], 0.38, s, 0.3, 1.0, sides=6, caps='flat'))
        d = Vector(top) - Vector(base)
        tip = Vector(top) + d.normalized() * 1.4
        keep(gtube("pencil_tip", [top, (tip.x, tip.y, tip.z)], 0.38, "oak", 0.4, 1.0, sides=6, caps='flat',
                   radius_fn=lambda i, n: 0.38 * (1 - i / max(1, n - 1)) + 0.05))
    # стопка книг, сок с трубочкой, кактус
    for i in range(4):
        keep(gbox("desk_book", (rnd(13, 15), rnd(1.8, 3.0), rnd(19, 23)), (168.0, 75.0 + 1.2 + i * 2.6, -48.0), random.choice(["red", "blue", "mint", "coral"]),
                  0.15, 1.0, bevel=0.35, yaw=rnd(-10, 10)))
    keep(glathe("juice", [(0, 0), (2.4, 0), (2.7, 8.0), (2.5, 8.1), (2.2, 0.5), (0, 0.5)], (150.0, 75.0, -120.0), mats=[B.M_GLASS_C], segs=24))
    keep(gcyl("juice_liquid", 2.3, 5.0, (150.0, 77.8, -120.0), mats=[mat("pr_juice", (1.0, 0.5, 0.1), 0.2, alpha=0.75)], segs=24, bevel=0.1))
    keep(gtube("straw", [(150.5, 76.0, -120.0), (151.2, 85.0, -120.5), (152.6, 86.5, -121.0)], 0.3, "pink", 0.4, 1.0, sides=8, smooth=0.8))
    keep(glathe("pot", [(0, 0), (2.8, 0), (3.6, 5.0), (3.9, 5.4), (0, 5.4)], (126.0, 75.0, -142.0), "coral", 0.2, 1.0, segs=24))
    keep(gcyl("soil", 3.4, 0.4, (126.0, 80.2, -142.0), "brown", segs=24))
    for k in range(7):
        a = math.tau * k / 7
        keep(puffy("leaf", (1.8, 5.0, 1.0), (126.0 + 1.3 * math.cos(a), 82.2, -142.0 + 1.3 * math.sin(a)), "green", 0.2, 1.0, puff=0.8,
                   cuts=3, yaw=math.degrees(-a), roll=28))
    # наушники
    hp = [gtube("hp_band", [(-4.5, 1.6, 0), (-4.0, 6.0, 0), (0, 8.4, 0), (4.0, 6.0, 0), (4.5, 1.6, 0)], 0.55, "ink", 0.2, 0.8, sides=10, smooth=2.5)]
    for s in (-1, 1):
        hp.append(puffy("hp_cup", (2.2, 4.2, 4.2), (s * 4.6, 1.6, 0), "coral", 0.2, 1.0, puff=0.6, cuts=4))
    keep(xform(hp, (150.0, 75.0, -30.0), 30, 0, 90))


# ======================================================================== ИГРУШКИ НА ПОЛУ

def floor_toys(keep):
    use_collection("Toys")
    # ксилофон (ноты при прыжках по пластинам)
    XO, XYAW = (24.0, RY, 22.0), 0.0
    xy = [gbox("xy_rail", (1.2, 1.6, 22.0), (-7.6, 0.8, 0), "oak", 0.2, 1.0, bevel=0.3),
          gbox("xy_rail", (1.2, 1.6, 22.0), (7.6, 0.8, 0), "oak", 0.2, 1.0, bevel=0.3)]
    keep(xform(xy, XO, XYAW))
    bars = []
    cols = ["red", "orange", "mustard", "lime", "green", "teal", "blue", "purple"]
    for k in range(8):
        ln = 16.0 - k * 1.0
        z = -9.1 + k * 2.6
        bar = [gbox("xy_bar", (ln, 0.8, 2.2), (0, 0, 0), cols[k], 0.3, 1.0, bevel=0.3)]
        for sx in (-ln / 2 + 1.2, ln / 2 - 1.2):
            bar.append(gcyl("xy_nail", 0.25, 0.2, (sx, 0.45, 0), "chrome", segs=8))
        wp = local_to_world((0, 2.0, z), XO, XYAW)
        dyn("XYLO_%d" % k, xform(bar, wp, XYAW), wp)
        bars.append({"node": "DYN_XYLO_%d" % k, "pos": [round(v, 2) for v in wp], "len": ln, "note": k})
    keep(gtube("mallet", [(XO[0] - 10, RY + 0.4, XO[2] + 12), (XO[0] - 1, RY + 0.4, XO[2] + 15)], 0.3, "oak", sides=6))
    keep(puffy("mallet_head", (1.8, 1.8, 1.8), (XO[0] - 0.4, RY + 0.9, XO[2] + 15.2), "red", 0.3, 1.0, puff=1.0, cuts=4))
    mark("xylophone", XO, XYAW, bars=bars, bar_w=2.2)
    # домино дугой
    doms = []
    for k in range(16):
        t = k / 15
        x = 36.0 + 46.0 * t
        z = 72.0 + 14.0 * math.sin(t * math.pi * 1.2)
        dz = 14.0 * math.pi * 1.2 * math.cos(t * math.pi * 1.2) / 46.0
        yaw = math.degrees(math.atan2(1.0, dz)) if False else math.degrees(math.atan2(46.0, 14.0 * math.pi * 1.2 * math.cos(t * math.pi * 1.2)))
        d = [gbox("domino", (2.4, 4.6, 0.8), (0, 2.3, 0), "paper", 0.45, 1.0, bevel=0.22),
             gbox("domino_line", (2.0, 0.12, 0.84), (0, 2.3, 0), "ink", bevel=0.02)]
        for (py, px) in [(1.2, -0.5), (1.2, 0.5), (3.4, 0.0), (0.9, 0.0)][:1 + k % 4]:
            d.append(gcyl("pip", 0.24, 0.86, (px, py, 0), "ink", axis='Z', segs=8))
        pos = (x, rug_y(x, z), z)
        dyn("DOMINO_%d" % k, xform(d, pos, yaw), pos)
        doms.append({"node": "DYN_DOMINO_%d" % k, "pos": [round(v, 2) for v in pos], "yaw": round(yaw, 1)})
    mark("dominoes", (36.0, RY, 72.0), 0, list=doms, size=[2.4, 4.6, 0.8])
    # пляжный мяч
    bc = (-52.0, RY + 6.0, 60.0)
    prof = []
    for i in range(25):
        a = -math.pi / 2 + math.pi * i / 24
        prof.append((6.0 * math.cos(a), 6.0 * math.sin(a)))
    ball_cols = [S("red", 0.3, 1.0), S("paper", 0.5, 1.0), S("sky", 0.3, 1.0), S("mustard", 0.3, 1.0)]
    bl = kit.lathe("ball", [(max(0.0, r), y) for (r, y) in prof], ball_cols, segs=36, smooth_angle=60)
    for poly in bl.data.polygons:
        c = poly.center
        if abs(c.z) > 5.4:
            poly.material_index = 1
        else:
            poly.material_index = [0, 1, 2, 3, 0, 2][int((math.atan2(c.y, c.x) + math.pi) / math.tau * 6) % 6]
    bl.matrix_world = rk.M(bc)
    dyn("BALL", [bl], bc)
    mark("ball", bc, 0, r=6.0)
    # алфавитные кубики — башенка у ящика с игрушками
    letters = "КРОХИМИР"
    for k in range(6):
        if k < 4:
            c = (-84.0 + (k % 2) * 0.9, 2.75 + 5.5 * k, 104.0 + (k % 2) * 0.5)
        else:
            c = (-75.0 + (k - 4) * 7.5, 2.75, 98.0 + (k - 4) * 4.0)
        s = random.choice(["red", "blue", "lime", "mustard", "coral", "teal"])
        yaw = rnd(-12, 12)
        blk = [gbox("block", (5.5, 5.5, 5.5), (0, 0, 0), s, 0.25, 1.0, bevel=0.6)]
        blk.append(gtext("block_l", letters[k], 3.2, (0, -1.1, 2.78), [S("paper", 0.6, 1.0)], fnt=B.FONT, facing="+z", depth=0.08))
        blk.append(gtext("block_l2", letters[(k + 3) % 8], 3.2, (2.78, -1.1, 0), [S("paper", 0.6, 1.0)], fnt=B.FONT, facing="+x", depth=0.08))
        keep(xform(blk, c, yaw))
        col_box("block", (5.5, 5.5, 5.5), c, yaw=yaw)
    # лего россыпью
    lego_cols = ["red", "blue", "mustard", "lime", "coral", "teal", "paper"]
    spots = [(60, 95), (66, 99), (-60, 30), (-66, 24), (95, 20), (-30, -60), (-20, -66), (40, -90), (110, -10), (-120, 70),
             (-125, 60), (70, -20), (-5, 104), (88, 120), (30, 100), (-90, -40)]
    for (x, z) in spots:
        for k in range(random.randint(1, 3)):
            lx, lz = x + rnd(-4, 4), z + rnd(-4, 4)
            yv = rug_y(lx, lz)
            w2 = random.choice([2, 4])
            br = [gbox("lego", (1.6, 1.15, 0.8 * w2), (0, 0.575, 0), random.choice(lego_cols), 0.25, 1.0, bevel=0.08)]
            for i in range(2):
                for j in range(w2):
                    br.append(gcyl("stud", 0.25, 0.2, (-0.4 + i * 0.8, 1.25, -0.4 * (w2 - 1) + j * 0.8), br[0].data.materials[0].name.split(":")[1]
                                   if False else "paper", 0.5, 1.0, segs=10))
            # шипы — того же цвета, что кирпичик
            for o in br[1:]:
                o.data.materials[0] = br[0].data.materials[0]
            keep(xform(br, (lx, yv, lz), rnd(0, 180)))
    # бумага с рисунком и мелки
    pp = (30.0, RY, -76.0)
    paper = [gbox("paper_sheet", (21.0, 0.06, 29.7), (0, 0.03, 0), "paper", 0.7, 1.0, bevel=0.01)]
    sun = [(math.cos(a) * 3.2 + 5, 0.1, math.sin(a) * 3.2 - 9) for a in [math.tau * i / 20 for i in range(21)]]
    paper.append(gtube("draw_sun", sun, 0.25, "orange", 0.5, 1.0, sides=5))
    for k in range(8):
        a = math.tau * k / 8
        paper.append(gtube("draw_ray", [(5 + 4.2 * math.cos(a), 0.1, -9 + 4.2 * math.sin(a)), (5 + 6.0 * math.cos(a), 0.1, -9 + 6.0 * math.sin(a))],
                           0.22, "orange", 0.5, 1.0, sides=5))
    house = [(-6, 0.1, 6), (-6, 0.1, -1), (0, 0.1, -1), (0, 0.1, 6), (-6, 0.1, 6)]
    paper.append(gtube("draw_house", house, 0.25, "red", 0.4, 1.0, sides=5))
    paper.append(gtube("draw_roof", [(-7, 0.1, -1), (-3, 0.1, -5), (1, 0.1, -1)], 0.25, "red", 0.4, 1.0, sides=5))
    fig = [(4, 0.1, 9), (5, 0.1, 5), (6, 0.1, 9)]
    paper.append(gtube("draw_kroha", fig, 0.22, "blue", 0.4, 1.0, sides=5))
    paper.append(gtube("draw_kroha_h", [(5 + 1.2 * math.cos(a), 0.1, 3.8 + 1.2 * math.sin(a)) for a in [math.tau * i / 12 for i in range(13)]],
                       0.2, "blue", 0.4, 1.0, sides=5))
    keep(xform(paper, pp, 15))
    for k, s in enumerate(["red", "blue", "lime", "mustard", "orange", "purple"]):
        c = (pp[0] + rnd(-16, 16), RY + 0.45, pp[2] + rnd(16, 22) * (1 if k % 2 else -1))
        yaw = rnd(0, 180)
        cr = [gcyl("crayon", 0.45, 7.0, (0, 0, 0), s, 0.3, 1.0, axis='X', segs=10),
              gcyl("crayon_wrap", 0.48, 4.0, (-0.6, 0, 0), "paper", 0.5, 1.0, axis='X', segs=10),
              glathe("crayon_tip", [(0, 0), (0.45, 0), (0.15, 1.2), (0, 1.3)], (3.5, 0, 0), s, 0.3, 1.0, segs=10, roll=-90)]
        keep(xform(cr, c, yaw))
    # слинки у батареи
    keep(helix("slinky", (-2.0, 4.0, -116.0), 3.6, 0.55, 22, 0.16, [S("chrome", 0.2, 1.0)], axis_dir=(1, 0, 0.3), bend=12.0, sides=6))
    # плюшевый мишка у стены
    TB, TYAW = (-84.0, 0.0, 136.0), 180.0
    bear = [puffy("bear_body", (16, 17, 13), (0, 8.5, 0), "brown", 0.3, 1.0, puff=0.75, cuts=7),
            puffy("bear_belly", (10, 11, 2.4), (0, 8.0, 6.0), "peach", 0.4, 1.0, puff=0.8, cuts=5),
            puffy("bear_head", (13, 12, 12), (0, 22.5, 0.5), "brown", 0.3, 1.0, puff=0.8, cuts=7),
            puffy("bear_muzzle", (6, 4.4, 4.0), (0, 20.8, 6.4), "peach", 0.4, 1.0, puff=0.8, cuts=4),
            puffy("bear_nose", (2.0, 1.4, 1.2), (0, 22.0, 8.4), "ink", 0.2, 0.8, puff=0.8, cuts=3)]
    for s in (-1, 1):
        bear.append(puffy("bear_ear", (4.4, 4.4, 2.6), (s * 5.4, 28.6, -0.5), "brown", 0.3, 1.0, puff=0.8, cuts=4))
        bear.append(puffy("bear_ear_in", (2.6, 2.6, 0.8), (s * 5.4, 28.6, 0.6), "peach", 0.4, 1.0, puff=0.8, cuts=3))
        bear.append(puffy("bear_eye", (1.4, 1.4, 0.8), (s * 2.6, 24.4, 5.9), "ink", 0.2, 0.9, puff=0.9, cuts=3))
        bear.append(puffy("bear_arm", (5.2, 11, 5.2), (s * 8.6, 9.5, 2.0), "brown", 0.3, 1.0, puff=0.8, cuts=5, roll=s * 25))
        bear.append(puffy("bear_leg", (6.2, 6.2, 11), (s * 4.6, 3.2, 7.0), "brown", 0.3, 1.0, puff=0.8, cuts=5))
        bear.append(puffy("bear_sole", (4.4, 4.4, 1.0), (s * 4.6, 3.2, 12.4), "peach", 0.4, 1.0, puff=0.8, cuts=3))
    bear.append(gtube("bear_bow", [(-2.5, 17.2, 5.6), (0, 16.6, 6.4), (2.5, 17.2, 5.6)], 0.9, "red", 0.3, 1.0, sides=8, smooth=1.0))
    keep(xform(bear, TB, TYAW))
    col_box("bear", (18, 30, 16), (TB[0], 15, TB[2]))
    # удлинитель под столом с горящей клавишей
    ps = (150.0, 0.0, -102.0)
    pst = [gbox("ps_body", (30.0, 3.4, 6.0), (0, 1.7, 0), "paper", 0.2, 1.0, bevel=0.8)]
    for k in range(4):
        pst.append(gcyl("ps_sock", 1.6, 0.3, (-9.0 + k * 6.0, 3.45, 0), "plastic", 0.3, 0.9, segs=16))
    pst.append(gbox("ps_switch", (2.4, 1.0, 3.2), (12.0, 3.6, 0), mats=[mat("pr_ps_glow", (1.0, 0.25, 0.15), 0.3)], bevel=0.3))
    keep(xform(pst, ps, -90))
    light("omni", (ps[0], 6.0, ps[2] - 12.0), (1.0, 0.3, 0.2), 0.5, 26.0, "strip")
    for (a, b) in [((ps[0], 3.0, ps[2] - 9), (176.0, 3.0, -100.0)), ((ps[0], 3.0, ps[2] + 9), (176.0, 72.0, -128.0))]:
        keep(gtube("ps_cable", [a, (a[0] + 6, 0.3, a[2]), (b[0] - 2, 0.3, b[2]), (b[0], b[1], b[2])], 0.25, "ink", 0.2, 0.7, sides=6, smooth=3.0))
    keep(gtube("ps_wall", [(ps[0] + 1, 0.3, ps[2] + 15), (170.0, 0.3, -40.0), (179.0, 0.3, -10.0), (179.4, 15.0, -8.0)], 0.3, "paper", 0.5, 1.0,
               sides=6, smooth=4.0))
    # провод телевизора к розетке
    keep(gtube("tv_cable", [(10.0, 60.0, 143.5), (16.0, 47.0, 146.5), (40.0, 0.3, 147.0), (58.0, 0.3, 148.0), (60.0, 15.5, 149.4)],
               0.3, "ink", 0.2, 0.7, sides=6, smooth=4.0))
    # лава-лампа и цветок на крыше шкафа
    LL = (-163.0, 100.0, 84.0)
    keep(glathe("lava_base", [(0, 0), (3.6, 0), (3.0, 4.0), (2.0, 5.0), (0, 5.0)], LL, "magenta", 0.2, 1.0, segs=28))
    keep(glathe("lava_glass", [(0, 0), (2.0, 0), (2.8, 6.5), (1.6, 13.0), (0, 13.0)], (LL[0], LL[1] + 5.0, LL[2]), mats=[mat("pr_lava", (1, 0.4, 0.3), 0.2)], segs=28))
    keep(glathe("lava_cap", [(0, 0), (1.7, 0), (1.2, 2.0), (0, 2.2)], (LL[0], LL[1] + 18.0, LL[2]), "magenta", 0.2, 1.0, segs=20))
    light("omni", (LL[0] + 4, LL[1] + 11, LL[2]), (1.0, 0.35, 0.6), 1.2, 60.0, "lava")
    keep(glathe("shelf_pot", [(0, 0), (2.4, 0), (3.0, 4.2), (0, 4.2)], (-166.0, 100.0, 100.0), "mustard", 0.2, 1.0, segs=20))
    for k in range(5):
        a = math.tau * k / 5
        keep(gtube("vine", [(-166.0, 104.0, 100.0), (-166.0 + 4 * math.cos(a), 106.0, 100.0 + 4 * math.sin(a)),
                            (-164.0 + 6 * math.cos(a), 98.0 - k * 6, 100.0 + 7 * math.sin(a))], 0.3, "green", 0.3, 1.0, sides=6, smooth=3.0))


def build(keep):
    global B
    import build_playroom as BP
    B = BP
    rug(keep)
    railway(keep)
    camp(keep)
    remote(keep)
    flashlight(keep)
    nightlight(keep)
    desklamp(keep)
    speaker(keep)
    rc_car(keep)
    console(keep)
    garland(keep)
    alarmclock(keep)
    excavator(keep)
    zipline(keep, "desk", (170.0, 75.0, -28.0), 9.0, (-112.0, 46.3, -20.0), 14.0, "teal")
    zipline(keep, "shelf", (-148.0, 100.0, 141.0), 4.0, (-10.0, RY, 4.0), 14.0, "coral")
    drum(keep, "top", (-124.0, 0.0, 106.0), 6.5, 6.0, "red", (-153.0, 100.5, 106.0))
    drum(keep, "shelf", (-125.0, 0.0, 84.0), 5.5, 5.0, "blue", (-153.0, 36.5, 104.0))
    slide_and_ramps(keep)
    cars(keep)
    phone(keep)
    computer(keep)
    desk_items(keep)
    floor_toys(keep)
