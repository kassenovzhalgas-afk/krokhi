"""CRT housing, phosphor eye, and antennae. All distances use the hero rig's units."""

from math import copysign, cos, pi, radians, sin, sqrt

import form
from form import Model, clamp, pal, wt
from mathutils import Euler
from mathutils import Vector as V

PALETTE = {
    "ink": ("100D25", "191534", "30265A"),
    "coat": ("170F32", "261A4C", "382576", "5033A0"),
    "velvet": ("100C21", "1B1438", "2D1D56"),
    "fold": ("1C143E", "302260", "51349C"),
    "panel": ("171438", "241D53", "362B82", "5843BD"),
    "glass": ("100C22", "191332", "211C44", "34266A"),
    "edge": ("412290", "7041D4", "A17AF6", "DBBAFF"),
    "case": ("2B206B", "42318F", "6248C9", "9879FF"),
    "indigo": ("201853", "34228B", "5051DC", "8071F7"),
    "heel": ("312274", "4B40B1", "6660EB", "928DFF"),
    "plasma": ("4931AD", "675BEB", "7297FF", "93E4FF"),
    "ice": ("4535B4", "5070F1", "75BBFF", "A9F6FF"),
    "lilac": ("5125AA", "6E46CB", "AB68F6", "E4BAFF"),
    "violet": ("5C25AD", "9348DD", "DB73FB", "FFD3FA"),
    "retina": ("AEA0FF", "D0C2FF", "E3D3ED", "FEF5FF"),
}
EXPRESSIONS = ("Blink", "Rage", "Skeptic", "Shock", "LookL", "LookR", "Laughing")


def palette():
    form.PAL.clear()
    for k, colors in PALETTE.items():
        pal(k, *colors)


class Sculpture(Model):
    def put(self, name, vs, fs, c, b, t=None, shade=None, mat=None):
        if mat is None:
            mat = {
                "glass": 2,
                "retina": 4,
                "ice": 3,
                "violet": 3,
                "lilac": 3,
                "plasma": 3,
                "edge": 1,
                "case": 1,
                "panel": 1,
                "heel": 1,
                "indigo": 1,
            }.get(c, 0)
        super().put(name, vs, fs, c, b, t, shade, mat)

    def block(self, p, size, c, b="Head", ang=(0, 0, 0), name="Packet", bevel=None, **kw):
        # A rounded edge, two support loops and a planar cap keep even tiny voxels crisp.
        a, d, h = [v / 2 for v in size]
        r = min(a, d, h) * 0.092 if bevel is None else min(a * 0.8, d * 0.8, h * 0.8, bevel)
        R = Euler(tuple(map(radians, ang))).to_matrix()
        pts = [
            (i, j)
            for i, j in [
                (a - r, d),
                (a, d - r),
                (a, -d + r),
                (a - r, -d),
                (-a + r, -d),
                (-a, -d + r),
                (-a, d - r),
                (-a + r, d),
            ]
        ]
        rows = []
        for z, k in [
            (-h, 0.88),
            (-h + r, 0),
            (-h + min(h * 0.7, 2 * r), 0),
            (h - min(h * 0.7, 2 * r), 0),
            (h - r, 0),
            (h, 0.88),
        ]:
            rows.append([V(p) + R @ V((x - copysign(k * r, x), y - copysign(k * r, y), z)) for x, y in pts])
        self.rings(name, rows, c, b, **kw)


def perimeter():
    # Rounded square; add samples on straight sides for the bowed glass.
    result = []
    for j in range(4):
        a = j * pi / 2
        for k in range(5):
            t = k * pi / 8
            x = 0.885 + 0.115 * cos(t)
            z = 0.84 + 0.16 * sin(t)
            result.append((x * cos(a) - z * sin(a), x * sin(a) + z * cos(a)))
        for k in range(1, 10):
            x = 0.885 * (1 - k / 5)
            result.append((x * cos(a) - sin(a), x * sin(a) + cos(a)))
    return result


def depth(x, z):
    return -63.1 + 5.0 * (x / 63) ** 2 + 3.6 * ((z - 355) / 42) ** 2


def monitor(m):
    row = perimeter()

    def outline(w, h, y, curve):
        pts = []
        for u, v in row:
            x = (w + 7.6 * v) * u
            z = 355 + (h - 3.75 * u * u) * v
            pts.append((x, y + curve * (depth(x, z) + 63.1), z))
        return pts

    def shell(name, profile, c, loop=False):
        rings = [outline(*v[:4]) for v in profile]
        # A fan on each sealed end avoids zero-area triangles along the straight sides.
        if not loop:
            rings = [[(0, profile[0][2], 355)]] + rings + [[(0, profile[-1][2], 355)]]

        def tint(p, i):
            ring = i // len(row) if loop else max(0, min(len(profile) - 1, (i - 1) // len(row)))
            return clamp(profile[ring][4] + 0.10 * p[0] / 70 - 0.06 * (p[2] - 355) / 52)

        m.rings(name, rings, c, "Head", t=tint, loop=loop)

    shell(
        "Flyback",
        [
            (57, 44, 54, 0, 0.35),
            (60, 46, 53, 0, 0.46),
            (62, 47, 50, 0, 0.63),
            (64, 49, 44, 0, 0.46),
            (65, 49.6, 39, 0, 0.26),
            (66, 50, 10, 0, 0.14),
            (67, 50, -44, 0.7, 0.25),
            (66, 49, -52, 0.8, 0.35),
            (63, 46, -54, 0.85, 0.42),
        ],
        "panel",
    )
    # Raised front and rear lips. Their inner walls roll back into the tube.
    shell(
        "Ceramic bezel",
        [
            (64, 48, -40, 0.72, 0.16),
            (68, 52, -42, 0.85, 0.28),
            (69, 53, -45, 0.9, 0.36),
            (69.3, 53.3, -54, 0.94, 0.41),
            (69, 53, -59, 1, 0.53),
            (68, 52, -62.5, 1, 0.82),
            (66.6, 50.8, -64.5, 1, 0.75),
            (64, 48.2, -65, 1, 0.51),
            (60.1, 43.5, -65.2, 1, 0.64),
            (58.8, 42, -65, 1, 0.80),
            (57.5, 41, -63.7, 1, 0.59),
            (57, 40.5, -61, 1, 0.24),
            (57, 40, -53, 1, 0.10),
            (58, 42, -43, 0.7, 0.05),
        ],
        "case",
        True,
    )
    shell(
        "Phosphor binding",
        [
            (69.4, 53.4, -57, 0.96, 0.28),
            (69.5, 53.5, -59, 1, 0.59),
            (69.1, 53.1, -61, 1, 0.85),
            (68.6, 52.6, -62.35, 1, 0.84),
            (68, 52, -61, 1, 0.5),
            (68, 52, -56, 1, 0.3),
        ],
        "lilac",
        True,
    )
    shell(
        "Seal",
        [
            (58.9, 42.35, -65.18, 1, 0.55),
            (58.15, 41.6, -65.30, 1, 0.77),
            (57.85, 41.2, -65.1, 1, 0.5),
            (57.65, 41.1, -63.9, 1, 0.28),
            (59.4, 42.8, -63.9, 1, 0.36),
        ],
        "plasma",
        True,
    )
    shell(
        "Back cap",
        [
            (63.2, 48, 35, 0, 0.0),
            (66.6, 50.5, 36, 0, 0.27),
            (67, 51, 38, 0, 0.47),
            (66.8, 50.7, 44, 0, 0.63),
            (65.8, 49.7, 48, 0, 0.90),
            (63, 47, 50.5, 0, 0.73),
            (60, 44.5, 52, 0, 0.28),
            (57.6, 42.2, 52, 0, 0.14),
            (57, 42, 45, 0, 0.08),
        ],
        "case",
        True,
    )
    shell(
        "Rear seam",
        [
            (67, 51, 37, 0, 0.29),
            (67.4, 51.4, 38, 0, 0.72),
            (67.35, 51.35, 39.5, 0, 0.78),
            (66.7, 50.8, 40, 0, 0.32),
        ],
        "edge",
        True,
    )
    # Continuous convex display. Its outer edge disappears inside the bezel.
    screen = [[(0, -56, 355)], outline(59, 43, -56, 1), outline(59, 43, -63.1, 1)]
    for i in range(1, 16):
        k = (16 - i) / 16
        screen.append(
            [(x * k, depth(x * k, 355 + (z - 355) * k), 355 + (z - 355) * k) for x, y, z in screen[2]]
        )
    screen.append([(0, depth(0, 355), 355)])
    m.rings(
        "Shadow mask",
        screen,
        "glass",
        "Head",
        t=lambda p, i: 0.32 + 0.30 * ((p[2] - 364) / 45) ** 2 + 0.32 * (p[0] / 65) ** 2,
    )
    # Side recessed ventilation gills and a small three-pixel mark at the back.
    for s in [-1, 1]:
        for k in range(5):
            m.block(
                (s * (66.9 - k * 0.15), -22 + 9 * k, 355),
                (1.75, 4, 33 - abs(2 - k) * 3),
                "ink",
                ang=(0, s * 8.25, 0),
                name="Louvre",
                t=0.22,
            )
        for k in range(3):
            m.block((s * (29 + k * 6), 54, 331), (3, 2, 9), "ink", ang=(0, 14, 0), name="Port", t=0.12)
    for x, z in [(-6, 356), (6, 356), (0, 347)]:
        m.block((x, 54, z), (8, 2, 8), "indigo", ang=(0, 45, 0), name="Triad")
    # Broken scanlines attached to the silhouette. Alternate dense and quiet sides.
    for x, y, z, w, d, h, c in [
        (-71, -40, 388, 33, 35, 12, "indigo"),
        (-79, -43, 378, 24, 26, 11, "panel"),
        (-66, -51, 365, 21, 21, 19, "plasma"),
        (-58, -53, 331, 19, 24, 14, "ice"),
        (-62, -35, 311, 30, 24, 13, "indigo"),
        (-46, -49, 306, 18, 25, 11, "plasma"),
        (-42, -29, 399, 30, 45, 15, "plasma"),
        (70, -35, 371, 18, 48, 24, "indigo"),
        (72, -18, 387, 14, 15, 9, "lilac"),
        (64, -43, 332, 15, 13, 11, "indigo"),
        (51, -39, 306, 19, 27, 5, "ice"),
        (-74, 26, 369, 20, 37, 20, "indigo"),
        (70, 19, 383, 21, 22, 15, "plasma"),
        (64, 28, 338, 27, 24, 22, "ice"),
        (57, 41, 312, 23, 19, 11, "indigo"),
        (-55, 26, 398, 25, 19, 9, "lilac"),
        (-93, -28, 375, 16, 16, 9, "violet"),
        (-78, 27, 290, 13, 13, 9, "ice"),
        (-72, -41, 348, 6, 7, 5, "lilac"),
        (86, 34, 322, 24, 15, 12, "plasma"),
        (86, 30, 393, 9, 10, 6, "ice"),
        (-92, 30, 314, 17, 11, 10, "plasma"),
    ]:
        m.block((x, y, z), (w, d, h), c, ang=(0, -2 if x < 0 else 2, 0))


def antennae(m):
    # Unequal, forked traces. The two joints in each antenna flex through the overlap.
    for s, u in [(1, ".L"), (-1, ".R")]:
        name = "Antenna" + u
        tip = "Tip" + u
        m.block((37 * s, 0, 404), (26, 27, 8), "panel", name=name, b=name)
        m.block((37 * s, 0, 408), (22, 24, 4), "plasma", name=name, b=name)
        if s == 1:
            m.block((45, 0, 416), (24, 21, 18), "case", name=name, b=name, ang=(0, -12, 0))
            m.block((51, -1, 430), (28, 19, 15), "indigo", name=name, b=wt(name, tip, 0.4), ang=(0, -19, 0))
            m.block((48, 0, 443), (17, 17, 25), "case", name=name, b=tip, ang=(0, -20, 0))
            m.block((42, 0, 462), (19, 16, 20), "indigo", name=name, b=tip, ang=(0, -8, 0))
            m.block((42, 0, 472.7), (21, 17, 3.3), "plasma", name=name, b=tip, ang=(0, 12, 0))
            m.block((55, -3, 453), (9, 17, 6), "lilac", name=name, b=tip)
        else:
            m.block((-35, 0, 418), (19, 19, 22), "indigo", name=name, b=name, ang=(0, 12, 0))
            m.block((-34, 0, 429), (46, 21, 8), "case", name=name, b=tip, ang=(0, -16, 0))
            m.block((-33, 0, 433), (47, 22, 2.6), "ice", name=name, b=tip, ang=(0, -16, 0))
            m.block((-48, -3, 426), (12, 17, 5), "plasma", name=name, b=tip, ang=(0, -16, 0))


def expression(key=""):
    m = Sculpture("Glitch", True)
    # Upper lid and the pupil notch share a contour, so no pupil can drift off the glass.
    # A curved, closed strip keeps topology identical for all expressions, even Blink.
    shift, scale, slope, top, low, depth_v, notch, tilt, focus = {
        "": (0, 40, 0, 363, 327, 16, 12, 0, 0),
        "Blink": (0, 39, 0, 348, 340, 6, 0, 0, 0),
        "Rage": (0, 41, 0, 362, 329, 23, 6, 2, 0),
        "Skeptic": (-3, 37, 0, 364, 329, 14, 13, 10, -0.16),
        "Shock": (0, 37, 0, 368, 321, -9, 26, 2, 0),
        "LookL": (7, 38, 0, 363, 328, 16, 12, 1, 0.22),
        "LookR": (-7, 38, 0, 363, 328, 16, 12, -1, -0.22),
        "Laughing": (0, 38, 0, 351, 329, -7, 16, 1, 0.05),
    }[key]

    def interval(t):
        dx = t - focus
        pupil = sqrt(max(0, 1 - (dx / 0.26) ** 2))
        a = top - depth_v * (1 - abs(t) ** 1.25) - notch * pupil
        b = top - (top - low) * sqrt(max(0, 1 - t * t))
        if key == "Blink":
            b = a - 1.75 * sqrt(max(0, 1 - t * t))
        if key == "Rage":
            b = top - (top - low) * (1 - t * t) ** 0.62
        if key == "Laughing":
            b = top - 19 * (1 - t * t) ** 0.62
        z = tilt * t + slope * t * t
        return a + z, b + z

    for glow in (True, False):
        rows = []
        for j in range(129):
            t = -cos(pi * j / 128)
            x = shift + t * (scale + (2.25 if glow else 0))
            a, b = interval(t)
            assert a >= b, (key, t, a, b)
            halo = (0.32 if key == "Blink" else 1.9) * sqrt(1 - t * t) if glow else 0
            hi = a + halo
            lo = b - halo
            yoff = -0.18 if glow else -1.02

            def point(k, y, lo=lo, hi=hi, x=x, yoff=yoff):
                z = lo + (hi - lo) * k
                return x, depth(x, z) + yoff + y, z

            if j in (0, 128):
                rows.append([point(0.5, 0)])
            else:
                rows.append(
                    [
                        point(k, y)
                        for k, y in [
                            (0, 0),
                            (0.04, -0.04),
                            (0.2, -0.05),
                            (0.4, -0.05),
                            (0.6, -0.05),
                            (0.8, -0.05),
                            (0.96, -0.04),
                            (1, 0),
                            (1, 0.53),
                            (0.66, 0.53),
                            (0.33, 0.53),
                            (0, 0.53),
                        ]
                    ]
                )
        m.rings(
            "Afterimage" if glow else "Iris",
            rows,
            "indigo" if glow else "retina",
            "Eye",
            t=0.43 if glow else lambda p, i: clamp(0.75 - (p[2] - 327) / 65),
        )
    return m
