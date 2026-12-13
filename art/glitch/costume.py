"""Tailcoat, four articulated digits per glove, boots and signal bands."""

from math import cos, pi, radians, sin, tau

from form import chain, clamp, mix, ss, wt
from mathutils import Vector as V
from rig import SIDES


def torso(m):
    def body(p, i):
        return chain(p[2], [(213, "Hips"), (230, "Spine"), (238, "Spine"), (260, "Chest")])

    m.lathe(
        "Tunic",
        [
            (192, 19, 13),
            (196, 25, 17),
            (206, 24, 16),
            (220, 18, 13),
            (236, 15, 12),
            (254, 20, 16),
            (266, 25, 18),
            (273, 27, 16),
            (279, 20, 13),
            (281, 12, 11),
        ],
        "velvet",
        body,
        32,
        2,
        0.82,
    )
    m.lathe(
        "Waist",
        [(224, 17.2, 13.7), (225, 17.7, 14), (229, 16.7, 13.8), (230, 16, 13.3)],
        "fold",
        body,
        32,
        1,
        0.84,
    )
    m.block((0, -14.2, 227), (7, 3.8, 6), "indigo", body, (0, 45, 0), "Waist clasp")
    m.block((0, -16, 227), (3, 1.6, 3), "ice", body, (0, 45, 0), "Waist LED")
    m.lathe(
        "Spindle",
        [(272, 11, 11), (282, 12.5, 11), (293, 10, 9), (304, 11, 10), (310, 14, 12)],
        "ink",
        lambda p, i: chain(p[2], [(276, "Chest"), (286, "Neck"), (296, "Neck"), (307, "Head")]),
        24,
        1,
        0.75,
    )
    m.cuff("Socket", (0, 0, 299), (0, 0, 1), 17, 16, 8, 1.2, "panel", "Head")
    m.cuff("Socket lamp", (0, 0, 298), (0, 0, 1), 17.45, 16.4, 2, 0.4, "plasma", "Head")
    # Standing collar with angled front and a double rim
    for name, z0, z1, c in [("Collar", 268, 295, "fold"), ("Piping", 292, 295.6, "edge")]:
        rows = []
        for z, pad in [(z0, -0.5), (z0 + 0.8, 0.4), (z1 - 0.9, 0.5), (z1, 0), (z1, -2.5), (z0, -2.5)]:
            ring = []
            for i in range(48):
                a = i * tau / 48
                k = (z - 268) / 27
                ring.append(
                    (
                        (15 + 9 * k + pad) * sin(a),
                        -(14 + 3 * k + pad) * cos(a),
                        z - (15 * max(cos(a), 0) ** 4 + 1.6 * cos(a)) * k,
                    )
                )
            rows.append(ring)
        m.rings(name, rows, c, "Chest", loop=True)
    for s, u in SIDES:
        # Face-forward lapels, cut along the shoulder
        def lap(x, z, d, s=s):
            return (x * s, -18.6 + 0.012 * x * x + 0.165 * abs(z - 267) - d, z)

        m.badge(
            "Lapel", [(2, 247), (32, 277), (19, 281), (21, 288), (6, 278)], lap, "fold", body, 3.6, 1.05, 0.04
        )
        m.badge(
            "Lapel seam",
            [(4, 249.5), (29, 275.2), (28, 278), (6, 255)],
            lambda x, z, d: lap(x, z, d + 3.5),
            "case",
            body,
            1.3,
            0.49,
        )
        m.ball(
            "Epaulette", (28 * s, 0, 270), (11, 13.7, 9), "coat", "Clavicle" + u, n=16, m=8, e=0.75, f=0.73
        )
        m.tube(
            "Dart",
            [(s * 4, -14, 232, 0.75), (s * 7, -13.6, 243, 1), (s * 12, -15.4, 254, 0.7)],
            "case",
            body,
            n=8,
            div=2,
        )
    # Cluster echoes the badge on the heroes. Triad surrounded by smaller sparks.
    m.badge(
        "Core socket",
        [(-13, 273), (-9, 278), (0, 276), (9, 278), (13, 273), (0, 253)],
        lambda x, z, d: (x, -18.6 - d, z),
        "indigo",
        "Chest",
        6,
        1.6,
        0.1,
    )
    for x, z, d, c in [
        (-6, 271, 7, "plasma"),
        (5.5, 272, 8, "violet"),
        (0, 265, 8, "ice"),
        (-7, 265, 4, "lilac"),
        (7, 266, 4, "plasma"),
        (0, 258, 4, "lilac"),
        (12, 274, 3, "ice"),
        (-11, 268, 3, "violet"),
        (0, 274, 3, "ice"),
    ]:
        m.block((x, -25.5, z), (d, 4.5, d), c, "Core", (0, 45, 0), "Core pixel")
    m.block((0, -28.5, 265), (4, 1.9, 4), "retina", "Core", (0, 45, 0), "Core spark")


def tails(m, s, u):
    # Two lined panels with a central vent. The blue stripe is inlaid in the surface.
    def point(a, k, offset):
        ang = mix(0.27 + 0.26 * k, pi - 0.04 - 0.04 * k, a)
        x = (17 + 17 * k + 14 * k * k + 4 * sin(k * pi) + offset) * sin(ang) + 2 * k
        y = -(14 + 11 * k + 10 * k * k + 4 * sin(k * pi) + offset) * cos(ang) + 6 * k * k
        z = 232 - (49 + 16 * sin(a * pi) + 6 * a) * k
        return (s * x, y, z)

    def w(p, i):
        k = clamp((232 - p[2]) / 62)
        return chain(k, [(0, "Spine"), (0.22, "Coat" + u), (0.38, "Coat" + u), (0.72, "Hem" + u)])

    def line(name, c, k0, k1, pad, r):
        rings = []
        for j in range(21):
            a = j / 20
            # Thickness is preserved down the front edge and the curved trailing seam.
            row = [
                point(a, mix(k0, k1, k), pad + off * r)
                for k, off in [
                    (0, 0.45),
                    (0.04, 1),
                    (0.18, 1),
                    (0.36, 1),
                    (0.52, 1),
                    (0.68, 1),
                    (0.84, 1),
                    (0.97, 1),
                    (1, 0.45),
                    (1, -0.7),
                    (0.96, -1),
                    (0.83, -1),
                    (0.68, -1),
                    (0.52, -1),
                    (0.36, -1),
                    (0.18, -1),
                    (0.04, -1),
                    (0, -0.6),
                ]
            ]
            rings.append(row)
        m.rings(
            name,
            rings,
            c,
            w,
            t=lambda p, i: 0.22 + 0.36 * (p[2] - 165) / 70 + 0.20 * (sin(i // 18 * pi / 5) ** 4),
        )

    line("Swallowtail", "coat", 0, 1, 0, 1.85)
    line("Signal hem", "indigo", 0.67, 0.957, 0.05, 2.25)
    line("Selvedge", "plasma", 0.92, 0.957, 0.05, 2.56)
    m.tube("Facing", [(*point(0, i / 12, 0.63), 1.27) for i in range(13)], "case", w, n=9, div=1)
    for a, k, c in [(0.19, 0.77, "plasma"), (0.35, 0.9, "ice"), (0.68, 0.77, "case")]:
        x, y, z = point(a, k, 2.3)
        m.block((x, y, z), (10, 3, 7), c, w, (0, 6 * s, -s * 180 * a), "Patch")


def sleeve(m, s, u):
    A, B, C = (V((s * x, y, z)) for x, y, z in [(29, 0, 269), (52, 3, 226), (74, -9, 177)])
    hi, lo, hand = "UpperArm" + u, "Forearm" + u, "Hand" + u

    def pose(p, i):
        return wt(hi, lo, ss(240, 213, p[2]))

    def arm(t):
        return A.lerp(B, t) if t < 1 else B.lerp(C, t - 1)

    m.tube(
        "Dolman",
        [
            (*arm(t), r, r * 1.08)
            for t, r in [
                (-0.1, 7),
                (0, 11.8),
                (0.2, 12.6),
                (0.57, 11),
                (0.83, 10.6),
                (1, 11),
                (1.2, 12),
                (1.6, 14),
                (1.92, 11),
                (2.04, 9),
            ]
        ],
        "velvet",
        pose,
        20,
        2,
        e=0.87,
    )
    m.cuff("Armband", arm(0.79), B - A, 12.2, 12.8, 10, 1.1, "indigo", pose, n=16)
    m.cuff("Armband selvedge", arm(0.69), B - A, 12.3, 12.9, 1.9, 0.42, "lilac", pose, n=16)

    def bell(name, curve, c, e=0.78):
        m.tube(
            name,
            [(*(arm(t) + V((s * 8 * ss(1.42, 2.14, t), 0, 0))), r, 0.91 * r) for t, r in curve],
            c,
            lo,
            n=20,
            div=1,
            e=e,
            t=lambda p, i: clamp(0.43 + 0.22 * p[1] / 32 - 0.20 * (p[2] - 185) / 30),
        )

    bell(
        "Bell sleeve",
        [
            (1.05, 11),
            (1.08, 13.6),
            (1.26, 15),
            (1.40, 18),
            (1.65, 21),
            (1.94, 30),
            (2.06, 34),
            (2.11, 34.1),
            (2.13, 33),
            (2.145, 29),
        ],
        "coat",
    )
    bell("Bracer", [(1.22, 14.9), (1.26, 16.6), (1.48, 20.6), (1.50, 20)], "indigo")
    bell("Emitter", [(1.90, 29.6), (1.92, 31), (2.05, 35), (2.09, 35.2), (2.13, 33.4)], "case")
    bell("Pulse", [(2.05, 35.1), (2.09, 35.7), (2.115, 35.5), (2.13, 34.1)], "plasma")
    # Offset fragments cut through the outside of each cuff.
    for x, y, z, w, d, h, c in [
        (106, -14, 191, 14, 20, 12, "indigo"),
        (108, -29, 179, 16, 14, 9, "plasma"),
        (95, -28, 187, 14, 15, 8, "case"),
        (96, 6, 196, 11, 13, 10, "violet"),
        (60, -36, 166, 18, 12, 9, "indigo"),
        (78, -37, 171, 17, 12, 9, "plasma"),
    ]:
        m.block((s * x, y, z), (w, d, h), c, lo, (8, -s * 13, 0), "Gauntlet")
    m.ball("Glove", (s * 80, -12, 160), (22.3, 13.3, 19), "indigo", hand, n=20, m=12, e=0.63, f=0.56)
    for digit, a, b, d, r in [
        ("Thumb", (64, -16, 166), (56, -25, 151), (58, -28, 139), 7.15),
        ("Index", (67, -15, 153), (67, -16, 139), (67, -17, 125), 6.6),
        ("Middle", (81, -14, 151), (81, -15, 136), (81, -16, 121), 6.65),
        ("Pinky", (95, -12, 154), (96, -13, 141), (97, -14, 128), 6.15),
    ]:
        one, two = digit + ".01" + u, digit + ".02" + u

        def joint(p, i, a=a, d=d, one=one, two=two):
            return chain(
                (a[2] - p[2]) / (a[2] - d[2]), [(-0.16, hand), (0.185, one), (0.31, one), (0.7, two)]
            )

        def curve(k, a=a, b=b, d=d):
            v = V(a).lerp(V(b), 2 * k) if k < 0.5 else V(b).lerp(V(d), 2 * k - 1)
            return V((v.x * s, v.y, v.z))

        m.tube(
            "Digit " + digit,
            [
                (*curve(k), r * t, r * t * 1.14)
                for k, t in [
                    (-0.16, 0.77),
                    (-0.085, 1),
                    (0.16, 1),
                    (0.33, 0.98),
                    (0.43, 0.94),
                    (0.5, 0.9),
                    (0.58, 0.92),
                    (0.66, 0.98),
                    (0.85, 0.96),
                    (0.93, 0.91),
                    (0.982, 0.76),
                    (1, 0.59),
                ]
            ],
            "case",
            joint,
            n=12,
            div=1,
            e=0.55,
            t=lambda p, i: 0.2 + 0.48 * i / 144,
        )
        m.tube(
            "Signal tip",
            [
                (*curve(k), r * t, r * t * 1.14)
                for k, t in [(0.74, 0.95), (0.76, 1), (0.88, 0.99), (0.96, 0.89), (1, 0.72), (1.02, 0.52)]
            ],
            "ice" if digit in ("Index", "Pinky") else "plasma",
            two,
            n=12,
            div=1,
            e=0.55,
            t=lambda p, i: 0.33 + 0.52 * i / 72,
        )
        m.cuff(
            "Knuckle",
            curve(0.31),
            curve(0.42) - curve(0.21),
            r * 1.035,
            r * 1.17,
            2.8,
            0.45,
            "indigo",
            joint,
            n=12,
            e=0.6,
        )


def leg(m, s, u):
    thigh, shin, foot, toe = (n + u for n in ("Thigh", "Shin", "Foot", "Toe"))

    def w(p, i):
        return chain(p[2], [(105, shin), (138, thigh), (183, thigh), (213, "Hips")])

    def leg_at(z, r):
        t = clamp((z - 121) / 80)
        k = clamp((121 - z) / 74)
        return (s * (29 - 13 * t + 13 * k), -6 + 6 * (t + k), z, r, r * 1.08)

    m.tube(
        "Leg",
        [
            leg_at(z, r)
            for z, r in [
                (208, 6),
                (195, 11.7),
                (177, 14),
                (145, 11.6),
                (130, 11),
                (120, 10.8),
                (109, 11.3),
                (84, 12.5),
                (55, 14.7),
                (37, 14),
            ]
        ],
        "ink",
        w,
        n=20,
        div=2,
        e=0.82,
    )
    for z, r, h, c in [
        (141, 12.9, 13, "indigo"),
        (95, 13.2, 23, "panel"),
        (72, 15, 11, "indigo"),
        (64, 15.4, 10, "plasma"),
    ]:
        m.cuff(
            "Signal band",
            leg_at(z, r)[:3],
            (s * 0.176, 0.081 if z < 121 else -0.075, -1),
            r,
            1.09 * r,
            h,
            0.65,
            c,
            w,
            n=16,
            e=0.7,
        )
    m.block(
        (s * 44, -10, 80 if s > 0 else 99),
        (12, 11, 15),
        "plasma" if s > 0 else "case",
        shin,
        (0, -s * 10, 0),
        "Fragment",
    )
    m.block((s * 46, 2, 78), (10, 16, 15), "violet" if s < 0 else "indigo", shin, (0, -s * 10, 0), "Fragment")

    def warp(x, y, z, t):
        # Splayed shoes pivot around the ankle.
        theta = s * radians(14)
        return (s * 42 + x * cos(theta) - y * sin(theta), x * sin(theta) + y * cos(theta), z)

    def sole(p, i):
        return wt(foot, toe, ss(-13, -31, p[1]))

    def boot(n, c, a, b=sole):
        m.lathe(n, a, c, b, n=32, div=1, e=0.59, warp=warp)

    boot(
        "Tread",
        "heel",
        [
            (0, 29, 44, 0, -15),
            (0.9, 33, 47, 0, -15),
            (2, 34, 48, 0, -15),
            (9, 34, 48, 0, -15),
            (11, 32, 47, 0, -15),
        ],
    )
    boot(
        "Light sole",
        "plasma",
        [
            (1, 33, 47, 0, -15),
            (1.4, 34.35, 48.35, 0, -15),
            (3.1, 34.35, 48.35, 0, -15),
            (3.5, 33, 47, 0, -15),
        ],
    )
    boot(
        "Upper",
        "velvet",
        [
            (9, 32, 46, 0, -15),
            (11, 33, 47, 0, -15),
            (17, 33, 46, 0, -15),
            (23, 32, 45, 0, -14),
            (27, 31, 43, 0, -13),
            (33, 29, 34, 0, -7),
            (38, 28, 29, 0, -3),
            (53, 26, 25),
            (60, 24.5, 24),
            (61, 23, 22),
        ],
    )
    boot("Ankle", "panel", [(57, 25.2, 24.7), (59, 26.3, 25), (64, 26, 25), (65, 24, 23)], foot)
    boot("Boot piping", "lilac", [(63, 26, 25), (64, 26.5, 25.6), (65.4, 26.3, 25), (65.6, 24, 23)], foot)
    # Single inlaid arch. The boot nose remains dark.
    pts = []
    for j in range(13):
        t = j * pi / 12
        pts.append((*warp(31.4 * cos(t), -37 + 4 * sin(t), 12 + 22 * sin(t), 0), 3.25, 6.8))
    m.tube("Instep", pts, "indigo", sole, n=12, div=1, e=0.57)
    for x, y, z, W, D, H, c in [
        (-19, -20, 46, 13, 12, 15, "case"),
        (8, -25, 55, 17, 12, 15, "indigo"),
        (22, -15, 59, 14, 14, 10, "plasma"),
        (31, -15, 38, 10, 13, 9, "ice"),
        (24, -52, 15, 13, 12, 14, "case"),
    ]:
        if s == 1 and z == 55:
            continue
        m.block(warp(x * s, y, z, 0), (W, D, H), c, sole, (0, 0, 14 * s), "Boot fragment")


def dress(m):
    torso(m)
    for s, u in SIDES:
        tails(m, s, u)
        sleeve(m, s, u)
        leg(m, s, u)
