"""Подвижные детали для геймплея -> game/assets/models/parts.glb
Каждая деталь — отдельный корневой меш в начале координат (точка опоры — уровень платы):
  R10, R100, R1K, RBurnt — резисторы с загнутыми выводами (тело вдоль X на высоте 1,6 мм)
  SolderJoint — капля припоя на выводе, WireJoint — пайка провода на площадке
  PowerKey — резиновая кнопка POWER со значком питания
Запуск: blender -b --factory-startup -P art/build_parts.py"""
import sys
import os
import math
import json

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
from mathutils import Vector, Matrix
import kit
from kit import lathe, tube, join, mat, use_collection, TAU
import parts as P

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "models", "parts.glb")
kit.reset_scene()
use_collection("Parts")
m = P.M()
m["print_white"] = mat("print_white", (0.92, 0.92, 0.9), 0.6)

RES = {"R10": ["brown", "black", "black", "gold"], "R100": ["brown", "black", "brown", "gold"],
       "R1K": ["brown", "black", "red", "gold"]}
for name, bands in RES.items():
    join(P.resistor(name, bands, m), name)
join(P.resistor("RBurnt", ["brown", "black", "brown", "gold"], m, burnt=True), "RBurnt")
join([P.solder_joint("sj", 0, 0, m, pad_r=0.9, lead_r=0.3, height=1.0)], "SolderJoint")
join([P.solder_joint("wj", 0, 0, m, pad_r=1.25, lead_r=0.62, height=1.15)], "WireJoint")

# резиновая кнопка: фланец + купол с плоской макушкой
KR, KH = 3.0, 1.45
prof = [(0.0, 0.0), (KR + 0.9, 0.0), (KR + 0.95, 0.12), (KR + 0.85, 0.28), (KR + 0.1, 0.34), (KR, 0.5),
        (KR - 0.05, KH - 0.45), (KR - 0.25, KH - 0.15), (KR - 0.6, KH - 0.02), (0.0, KH)]
key = [lathe("key", prof, [m["rubber_red"]], segs=64)]
# значок питания: дуга 300° + вертикальная черта, напечатаны на макушке
arc = []
for k in range(41):
    a = math.radians(-60 + 300 * k / 40 + 90)
    arc.append((math.cos(a) * 1.0, math.sin(a) * 1.0, KH + 0.01))
key.append(tube("pw_arc", arc, 0.13, [m["print_white"]], sides=8, caps='round'))
key.append(tube("pw_bar", [(0, 0.15, KH + 0.01), (0, 1.25, KH + 0.01)], 0.13, [m["print_white"]], sides=8, caps='round'))
for o in key[1:]:
    o.scale = (1.0, 1.0, 0.25)
    o.location = (0, 0, KH * 0.75)
join(key, "PowerKey")

import palette
import pgkit
pgkit.palettize([o for o in bpy.context.scene.objects])
kit.export_glb(OUT, [o for o in bpy.context.scene.objects])
info = {"resistor_body_radius": 1.2, "resistor_body_h": 1.6, "resistor_length": 6.3, "pitch": 10.16,
        "power_key_radius": KR, "power_key_height": KH}
json.dump(info, open(os.path.join(ROOT, "game", "data", "parts.json"), "w"), indent=1)
print("OK parts")
