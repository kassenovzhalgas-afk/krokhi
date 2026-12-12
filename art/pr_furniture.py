"""Мебель детской: кровать, тумбочка, стол, стул, книжный шкаф, ТВ-тумба с телевизором,
ящик для игрушек, полка над кроватью, постер, пробковая доска, неон, часы, мобиль.
Координаты Godot, 1 = 1 см (см. build_playroom.py)."""
import math
import random

import bpy
from mathutils import Vector, Matrix
import kit
from kit import mat, use_collection, font
from pgkit import S
import rk
from rk import P, gbox, gcyl, glathe, gtube, gslab, puffy, grid_mesh, gstar, gtext, col_box, col_cyl, light, mark, \
    dyn, xform, rnd, prism

ROOT = None
FONT = None
FONT_R = None

BOOK_STRIPS = ["red", "blue", "mustard", "mint", "coral", "lilac", "navy", "orange", "green", "teal", "pink",
               "sky", "peach", "magenta", "lime", "purple"]


def wall_prism(name, pts, depth, center, mats, yaw=0.0, bevel=0.0):
    """Плоская фигура из контура [(x, y)] стоя, лицом к +Z (после yaw — куда повернёт), толщина depth к лицу."""
    o = prism(name, pts, depth, mats, bevel)
    o.matrix_world = rk.M(center, yaw) @ Matrix.Rotation(math.radians(90), 4, 'X')
    return o


def arch_pts(w, h, arch, n=24):
    """Прямоугольник шириной w и высотой h с полукруглым верхом высотой arch (низ — y=0)."""
    pts = [(-w / 2, 0), (w / 2, 0), (w / 2, h)]
    for i in range(1, n):
        t = i / n
        x = w / 2 - w * t
        y = h + arch * math.sqrt(max(0.0, 1 - (2 * t - 1) ** 2))
        pts.append((x, y))
    pts.append((-w / 2, h))
    return pts


def book(x, y, z, t, h, d, strip, yaw=0.0, lean=0.0, title=None):
    """Книга стоя: толщина t по X, высота h, глубина d по Z; корешок — грань +Z (страницы на −Z)."""
    out = []
    out.append(gbox("book_cover", (t, h, d), (0, h / 2, 0), strip, 0.1, 1.0, bevel=min(0.4, t * 0.2)))
    out.append(gbox("book_pages", (t * 0.78, 0.4, d - 1.2), (0, h - 0.05, -0.5), "paper", 0.5, 1.0, bevel=0.08))
    for by in (h * 0.14, h * 0.86):
        out.append(gbox("book_band", (t + 0.06, 0.5, 0.4), (0, by, d / 2), "mustard" if strip != "mustard" else "navy",
                        0.4, 1.0, bevel=0.1))
    if title:
        tt = gtext("book_t", title, min(1.3, t * 0.45), (0, h / 2, d / 2 + 0.05), [S("paper", 0.8, 1.0)], fnt=FONT,
                   facing="+z", depth=0.05)
        tt.matrix_world = rk.M((0, h / 2, d / 2 + 0.06), 0) @ Matrix.Rotation(math.radians(90), 4, "X") \
            @ Matrix.Rotation(math.radians(90), 4, "Z")
        out.append(tt)
    return xform(out, (x, y, z), yaw, 0, lean)


def build(keep):
    global FONT, FONT_R
    import build_playroom as B
    FONT, FONT_R = B.FONT, B.FONT_R
    Z0, Z1, X0, X1, H = B.Z0, B.Z1, B.X0, B.X1, B.H

    # ===================================================================== КРОВАТЬ
    use_collection("Bed")
    bx0, bx1, bz0, bz1 = -180.0, -86.0, -148.0, 50.0
    bcx, bcz = (bx0 + bx1) / 2, (bz0 + bz1) / 2
    bed = []
    for (lx, lz) in [(bx0 + 3, bz0 + 3), (bx1 - 3, bz0 + 3), (bx0 + 3, bz1 - 3), (bx1 - 3, bz1 - 3)]:
        bed.append(gcyl("bed_leg", 2.8, 15, (lx, 7.5, lz), "oak", 0.1, 0.8, segs=16))
        col_cyl("bed_leg", 2.8, 15, (lx, 7.5, lz))
    bed.append(gbox("rail_e", (3.0, 16, bz1 - bz0), (bx1 - 1.5, 22, bcz), "oak", 0.15, 1.0, bevel=0.8))
    bed.append(gbox("rail_w", (3.0, 16, bz1 - bz0), (bx0 + 1.5, 22, bcz), "oak", 0.15, 1.0, bevel=0.8))
    bed.append(gbox("rail_f", (bx1 - bx0, 16, 3.0), (bcx, 22, bz1 - 1.5), "oak", 0.15, 1.0, bevel=0.8))
    # матрас и простыня
    bed.append(gbox("mattress", (bx1 - bx0 - 3, 16, bz1 - bz0 - 3), (bcx, 38, bcz), "paper", 0.25, 1.0, bevel=3.0, segs=3))
    bed.append(gbox("mattress_seam", (bx1 - bx0 - 2.4, 0.8, bz1 - bz0 - 2.4), (bcx, 36.5, bcz), "sky", 0.4, 0.9, bevel=0.35))
    keep(bed)
    col_box("bed_top", (bx1 - bx0, 16, bz1 - bz0), (bcx, 38, bcz))      # простыня: верх 46
    col_box("bed_rail_e", (3.0, 16, bz1 - bz0), (bx1 - 1.5, 22, bcz))
    col_box("bed_rail_f", (bx1 - bx0, 16, 3.0), (bcx, 22, bz1 - 1.5))

    # изголовье с аркой и звёздами, изножье пониже
    hb = wall_prism("headboard", arch_pts(bx1 - bx0 + 2, 60, 16), 4.0, (bcx, 28, Z0 + 0.2), [S("lilac", 0.1, 1.0)], bevel=1.2)
    hb2 = wall_prism("headboard_in", arch_pts(bx1 - bx0 - 12, 50, 11), 1.0, (bcx, 34, Z0 + 4.0), [S("purple", 0.2, 0.9)], bevel=0.5)
    keep(hb, hb2)
    keep(gstar("hb_star", 9, 4.2, 1.2, (bcx, 74, Z0 + 5.0), [S("mustard", 0.3, 1.0)], facing="+z", bevel=0.3))
    for (sx, sy, r) in [(-28, 62, 4.5), (27, 58, 3.6), (-14, 84, 2.6), (16, 86, 2.2)]:
        keep(gstar("hb_star_s", r, r * 0.45, 0.8, (bcx + sx, sy, Z0 + 5.0), [S("mustard", 0.3, 1.0)], facing="+z", bevel=0.2))
    col_box("headboard", (bx1 - bx0 + 2, 80, 5), (bcx, 60, Z0 + 2.5))
    fb = wall_prism("footboard", arch_pts(bx1 - bx0 + 2, 26, 8), 3.5, (bcx, 28, bz1 - 0.5), [S("lilac", 0.1, 1.0)], bevel=1.0)
    keep(fb)
    col_box("footboard", (bx1 - bx0 + 2, 34, 3.5), (bcx, 45, bz1 + 1.25))

    # гирлянда-огоньки по изголовью (тёплые, всегда горят — уют)
    pts = []
    for i in range(23):
        t = i / 22
        x = bx0 + 4 + (bx1 - bx0 - 8) * t
        y = 88 + 16 * math.sqrt(max(0.0, 1 - (2 * t - 1) ** 2)) - 3.5 * abs(math.sin(t * math.pi * 5))
        pts.append((x, y, Z0 + 5.5))
    keep(gtube("fairy_wire", pts, 0.25, "ink", 0.2, 0.6, sides=6, smooth=1.0))
    fairy_m = mat("pr_fairy_warm", (1.0, 0.7, 0.35), 0.4)
    for i, p in enumerate(pts[1:-1:2]):
        keep(glathe("fairy_bulb", [(0, 0), (0.7, 0.2), (0.9, 1.0), (0.6, 1.8), (0, 2.0)], (p[0], p[1] - 2.0, p[2] + 0.4),
                    mats=[fairy_m], segs=10))
        if i % 3 == 1:
            light("omni", (p[0], p[1] - 1.5, p[2] + 3), (1.0, 0.66, 0.36), 0.55, 36.0, "fairy")

    # одеяло: складки, свисает с восточного края; отогнутый край простыни
    def blanket_fn(u, v):
        z = -96.0 + v * (14.0 + 96.0)          # одеяло откинуто: в ногах видна простыня
        edge = min(1.0, (1.0 - v) * 9.0)      # к краю одеяло тоньше и ниже
        # u: 0..0.86 — по верху, 0.86..1 — вниз по боку
        top_w = bx1 - bx0 + 1.0
        if u <= 0.86:
            x = bx0 - 0.5 + top_w * (u / 0.86)
            w = 0.28 * math.sin(v * 19.0 + u * 4.0) * math.sin(u * 7.0 + 0.6) + 0.25 * math.sin(v * 6.3 + 1.2) * (u * 0.8)
            w += 0.45 * math.exp(-((u - 0.45) / 0.18) ** 2) * (0.4 + 0.6 * math.sin(v * 3.1 + 0.4) ** 2)
            y = 46.05 + edge * (0.35 + w)
        else:
            k = (u - 0.86) / 0.14
            x = bx1 + 0.5 + 1.6 * math.sin(k * math.pi * 0.5) + 0.5 * math.sin(v * 23.0) * k
            y = 46.05 + edge * 0.35 - k * 17.0
        return (x, y, z)

    bl = grid_mesh("blanket", 44, 60, blanket_fn, [S("blanket", 0.05, 1.0)], solid=1.4)
    keep(bl)
    bc = grid_mesh("blanket-colonly", 22, 30, blanket_fn, [mat("collider", (1, 0, 1), 1.0)], solid=0.0)
    bc.modifiers.clear()
    rk.COLS.append(bc)
    # отогнутый край (кремовая полоса) и узор-звёздочки на одеяле
    def fold_fn(u, v):
        x = bx0 - 0.3 + (bx1 - bx0 + 0.6) * u
        z = -100.0 + v * 6.0
        y = 46.75 + 0.25 * math.sin(u * 9.0) + 0.55 * math.sin(v * math.pi)
        return (x, y, z)

    keep(grid_mesh("blanket_fold", 30, 4, fold_fn, [S("pillow", 0.2, 1.0)], solid=1.2))
    for i in range(16):
        u, v = random.uniform(0.08, 0.8), random.uniform(0.08, 0.95)
        x, y, z = blanket_fn(u, v)
        keep(gstar("blanket_star", 2.4, 1.0, 0.35, (x, y - 0.12, z), [S("mustard", 0.5, 1.0)], facing="up", yaw=rnd(0, 72)))
    # подушки
    keep(puffy("pillow", (36, 9.5, 24), (-158, 50.5, -133), "pillow", 0.25, 1.0, yaw=4, roll=-3))
    keep(puffy("pillow", (34, 9.0, 23), (-112, 50.2, -135), "pillow", 0.25, 1.0, yaw=-6, roll=4))
    keep(puffy("cushion", (18, 6.5, 14), (-135, 52, -116), "coral", 0.2, 1.0, yaw=22, pitch=-12))
    col_box("pillow", (33, 8, 21), (-158, 50.0, -133), yaw=4)
    col_box("pillow", (31, 7.6, 20), (-112, 49.8, -135), yaw=-6)
    col_box("cushion", (16, 5, 12), (-135, 50.5, -116), yaw=22)

    # плюшевый зайка на подушке
    bun = []
    bun.append(puffy("bun_body", (9, 11, 8), (0, 5.5, 0), "lilac", 0.3, 1.0, puff=0.7))
    bun.append(puffy("bun_head", (8.5, 8, 8), (0, 13.5, 0.6), "lilac", 0.3, 1.0, puff=0.75))
    for sx in (-1, 1):
        bun.append(puffy("bun_ear", (2.6, 11, 1.8), (sx * 2.3, 21.5, 0.2), "lilac", 0.3, 1.0, puff=0.7, roll=-sx * 12))
        bun.append(puffy("bun_ear_in", (1.4, 8, 0.6), (sx * 2.45, 21.5, 1.15), "pink", 0.4, 1.0, puff=0.7, roll=-sx * 12))
        bun.append(gcyl("bun_eye", 0.55, 0.3, (sx * 1.7, 14.3, 4.6), "ink", axis='Z', segs=10))
        bun.append(puffy("bun_paw", (2.6, 2.4, 3.4), (sx * 3.6, 1.2, 3.2), "lilac", 0.3, 1.0, puff=0.7))
    bun.append(puffy("bun_nose", (1.0, 0.7, 0.6), (0, 12.8, 4.65), "pink", 0.4, 1.0, puff=0.6))
    bun.append(puffy("bun_belly", (5.2, 6, 1.5), (0, 5.5, 3.7), "pillow", 0.4, 1.0, puff=0.7))
    keep(xform(bun, (-163, 51, -124), 18, -8))

    # ================================================================= ТУМБОЧКА
    use_collection("Nightstand")
    nx0, nx1, nz0, nz1 = -84.0, -46.0, -149.0, -113.0
    ncx, ncz = (nx0 + nx1) / 2, (nz0 + nz1) / 2
    NTOP = 47.8
    ns = []
    ns.append(gbox("ns_body", (nx1 - nx0 - 1, NTOP - 4.5, nz1 - nz0 - 1), (ncx, 2.5 + (NTOP - 4.5) / 2, ncz), "lilac", 0.1, 1.0, bevel=1.0))
    ns.append(gbox("ns_top", (nx1 - nx0 + 1.5, 2.2, nz1 - nz0 + 1.5), (ncx, NTOP - 1.1, ncz), "oak", 0.3, 1.0, bevel=0.7))
    for (dy, dh) in [(34, 13), (16, 18)]:
        ns.append(gbox("ns_drawer", (nx1 - nx0 - 5, dh, 1.2), (ncx, dy, nz1 + 0.2), "lilac", 0.35, 1.0, bevel=0.6))
        ns.append(glathe("ns_knob", [(0, 0), (0.9, 0), (0.7, 0.8), (1.5, 1.6), (1.2, 2.6), (0, 2.8)], (ncx, dy, nz1 + 0.8),
                         "mustard", 0.3, 1.0, segs=16, pitch=90))
    for (lx, lz) in [(nx0 + 2, nz0 + 2), (nx1 - 2, nz0 + 2), (nx0 + 2, nz1 - 2), (nx1 - 2, nz1 - 2)]:
        ns.append(gcyl("ns_foot", 1.4, 2.6, (lx, 1.3, lz), "oak", segs=12))
    keep(ns)
    col_box("nightstand", (nx1 - nx0 + 1.5, NTOP, nz1 - nz0 + 1.5), (ncx, NTOP / 2, ncz))
    # стакан воды и книжка
    keep(glathe("glass_cup", [(0, 0), (2.2, 0), (2.5, 7.5), (2.3, 7.6), (2.0, 0.4), (0, 0.4)], (nx1 - 7, NTOP, nz0 + 8),
                mats=[B.M_GLASS_C], segs=24))
    keep(gcyl("water", 2.05, 4.5, (nx1 - 7, NTOP + 2.7, nz0 + 8), mats=[mat("pr_water", (0.5, 0.7, 1.0), 0.05, alpha=0.4)], segs=24, bevel=0.1))
    keep(gbox("ns_book", (12, 2.2, 16), (nx0 + 9, NTOP + 1.1, nz0 + 11), "coral", 0.2, 1.0, bevel=0.3, yaw=8))
    keep(gbox("ns_book_pages", (11.4, 1.6, 15.2), (nx0 + 9.4, NTOP + 1.1, nz0 + 11), "paper", 0.5, 1.0, bevel=0.2, yaw=8))

    # ====================================================================== СТОЛ
    use_collection("Desk")
    dx0, dx1, dz0, dz1 = 110.0, 178.0, -148.0, -20.0
    dcx, dcz = (dx0 + dx1) / 2, (dz0 + dz1) / 2
    DTOP = 75.0
    desk = []
    desk.append(gbox("desk_top", (dx1 - dx0, 3.2, dz1 - dz0), (dcx, DTOP - 1.6, dcz), "oak", 0.25, 1.0, bevel=0.9))
    for (lx, lz) in [(dx0 + 3, dz0 + 3), (dx0 + 3, dz1 - 3), (dx1 - 3, dz0 + 3)]:
        desk.append(gbox("desk_leg", (4.5, DTOP - 3.2, 4.5), (lx, (DTOP - 3.2) / 2, lz), "paper", 0.2, 0.95, bevel=0.8))
        col_box("desk_leg", (4.5, DTOP, 4.5), (lx, DTOP / 2, lz))
    # тумба с ящиками справа (у южного края), ручки-скобы
    ux0, ux1, uz0, uz1 = 112.0, 176.0, -64.0, -22.0
    desk.append(gbox("desk_unit", (ux1 - ux0, DTOP - 3.2 - 2, uz1 - uz0), ((ux0 + ux1) / 2, 2 + (DTOP - 5.2) / 2, (uz0 + uz1) / 2),
                     "paper", 0.1, 0.95, bevel=1.0))
    for i, (dy, dh) in enumerate([(60, 16), (40, 18), (16, 22)]):
        desk.append(gbox("desk_drawer", (1.2, dh, uz1 - uz0 - 5), (ux0 - 0.3, dy, (uz0 + uz1) / 2), "mint", 0.3, 1.0, bevel=0.6))
        desk.append(gtube("desk_handle", [(ux0 - 0.8, dy, (uz0 + uz1) / 2 - 6), (ux0 - 2.8, dy, (uz0 + uz1) / 2 - 5),
                                          (ux0 - 2.8, dy, (uz0 + uz1) / 2 + 5), (ux0 - 0.8, dy, (uz0 + uz1) / 2 + 6)],
                          0.55, "chrome", 0.3, 1.0, smooth=1.2))
    desk.append(gbox("desk_modesty", (1.5, 36, dz1 - dz0 - 46), (dx1 - 4, 52, dz0 + (dz1 - dz0 - 46) / 2 + 2), "paper", 0.3, 0.9, bevel=0.5))
    keep(desk)
    col_box("desk_top", (dx1 - dx0, 3.2, dz1 - dz0), (dcx, DTOP - 1.6, dcz))
    col_box("desk_unit", (ux1 - ux0, DTOP - 3.2, uz1 - uz0), ((ux0 + ux1) / 2, (DTOP - 3.2) / 2, (uz0 + uz1) / 2))

    # ================================================================== СТУЛ
    use_collection("Chair")
    ch = []
    for k in range(5):
        a = math.radians(k * 72 + 10)
        e = (math.cos(a) * 24, 4.5, math.sin(a) * 24)
        ch.append(gtube("chair_leg", [(0, 6, 0), (e[0] * 0.95, 5.2, e[2] * 0.95)], 1.6, "ink", 0.2, 0.9, sides=10))
        ch.append(gcyl("chair_wheel", 2.2, 2.0, (e[0], 2.2, e[2]), "ink", axis='X', segs=16, yaw=math.degrees(-a)))
    ch.append(gcyl("chair_hub", 3.2, 4, (0, 6, 0), "ink", segs=16))
    ch.append(gcyl("chair_gas", 1.8, 30, (0, 22, 0), "chrome", 0.2, 1.0, segs=16))
    ch.append(gcyl("chair_gas_cover", 2.6, 10, (0, 13, 0), "ink", segs=16))
    ch.append(puffy("chair_seat", (44, 7, 42), (0, 41, 0), "coral", 0.2, 1.0, puff=0.4))
    ch.append(gbox("chair_plate", (30, 2, 28), (0, 37, 0), "ink", bevel=0.6))
    ch.append(gtube("chair_spine", [(0, 38, -17), (0, 52, -21), (0, 66, -20)], 1.6, "ink", 0.2, 0.9, smooth=6))
    ch.append(puffy("chair_back", (40, 38, 7), (0, 70, -21), "coral", 0.2, 1.0, puff=0.45, pitch=-8))
    keep(xform(ch, (84, 0, -112), -70))
    col_cyl("chair", 22, 44, (84, 22, -112))

    # ============================================================ КНИЖНЫЙ ШКАФ
    use_collection("Bookshelf")
    sx0, sx1, sz0, sz1 = -178.0, -142.0, 70.0, 148.0
    scx, scz = (sx0 + sx1) / 2, (sz0 + sz1) / 2
    SH = [4.0, 36.0, 68.0, 100.0]      # верх каждой полки (последняя — крыша шкафа)
    sh = []
    sh.append(gbox("bs_back", (1.2, SH[-1], sz1 - sz0), (sx0 + 0.6, SH[-1] / 2, scz), "oak", 0.05, 0.6, bevel=0.3))
    for zz in (sz0 + 1.3, sz1 - 1.3):
        sh.append(gbox("bs_side", (sx1 - sx0, SH[-1], 2.6), (scx, SH[-1] / 2, zz), "oak", 0.1, 1.0, bevel=0.7))
        col_box("bs_side", (sx1 - sx0, SH[-1], 2.6), (scx, SH[-1] / 2, zz))
    for y in SH:
        sh.append(gbox("bs_shelf", (sx1 - sx0, 2.4, sz1 - sz0 - 1), (scx, y - 1.2, scz), "oak", 0.3, 1.0, bevel=0.6))
        col_box("bs_shelf", (sx1 - sx0, 2.4, sz1 - sz0), (scx, y - 1.2, scz))
    sh.append(gbox("bs_plinth", (2.0, 4, sz1 - sz0 - 4), (sx1 - 1.5, 2, scz), "oak", 0.05, 0.6, bevel=0.4))
    col_box("bs_back", (2.0, SH[-1], sz1 - sz0), (sx0 + 1, SH[-1] / 2, scz))
    keep(sh)
    # книги: на нижней полке — сплошной ряд, на второй — справа (слева будет колонка), на третьей — с наклоном
    titles = {3: "ФИЗИКА", 9: "СКАЗКИ", 15: "КОСМОС", 22: "ОМ", 27: "ЗВЁЗДЫ"}
    k = 0
    for (y0, zstart, zend) in [(SH[0], sz0 + 4, sz1 - 18), (SH[1], sz0 + 4, sz0 + 26), (SH[2], sz0 + 4, sz0 + 38)]:
        z = zstart
        while z < zend:
            t = rnd(1.8, 4.2)
            h = rnd(18, 28)
            if y0 + h > (SH[SH.index(y0) + 1] - 3 if y0 != SH[-1] else 999):
                h = SH[SH.index(y0) + 1] - 3 - y0
            d = rnd(15, 22)
            strip = random.choice(BOOK_STRIPS)
            keep(book(sx1 - 1.5 - d / 2, y0, z + t / 2, t, h, d, strip, yaw=90, title=titles.get(k)))
            z += t + rnd(0.05, 0.4)
            k += 1
    # стопка лёжа на нижней полке и игрушки на полках
    for i in range(4):
        keep(gbox("bs_flat", (rnd(18, 22), 2.4, rnd(14, 17)), (scx + rnd(-1, 1), SH[0] + 1.2 + i * 2.45, sz1 - 9), random.choice(BOOK_STRIPS),
                  0.15, 1.0, bevel=0.35, yaw=rnd(-6, 6)))
    # глобус
    globe = []
    globe.append(glathe("globe_base", [(0, 0), (4.5, 0), (4.0, 1.2), (1.0, 1.8), (0.8, 3)], (0, 0, 0), "oak", 0.3, 1.0, segs=24))
    globe.append(gtube("globe_arc", [(0, 2.5, 0), (-6.4, 9, 0), (0, 15.5, 0)], 0.35, "gold", 0.3, 1.0, smooth=6))
    globe.append(puffy("globe_ball", (11, 11, 11), (0.6, 9.0, 0), "sky", 0.3, 1.0, puff=1.0, cuts=8))
    for i in range(5):
        a = random.uniform(0, math.tau)
        bb = random.uniform(-0.6, 0.6)
        globe.append(puffy("globe_land", (rnd(2.5, 4.5), 1.2, rnd(2, 4)), (0.6 + 5.2 * math.cos(a) * math.cos(bb), 9 + 5.2 * math.sin(bb),
                                                                         5.2 * math.sin(a) * math.cos(bb)), "lime", 0.4, 1.0, puff=0.8, cuts=3))
    keep(xform(globe, (scx + 2, SH[2], sz1 - 8.5), 0))
    # кубок
    keep(glathe("trophy", [(0, 0), (3.2, 0), (3.2, 1.6), (1.0, 2.4), (0.7, 6), (1.2, 6.6), (3.6, 9.5), (3.8, 13), (3.4, 13.2), (0, 13.2)],
                (scx + 4, SH[2], sz0 + 47), "gold", 0.2, 1.0, segs=28))
    # робот-игрушка на второй полке
    rob = []
    rob.append(gbox("rob_body", (7, 8, 5), (0, 7, 0), "teal", 0.2, 1.0, bevel=1.2))
    rob.append(gbox("rob_head", (6, 5, 5), (0, 14, 0), "teal", 0.2, 1.0, bevel=1.4))
    rob.append(gbox("rob_visor", (4.6, 1.6, 0.6), (0, 14.4, 2.5), mats=[B.M_NEON_C], bevel=0.3))
    rob.append(gcyl("rob_ant", 0.25, 3, (0, 18, 0), "chrome", segs=8))
    rob.append(puffy("rob_ant_ball", (1.2, 1.2, 1.2), (0, 19.6, 0), mats=[B.M_LED_R], puff=1.0, cuts=3))
    for sx in (-1, 1):
        rob.append(gbox("rob_arm", (1.8, 6, 2), (sx * 4.6, 7.5, 0), "chrome", 0.3, 1.0, bevel=0.6, roll=sx * 10))
        rob.append(gbox("rob_leg", (2.4, 3.2, 3), (sx * 1.8, 1.6, 0), "ink", bevel=0.6))
    keep(xform(rob, (scx + 3, SH[2], sz0 + 56), 90))

    # ============================================================ ТВ-ТУМБА И ТЕЛЕВИЗОР
    use_collection("TVStand")
    tx0, tx1, tz0, tz1 = -70.0, 50.0, 112.0, 148.0
    tcx, tcz = (tx0 + tx1) / 2, (tz0 + tz1) / 2
    TTOP = 46.0
    tv = []
    tv.append(gbox("ts_top", (tx1 - tx0 + 2, 3, tz1 - tz0 + 1.5), (tcx, TTOP - 1.5, tcz), "oak", 0.3, 1.0, bevel=0.8))
    tv.append(gbox("ts_base", (tx1 - tx0, 1.6, tz1 - tz0), (tcx, 0.8, tcz), "paper", 0.1, 0.9, bevel=0.5))
    tv.append(gbox("ts_back", (tx1 - tx0, TTOP - 3, 1.5), (tcx, (TTOP - 3) / 2, tz1 - 0.75), "paper", 0.05, 0.7, bevel=0.4))
    for xx in (tx0 + 1.25, -10.0, tx1 - 1.25):
        tv.append(gbox("ts_side", (2.5, TTOP - 3, tz1 - tz0), (xx, (TTOP - 3) / 2, tcz), "paper", 0.15, 1.0, bevel=0.6))
        col_box("ts_side", (2.5, TTOP, tz1 - tz0), (xx, TTOP / 2, tcz))
    tv.append(gbox("ts_shelf", (tx1 - (-10) - 2.5, 2, tz1 - tz0 - 1.5), ((tx1 - 10) / 2, 24, tcz), "paper", 0.3, 1.0, bevel=0.5))
    col_box("ts_shelf", (tx1 + 10 - 2.5, 2, tz1 - tz0), ((tx1 - 10) / 2, 24, tcz))
    # левая половина — два ящика
    for (dy, dh) in [(33, 18), (13, 18)]:
        tv.append(gbox("ts_drawer", (tx0 * -1 - 10 - 4, dh, 1.2), ((tx0 - 10) / 2, dy, tz0 + 0.4), "coral", 0.3, 1.0, bevel=0.7))
        tv.append(gtube("ts_handle", [((tx0 - 10) / 2 - 7, dy + 5, tz0 - 0.3), ((tx0 - 10) / 2 - 7, dy + 5, tz0 - 1.8),
                                      ((tx0 - 10) / 2 + 7, dy + 5, tz0 - 1.8), ((tx0 - 10) / 2 + 7, dy + 5, tz0 - 0.3)],
                          0.5, "chrome", 0.3, 1.0, smooth=1.0))
    keep(tv)
    col_box("ts_top", (tx1 - tx0 + 2, 3, tz1 - tz0 + 1.5), (tcx, TTOP - 1.5, tcz))
    col_box("ts_base", (tx1 - tx0, 1.6, tz1 - tz0), (tcx, 0.8, tcz))
    col_box("ts_left", (tx0 * -1 - 10, TTOP, tz1 - tz0), ((tx0 - 10) / 2, TTOP / 2, tcz))
    # игры и роутер в верхней нише
    for i in range(7):
        keep(gbox("game_case", (1.4, 17, 13.5), (-6 + i * 1.6, 25 + 8.5, tz1 - 10), random.choice(["blue", "red", "teal", "magenta"]),
                  0.2, 1.0, bevel=0.25))
    rt = []
    rt.append(gbox("router", (16, 3.2, 11), (0, 1.6, 0), "ink", 0.2, 0.9, bevel=1.0))
    for sx in (-5, 5):
        rt.append(gbox("router_ant", (0.8, 12, 0.8), (sx, 8, -4.5), "ink", 0.2, 0.9, bevel=0.3, roll=sx * 1.8))
    for i in range(5):
        rt.append(gbox("router_led", (0.7, 0.4, 0.4), (-4 + i * 2, 2.2, 5.5), mats=[B.M_LED_G], bevel=0.05))
    keep(xform(rt, (28, 25, tz1 - 12), 0))
    # телевизор на ножке
    TVC = (-10.0, 80.0, 140.0)
    tvm = []
    tvm.append(gslab("tv_foot", 34, 14, TTOP, TTOP + 1.2, (TVC[0], TVC[2] - 2), "ink", 0.2, 0.9, corner=3))
    tvm.append(gbox("tv_neck", (6, 9, 2.5), (TVC[0], TTOP + 5, TVC[2]), "ink", 0.2, 0.9, bevel=0.8))
    tvm.append(gbox("tv_body", (94, 55, 3.4), TVC, "ink", 0.15, 0.75, bevel=1.0))
    tvm.append(gbox("tv_back", (60, 36, 3.0), (TVC[0], TVC[1] - 2, TVC[2] + 2.8), "ink", 0.1, 0.6, bevel=1.5))
    tvm.append(gbox("tv_screen", (89.5, 50.3, 0.3), (TVC[0], TVC[1] + 0.8, TVC[2] - 1.75), mats=[B.M_TV], bevel=0.0))
    tvm.append(gbox("tv_led", (0.8, 0.5, 0.3), (TVC[0] + 40, TVC[1] - 26.3, TVC[2] - 1.8), mats=[B.M_LED_R], bevel=0.05))
    keep(tvm)
    keep(gtext("tv_logo", "КРОХА", 1.4, (TVC[0], TVC[1] - 26.6, TVC[2] - 1.75), [S("plastic", 0.5, 1.0)], fnt=FONT,
               facing="-z", depth=0.05))
    col_box("tv", (94, 60, 6), (TVC[0], TTOP + 30, TVC[2] + 1))
    mark("tv_screen", (TVC[0], TVC[1] + 0.8, TVC[2] - 2.5), size=[89.5, 50.3])

    # ============================================================ ЯЩИК ДЛЯ ИГРУШЕК
    use_collection("ToyBox")
    tb = []
    W, Hh, D = 34.0, 20.0, 22.0
    tb.append(gbox("tb_floor", (W, 1.5, D), (0, 0.75, 0), "coral", 0.1, 0.8, bevel=0.4))
    tb.append(gbox("tb_front", (W, Hh, 1.6), (0, Hh / 2, -D / 2 + 0.8), "coral", 0.1, 1.0, bevel=0.6))
    tb.append(gbox("tb_back", (W, Hh, 1.6), (0, Hh / 2, D / 2 - 0.8), "coral", 0.1, 1.0, bevel=0.6))
    for sx in (-1, 1):
        tb.append(gbox("tb_side", (1.6, Hh, D), (sx * (W / 2 - 0.8), Hh / 2, 0), "coral", 0.1, 1.0, bevel=0.6))
        tb.append(gbox("tb_grip", (0.8, 2.5, 7), (sx * (W / 2 + 0.2), Hh - 5, 0), "ink", bevel=0.35))
    for (yy, zz) in [(Hh - 1.0, -D / 2 + 0.8), (2.5, -D / 2 + 0.8)]:
        tb.append(gbox("tb_trim", (W + 0.6, 1.6, 2.2), (0, yy, zz), "mustard", 0.3, 1.0, bevel=0.5))
    # открытая крышка (откинута назад)
    lid = [gbox("tb_lid", (W + 1, 1.8, D + 1), (0, 0.9, -D / 2 - 0.5), "coral", 0.2, 1.0, bevel=0.6),
           gbox("tb_lid_trim", (W + 1.4, 0.6, 2.2), (0, 1.9, -D - 0.2), "mustard", 0.3, 1.0, bevel=0.25)]
    tb += xform(lid, (0, Hh, D / 2), 0, 105)
    tb.append(gstar("tb_star", 4.5, 2.0, 0.5, (0, 10.5, -D / 2 - 0.1), [S("mustard", 0.4, 1.0)], facing="-z", bevel=0.15))
    # игрушки внутри: мячики, кубики, молоток
    tb.append(puffy("tb_ball", (9, 9, 9), (-8, Hh - 3, -2), "orange", 0.3, 1.0, puff=1.0, cuts=7))
    tb.append(puffy("tb_ball2", (7, 7, 7), (9, Hh - 4, 3), "sky", 0.3, 1.0, puff=1.0, cuts=7))
    tb.append(gbox("tb_block", (5, 5, 5), (1, Hh - 2.5, -4), "lime", 0.3, 1.0, bevel=0.7, yaw=25, roll=18))
    tb.append(gcyl("tb_hammer_h", 0.8, 14, (6, Hh + 1, -6), "oak", segs=10, roll=60, yaw=20))
    tb.append(gbox("tb_hammer_hd", (6, 3, 3), (12, Hh + 4.5, -8), "red", 0.2, 1.0, bevel=0.8, yaw=20, roll=60))
    keep(xform(tb, (-112, 0, 130), 0))
    col_box("toybox", (W + 2, Hh, D + 2), (-112, Hh / 2, 130))

    # ======================================================== ПОЛКА НАД КРОВАТЬЮ
    use_collection("WallShelf")
    ws = []
    ws.append(gbox("ws_board", (16, 2.2, 64), (X0 + 8, 128, -36), "oak", 0.3, 1.0, bevel=0.6))
    for zz in (-62, -10):
        ws.append(gbox("ws_bracket", (12, 8, 1.4), (X0 + 6, 122.5, zz), "mustard", 0.2, 1.0, bevel=0.4))
    # банка со звёздами (светится), книжки, плюшевый медвежонок
    ws.append(glathe("jar", [(0, 0), (4.2, 0), (4.6, 1.2), (4.6, 10), (3.6, 11.5), (3.6, 13), (0, 13)], (X0 + 8, 129.2, -50),
                     mats=[B.M_GLASS_C], segs=28))
    ws.append(gbox("jar_lid", (8.2, 1.6, 8.2), (X0 + 8, 142.6, -50), "mustard", 0.3, 1.0, bevel=0.6))
    for i in range(9):
        ws.append(gstar("jar_star", rnd(0.8, 1.4), 0.5, 0.4, (X0 + 8 + rnd(-2.5, 2.5), 130.5 + rnd(0, 8), -50 + rnd(-2.5, 2.5)),
                        [B.M_STAR], facing="+z", yaw=rnd(0, 360)))
    light("omni", (X0 + 10, 136, -50), (0.7, 1.0, 0.55), 0.45, 28.0, "jar")
    for i in range(5):
        ws.append(gbox("ws_book", (14, rnd(14, 19), 2.4), (X0 + 8, 129.2 + 8, -30 + i * 2.6), random.choice(BOOK_STRIPS), 0.2, 1.0, bevel=0.3))
    keep(ws)

    # ======================================================== ПОСТЕР «КОСМОС», НЕОН, ДОСКА
    use_collection("WallDecor")
    po = []
    po.append(gbox("poster_frame", (1.2, 64, 46), (0, 0, 0), "mustard", 0.3, 1.0, bevel=0.5))
    po.append(gbox("poster_bg", (0.4, 60, 42), (-0.6, 0, 0), "navy", 0.0, 0.75, bevel=0.1))
    pl = [((-0.9, 14, -9), 7.5, "orange"), ((-0.9, -15, 10), 5.0, "teal"), ((-0.9, 20, 12), 3.0, "pink")]
    for (c, r, s) in pl:
        po.append(gcyl("poster_planet", r, 0.4, c, s, 0.4, 1.0, axis='X', segs=32))
    po.append(glathe("poster_ring", [(8.0, -0.15), (9.8, -0.15), (9.8, 0.15), (8.0, 0.15), (8.0, -0.15)], (-1.2, 14, -9),
                     "mustard", 0.4, 1.0, segs=40, roll=90, yaw=0, pitch=0))
    rocket = [glathe("rocket_body", [(0, 0), (2.6, 0), (3.0, 6), (2.6, 13), (1.4, 17), (0, 18.5)], (0, 0, 0), "paper", 0.4, 1.0, segs=20),
              gcyl("rocket_win", 1.1, 0.5, (-2.75, 10, 0), "sky", axis='X', segs=16)]
    for k in range(3):
        a = k * 120 + 90
        ra = math.radians(a)
        rocket.append(gbox("rocket_fin", (0.5, 5, 3.0), (3.2 * math.sin(ra), 2.5, 3.2 * math.cos(ra)), "red", 0.3, 1.0,
                           bevel=0.15, yaw=a))
    po += xform(rocket, (-4.0, -10, -10), 0, 30, 0)
    for i in range(18):
        po.append(gstar("poster_star", rnd(0.5, 1.2), 0.25, 0.2, (-0.9, rnd(-28, 28), rnd(-19, 19)), [S("paper", 0.8, 1.0)], facing="-x"))
    po.append(gtext("poster_t", "КОСМОС", 4.2, (-0.95, -24, 0), [S("mustard", 0.5, 1.0)], fnt=FONT, facing="-x", depth=0.2))
    keep(xform(po, (X1 - 1.0, 160, -96), 0))
    # неон: молния и звёздочка над столом (оранжево-розовый, как в цехе)
    bolt = [(0, 16), (-5, 2), (-0.5, 2), (-4, -14), (6, 3), (1.5, 3), (5, 16)]
    neon = [gtube("neon_bolt", [(-0.0, p[1], p[0]) for p in bolt + [bolt[0]]], 0.55, mats=[B.M_NEON_O], sides=8, smooth=0.8)]
    star = rk.star_shape(7, 3.2)
    neon.append(gtube("neon_star", [(0.0, p[1] + 2, p[0] - 17) for p in star + [star[0]]], 0.5, mats=[B.M_NEON_P], sides=8, smooth=0.6))
    neon.append(gbox("neon_back", (0.6, 36, 44), (0.6, 0, -8), mats=[mat("pr_neon_backplate", (0.1, 0.1, 0.15), 0.2, alpha=0.25)], bevel=0.8))
    keep(xform(neon, (X1 - 1.6, 128, -40), 0))
    light("omni", (X1 - 14, 128, -42), (1.0, 0.5, 0.22), 1.4, 90.0, "neon")
    light("omni", (X1 - 14, 132, -58), (1.0, 0.35, 0.65), 0.9, 70.0, "neon2")
    # пробковая доска с записками и рисунком
    cb = []
    cb.append(gbox("cork_frame", (1.6, 40, 58), (0, 0, 0), "oak", 0.3, 1.0, bevel=0.6))
    cb.append(gbox("cork", (0.6, 36, 54), (-0.8, 0, 0), "mustard", 0.05, 0.55, bevel=0.1))
    notes = [("ПЛАН", "yellow", (-10, -14)), ("ОМ!", "pink", (6, -2)), ("КРОХИ", "sky", (-6, 12)), ("I=U/R", "lime", (9, 16))]
    for (txt, s, (py, pz)) in notes:
        cb.append(gbox("note", (0.2, 9, 9), (-1.3, py, pz), s, 0.6, 1.0, bevel=0.05, roll=rnd(-6, 6)))
        cb.append(gtext("note_t", txt, 1.6, (-1.45, py - 1.0, pz), [S("ink", 0.2, 0.6)], fnt=FONT, facing="-x", depth=0.04))
        cb.append(glathe("pin", [(0, 0), (0.6, 0), (0.6, 0.5), (0.3, 0.8), (0, 0.9)], (-1.5, py + 3.6, pz), "red", 0.3, 1.0, segs=10, roll=90))
    # детский рисунок: солнце и домик
    cb.append(gbox("drawing", (0.2, 14, 18), (-1.3, -6, 18), "paper", 0.7, 1.0, bevel=0.05, roll=4))
    cb.append(gcyl("sun", 2.4, 0.2, (-1.45, -1, 22), "yellow", 0.5, 1.0, axis='X', segs=20))
    cb.append(gbox("house", (0.2, 5, 6), (-1.45, -9, 15), "red", 0.5, 1.0, bevel=0.05))
    keep(xform(cb, (X1 - 0.8, 140, 70), 0))

    # =============================================================== НАСТЕННЫЕ ЧАСЫ
    use_collection("Clock")
    ck = []
    CK = (-10.0, 176.0, Z1 - 1.2)
    ck.append(glathe("clock_rim", [(0, 0), (14, 0), (15, 1.2), (14.6, 3.0), (13.2, 3.0), (13, 0.8), (0, 0.8)], (0, 0, 0), "coral", 0.25, 1.0, segs=56, pitch=-90))
    # циферблат смотрит в −Z (в комнату): «3 часа» — со стороны −X (справа для зрителя)
    ck.append(gcyl("clock_face", 13.1, 0.4, (0, 0, -1.0), "paper", 0.6, 1.0, axis='Z', segs=56))
    for h in range(12):
        a = math.radians(h * 30)
        r = 10.8
        if h % 3 == 0:
            num = str(12 if h == 0 else h)
            ck.append(gtext("clock_n", num, 2.6, (-r * math.sin(a) * 0.93, r * math.cos(a) * 0.93, -1.3), [S("navy", 0.3, 0.9)],
                            fnt=FONT, facing="-z", depth=0.12))
        else:
            ck.append(gbox("clock_tick", (0.6, 1.8, 0.2), (-r * math.sin(a), r * math.cos(a), -1.3), "navy", 0.3, 0.9, bevel=0.05,
                           roll=h * 30))
    keep(xform(ck, CK, 0))
    for (nm, ln, wd, s, dz) in [("H", 6.5, 1.0, "navy", 1.6), ("M", 9.5, 0.7, "navy", 1.9), ("S", 10.5, 0.3, "red", 2.2)]:
        hb_ = gbox("hand_" + nm, (wd, ln, 0.25), (CK[0], CK[1] + ln / 2 - 1.2, CK[2] - dz), s, 0.4, 1.0, bevel=0.08)
        dyn("CLOCK_" + nm, [hb_], (CK[0], CK[1], CK[2] - dz))
    keep(gcyl("clock_pin", 0.7, 1.2, (CK[0], CK[1], CK[2] - 1.9), "gold", axis='Z', segs=12))
    mark("clock_wall", (CK[0], CK[1], CK[2] - 1.9), 0)

    # =============================================================== МОБИЛЬ НАД КРОВАТЬЮ
    use_collection("Mobile")
    mb = []
    MC = (-132.0, 0, -60.0)
    mb.append(gtube("mob_rod", [(MC[0], H, MC[2]), (MC[0], 205, MC[2])], 0.2, "ink", 0.3, 0.8, sides=6))
    mb.append(gtube("mob_bar", [(MC[0] - 18, 205, MC[2]), (MC[0] + 18, 205, MC[2])], 0.45, "oak", 0.3, 1.0, sides=8))
    mb.append(gtube("mob_bar2", [(MC[0], 205, MC[2] - 18), (MC[0], 205, MC[2] + 18)], 0.45, "oak", 0.3, 1.0, sides=8))
    for (dx, dz, ln, s, r) in [(-18, 0, 22, "orange", 4.5), (18, 0, 16, "teal", 3.6), (0, -18, 28, "mustard", 3.0), (0, 18, 18, "pink", 3.8)]:
        mb.append(gtube("mob_str", [(MC[0] + dx, 205, MC[2] + dz), (MC[0] + dx, 205 - ln, MC[2] + dz)], 0.08, "ink", sides=4))
        mb.append(puffy("mob_planet", (2 * r, 2 * r, 2 * r), (MC[0] + dx, 205 - ln - r, MC[2] + dz), s, 0.3, 1.0, puff=1.0, cuts=6))
    mb.append(glathe("mob_ring", [(4.6, -0.15), (6.2, -0.15), (6.2, 0.15), (4.6, 0.15), (4.6, -0.15)], (MC[0] + 18, 205 - 16 - 3.6, MC[2]),
                     "mustard", 0.4, 1.0, segs=32, pitch=18))
    keep(mb)
