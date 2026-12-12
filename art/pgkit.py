"""Перевод готовых мешей на палитру-сетку (см. palette.py).

palettize(objects) — для каждой грани, чей материал есть в palette.TABLE:
  * модификаторы применяются (фаски получают свои грани и тоже красятся),
  * U = центр полосы, V = высота точки внутри СВОЕЙ детали (связного куска меша),
    так что каждая деталь сама по себе тёмная снизу и светлая сверху,
  * материал грани меняется на общий «pg».
Грани со «спецматериалами» (светятся, стекло, шейдеры) не трогаются.
"""
import bpy
import bmesh
import palette

PG = "pg"


def pg_material():
    m = bpy.data.materials.get(PG)
    if m is None:
        m = bpy.data.materials.new(PG)
        m.diffuse_color = (1, 1, 1, 1)
    return m


def _islands(bm):
    """Номер связного куска для каждой вершины."""
    parent = list(range(len(bm.verts)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for e in bm.edges:
        a, b = find(e.verts[0].index), find(e.verts[1].index)
        if a != b:
            parent[a] = b
    return [find(i) for i in range(len(bm.verts))]


def S(strip, lo=0.05, hi=1.0):
    """Материал-ярлык «pg:полоса:низ:верх» — сразу ложится на палитру."""
    name = "pg:%s:%.2f:%.2f" % (strip, lo, hi)
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.diffuse_color = (1, 0, 1, 1)
    return m


class _Table(dict):
    """TABLE + материалы-ярлыки «pg:…» (разбираются на лету)."""

    def __init__(self, base):
        super().__init__(base)

    def get(self, k, default=None):
        if k.startswith("pg:"):
            p = k.split(":")
            return (p[1], float(p[2]) if len(p) > 2 else 0.05, float(p[3]) if len(p) > 3 else 1.0)
        return super().get(k, default)

    def __contains__(self, k):
        return (isinstance(k, str) and k.startswith("pg:")) or super().__contains__(k)


def pg_variant_material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.diffuse_color = (1, 1, 1, 1)
    return m


def palettize(objects, table=None, per_island=True, override=None, variant=None):
    """override: {имя_объекта: (полоса, низ, верх)} — покрасить весь объект одной полосой.
    variant(имя_объекта, полоса) -> имя копии палитры («pg_fab», «pg_wood») или None:
    та же палитра, но в игре с фактурой (ткань, древесина)."""
    table = _Table(table or palette.TABLE)
    override = override or {}
    pg = pg_material()
    dg = bpy.context.evaluated_depsgraph_get()
    done = 0
    for o in objects:
        if o.type != 'MESH':
            continue
        names = [(m.name if m else "") for m in o.data.materials]
        ov = override.get(o.name)
        if ov is None and not any(n in table for n in names):
            continue
        # применить модификаторы
        if o.modifiers:
            me_new = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
            o.modifiers.clear()
            old = o.data
            o.data = me_new
            if old.users == 0:
                bpy.data.meshes.remove(old)
            names = [(m.name if m else "") for m in o.data.materials]
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        mw = o.matrix_world
        zw = [(mw @ v.co).z for v in bm.verts]
        isl = _islands(bm) if per_island else [0] * len(bm.verts)
        zmin, zmax = {}, {}
        for i, k in enumerate(isl):
            z = zw[i]
            if k not in zmin or z < zmin[k]:
                zmin[k] = z
            if k not in zmax or z > zmax[k]:
                zmax[k] = z
        uvl = bm.loops.layers.uv[0] if len(bm.loops.layers.uv) else bm.loops.layers.uv.new("UVMap")
        # новый список материалов: спецматериалы как были + pg в конце
        keep = [n for n in names if n not in table] if ov is None else []
        keep_idx = {n: i for i, n in enumerate(keep)}
        pg_names = []
        new_idx = []
        for f in bm.faces:
            n = names[f.material_index] if f.material_index < len(names) else ""
            spec = ov if ov is not None else table.get(n)
            if spec is None:
                new_idx.append(keep_idx.get(n, 0))
                continue
            strip, lo, hi = spec
            vname = (variant(o.name, strip) if variant else None) or PG
            if vname not in pg_names:
                pg_names.append(vname)
            uu = palette.u(strip)
            for lp in f.loops:
                vi = lp.vert.index
                k = isl[vi]
                h = zmax[k] - zmin[k]
                t = (zw[vi] - zmin[k]) / h if h > 1e-5 else 1.0
                lp[uvl].uv = (uu, lo + (hi - lo) * t)
            new_idx.append(len(keep) + pg_names.index(vname))
        bm.to_mesh(me)
        bm.free()
        mats = [bpy.data.materials.get(n) for n in keep]
        me.materials.clear()
        for mm in mats:
            me.materials.append(mm)
        for vn in pg_names:
            me.materials.append(pg if vn == PG else pg_variant_material(vn))
        if len(me.materials) == 0:
            me.materials.append(pg)
        me.polygons.foreach_set("material_index", new_idx)
        me.update()
        done += 1
    return done
