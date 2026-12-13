"""Glitch, in front-sheet units. +X = character left. Use Krokhi's IK/FK rig."""

import rig
from mathutils import Vector as V


def bones(hero="Glitch"):
    rows = []

    def link(n, parent, a, b, deform=True, normal=None):
        rows.append((n, parent, V(a), V(b), deform, normal))

    link("Root", None, (0, 0, 0), (0, 0, 28), False)
    parent = "Root"
    for name, z, end in zip(
        ["Hips", "Spine", "Chest", "Neck", "Head"], [194, 219, 249, 281, 301], [219, 249, 281, 301, 380]
    ):
        link(name, parent, (0, 0, z), (0, 0, end))
        parent = name
    link("Core", "Chest", (0, -20, 267), (0, -32, 267))
    link("Eye", "Head", (0, -60, 345), (0, -74, 345))
    for s, u in rig.SIDES:

        def p(x, y, z, s=s):
            return V((s * x, y, z))

        def hinge(n, m, parent, a, b, c, u=u):
            normal = (b - a).cross(c - a).normalized()
            link(n + u, parent, a, b, True, normal)
            link(m + u, n + u, b, c, True, normal)

        link("Clavicle" + u, "Chest", p(7, 0, 273), p(29, 0, 269))
        hinge("UpperArm", "Forearm", "Clavicle" + u, p(29, 0, 269), p(52, 3, 226), p(74, -9, 177))
        link("Hand" + u, "Forearm" + u, p(74, -9, 177), p(80, -12, 153))
        link("Grip" + u, "Hand" + u, p(78, -22, 156), p(78, -22, 144), False)
        # Fingers lie side by side along X. Curl towards -Y, thumb towards +X on L.
        for digit, a, b, c in [
            ("Thumb", (64, -16, 166), (56, -25, 151), (58, -28, 139)),
            ("Index", (67, -15, 153), (67, -16, 139), (67, -17, 125)),
            ("Middle", (81, -14, 151), (81, -15, 136), (81, -16, 121)),
            ("Pinky", (95, -12, 154), (96, -13, 141), (97, -14, 128)),
        ]:
            link(digit + ".01" + u, "Hand" + u, p(*a), p(*b))
            link(digit + ".02" + u, digit + ".01" + u, p(*b), p(*c))
        hinge("Thigh", "Shin", "Hips", p(16, 0, 201), p(29, -6, 121), p(42, 0, 47))
        link("Foot" + u, "Shin" + u, p(42, 0, 47), p(42, -19, 15))
        link("Toe" + u, "Foot" + u, p(42, -19, 15), p(42, -49, 15))
        link("Coat" + u, "Hips", p(14, 10, 230), p(26, 16, 199))
        link("Hem" + u, "Coat" + u, p(26, 16, 199), p(39, 24, 168))
        a, b, c = (
            ((38, 0, 400), (51, 0, 426), (41, 0, 475))
            if s == 1
            else ((37, 0, 400), (35, 0, 423), (52, 0, 438))
        )
        link("Antenna" + u, "Head", p(*a), p(*b))
        link("Tip" + u, "Antenna" + u, p(*b), p(*c))
    return rows


def create():
    original = rig.bone_table
    try:
        rig.bone_table = bones
        return rig.create("Glitch")
    finally:
        rig.bone_table = original
