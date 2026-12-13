"""Source, skin and GLB round-trip regression test. Run after make_glitch.py."""

import json
import struct
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "krokhi")]
import form
import motion
import signal_model
import skeleton
from rig import SIDES

folder = Path(sys.argv[sys.argv.index("--") + 1]).resolve() if "--" in sys.argv else HERE / "build"
signal_model.palette()
names = [row[0] for row in skeleton.bones()]


def check_mesh(ob):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    assert all(e.is_manifold for e in bm.edges) and all(v.is_manifold for v in bm.verts), ob.name
    assert all(f.calc_area() > 0 for f in bm.faces), ob.name
    bm.free()
    assert ob.find_armature() and len(me.uv_layers) == 1 and len(me.color_attributes) == 1
    assert all(
        0 < len(v.groups) <= 4
        and min(g.weight for g in v.groups) > 0
        and abs(sum(g.weight for g in v.groups) - 1) < 0.0001
        for v in me.vertices
    )
    if me.shape_keys:
        blocks = me.shape_keys.key_blocks
        assert tuple(b.name for b in blocks[1:]) == signal_model.EXPRESSIONS
        for b in blocks[1:]:
            assert b.value == 0 and max((v.co - u.co).length for u, v in zip(blocks[0].data, b.data)) > 0.006
    return sum(len(p.vertices) - 2 for p in me.polygons)


def check_controls(a, sc):
    assert len(a.animation_data.drivers) == 8
    assert all(d.driver.is_valid for d in a.animation_data.drivers)
    a.animation_data.action = None
    for p in a.pose.bones:
        p.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    for s, side in SIDES:
        for joint, mid in [("Hand", "Forearm"), ("Foot", "Shin")]:
            goal = a.pose.bones["IK." + joint + side]
            tip = a.pose.bones[joint + side]
            hinge = a.pose.bones[mid + side]
            assert goal.custom_shape and a.pose.bones["Curl" + side].custom_shape
            pos = hinge.head.copy()
            goal["IK"] = 1.0
            a.update_tag()
            bpy.context.view_layer.update()
            assert (hinge.head - pos).length < 0.001 and (tip.head - goal.head).length < 0.001
            goal.matrix = Matrix.Translation(V((-s * 0.018, -0.036, 0.048))) @ goal.matrix
            a.update_tag()
            bpy.context.view_layer.update()
            assert (tip.head - goal.head).length < 0.001, (goal.name, tip.head, goal.head)
            goal["IK"] = 0.0
            goal.matrix_basis = Matrix.Identity(4)
            a.update_tag()
            bpy.context.view_layer.update()


def check_palette():
    im = next(i for i in bpy.data.images if tuple(i.size) == (256, 512))
    pixels = np.array(im.pixels[:]).reshape(512, 256, 4)
    err = 0.0
    for i, key in enumerate(form.PAL):
        for x in range(256):
            rgb = np.array(form.grad(key, x / 255))
            target = np.where(rgb <= 0.0031308, 12.92 * rgb, 1.055 * rgb ** (1 / 2.4) - 0.055)
            err = max(err, float(abs(pixels[i * 8 + 4, x, :3] - target).max()))
    assert err <= 0.5 / 255 + 0.00001, err
    return err


def assess(source):
    sc = bpy.context.scene
    arm = next(o for o in sc.objects if o.type == "ARMATURE")
    meshes = [o for o in sc.objects if o.type == "MESH" and o.find_armature()]
    assert len(meshes) == 2 and len(arm.data.bones) == len(names) + (10 if source else 0)
    tris = sorted(check_mesh(o) for o in meshes)
    actions = {a.name: a for a in bpy.data.actions}
    assert set(actions) == set(motion.DURATIONS), list(actions)
    if source:
        assert arm.animation_data.action.name == "Idle"
        check_controls(arm, sc)
    else:
        arm.animation_data_clear()
    arm.animation_data_create()
    frames = {}
    for name, count in motion.DURATIONS.items():
        action = actions[name]
        arm.animation_data.action = action
        if not arm.animation_data.action_slot:
            arm.animation_data.action_slot = action.slots[0]
        first, last = map(int, action.frame_range)
        assert last - first == count, (name, first, last)
        trace = []
        for frame in range(first, last + 1):
            sc.frame_set(frame)
            dg = bpy.context.evaluated_depsgraph_get()
            sk = arm.evaluated_get(dg)
            pos = np.array([sk.pose.bones[n].head[:] for n in names])
            xyz = []
            for obj in meshes:
                me = obj.evaluated_get(dg).data
                a = np.empty(len(me.vertices) * 3, dtype=np.float32)
                me.vertices.foreach_get("co", a)
                xyz.append(a.reshape(-1, 3))
            xyz = np.vstack(xyz)
            assert np.isfinite(xyz).all()
            lo, hi = xyz.min(axis=0), xyz.max(axis=0)
            assert lo[2] >= -0.001, (name, frame, lo)
            if name in {"Point", "Idle", "Laugh"}:
                assert abs(lo[2]) < 0.001
            trace.append(np.vstack((pos, lo, hi)))
        frames[name] = np.array(trace)
        assert np.ptp(frames[name], axis=0).max() > 0.001
        if name in motion.LOOPS:
            assert np.max(abs(trace[0] - trace[-1])) < 0.0002, name
    return tris, frames


blob = (folder / "Glitch.glb").read_bytes()
doc = json.loads(blob[20 : 20 + struct.unpack_from("<I", blob, 12)[0]])
assert {m["name"] for m in doc["materials"]} == {"Mantle", "Casing", "CRT", "Flux", "Iris"}
assert all(all(v == 0 for v in m.get("weights", [])) for m in doc["meshes"])
assert len(doc["skins"]) == 1 and len(doc["skins"][0]["joints"]) == len(names)
bpy.ops.wm.open_mainfile(filepath=str(folder / "Glitch.blend"))
t0, f0 = assess(True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = 30
bpy.ops.import_scene.gltf(filepath=str(folder / "Glitch.glb"), merge_vertices=True)
t1, f1 = assess(False)
err = check_palette()
drift = max(float(abs(f0[k] - f1[k]).max()) for k in f0)
assert drift < 0.0005 and t0 == t1, (drift, t0, t1)
print(
    "PASS",
    json.dumps(
        {
            "joints": len(names),
            "triangles": sum(t1),
            "sampled_frames": sum(len(t) for t in f0.values()),
            "max_joint_and_bounds_drift": drift,
            "palette_error_8bit": err * 255,
        }
    ),
)
