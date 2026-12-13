"""Build from a clean background Blender. Uses the same library as the three heroes."""

import sys
from pathlib import Path

import bpy
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "krokhi")]
import costume
import motion
import rig
import signal_model
import skeleton
from form import U, atlas, material
from studio import camera, clean, light

from build import filters


def generate(ao=True):
    signal_model.palette()
    image = atlas()
    mats = [
        material(n, image, r, s)
        for n, r, s in [
            ("Mantle", 0.67, 0.14),
            ("Casing", 0.51, 0.18),
            ("CRT", 0.39, 0.08),
            ("Flux", 0.38, 0.14),
            ("Iris", 0.57, 0.06),
        ]
    ]
    for m, e in zip(mats, [0.12, 0.21, 0.32, 0.67, 1.0]):
        t = m.node_tree
        bs = t.nodes.get("Principled BSDF")
        tex = next(n for n in t.nodes if n.type == "TEX_IMAGE")
        t.links.new(tex.outputs["Color"], bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value = e
    arm = skeleton.create()
    body = signal_model.Sculpture("Glitch")
    signal_model.monitor(body)
    signal_model.antennae(body)
    costume.dress(body)
    b = body.bake(mats, arm, ao=ao)
    face = signal_model.expression()
    f = face.bake(mats, arm, {k: signal_model.expression(k) for k in signal_model.EXPRESSIONS})
    return arm, b, f


def setup_scene(sc, a, b, f):
    rig.controls(a, "Glitch")
    for s, u in rig.SIDES:
        rig._activate(a, "EDIT")
        curl = a.data.edit_bones["Curl" + u]
        curl.head = V((s * 116, -17, 151)) * U
        curl.tail = curl.head + V((0, 0, -18 * U))
        bpy.ops.object.mode_set(mode="OBJECT")
    a.animation_data_create()
    a.animation_data.action = bpy.data.actions["Idle"]
    if not a.animation_data.action_slot:
        a.animation_data.action_slot = a.animation_data.action.slots[0]
    bpy.context.view_layer.update()
    sc.frame_start = 1
    sc.frame_end = 97
    sc.frame_set(1)
    light(sc)
    for ob in sc.objects:
        if ob.type != "LIGHT":
            continue
        if ob.name == "Sunset rim":
            ob.data.color = (0.85, 0.14, 1.0)
            ob.data.energy = 1120
        if ob.name == "Lilac edge":
            ob.data.color = (0.18, 0.42, 1.0)
            ob.data.energy = 1020
        if ob.name == "Pearl key":
            ob.data.color = (0.85, 0.78, 1.0)
            ob.data.energy = 295
        if ob.name == "Sky fill":
            ob.data.color = (0.30, 0.55, 1.0)
            ob.data.energy = 180
        if ob.name == "Bounce":
            ob.data.color = (0.43, 0.34, 0.95)
            ob.data.energy = 84
    # Edge emission for the authoring file. Godot computes its own view-dependent rim.
    for i, m in enumerate(b.data.materials):
        nt = m.node_tree
        bs = nt.nodes.get("Principled BSDF")
        edge = nt.nodes.new("ShaderNodeLayerWeight")
        edge.location = (-580, -440)
        edge.inputs[0].default_value = 0.28
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.location = (-360, -450)
        ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
        ramp.color_ramp.elements[0].position = 0.22
        ramp.color_ramp.elements[1].color = (0.36, 0.19, 1.0, 1)
        ramp.color_ramp.elements[1].position = 0.96
        nt.links.new(edge.outputs["Facing"], ramp.inputs[0])
        add = nt.nodes.new("ShaderNodeMixRGB")
        add.location = (-80, -270)
        add.blend_type = "ADD"
        add.inputs[0].default_value = [1.9, 1.55, 0.005, 1.0, 0.1][i]
        nt.links.new(bs.inputs["Emission Color"].links[0].from_socket, add.inputs[1])
        nt.links.new(ramp.outputs[0], add.inputs[2])
        nt.links.new(add.outputs[0], bs.inputs["Emission Color"])
        bs.location = (170, 340)
        nt.nodes.get("Material Output").location = (525, 340)
    camera(sc, 1440, 1800, 3.42, 1.475, 0.045, 0.23)
    sc.render.film_transparent = False
    sc.cycles.samples = 32
    sc.render.filepath = "//Glitch.png"
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = a
    a.select_set(True)
    for area in bpy.data.screens["Layout"].areas:
        if area.type == "DOPESHEET_EDITOR":
            area.ui_type = "DOPESHEET"
            area.spaces.active.mode = "ACTION"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                sp = area.spaces.active
                sp.overlay.show_overlays = False
                sp.shading.type = "MATERIAL"
                sp.shading.studiolight_rotate_z = 0.35
                sp.region_3d.view_distance = 5.1
                sp.region_3d.view_location = (0, 0, 1.48)
                sp.region_3d.view_rotation = sc.camera.rotation_euler.to_quaternion()
                sp.region_3d.view_perspective = "ORTHO"
    bpy.context.preferences.filepaths.save_version = 0


def build(dest):
    dest.mkdir(parents=True, exist_ok=True)
    sc = clean()
    a, b, f = generate()
    motion.animate(a)
    sc.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in [a, b, f]:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = a
    path = str(dest / "Glitch.glb")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_def_bones=False,
        export_skins=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_anim_slide_to_zero=True,
        export_anim_single_armature=True,
        export_morph=True,
        export_morph_animation=False,
        export_morph_normal=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_yup=True,
        export_apply=False,
        export_tangents=False,
    )
    filters(path)
    setup_scene(sc, a, b, f)
    bpy.ops.wm.save_as_mainfile(filepath=str(dest / "Glitch.blend"), compress=True)


if __name__ == "__main__":
    build(Path(sys.argv[sys.argv.index("--") + 1]).resolve() if "--" in sys.argv else HERE / "build")
