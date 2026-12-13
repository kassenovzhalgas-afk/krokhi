"""Проверки уже записанного GLB детской. Запуск без Blender: python3 art/pr_verify.py."""
import json
import math
from pathlib import Path
import struct


def verify(path):
    raw = Path(path).read_bytes()
    magic, version, size, length, tag = struct.unpack_from("<4sIII4s", raw)
    assert (magic, version, size, tag) == (b"glTF", 2, len(raw), b"JSON")
    g = json.loads(raw[20:20 + length])
    nodes = {n["name"]: n for n in g["nodes"]}
    assert len(nodes) == len(g["nodes"])
    assert raw[24 + length:28 + length] == b"BIN\x00"

    def vertices(name, material=None):
        node = nodes[name]
        for part in g["meshes"][node["mesh"]]["primitives"]:
            if material and g["materials"][part["material"]]["name"] != material:
                continue
            acc = g["accessors"][part["attributes"]["POSITION"]]
            assert (acc["componentType"], acc["type"]) == (5126, "VEC3")
            view = g["bufferViews"][acc["bufferView"]]
            offset = 28 + length + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            stride = view.get("byteStride", 12)
            for i in range(acc["count"]):
                yield struct.unpack_from("<3f", raw, offset + i * stride)

    # Поворот костяшек остаётся у узлов, а не запекается в вершины.
    tiles = [nodes["DYN_DOMINO_%d" % i] for i in range(16)]
    for i, tile in enumerate(tiles):
        x, y, z = tile["translation"]
        assert abs(y - 0.4) < 1e-5 and abs(math.hypot(x - 5, z - 5) - 88.5) < 0.001
        if i + 1 < len(tiles):
            pt = tiles[i+1]["translation"]
            _, qy, _, qw = tile["rotation"]
            forward = (2*qy*qw, 0, 1 - 2*qy*qy)
            assert abs(math.dist(pt, (x, y, z)) - 3.36) < 0.001
            assert sum((p - t) * d for p, t, d in zip(pt, (x, y, z), forward)) > 3.35

    # Колёса и люк раньше сбрасывались в начало мира при назначении родителя.
    for car in ("RC", "CAR_0", "CAR_1", "CAR_2"):
        parent = nodes["DYN_" + car]
        offsets = set()
        for i in range(4):
            key = "DYN_%s_W%d" % (car, i)
            wheel = nodes[key]
            assert any(g["nodes"][j] == wheel for j in parent["children"])
            x, y, z = wheel["translation"]
            assert 3 < abs(x) < 8 and 3 < abs(z) < 8, key
            assert abs(y + min(v[1] for v in vertices(key))) < 0.005, key
            offsets.add((x > 0, z > 0))
        assert len(offsets) == 4
    assert math.dist(nodes["DYN_LID_rc"]["translation"], (3.5, 9.7, 0)) < 0.001

    points = list(vertices("PR_Devices"))
    lens = list(vertices("PR_Devices", "pr_flash_lens"))
    head = [(x, y, z) for x, y, z in points if x < -99.1 and abs(z + 10) < 2.5]
    assert max(x for x, _, _ in head) > min(x for x, _, _ in lens)
    assert min(x for x, _, _ in head) < min(x for x, _, _ in lens)
    assert abs(min(y for _, y, _ in head)) < 0.001
    cap_y = nodes["DYN_LID_flashlight"]["translation"][1]
    assert abs(cap_y + min(v[1] for v in vertices("DYN_LID_flashlight")) - 0.4) < 0.001

    # Точки батарей берём в системе пульта, не захватывая края ванночки.
    a = math.radians(188)
    cells = [y for x, y, z in points
             if abs((x+10)*math.cos(a) - (z-78)*math.sin(a)) < 1.8
             and 3.2 < (x+10)*math.sin(a) + (z-78)*math.cos(a) < 8.2]
    lid_y = nodes["DYN_LID_remote"]["translation"][1] + min(v[1] for v in vertices("DYN_LID_remote"))
    assert 0.09 < lid_y - max(cells) < 0.11

    margin = min(math.hypot(x - 5, z - 5) - 95 for x, y, z in vertices("PR_Camp") if y < 0.4)
    assert margin > 2.3, margin
    clearance = []
    for name, node in nodes.items():
        if name.startswith("lego_") and name.endswith("-colonly"):
            x, y, z = node["translation"]
            r = max(math.hypot(v[0], v[2]) for v in vertices(name))
            clearance.append(abs(math.hypot(max(0, abs(x - 7.5) - 37.5), z - 5) - 45) - r)
            assert abs(y - 0.63 - (0.4 if math.hypot(x-5, z-5) < 95 else 0)) < 0.001
    assert len(clearance) >= 16 and min(clearance) > 4.2
    print("GLB OK: 16 wheels, hatch, 16 dominoes, flashlight, remote. "
          "Camp clearance %.3f cm, %d bricks, track clearance %.3f cm." %
          (margin, len(clearance), min(clearance)))


if __name__ == "__main__":
    verify(Path(__file__).resolve().parents[1] / "game/assets/models/playroom.glb")
