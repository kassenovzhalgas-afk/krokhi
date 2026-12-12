class_name WireRope
extends Node3D
## Мягкий провод (верле): один конец припаян к батарейке, другой лежит на плате,
## едет над головой Искры или припаян к площадке. Сетка трубки пересобирается каждый кадр.

var segments := 30
var length := 24.0
var radius := 0.65
var strip := 1.3              # зачищенный лужёный кончик, мм
var anchor := Vector3.ZERO
var anchor_dir := Vector3(0, 0, -1)   # куда смотрит провод из батарейки
## Куда притянут свободный конец (Vector3) или null — лежит сам.
var end_target: Variant = null
var gravity := 60.0
var board_half := Vector2(20.6, 74.6)

var p: PackedVector3Array = []
var q: PackedVector3Array = []   # прошлые положения
var _prev_render: PackedVector3Array = []
var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _ins_mat: Material
var _core_mat: Material


func setup(start: Vector3, dir: Vector3, free_end: Vector3, len_mm: float, r: float) -> void:
	anchor = start
	anchor_dir = dir.normalized()
	length = len_mm
	radius = r
	p.resize(segments + 1)
	q.resize(segments + 1)
	# начальная форма: плавная дуга нужной длины (квадратичная кривая Безье),
	# потом точки расставляются ровно через длину сегмента — без сжатых звеньев и зигзагов
	var side := Vector3(-(free_end - start).z, 0, (free_end - start).x).normalized()
	var mid := (start + free_end) * 0.5
	# провод выгибается к краю платы, а не к центру (там стоит герой)
	if absf((mid + side).x) < absf(mid.x):
		side = -side
	var ctrl := mid
	var lo := 0.0
	var hi := 60.0
	for _i in 30:
		var k := (lo + hi) * 0.5
		ctrl = mid + side * k
		ctrl.y = 0.0
		if _bezier_len(start, ctrl, free_end) < len_mm:
			lo = k
		else:
			hi = k
	var dense: Array[Vector3] = []
	for i in 400:
		var t := float(i) / 399.0
		var a := start.lerp(ctrl, t).lerp(ctrl.lerp(free_end, t), t)
		a.y = maxf(a.y, r) if t > 0.15 else a.y
		dense.append(a)
	var rest := len_mm / segments
	var acc := 0.0
	var k_seg := 1
	p[0] = start
	for i in range(1, dense.size()):
		acc += dense[i].distance_to(dense[i - 1])
		while k_seg <= segments and acc >= rest * k_seg:
			p[k_seg] = dense[i]
			k_seg += 1
	while k_seg <= segments:
		p[k_seg] = free_end
		k_seg += 1
	for i in segments + 1:
		q[i] = p[i]
	_ins_mat = MaterialLibrary.get_material("pvc_red")
	if _ins_mat is BaseMaterial3D:
		# у самой камеры провод растворяется, чтобы не закрывать героя
		var m := (_ins_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		m.distance_fade_min_distance = 2.0
		m.distance_fade_max_distance = 4.5
		_ins_mat = m
	_core_mat = MaterialLibrary.get_material("solder")
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mi)
	for i in 60:
		_step(1.0 / 60.0)


func _bezier_len(a: Vector3, c: Vector3, b: Vector3) -> float:
	var l := 0.0
	var prev := a
	for i in range(1, 65):
		var t := float(i) / 64.0
		var pnt := a.lerp(c, t).lerp(c.lerp(b, t), t)
		l += pnt.distance_to(prev)
		prev = pnt
	return l


func end_point() -> Vector3:
	return p[segments]


func end_dir() -> Vector3:
	return (p[segments] - p[segments - 1]).normalized()


func _physics_process(delta: float) -> void:
	_step(delta)


func _step(delta: float) -> void:
	var n := segments
	var rest := length / n
	var g := Vector3.DOWN * gravity * delta * delta
	for i in range(1, n + 1):
		var cur := p[i]
		var vel := (cur - q[i]) * 0.97
		# трение о плату
		if cur.y <= radius + 0.05:
			vel.x *= 0.82
			vel.z *= 0.82
		q[i] = cur
		p[i] = cur + vel + g
	for _it in 24:
		p[0] = anchor
		p[1] = p[1].lerp(anchor + anchor_dir * rest, 0.5)
		if end_target is Vector3:
			p[n] = end_target
		for i in n:
			var a := p[i]
			var b := p[i + 1]
			var d := b - a
			var l := d.length()
			if l < 0.0001:
				continue
			var corr := d * ((l - rest) / l) * 0.5
			var wa := 0.0 if i == 0 else 1.0
			var wb := 0.0 if (i + 1 == n and end_target is Vector3) else 1.0
			var s := wa + wb
			if s <= 0.0:
				continue
			p[i] = a + corr * (2.0 * wa / s)
			p[i + 1] = b - corr * (2.0 * wb / s)
		for i in range(1, n - 1):
			var a2 := p[i]
			var b2 := p[i + 2]
			var d2 := b2 - a2
			var l2 := d2.length()
			if l2 < rest * 1.7 and l2 > 0.0001:
				var c2 := d2 * ((l2 - rest * 1.7) / l2) * 0.25
				p[i] = a2 + c2
				if not (i + 2 == n and end_target is Vector3):
					p[i + 2] = b2 - c2
		for i in range(1, n + 1):
			var c := p[i]
			if absf(c.x) < board_half.x and absf(c.z) < board_half.y and c.y < radius:
				c.y = radius
				p[i] = c


func _process(_delta: float) -> void:
	_rebuild()


func _rebuild() -> void:
	_mesh.clear_surfaces()
	var n := segments
	var pts: Array[Vector3] = []
	for i in n + 1:
		pts.append(p[i])
	# длина вдоль провода — для зачищенного конца
	var dist: Array[float] = [0.0]
	for i in range(1, n + 1):
		dist.append(dist[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := dist[n]
	var cut := total - strip
	var ins: Array[Vector3] = []
	var core: Array[Vector3] = []
	for i in n + 1:
		if dist[i] <= cut:
			ins.append(pts[i])
		else:
			if core.is_empty() and i > 0:
				var t := (cut - dist[i - 1]) / maxf(dist[i] - dist[i - 1], 0.0001)
				var mid := pts[i - 1].lerp(pts[i], t)
				ins.append(mid)
				core.append(mid)
			core.append(pts[i])
	_tube(ins, radius, _ins_mat, 14, true)
	if core.size() >= 2:
		_tube(core, radius * 0.55, _core_mat, 10, true)


func _tube(pts: Array[Vector3], r: float, mat: Material, sides: int, cap_end: bool) -> void:
	if pts.size() < 2:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	var tan_prev := (pts[1] - pts[0]).normalized()
	var up := Vector3.UP if absf(tan_prev.y) < 0.9 else Vector3.RIGHT
	var nrm := tan_prev.cross(up).normalized()
	var rings: Array = []
	var normals: Array = []
	for i in pts.size():
		var t: Vector3
		if i == 0:
			t = pts[1] - pts[0]
		elif i == pts.size() - 1:
			t = pts[i] - pts[i - 1]
		else:
			t = (pts[i + 1] - pts[i]).normalized() + (pts[i] - pts[i - 1]).normalized()
		t = t.normalized()
		var axis := tan_prev.cross(t)
		if axis.length() > 0.00001:
			nrm = nrm.rotated(axis.normalized(), tan_prev.angle_to(t))
		nrm = (nrm - t * nrm.dot(t)).normalized()
		var bin := t.cross(nrm)
		tan_prev = t
		var ring: Array[Vector3] = []
		var ns: Array[Vector3] = []
		for j in sides:
			var a := TAU * j / sides
			var dir := nrm * cos(a) + bin * sin(a)
			ring.append(pts[i] + dir * r)
			ns.append(dir)
		rings.append(ring)
		normals.append(ns)
	for i in pts.size() - 1:
		var r0: Array[Vector3] = rings[i]
		var r1: Array[Vector3] = rings[i + 1]
		var n0: Array[Vector3] = normals[i]
		var n1: Array[Vector3] = normals[i + 1]
		for j in sides:
			var j1 := (j + 1) % sides
			_v(n0[j], r0[j]); _v(n1[j], r1[j]); _v(n1[j1], r1[j1])
			_v(n0[j], r0[j]); _v(n1[j1], r1[j1]); _v(n0[j1], r0[j1])
	if cap_end:
		var last: Array[Vector3] = rings[pts.size() - 1]
		var tip := pts[pts.size() - 1] + tan_prev * r * 0.6
		for j in sides:
			var j1 := (j + 1) % sides
			_v(tan_prev, last[j]); _v(tan_prev, tip); _v(tan_prev, last[j1])
	_mesh.surface_end()


func _v(n: Vector3, v: Vector3) -> void:
	_mesh.surface_set_normal(n)
	_mesh.surface_add_vertex(v)
