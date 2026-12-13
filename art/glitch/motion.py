"""Performance for the intro. Times are normalized within each shot.
Directions, translations and IK targets are in the drawing's coordinate system.
"""

from math import radians, sin, sqrt, tau

import bpy
from mathutils import Matrix
from mathutils import Quaternion as Q
from mathutils import Vector as V
from rig import FINGERS, SIDES, Pose, _curve, _e

DURATIONS = {"Idle": 96, "Appear": 24, "Point": 23, "Laugh": 48, "Raise": 18, "Surge": 48, "Vanish": 33}
LOOPS = {"Idle", "Laugh", "Surge"}
AIM = V((0, -0.92, -0.39)).normalized()


def ease(t, a, b):
    u = min(1.0, max(0.0, (t - a) / (b - a)))
    return u * u * (3 - 2 * u)


def beat(t, a, peak, b):
    return ease(t, a, peak) - ease(t, peak, b)


def laugh(t):
    # Envelopes of the opening six stresses of villain_laugh.wav, at 30 Hz.
    return sum(
        w * beat(t * 48, f - 3, f, f + 4)
        for f, w in ((3, 0.66), (10, 1), (17, 0.95), (25, 0.84), (34, 0.68), (42, 0.4))
    )


def charge(clip, t):
    """End of Raise and start of Surge are the same pose, including offsets."""
    if clip == "Surge":
        return 1.0
    return ease(t, 0.18, 0.86) if clip == "Raise" else 0.0


def hover(clip, t):
    if clip == "Vanish":
        return 76 * ease(t, 0.19, 0.99)
    return (
        14 * ease(t, 0.44, 0.92) if clip == "Raise" else (14 + 4 * sin(t * tau) if clip == "Surge" else 0.0)
    )


def torso(p, clip, t):
    a = t * tau
    breath = sin(a)
    dx, dy, dz = 0.0, 0.0, -1.7
    yaw = lean = bank = twist = 0.0
    pitch = tilt = look = 0.0
    if clip == "Idle":
        dx, dz = 2.25 * breath, -1.7 + 1.25 * breath
        yaw, lean, bank, twist = -1.6 * breath, 0.9 * breath, -0.9 * breath, 3 * breath
        # Keep the pupil within the opening camera's tight framing.
        pitch, tilt, look = 1.6 * sin(a * 2), 2.5 * breath, -2.8 * sin(a * 2)
    elif clip == "Appear":
        lock = 1 - ease(t, 0.22, 0.76)
        recoil = beat(t, 0.50, 0.74, 1)
        dy, dz = 4.8 * lock, dz - 2 * lock + 1.5 * recoil
        lean, twist = 3 * lock, -9 * lock + 3 * recoil
        pitch, tilt, look = 1.4 * lock - 2 * recoil, -4 * lock, 5 * lock - 2 * recoil
    elif clip == "Point":
        pull = beat(t, 0, 0.21, 0.55)
        hit = ease(t, 0.19, 0.70)
        follow = beat(t, 0.46, 0.70, 1)
        dx, dy, dz = 4 * pull - 5 * hit, 2 * pull - 4 * hit, dz - 3 * pull - 4 * hit - 2 * follow
        yaw, lean = -5 * pull + 7 * hit, -5 * pull + 7 * hit + 3 * follow
        twist, bank = -13 * pull + 20 * hit + 4 * follow, 3 * pull - 4 * hit
        pitch, tilt, look = 8 * hit - 3 * pull, 4 * pull - 7 * hit - 3 * follow, -9 * ease(t, 0, 0.45)
    elif clip == "Laugh":
        open_up = beat(t, 0, 0.36, 1)
        hit = laugh(t)
        dx, dz = 4 * breath * open_up, dz - 5 * hit
        yaw, bank, twist = -4 * breath, 5 * breath, 10 * breath
        lean = -8 * open_up + 7 * hit
        pitch = -9 * open_up + 11 * laugh(t - 0.023)
        tilt, look = -8 * breath, 8 * open_up - 5 * breath
    elif clip in ("Raise", "Surge"):
        up = charge(clip, t)
        dip = beat(t, 0, 0.21, 0.54) if clip == "Raise" else 0.0
        hit = beat(t, 0.48, 0.75, 1) if clip == "Raise" else 0.0
        sway = breath if clip == "Surge" else 0.0
        dx, dy, dz = 3 * sway, -4 * dip, dz - 10 * dip - 2 * hit
        lean, bank, twist = 11 * dip - 4 * up - 3 * hit, 3 * sway, -12 * dip + 5 * sway
        pitch, tilt, look = 9 * dip + 6 * up - 7 * hit, -5 * dip + 4 * sway, -7 * sway
    else:  # Vanish: a compression, then a suspended spin and trailing feet.
        dip = beat(t, 0, 0.17, 0.42)
        fly = ease(t, 0.18, 0.89)
        dx, dy, dz = 8 * fly, 6 * fly, dz - 10 * dip
        yaw, lean = -8 * dip + 21 * fly, 10 * dip - 6 * fly
        bank, twist = -6 * fly, 11 * dip - 14 * fly
        pitch, tilt, look = 6 * dip + 7 * fly, 10 * fly, -16 * fly
    p.set("Hips", _e(0, 0, yaw), V((dx, dy, dz + hover(clip, t))))
    p.set("Spine", _e(0.48 * lean, 0.45 * bank, 0.42 * twist))
    p.set("Chest", _e(lean, bank, twist))
    p.set("Neck", _e(0.4 * lean + 0.35 * pitch, 0.5 * bank, 0.4 * look))
    p.set("Head", _e(pitch, tilt, look))


def legs(p, clip, t, s, u, sway):
    lift = hover(clip, t)
    loose = ease(t, 0.26, 0.90) if clip == "Vanish" else 0.0
    drift = lift / 14 if clip in ("Raise", "Surge") else 0.0
    goal = p.bind["Foot" + u] + V((s * 4 * drift, drift * (7 + s * 4), lift))
    goal += loose * V((s * 9, 14 + 16 * s, 20 + 13 * s))
    p.ik("Thigh", "Shin", "Foot", u, goal, (s * 0.17, -1, 0))
    pitch = 7 * drift + (18 + 6 * s) * loose
    foot = _e(pitch, -3 * s * loose, 11 * loose)
    p.set("Foot" + u, foot)
    p.set("Toe" + u, foot @ _e(-0.3 * pitch))
    # The high waist follows about a third of the thigh swing. The hem
    # travels farther than the leg because its pivot is above the hip.
    gust = drift + loose
    coat = p.abs["Hips"].slerp(p.abs["Thigh" + u], 0.36) @ _e(0.8 * sway, -s * (0.7 + gust))
    p.set("Coat" + u, coat)
    p.set("Hem" + u, coat @ _e(2 * sway + 5 * gust, -s * (1 + gust)))


def arms(p, clip, t, s, u, sway):
    def spread(out, fwd=0, turn=0):
        # Sweep in the frontal plane before pitching and turning the arm.
        return _e(-fwd, 0, -s * turn) @ _e(0, -s * out)

    a = t * tau
    up = charge(clip, t)
    shrug = 0.0
    upper, lower, hand = spread(5), spread(6), _e()
    grasp, fan = 0.26, 0.20
    point = 0.0
    if clip == "Idle":
        shrug = 2 * sin(a)
        upper = spread(5 + 2 * sin(a), 2 * s * sin(a))
        lower = spread(6 + 3 * sin(a), 5 * s * sin(a))
        hand = spread(3 * sway, 6 * s * sway)
        grasp += 0.08 * sway
    elif clip == "Appear":
        wake = 1 - ease(t, 0.41, 1)
        shrug = -7 * wake
        upper = spread(5 + 18 * wake, -9 * wake)
        lower = spread(6 + 15 * wake, 12 * wake)
        hand = spread(9 * wake, -12 * wake)
        grasp, fan = 0.26 - 0.3 * wake, 0.2 + 0.78 * wake
    elif clip == "Point":
        pull = beat(t, 0, 0.21, 0.53)
        fire = ease(t, 0.20, 0.64)
        shrug = -5 * pull + 9 * fire
        if s == -1:
            # Put both phalanges on the ray from shoulder to target. Account
            # for the thumb-side offset of the index knuckle from the wrist.
            point = ease(t, 0.30, 0.77)
            shoulder = p.bind["UpperArm" + u]
            elbow = p.bind["Forearm" + u]
            wrist = p.bind["Hand" + u]
            aim_hi = (elbow - shoulder).rotation_difference(V((-0.28, -0.85, -0.47)))
            knuckle = p.bind["Index.01" + u]
            index = p.bind["Index.02" + u] - knuckle
            aim_hand = Q(AIM, radians(45)) @ index.rotation_difference(AIM)
            offset = aim_hi @ (elbow - shoulder) + aim_hand @ (knuckle - wrist)
            side = offset - AIM * offset.dot(AIM)
            depth = sqrt((wrist - elbow).length_squared - side.length_squared)
            aim_lo = (wrist - elbow).rotation_difference(AIM * depth - side)
            upper = spread(5 + 17 * pull, -22 * pull).slerp(aim_hi, fire)
            lower = spread(6 + 7 * pull, 19 * pull).slerp(aim_lo, ease(t, 0.25, 0.69))
            hand = spread(8 * pull, 17 * pull).slerp(aim_hand, point)
            grasp, fan = 0.26 + 0.66 * ease(t, 0.04, 0.44), 0.2 * (1 - point)
        else:
            upper = spread(5 + 24 * fire, -22 * fire)
            lower = spread(6 + 27 * fire, -5 * fire)
            hand = spread(26 * fire, 9 * fire)
            grasp, fan = 0.26 - 0.38 * fire, 0.2 + 0.7 * fire
    elif clip == "Laugh":
        wide = beat(t, 0, 0.30, 1)
        hit = laugh(t - 0.02)
        shrug = 11 * hit - 5 * wide
        upper = spread(5 + 26 * wide - 6 * hit, -9 * wide)
        lower = spread(6 + 11 * wide, 56 * wide - 14 * hit)
        hand = spread(8 * wide, 68 * wide - 9 * hit) @ _e(0, 0, s * 28 * wide)
        grasp, fan = 0.26 - 0.1 * wide + 0.3 * hit, 0.2 + 0.55 * wide
    elif clip in ("Raise", "Surge"):
        dip = beat(t, 0, 0.21, 0.5) if clip == "Raise" else 0.0
        follow = beat(t, 0.52, 0.76, 1) if clip == "Raise" else 0.0
        trail = ease(t, 0.24, 0.89) if clip == "Raise" else 1.0
        fist = ease(t, 0.32, 0.91) if clip == "Raise" else 1.0
        shrug = 14 * up - 9 * dip + 3 * follow
        upper = spread(5 + 7 * dip + (62 + s * 3) * up + 4 * follow, -12 * dip, 12 * up)
        lower = spread(6 + 6 * dip + 97 * trail + 7 * follow, 23 * dip - 17 * trail, 5 * trail)
        hand = spread(141 * fist + 8 * follow, 24 * dip - 19 * fist, 14 * fist)
        grasp, fan = 0.26 + 0.6 * dip - 0.42 * fist, 0.2 + 0.8 * fist
        if clip == "Surge":
            tremor = sin(2 * a) * s
            upper = upper @ _e(4 * tremor, -2 * sin(a))
            lower = lower @ _e(5 * tremor, -3 * sin(a))
            hand = hand @ _e(7 * tremor, 4 * sin(a), 8 * tremor)
            grasp += 0.14 * sin(3 * a)
    else:
        dip = beat(t, 0, 0.17, 0.42)
        rise = ease(t, 0.16, 0.79)
        release = ease(t, 0.25, 0.91)
        shrug = -6 * dip + 6 * rise
        upper = spread(5 + 37 * rise, -15 * dip, 13 * rise)
        lower = spread(6 + (34 + 15 * s) * release, 23 * release)
        hand = spread((26 + 14 * s) * release, 38 * release, 16 * release)
        grasp, fan = 0.26 + 0.44 * dip - 0.36 * release, 0.2 + 0.8 * release

    # Open the resting arms just enough to clear the flared coat. Fade
    # this out before reaching so the solved gesture stays on target.
    neutral = 1 - ease(t, 0.19, 0.4)
    if clip == "Idle":
        neutral = 1 - 0.5 * sin(a)
    elif clip == "Appear":
        neutral = ease(t, 0.55, 1)
    elif clip == "Surge":
        neutral = 0.0
    elif clip == "Laugh":
        neutral += ease(t, 0.8, 1)
    upper = upper @ spread(2.4 * neutral)
    lower = lower @ spread(2.4 * neutral)
    p.set("Clavicle" + u, p.abs["Chest"] @ spread(shrug))
    p.set("UpperArm" + u, upper)
    p.set("Forearm" + u, lower)
    p.set("Hand" + u, hand)
    for j, name in enumerate(FINGERS):
        root, tip = name + ".01" + u, name + ".02" + u
        if j == 0:
            base = _e(-19 - 10 * grasp, s * (16 + 10 * fan - 4 * grasp))
            end = _e(10 - 29 * grasp, -s * (12 + 6 * grasp))
        else:
            flex = grasp * (1 - point if j == 1 else 1.0)
            base = _e(-(34 + 4 * j) * flex, s * (2 - j) * 10 * fan)
            end = _e(-(48 + 3 * j) * flex)
        p.set(root, hand @ base)
        p.set(tip, p.abs[root] @ end)


def sample(p, clip, t):
    p.start()
    torso(p, clip, t)
    for s, u in SIDES:
        sway = sin(tau * t)
        if clip == "Laugh":
            sway = laugh(t - 0.055) - laugh(t + 0.035)
        elif clip == "Surge":
            sway = sin(2 * tau * t)
        elif clip not in LOOPS:
            sway = sin(2 * tau * t) * sin(t * tau * 0.5)
        legs(p, clip, t, s, u, sway)
        arms(p, clip, t, s, u, sway)
        p.set("Antenna" + u, p.abs["Head"] @ _e(3 * sway, -4 * s * sway))
        p.set("Tip" + u, p.abs["Antenna" + u] @ _e(4 * sway, 6 * s * sway))


def animate(arm):
    sc = bpy.context.scene
    sc.render.fps, sc.render.fps_base = 30, 1
    sc.frame_start, sc.frame_end = 1, DURATIONS["Idle"] + 1
    actions = {}
    p = Pose(arm)
    for name, frames in DURATIONS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        action.use_cyclic = name in LOOPS
        slot = action.slots.new("OBJECT", arm.name)
        bag = action.layers.new("Performance").strips.new(type="KEYFRAME").channelbag(slot, ensure=True)
        keys = {}
        for j in range(frames + 1):
            t = 0 if action.use_cyclic and j == frames else j / frames
            sample(p, name, t)
            for bone, q in p.keys.items():
                track = keys.setdefault((bone, "rotation_quaternion"), [])
                if track and q.dot(track[-1]) < 0:
                    q.negate()
                track.append(q)
            for bone, v in p.shift.items():
                keys.setdefault((bone, "location"), []).append(v)
        for (bone, prop), values in keys.items():
            assert len(values) == frames + 1, (name, bone, prop)
            path = arm.pose.bones[bone].path_from_id(prop)
            for i, nums in enumerate(zip(*values)):
                _curve(bag, path, i, nums)
        actions[name] = action
    arm.animation_data_create().action = None
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    return actions
