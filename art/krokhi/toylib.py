# ==================================================================
#  toylib - the procedural-toy machinery, shared by every build here.
#
#  Lifted from the Brum bear and the penguin before it.  Every comment
#  that reads like a warning is one; each marks a failure that cost a
#  session to find.
# ==================================================================
import bpy
import bmesh
from math import sin, cos, exp, pi, sqrt, atan2
from mathutils import Vector

HEIGHT = 2.0


# ------------------------------------------------------------ maths

def catmull_rom(points, spseg=24, closed=False, alpha=0.5):
    """Centripetal Catmull-Rom through 2D control points -> dense list."""
    P = [Vector(p) for p in points]
    if closed:
        ctrl = [P[-1]] + P + [P[0], P[1]]
    else:
        ctrl = [P[0] + (P[0] - P[1])] + P + [P[-1] + (P[-1] - P[-2])]
    out = []
    for i in range(1, len(ctrl) - 2):
        p0, p1, p2, p3 = ctrl[i - 1], ctrl[i], ctrl[i + 1], ctrl[i + 2]
        t0 = 0.0
        t1 = t0 + max((p1 - p0).length, 1e-6) ** alpha
        t2 = t1 + max((p2 - p1).length, 1e-6) ** alpha
        t3 = t2 + max((p3 - p2).length, 1e-6) ** alpha
        for j in range(spseg):
            t = t1 + (t2 - t1) * j / spseg
            a1 = p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
            a2 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
            a3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
            b1 = a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
            b2 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
            out.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
    if not closed:
        out.append(P[-1])
    return out


class Curve1D:
    """y(x) sampled from a smooth spline through control points.

    Evaluation is a uniform Catmull-Rom over a RESAMPLED table, which
    makes the curve C1 - its slope is continuous.  That matters because
    the shading normals here are taken analytically from these curves: a
    linear interpolation has values good to five decimals and a slope
    that is a staircase, and every step of that staircase prints as a
    horizontal band across the surface.

    `n` is the resampling resolution and it is NOT cosmetic.  A control
    point finer than the sample pitch is aliased away, and the
    Catmull-Rom over what survives can undershoot past zero - on the
    bear, n=30 gave the head a 0.0154 pitch while its crown closed over
    0.007, the radius went NEGATIVE, the ring turned inside out and the
    top of the head folded into a crater.  Anything that closes to a
    point wants n >= 130.
    """
    def __init__(self, points, spseg=24, n=513, sigma=0.0, keep=None):
        xs, ys, last = [], [], -1e18
        for p in catmull_rom(points, spseg):
            x = max(p.x, last + 1e-7)
            last = x
            xs.append(x)
            ys.append(p.y)
        self.x0, self.x1 = xs[0], xs[-1]
        self.n = n
        self.h = (self.x1 - self.x0) / (n - 1)
        self.y = []
        j = 0
        for i in range(n):
            x = self.x0 + self.h * i
            while j < len(xs) - 2 and xs[j + 1] < x:
                j += 1
            seg = xs[j + 1] - xs[j]
            f = 0.0 if seg < 1e-12 else (x - xs[j]) / seg
            f = min(max(f, 0.0), 1.0)
            self.y.append(ys[j] * (1 - f) + ys[j + 1] * f)
        if sigma > 0.0:
            self._smooth(sigma, keep)

    def _smooth(self, sigma, keep):
        """Gaussian-blur the table, tapering off at the ends.

        The tables are digitised off an image, so their values are
        accurate but their slope jitters by the reading error.  The taper
        exists because the ends must not move: a profile is exactly zero
        at a pole and rises to a fifth of its width within z=0.01, which
        any useful blur would flatten.
        """
        h, n = self.h, self.n
        r = max(1, int(3.0 * sigma / h))
        w = [exp(-0.5 * ((k * h) / sigma) ** 2) for k in range(-r, r + 1)]
        s = sum(w)
        w = [q / s for q in w]
        lo, hi = keep if keep else (self.x0, self.x1)
        out = []
        for i in range(n):
            acc = 0.0
            for k in range(-r, r + 1):
                acc += w[k + r] * self.y[min(max(i + k, 0), n - 1)]
            x = self.x0 + h * i
            t = smoothstep(self.x0, lo, x) * (1.0 - smoothstep(hi, self.x1, x))
            out.append(self.y[i] + (acc - self.y[i]) * t)
        self.y = out

    def __call__(self, x):
        y, h = self.y, self.h
        if x <= self.x0:
            return y[0]
        if x >= self.x1:
            return y[-1]
        u = (x - self.x0) / h
        i = min(int(u), self.n - 2)
        t = u - i
        p0 = y[i - 1] if i > 0 else y[0]
        p1 = y[i]
        p2 = y[i + 1]
        p3 = y[i + 2] if i + 2 < self.n else y[-1]
        a = -0.5 * p0 + 1.5 * p1 - 1.5 * p2 + 0.5 * p3
        b = p0 - 2.5 * p1 + 2.0 * p2 - 0.5 * p3
        c = -0.5 * p0 + 0.5 * p2
        return ((a * t + b) * t + c) * t + p1


def gauss(d, s):
    return exp(-(d / s) ** 2)


def smoothstep(a, b, x):
    if b <= a:
        return 0.0 if x < a else 1.0
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def seg_dist(p, a, b):
    ab = b - a
    t = 0.0 if ab.length_squared < 1e-12 else \
        min(1.0, max(0.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def poly_dist(p, chains):
    """Distance to a SET of polylines.

    Takes a list of chains, not one flat list.  Concatenating two chains
    silently adds a segment joining the end of one to the start of the
    other, and on the bear that phantom segment grooved a second line
    clean across the muzzle.
    """
    best = 1e18
    for pts in chains:
        for i in range(len(pts) - 1):
            d = seg_dist(p, pts[i], pts[i + 1])
            if d < best:
                best = d
    return best


# ------------------------------------------------------- scene utils

def clear(prefix, coll_name):
    for ob in list(bpy.data.objects):
        if ob.name.startswith(prefix):
            bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)
    coll = bpy.data.collections.get(coll_name)
    if coll is None:
        coll = bpy.data.collections.new(coll_name)
        bpy.context.scene.collection.children.link(coll)
    return coll


def srgb(hexstr):
    h = hexstr.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return out


def mix_hex(a, b, f):
    ca, cb = srgb(a), srgb(b)
    return [ca[i] * (1 - f) + cb[i] * f for i in range(3)]


def new_mesh(name, verts, faces, mats, coll, slot_of=None, scale=None):
    """Build a mesh.  `mats` is a list of materials; `slot_of(centre, i)`
    returns which slot each face takes, so a two-tone part stays ONE
    closed shell instead of two shells meeting at a seam."""
    s = HEIGHT if scale is None else scale
    me = bpy.data.meshes.new(name)
    me.from_pydata([(v[0] * s, v[1] * s, v[2] * s) for v in verts], [], faces)
    me.validate(verbose=False)
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    for m in mats:
        ob.data.materials.append(m)
    coll.objects.link(ob)
    if slot_of and len(mats) > 1:
        for i, p in enumerate(me.polygons):
            c = Vector((0.0, 0.0, 0.0))
            for vi in p.vertices:
                c += Vector(me.vertices[vi].co)
            p.material_index = slot_of(c / len(p.vertices) / s, i)
    return ob


def grid_faces(nu, nv, wrap_u=False, wrap_v=False, offset=0, flip=False):
    faces = []
    lu = nu if wrap_u else nu - 1
    lv = nv if wrap_v else nv - 1
    for i in range(lu):
        i2 = (i + 1) % nu
        for j in range(lv):
            j2 = (j + 1) % nv
            f = (offset + i * nv + j,
                 offset + i2 * nv + j,
                 offset + i2 * nv + j2,
                 offset + i * nv + j2)
            faces.append(tuple(reversed(f)) if flip else f)
    return faces


def cleanup(ob, merge=1e-5, uv=True):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=merge * HEIGHT)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    if uv:
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode='OBJECT')
    # normals_make_consistent decides which side is "outside" by ray
    # casting and got it wrong on the bear's ear, whose polar grid winds
    # the other way once its frame goes left-handed on the mirrored side:
    # the whole shell rendered inside-out.  The signed volume of a closed
    # mesh cannot be argued with, so settle it here.
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    inverted = bm.calc_volume(signed=True) < 0.0
    if inverted:
        for f in bm.faces:
            f.normal_flip()
        bm.to_mesh(me)
        me.update()
    bm.free()
    return inverted


def set_custom_normals(ob, pairs, eps=2e-4):
    """Replace tessellation-derived vertex normals with analytic ones.

    Polygon-averaged normals run tens of degrees out wherever a polar
    grid's cell aspect flips.  The surface is never wrong there, only the
    averaging, and the result is a hairline crease no amount of extra
    resolution removes.

    Matching is by rounded position because cleanup() welds vertices and
    reindexes them.  Anything not found keeps Blender's normal.
    """
    def key(c):
        return (round(c.x / eps), round(c.y / eps), round(c.z / eps))

    d = {}
    for (p, n) in pairs:
        d.setdefault(key(p), n)
    me = ob.data
    ns = [d.get(key(v.co), Vector(v.normal)) for v in me.vertices]
    # A mirrored parametrisation (x -> -x for the right-hand limbs) flips
    # the handedness of d/du x d/dv, so the analytic normals come out
    # pointing INTO the shell and the part renders lit from inside.
    # Reasoning about handedness per builder is how that got missed;
    # settling it against the mesh's own normals cannot be got wrong.
    s = sum(n.dot(Vector(v.normal)) for n, v in zip(ns, me.vertices))
    if s < 0.0:
        ns = [-n for n in ns]
    me.normals_split_custom_set_from_vertices(ns)


# ========================================================= MATERIALS

def _set(node, name, value):
    """Set a socket if this Blender build has it; ignore it otherwise."""
    if name in node.inputs:
        node.inputs[name].default_value = value
        return True
    return False


def _nt(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    return mat, nt


def make_vinyl(name, base_hex, shade_hex=None, rough=0.58, spec=0.16,
               grain=520.0, b_grain=0.05, dye=6.0, dye_mix=0.16,
               sss=0.0, sss_radius=0.010, seed=0.0, bump_scale=1.0):
    """Matte soft-vinyl toy.

    NOT the plush felt the bear and the penguin used: this reference is a
    smooth moulded toy with broad soft speculars and no fibre at all.
    Sheen is therefore off - it is the fabric cue, and at any useful
    weight it lights the whole silhouette and turns rounded tips into
    white blobs.  What is left is a very low bump for moulding texture
    and a slow dye drift so large surfaces are not dead flat.

    Specular and subsurface are both LOW, and that is load-bearing.  At
    spec 0.34 with any subsurface at all, the broad white gloss laid over
    a bright albedo cost the orange half its saturation: a thigh that
    should render #B16839 came back #DDB093, a pale peach.  It survived
    three passes of colour "correction" because a class-median check
    could not see it - the washed-out orange had crossed the b/r line
    into the CREAM class, so both classes reported themselves healthy.
    Sample named points on the model, not class statistics.

    All noise is OBJECT space: a UV-space texture seams at every
    smart_project island and moires against the pixel grid.
    """
    if shade_hex is None:
        shade_hex = base_hex
    mat, nt = _nt(name)
    N = nt.nodes.new
    out = N('ShaderNodeOutputMaterial')
    out.location = (700, 0)
    bsdf = N('ShaderNodeBsdfPrincipled')
    bsdf.location = (420, 0)
    tc = N('ShaderNodeTexCoord')
    tc.location = (-1100, 0)

    def noise(loc, scale, detail, w):
        n = N('ShaderNodeTexNoise')
        n.location = loc
        n.noise_dimensions = '4D'
        _set(n, 'Scale', scale)
        _set(n, 'Detail', detail)
        _set(n, 'Roughness', 0.5)
        _set(n, 'W', w)
        nt.links.new(tc.outputs['Object'], n.inputs['Vector'])
        return n

    ng = noise((-800, 220), grain, 3.0, seed)
    nd = noise((-800, -180), dye, 3.0, seed + 7.0)

    # Distance is in SCENE units and the toy is 2.0 tall.  On the penguin
    # a Distance of 0.0016 moved the normal by 0.08% of the model and no
    # amount of Strength brought the grain back: Strength sets how much
    # of the height map is used, Distance sets whether there is anything
    # there to use.
    bmp = N('ShaderNodeBump')
    bmp.location = (-160, 120)
    bmp.inputs['Strength'].default_value = b_grain
    bmp.inputs['Distance'].default_value = 0.0060 * bump_scale
    nt.links.new(ng.outputs['Fac'], bmp.inputs['Height'])
    nt.links.new(bmp.outputs['Normal'], bsdf.inputs['Normal'])

    cr = N('ShaderNodeValToRGB')
    cr.location = (-520, -180)
    cr.color_ramp.elements[0].position = 0.34
    cr.color_ramp.elements[1].position = 0.68
    c0 = mix_hex(base_hex, shade_hex, dye_mix)
    c1 = srgb(base_hex)
    cr.color_ramp.elements[0].color = (c0[0], c0[1], c0[2], 1.0)
    cr.color_ramp.elements[1].color = (c1[0], c1[1], c1[2], 1.0)
    nt.links.new(nd.outputs['Fac'], cr.inputs['Fac'])
    nt.links.new(cr.outputs['Color'], bsdf.inputs['Base Color'])

    _set(bsdf, 'Metallic', 0.0)
    _set(bsdf, 'Roughness', rough)
    _set(bsdf, 'Specular IOR Level', spec)
    _set(bsdf, 'Sheen Weight', 0.0)
    if sss > 0.0:
        _set(bsdf, 'Subsurface Weight', sss)
        _set(bsdf, 'Subsurface Radius',
             (sss_radius, sss_radius * 0.90, sss_radius * 0.82))
        _set(bsdf, 'Subsurface Scale', 1.0)
    nt.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    base = srgb(base_hex)
    mat.diffuse_color = (base[0], base[1], base[2], 1.0)
    mat.roughness = rough
    return mat


def make_solid(name, base_hex, rough=0.45, spec=0.35):
    """Moulded resin part - the button eyes, the nose."""
    mat, nt = _nt(name)
    N = nt.nodes.new
    out = N('ShaderNodeOutputMaterial')
    out.location = (400, 0)
    bsdf = N('ShaderNodeBsdfPrincipled')
    bsdf.location = (150, 0)
    base = srgb(base_hex)
    bsdf.inputs['Base Color'].default_value = (base[0], base[1], base[2], 1.0)
    _set(bsdf, 'Roughness', rough)
    _set(bsdf, 'Metallic', 0.0)
    _set(bsdf, 'Specular IOR Level', spec)
    _set(bsdf, 'Sheen Weight', 0.0)
    nt.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mat.diffuse_color = (base[0], base[1], base[2], 1.0)
    mat.roughness = rough
    return mat


# ====================================================== SURFACE UTILS

def lathe_point(th, z, RX, K, DY=None, DX=None, wob=None):
    """Ellipse cross section about Z."""
    # A profile that reaches zero at a pole is a place a Catmull-Rom can
    # undershoot, and a NEGATIVE radius turns the ring inside out - it
    # folds the surface into a crater around the pole instead of closing
    # it.  Resolution is the real fix (see Curve1D's n); this is the
    # guard that makes the failure impossible.
    rx = max(RX(z), 0.0)
    ry = rx * K(z)
    p = Vector((rx * sin(th) + (DX(z) if DX else 0.0),
                -ry * cos(th) + (DY(z) if DY else 0.0), z))
    if wob and rx > 1e-6:
        n = Vector((sin(th) / max(rx, 1e-6), -cos(th) / max(ry, 1e-6), 0.0))
        if n.length > 1e-9:
            p = p + n.normalized() * wob(p)
    return p


def arc_samples(RX, z0, z1, n, m=1600):
    """Heights spaced evenly along the PROFILE, not along z.

    A lathe whose radius closes at a pole has a horizontal tangent
    there - dr/dz runs away - so uniform z sampling always ends with one
    ring of finite radius jumping straight to the pole.  On the fox's
    crown that was a ring of radius 0.036 closing over 0.002 of height:
    a 19:1 cone, which renders as a flat disc with a hard rim sitting on
    top of the skull.  No amount of extra rings fixes it, because they
    are all spent down the straight part of the profile.
    """
    zs = [z0 + (z1 - z0) * i / m for i in range(m + 1)]
    s, prev = [0.0], RX(zs[0])
    for i in range(1, m + 1):
        r = RX(zs[i])
        dz = zs[i] - zs[i - 1]
        s.append(s[-1] + sqrt(dz * dz + (r - prev) ** 2))
        prev = r
    total = max(s[-1], 1e-12)
    out, j = [], 0
    for i in range(n):
        t = total * i / (n - 1)
        while j < m - 1 and s[j + 1] < t:
            j += 1
        seg = s[j + 1] - s[j]
        f = 0.0 if seg < 1e-12 else (t - s[j]) / seg
        out.append(zs[j] + (zs[j + 1] - zs[j]) * f)
    out[0], out[-1] = z0, z1
    return out


def boundary_lut(loop, na):
    """Radius per angle bin around a closed outline's centroid.

    Built by WALKING each segment into the bins it spans, never by
    sorting the points by angle: a spline through hand-placed control
    points overshoots, so its traversal is not monotone in angle, and
    sorting silently folds the outline back on itself - on the penguin
    that printed as a bite out of the cream panel.

    `loop` is a closed list of (s, z) in a locally isotropic surface
    coordinate: s is theta scaled by a nominal radius, so the polar grid
    laid inside this LUT has roughly square cells.
    """
    cx = sum(p[0] for p in loop) / len(loop)
    cy = sum(p[1] for p in loop) / len(loop)
    r = [None] * na
    step = 2.0 * pi / na

    def put(a, rad):
        i = int(round(a / step)) % na
        if r[i] is None or rad > r[i]:
            r[i] = rad

    n = len(loop)
    for k in range(n):
        x0, y0 = loop[k][0] - cx, loop[k][1] - cy
        x1, y1 = loop[(k + 1) % n][0] - cx, loop[(k + 1) % n][1] - cy
        a0, a1 = atan2(y0, x0), atan2(y1, x1)
        d = (a1 - a0 + pi) % (2.0 * pi) - pi          # short way round
        m = max(2, int(abs(d) / step) + 2)
        for q in range(m + 1):
            t = q / m
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t
            put(atan2(y, x), sqrt(x * x + y * y))
    # fill any bin no segment happened to land in
    for i in range(na):
        if r[i] is None:
            lo = hi = i
            while r[lo] is None:
                lo = (lo - 1) % na
            while r[hi] is None:
                hi = (hi + 1) % na
            f = ((i - lo) % na) / max(((hi - lo) % na), 1)
            r[i] = r[lo] * (1 - f) + r[hi] * f
    return (cx, cy), r


def build_panel(name, pt, nrm, loop, mat, coll, s_scale,
                out=0.0035, rim=0.0045, na=128, nr=26, name_uv=True):
    """A marking as its own shell: the base surface pushed out inside a
    closed outline, and the same disc pushed IN behind it, joined at the
    boundary.  The visible edge is then the outline exactly, at any mesh
    resolution.

    Assigning the colour per FACE instead is what the first version did,
    and on any boundary that crosses the rings diagonally - the bib, the
    face mask, the inner ear - it staircases: the edge can only ever run
    along cell walls.
    """
    (cs, cz), lut = boundary_lut(loop, na)
    verts, pairs, faces = [], [], []
    ring = []
    for side, off in ((0, out), (1, -rim)):
        base = len(verts)
        for i in range(na):
            a = 2.0 * pi * i / na
            for j in range(nr):
                f = (j / (nr - 1)) ** 0.86       # bunch samples outward,
                s = cs + lut[i] * cos(a) * f     # where a polar grid is
                z = cz + lut[i] * sin(a) * f     # coarsest
                th = s / s_scale
                p = pt(th, z)
                n = nrm(th, z)
                verts.append(p + n * off)
                pairs.append(((p + n * off) * HEIGHT, n if side == 0 else -n))
        # pole: exactly ONE position, or the surface tears open there
        pole = len(verts)
        p = pt(cs / s_scale, cz)
        n = nrm(cs / s_scale, cz)
        verts.append(p + n * off)
        pairs.append(((p + n * off) * HEIGHT, n if side == 0 else -n))
        for i in range(na):
            i2 = (i + 1) % na
            for j in range(nr - 1):
                q = (base + i * nr + j, base + i2 * nr + j,
                     base + i2 * nr + j + 1, base + i * nr + j + 1)
                faces.append(q if side == 0 else tuple(reversed(q)))
            q = (pole, base + i2 * nr, base + i * nr)
            faces.append(q if side == 0 else tuple(reversed(q)))
        ring.append(base)
    a0, b0 = ring
    for i in range(na):
        i2 = (i + 1) % na
        faces.append((a0 + i * nr + nr - 1, a0 + i2 * nr + nr - 1,
                      b0 + i2 * nr + nr - 1, b0 + i * nr + nr - 1))
    ob = new_mesh(name, verts, faces, [mat], coll)
    cleanup(ob)
    set_custom_normals(ob, pairs)
    return ob


def build_band_panel(name, pt, nrm, z0, z1, lo, hi, mat, coll,
                     out=0.0018, rim=0.0022, nz=90, nt=44, taper=0.045):
    """A marking bounded by two theta limits per height.

    Better conditioned than a polar patch whenever the outline is
    single-peaked in height, which the bib, the muzzle mask, the cheek
    ruff and the inner ear all are: the grid runs along the marking
    instead of radiating from a centre, so it has no coarse mid-radius
    band and no angle-sorting to get wrong.

    The cross section at each height is a closed loop - out across the
    front, back in behind - so the panel is a solid whose visible edge is
    exactly `lo`/`hi`.  The offset tapers to zero over the last `taper`
    of the height at each end, which both closes those poles to a single
    point and gives the marking the soft-ended look the reference has.

    KEEP `out` AND `rim` TINY.  Together they are the height of a cliff
    at the marking's edge, and that cliff catches its own shading and
    its own occlusion: at 0.0035/0.0045 the bib printed a dark outline
    down both sides of the torso that read as a moulding seam.  The
    reference marking is PAINT - zero relief - so the offset exists only
    to stop the panel z-fighting the shell it rides on, and wants to be
    just clear of the wobble amplitude, nothing more.
    """
    verts, pairs, faces = [], [], []
    nk = 2 * nt
    for iz in range(nz):
        t = iz / (nz - 1)
        z = z0 + (z1 - z0) * t
        # FLOORED at 0.55.  Tapering the offset all the way to zero
        # was fine while the shell underneath was a clean lathe - both
        # meshes agreed to the last decimal there.  Once the shell is
        # welded the two grids differ by their own chord sagitta, and a
        # marking sitting at zero offset interleaves with the shell and
        # tears into notches at exactly its two ends.  The panel still
        # closes to a point, because lo and hi converge on their own.
        k = 0.55 + 0.45 * (smoothstep(0.0, taper, t)
                           * (1.0 - smoothstep(1.0 - taper, 1.0, t)))
        a, b = lo(z), hi(z)
        for i in range(nk):
            if i < nt:
                f, off = i / (nt - 1), out * k
            else:
                f, off = (nk - 1 - i) / (nt - 1), -rim * k
            th = a + (b - a) * f
            p = pt(th, z)
            n = nrm(th, z)
            verts.append(p + n * off)
            pairs.append(((p + n * off) * HEIGHT, n if i < nt else -n))
    faces = grid_faces(nz, nk, wrap_v=True)
    ob = new_mesh(name, verts, faces, [mat], coll)
    cleanup(ob)
    set_custom_normals(ob, pairs)
    return ob


def surf_normal(fn, u, v, vlo, vhi, e=2.0e-3):
    """Outward normal of a parametric surface, from the surface itself.

    d/du x d/dv comes out outward for the lathe parametrisation used
    here (x = rx*sin(th), y = -ry*cos(th)): at the front it is -Y, which
    is the direction the toy faces.
    """
    du = fn(u + e, v) - fn(u - e, v)
    dv = fn(u, min(vhi, v + e)) - fn(u, max(vlo, v - e))
    n = du.cross(dv)
    if n.length < 1e-9:
        return Vector((sin(u), -cos(u), 0.0)).normalized()
    return n.normalized()


# =================================================== BLENDED UNION
#
# Shells that merely INTERSECT print a hard crease along the
# intersection curve - the tail leaving the rump, the arm leaving the
# shoulder, the ear leaving the skull.  A moulded toy has none of those:
# it has a fillet everywhere one form runs into another.
#
# So every shell is pushed out onto the smooth-minimum union of the
# parts near it.  Where nothing else is close the union IS the shell's
# own surface and nothing moves; where two surfaces approach within `k`
# they are both pushed onto the same blend, so they coincide there and
# the crease has nowhere to be.  The shells still interpenetrate - that
# is fine, and much cheaper than a boolean - they simply stop
# disagreeing about where the surface is.

def smin(a, b, k):
    """Polynomial smooth minimum.  Exactly min(a, b) once |a-b| >= k."""
    h = 0.5 + 0.5 * (b - a) / k
    h = 0.0 if h < 0.0 else (1.0 if h > 1.0 else h)
    return b + (a - b) * h - k * h * (1.0 - h)


def lathe_field(RX, z0, z1, CU=None, K=None, DY=None, sgn=1.0):
    """Approximate signed distance to a lathe: negative inside.

    Not a true distance - the radial term is divided by the depth ratio
    rather than measured - but it is zero exactly ON the surface and
    grows monotonically away from it, which is all a fillet needs.
    """
    def f(x, y, z):
        zc = z0 if z < z0 else (z1 if z > z1 else z)
        k = K(zc) if K else 1.0
        dx = x - (sgn * CU(zc) if CU else 0.0)
        dy = (y - (DY(zc) if DY else 0.0)) / (k if k > 1e-6 else 1e-6)
        r = RX(zc)
        dr = sqrt(dx * dx + dy * dy) - (r if r > 0.0 else 0.0)
        dz = max(z0 - z, z - z1)
        if dr > 0.0 or dz > 0.0:
            a = dr if dr > 0.0 else 0.0
            b = dz if dz > 0.0 else 0.0
            return sqrt(a * a + b * b)
        return dr if dr > dz else dz
    return f


def tube_field(axis, radius_at, coarse=4):
    """Approximate signed distance to a tube swept along a polyline.

    Nearest axis sample on a coarse stride, then refined on its
    neighbourhood - a full scan per query costs more than the whole
    fillet pass.  A bounding sphere rejects the great majority of points
    before any of that runs.
    """
    n = len(axis)
    c = Vector((0.0, 0.0, 0.0))
    for p in axis:
        c = c + p
    c = c / n
    rmax = max((p - c).length for p in axis)
    rmax += max(radius_at(i / (n - 1.0)) for i in range(n))

    def f(x, y, z):
        p = Vector((x, y, z))
        d0 = (p - c).length
        if d0 > rmax + 0.06:
            return d0 - rmax
        best, bi = 1e18, 0
        for i in range(0, n, coarse):
            d = (p - axis[i]).length_squared
            if d < best:
                best, bi = d, i
        lo = bi - coarse if bi > coarse else 0
        hi = bi + coarse if bi + coarse < n else n - 1
        # Nearest point on the nearest SEGMENT, not the nearest sample.
        # Distance to a set of samples is a union of spheres: it ripples
        # at the sample pitch, and a fillet reads that ripple straight
        # onto the surface - the tail root came out corrugated.
        best, bs = 1e18, 0.0
        for i in range(lo, hi):
            a, b = axis[i], axis[i + 1]
            ab = b - a
            L = ab.length_squared
            t = 0.0 if L < 1e-14 else (p - a).dot(ab) / L
            t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
            d = (p - (a + ab * t)).length_squared
            if d < best:
                best, bs = d, (i + t) / (n - 1.0)
        r = radius_at(bs)
        return sqrt(best) - (r if r > 0.0 else 0.0)
    return f


def union_field(fields, k):
    """smin of several fields.  Used as the OTHER parts' field, never
    including the shell being welded - see weld()."""
    def F(x, y, z):
        v = fields[0](x, y, z)
        for g in fields[1:]:
            v = smin(v, g(x, y, z), k)
        return v
    return F


def weld(p, n, F, k, bias=0.0, width=2.2):
    """Blend a shell into its neighbours by DISPLACEMENT, not projection.

    The previous version solved for the exact smooth-minimum surface
    along each vertex's normal.  That is the right surface and it cannot
    be made to behave: the union is not monotone along a shell's own
    normal, a ray can miss it entirely, and every guard against those
    two facts is a discontinuity that prints.  In order: bisection
    picking different roots for neighbouring vertices (staircase), the
    inside-a-neighbour cut-off (staircase), the no-root fallback
    (shelves), and finally - even after all of those - a comb of teeth
    everywhere the welded and unwelded sets interleaved along a ring.

    So displace instead: t = k * smoothstep(1 - F/2k), a SMOOTH, BOUNDED
    function of the neighbour field alone.  Both shells lift toward each
    other by the same rule, so the junction opens out into a soft valley
    instead of a crease.  It is not a circular fillet and it does not
    need to be - what it is, is continuous everywhere by construction,
    with no root to find and nothing to fall back to.

    The normal is the displaced surface's own: n - grad_s(t), the
    standard displacement-map correction, so shading matches geometry
    exactly rather than describing the surface the solver aimed at.
    """
    # Lift profile.  The EXACT fillet is k*(1 - sqrt(F/k))^2, and it is
    # unusable as written: its slope runs to -infinity at F = 0, so the
    # normal swings wildly right where a shell crosses its neighbour and
    # the markings riding it came out shredded.  (1 - F/k)^3 tracks it
    # closely - 0.125k against 0.086k at half a radius out - with a
    # slope bounded by 3.  What must NOT be used is a smoothstep over
    # the same range: at F = k/2 that is still at 0.84k, which is not a
    # fillet but a general inflation of everything near a neighbour, and
    # it swelled the skull into a collar under the ears.
    fo = F(p.x, p.y, p.z)
    if fo >= k * width:
        return p, n                # nothing else is near: exact
    u = fo / (k * width)
    if u < 0.0:
        u = 0.0                        # inside a neighbour: saturate
    v = 1.0 - u
    lift = k - bias
    e = 2.0e-3
    g = Vector(((F(p.x + e, p.y, p.z) - F(p.x - e, p.y, p.z)) / (2.0 * e),
                (F(p.x, p.y + e, p.z) - F(p.x, p.y - e, p.z)) / (2.0 * e),
                (F(p.x, p.y, p.z + e) - F(p.x, p.y, p.z - e)) / (2.0 * e)))
    gt = g - n * g.dot(n)
    w = 3.0 * lift * v * v / (k * width)
    m = n + gt * (w if w < 1.6 else 1.6)
    return p + n * (lift * v * v * v), (m.normalized()
                                        if m.length > 1e-9 else n)


def welded_surface(pt, nrm, F, k, bias=0.0):
    """(point, normal) functions for a marking panel riding a welded
    shell.  One-entry cache because build_band_panel asks for the point
    and the normal of the same sample back to back, and the weld is the
    expensive half."""
    cache = {}

    def both(th, z):
        key = (th, z)
        v = cache.get(key)
        if v is None:
            v = weld(pt(th, z), nrm(th, z), F, k, bias)
            cache.clear()
            cache[key] = v
        return v

    return (lambda th, z: both(th, z)[0]), (lambda th, z: both(th, z)[1])
