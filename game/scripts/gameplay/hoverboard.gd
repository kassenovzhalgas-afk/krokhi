class_name Hoverboard
extends Node3D
## Ховерборд крохи в детской (1 = 1 см, кроха ростом 2,3).
## F — вызвать доску и встать на неё / сойти. W A S D — лететь (относительно камеры),
## ПРОБЕЛ — прыжок, SHIFT — турбо. Модель — art/build_hoverboard.py.
##
## Эффекты: лучи магнитного поля из обеих турбин, рябь поля по полу, медные катушки
## крутятся, подсветка снизу и фара вперёд, бегущие огни по канту, ток по дорожкам деки,
## искры-пылинки из-под доски, брызги искр на скорости, ленты-шлейфы с хвоста,
## линии ветра, на турбо — пламя из сопел, ударное кольцо и расширение обзора.
## Появление и уход — голограмма-сканер, спираль искр, вспышка и волна по полу.

signal mounted
signal dismounted

const MODEL := "res://assets/models/hoverboard.glb"
const HOVER := 0.85          ## верх деки над полом
const MAX_SPEED := 34.0      ## пешком кроха бегает 9
const BOOST_SPEED := 56.0
const ACCEL := 40.0
const BOOST_ACCEL := 80.0
const DRAG := 20.0           ## без газа доска катится по инерции
const AIR_CONTROL := 0.35
const JUMP := 14.0
const GRAVITY := 40.0
const TURN := 7.5
const POD_Z := 0.62
const LENS_Y := -0.325
const NOZZLE := Vector3(0.17, 0.0, -1.08)
const TAIL := Vector3(0.266, 0.1, -1.03)
const FOV_BASE := 50.0

const BEAM_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float power = 1.0;
uniform float phase = 0.0;
uniform float width = 1.0;
varying float h;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { h = 0.5 - VERTEX.y; }
void fragment() {
	float nv = abs(dot(NORMAL, VIEW));
	float fres = pow(1.0 - nv, 1.4 * width);
	float bands = pow(0.5 + 0.5 * sin((h * 3.2 - phase) * 6.2832), 3.0);
	float n = noise(vec2(UV.x * 16.0, h * 4.0 - phase * 1.7));
	float top = exp(-h * 1.6);
	float bottom = smoothstep(1.0, 0.78, h);
	float a = (0.3 + 0.9 * fres) * (0.35 + 0.65 * bands) * (0.6 + 0.7 * n) * top * bottom;
	vec3 c = mix(tint.rgb, vec3(1.0), 0.45 * top * bands);
	ALBEDO = c * a * power * 1.4;
}
"

const FIELD_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float power = 1.0;
uniform float phase = 0.0;
uniform float pulse = 0.0;
uniform vec2 drift = vec2(0.0);
uniform float pod = 0.62;
varying vec2 lp;
void vertex() { lp = VERTEX.xz; }
float capsule(vec2 p, float len) { p.y -= clamp(p.y, -len, len); return length(p); }
void fragment() {
	vec2 p = lp;
	// поле сносит назад по ходу движения — кольца вытягиваются в кильватер
	vec2 q = p - drift * clamp(dot(normalize(drift + vec2(0.0001)), p) * 0.5 + 0.5, 0.0, 1.0);
	float d = capsule(q, pod);
	float glowp = exp(-dot(p - vec2(0.0, pod), p - vec2(0.0, pod)) * 11.0)
		+ exp(-dot(p + vec2(0.0, pod), p + vec2(0.0, pod)) * 11.0);
	float rings = pow(0.5 + 0.5 * sin((d * 7.0 - phase) * 6.2832), 5.0);
	float fall = exp(-d * 2.1);
	float ang = atan(p.y, p.x);
	float ticks = 0.7 + 0.3 * sin(ang * 22.0 + phase * 2.0);
	float edge = 1.0 - smoothstep(0.62, 0.98, length(p / vec2(1.6, 2.3)));
	float land = pulse > 0.001 ? exp(-pow((d - pulse * 2.0) * 7.0, 2.0)) * (1.0 - pulse) * 2.5 : 0.0;
	float a = (glowp * 0.85 + rings * fall * 0.7 * ticks + fall * 0.16) * power + land;
	vec3 c = mix(tint.rgb, vec3(1.0), clamp(glowp * 0.45 + land * 0.2, 0.0, 0.7));
	ALBEDO = c * a * edge;
}
"

const LED_SHADER := "
shader_type spatial;
render_mode cull_back;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float energy = 3.0;
uniform float phase = 0.0;
uniform float boost = 0.0;
uniform float fade = 1.0;
void fragment() {
	float x = UV.x;
	float chase = pow(0.5 + 0.5 * sin((x * 14.0 - phase) * 6.2832), 10.0);
	float dots = smoothstep(0.05, 0.25, fract(x * 160.0)) * smoothstep(0.95, 0.75, fract(x * 160.0));
	vec3 c = mix(tint.rgb, vec3(1.0), 0.2 + chase * 0.55);
	ALBEDO = tint.rgb * 0.25;
	ROUGHNESS = 0.25;
	EMISSION = c * energy * (0.55 + 0.45 * dots) * (0.6 + chase * 2.2 + boost * 1.6) * fade;
}
"

const TOP_SHADER := "
shader_type spatial;
uniform vec4 base : source_color = vec4(0.07, 0.05, 0.13, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float phase = 0.0;
uniform float glow = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 m = vec2((UV.x - 0.5) * 0.82, (UV.y - 0.5) * 2.3);
	// мелкая сетка дорожек платы
	vec2 g = m / 0.085;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float r = hash(cell);
	float r2 = hash(cell + 17.3);
	float line = r < 0.42 ? abs(f.y) : (r < 0.84 ? abs(f.x) : abs(f.x - f.y) * 0.7071);
	float trace = (1.0 - smoothstep(0.05, 0.09, line)) * step(0.3, r2);
	float pad = (1.0 - smoothstep(0.16, 0.2, length(f))) * step(0.86, r2);
	float hole = 1.0 - smoothstep(0.05, 0.08, length(f));
	float net = max(trace, pad * (1.0 - hole));
	// две силовые шины вдоль бортов: по ним бежит ток к носу
	float bus = 1.0 - smoothstep(0.006, 0.013, abs(abs(m.x) - 0.29));
	float flow = pow(fract(UV.y * 2.0 + phase), 7.0) + pow(fract(UV.y * 2.0 + phase + 0.5), 7.0) * 0.5;
	float k = max(net * 0.55, bus);
	vec3 copper = vec3(0.78, 0.48, 0.24);
	ALBEDO = mix(base.rgb, copper * 0.4, k * 0.7);
	METALLIC = k * 0.75;
	ROUGHNESS = mix(0.2, 0.32, k);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.08;
	EMISSION = tint.rgb * (net * 0.1 + bus * (0.35 + flow * 3.0)) * glow;
}
"

const HOLO_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float power = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float lines = 0.55 + 0.45 * sin(wp.y * 60.0 - TIME * 18.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.4) * (0.25 + f * 2.2) * lines * power;
}
"

const FLAME_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float power = 0.0;
varying float h;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { h = 0.5 - VERTEX.y; }
void fragment() {
	float nv = abs(dot(NORMAL, VIEW));
	float core = pow(nv, 2.0);
	float n = noise(vec2(UV.x * 9.0, h * 6.0 - TIME * 22.0));
	float len = smoothstep(1.0, 0.15 + n * 0.25, h);
	vec3 c = mix(vec3(1.0, 0.98, 0.9), tint.rgb, smoothstep(0.0, 0.55, h));
	ALBEDO = c * (0.35 + core * 1.6) * len * (0.7 + n * 0.6) * power * 2.0;
}
"

const RING_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float t = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring = exp(-pow((r - t * 0.9) * 10.0, 2.0)) * (1.0 - t);
	float inner = exp(-r * 4.0) * (1.0 - t) * 0.5;
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.45) * (ring * 2.6 + inner);
}
"

## Искра-чёрточка вдоль скорости: стандартный billboard частиц ставит квад
## вертикально на экране, поэтому разворачиваем его сами — ось по скорости
## (particle_flag_align_y), ширина — к камере.
const STREAK_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
uniform vec2 size = vec2(0.03, 0.3);
uniform float energy = 2.0;
varying vec4 col;
void vertex() {
	col = COLOR;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float s = length(axis);
	vec3 ax = s > 0.00001 ? axis / s : vec3(0.0, 1.0, 0.0);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - center);
	vec3 side = cross(ax, to_cam);
	side = length(side) > 0.00001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	vec2 q = UV - 0.5;
	VERTEX = center + side * q.x * size.x * s - ax * q.y * size.y * s;
}
void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float head = 1.0 - UV.y;
	float a = x * x * pow(head, 0.7) * smoothstep(0.0, 0.08, UV.y);
	ALBEDO = col.rgb * col.a * energy * a;
}
"

static var _shaders := {}

var world: OpenWorld
var hero: Hero
var rig: CameraRig
var hud: Hud
var anim: HeroAnimator

var active := false              ## кроха стоит на доске
var busy := false                ## доска появляется / исчезает
var speed := 0.0                 ## текущая скорость по горизонтали

var board: Node3D                ## видимая доска (top_level)
var _model: Node3D
var _meshes: Array[MeshInstance3D] = []
var _coils: Array[Node3D] = []
var _mats := {}
var _tint := Color(1.0, 0.55, 0.28)

var _beams: Array[MeshInstance3D] = []
var _beam_mats: Array[ShaderMaterial] = []
var _field: MeshInstance3D
var _field_mat: ShaderMaterial
var _under: OmniLight3D
var _head: SpotLight3D
var _flames: Array[MeshInstance3D] = []
var _flame_mat: ShaderMaterial
var _holo: ShaderMaterial
var _motes: GPUParticles3D
var _spray: GPUParticles3D
var _wind: GPUParticles3D
var _jets: Array[GPUParticles3D] = []
var _trail_mi: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trails: Array = [[], []]    ## точки лент: [позиция, время, ширина, яркость]

var _vel := Vector3.ZERO
var _yaw := 0.0
var _yaw_rate := 0.0
var _bank := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _boost := 0.0
var _boosting := false
var _phase := 0.0
var _led_phase := 0.0
var _top_phase := 0.0
var _coil_spin := 0.0
var _t := 0.0
var _ground := Vector3.ZERO
var _ground_n := Vector3.UP
var _ground_ok := false
var _height := HOVER
var _pulse := 0.0
var _lift := 0.0                 ## подъём деки над полом при появлении (0…1)
var _scale := 1.0
var _mouse_idle := 0.0
var _zoom_before := -1.0
var _hum: AudioStreamPlayer
var _was_floor := true
var _bump_cd := 0.0
var _boost_cd := 0.0
var _anchor := Vector3.ZERO     ## где стоит доска (после спрыгивания она остаётся на месте)


static func _sh(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	return _shaders[key]


func _exit_tree() -> void:
	if is_instance_valid(_hum):
		_hum.stop()


func setup(w: OpenWorld) -> void:
	world = w
	hero = w.hero
	rig = w.rig
	hud = w.hud
	anim = hero.get_node("Animator") as HeroAnimator
	process_priority = 6
	process_physics_priority = -6
	_build()
	_apply_tint()
	Game.hero_changed.connect(_apply_tint)
	_hum = Sfx.loop_player("hover_hum")
	# Комната временно выходит из дерева на время ремонта, а затем возвращается.
	_hum.reparent(self)
	hero.landed.connect(_on_landed)


# ================================================================== сборка

func _build() -> void:
	board = Node3D.new()
	board.name = "Board"
	board.top_level = true
	board.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(board)
	var packed := load(MODEL) as PackedScene
	_model = packed.instantiate() as Node3D
	board.add_child(_model)
	_make_materials()
	_holo = ShaderMaterial.new()
	_holo.shader = _sh("holo", HOLO_SHADER)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
		mi.layers = OpenWorld.HERO_LAYER
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var key := String(m.resource_name) if m else ""
			if _mats.has(key):
				mi.set_surface_override_material(s, _mats[key])
	for n in ["CoilF", "CoilR"]:
		var c := _model.find_child(n, true, false) as Node3D
		if c:
			_coils.append(c)
	# лучи поля: внешний мягкий и внутренний яркий в каждой турбине
	for z in [POD_Z, -POD_Z]:
		for inner in [false, true]:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.12 if inner else 0.19
			cm.bottom_radius = 0.2 if inner else 0.42
			cm.height = 1.0
			cm.radial_segments = 32
			cm.rings = 4
			cm.cap_top = false
			cm.cap_bottom = false
			var mi := MeshInstance3D.new()
			mi.mesh = cm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sm := ShaderMaterial.new()
			sm.shader = _sh("beam", BEAM_SHADER)
			sm.set_shader_parameter("width", 0.6 if inner else 1.0)
			mi.material_override = sm
			mi.set_meta("z", z)
			mi.set_meta("inner", inner)
			board.add_child(mi)
			_beams.append(mi)
			_beam_mats.append(sm)
	# рябь поля по полу (ставится на пол под доской отдельно от наклонов доски)
	_field = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.2, 4.6)
	_field.mesh = pm
	_field.top_level = true
	_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_field_mat = ShaderMaterial.new()
	_field_mat.shader = _sh("field", FIELD_SHADER)
	_field_mat.set_shader_parameter("pod", POD_Z)
	_field.material_override = _field_mat
	_field.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_field)
	# подсветка пола и ног снизу, фара вперёд
	_under = OmniLight3D.new()
	_under.omni_range = 6.5
	_under.omni_attenuation = 1.4
	_under.shadow_enabled = false
	_under.position = Vector3(0, -0.45, 0)
	board.add_child(_under)
	_head = SpotLight3D.new()
	_head.spot_range = 22.0
	_head.spot_angle = 26.0
	_head.spot_attenuation = 1.2
	_head.light_energy = 2.2
	_head.light_color = Color(1.0, 0.92, 0.78)
	_head.shadow_enabled = false
	_head.position = Vector3(0, 0.05, 1.15)
	_head.rotation = Vector3(deg_to_rad(-14), PI, 0)
	board.add_child(_head)
	# пламя турбо из сопел
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = _sh("flame", FLAME_SHADER)
	for sx in [-1.0, 1.0]:
		var fm := CylinderMesh.new()
		fm.top_radius = 0.058
		fm.bottom_radius = 0.0
		fm.height = 1.0
		fm.radial_segments = 16
		fm.rings = 6
		fm.cap_top = false
		fm.cap_bottom = false
		var f := MeshInstance3D.new()
		f.mesh = fm
		f.material_override = _flame_mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.set_meta("x", sx)
		board.add_child(f)
		_flames.append(f)
		var jet := _particles(28, 0.26, 0.05, 0.55, true)
		jet.position = Vector3(NOZZLE.x * sx, NOZZLE.y, NOZZLE.z)
		var jm := jet.process_material as ParticleProcessMaterial
		jm.direction = Vector3(0, 0.1, -1)
		jm.spread = 7.0
		jm.initial_velocity_min = 9.0
		jm.initial_velocity_max = 15.0
		jm.gravity = Vector3.ZERO
		jm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		jm.emission_sphere_radius = 0.03
		board.add_child(jet)
		_jets.append(jet)
	# искорки поля: поднимаются из-под доски и остаются позади на ходу
	_motes = _particles(56, 1.1, 0.035, 0.08, false)
	var mm := _motes.process_material as ParticleProcessMaterial
	mm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mm.emission_box_extents = Vector3(0.35, 0.05, 0.95)
	mm.direction = Vector3(0, 1, 0)
	mm.spread = 70.0
	mm.initial_velocity_min = 0.3
	mm.initial_velocity_max = 1.4
	mm.gravity = Vector3(0, 0.6, 0)
	mm.damping_min = 1.0
	mm.damping_max = 2.0
	mm.radial_velocity_min = 0.4
	mm.radial_velocity_max = 1.2
	_motes.position = Vector3(0, -HOVER + 0.15, 0)
	board.add_child(_motes)
	# брызги искр из-под турбин на скорости
	_spray = _particles(70, 0.45, 0.03, 0.32, true)
	var sp := _spray.process_material as ParticleProcessMaterial
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(0.35, 0.02, 0.5)
	sp.direction = Vector3(0, 0.55, -1)
	sp.spread = 38.0
	sp.initial_velocity_min = 3.0
	sp.initial_velocity_max = 8.0
	sp.gravity = Vector3(0, -14, 0)
	sp.damping_min = 0.5
	sp.damping_max = 1.5
	_spray.position = Vector3(0, -HOVER + 0.08, -0.3)
	_spray.amount_ratio = 0.0
	board.add_child(_spray)
	# линии ветра вокруг крохи на большой скорости (летят в системе доски)
	_wind = _particles(30, 0.3, 0.014, 1.1, true)
	_wind.local_coords = true
	var wm := _wind.process_material as ParticleProcessMaterial
	wm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wm.emission_box_extents = Vector3(1.8, 1.3, 0.6)
	wm.direction = Vector3(0, 0, -1)
	wm.spread = 0.0
	wm.initial_velocity_min = 30.0
	wm.initial_velocity_max = 44.0
	wm.gravity = Vector3.ZERO
	wm.damping_min = 0.0
	wm.damping_max = 0.0
	wm.tangential_accel_min = 0.0
	wm.tangential_accel_max = 0.0
	((_wind.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("energy", 0.7)
	_wind.position = Vector3(0, 1.3, 3.2)
	_wind.amount_ratio = 0.0
	board.add_child(_wind)
	# ленты-шлейфы с задних огней
	_trail_mesh = ImmediateMesh.new()
	_trail_mi = MeshInstance3D.new()
	_trail_mi.mesh = _trail_mesh
	_trail_mi.top_level = true
	_trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_trail_mi.extra_cull_margin = 400.0
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.vertex_color_use_as_albedo = true
	tm.albedo_texture = _strip_texture()
	tm.disable_receive_shadows = true
	_trail_mi.material_override = tm
	add_child(_trail_mi)
	board.visible = false
	_field.visible = false
	_set_fx(false)


## Мягкая полоса поперёк ленты: ярче в середине, гаснет к краям.
func _strip_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.5, 0.65, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 4
	return t


func _particles(amount: int, life: float, s0: float, s1: float, streak: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-12, -6, -12), Vector3(24, 14, 24))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = OpenWorld.HERO_LAYER
	var m := ParticleProcessMaterial.new()
	m.scale_min = 1.0
	m.scale_max = 1.6
	m.particle_flag_align_y = streak
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.3))
	sc.add_point(Vector2(0.2, 1.0))
	sc.add_point(Vector2(1, 0))
	var sct := CurveTexture.new()
	sct.curve = sc
	m.scale_curve = sct
	m.color_ramp = _ramp()
	p.process_material = m
	var q := QuadMesh.new()
	if streak:
		q.size = Vector2(1, 1)
		var sm := ShaderMaterial.new()
		sm.shader = _sh("streak", STREAK_SHADER)
		sm.set_shader_parameter("size", Vector2(s0, s1))
		q.material = sm
	else:
		q.size = Vector2(s1, s1)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.vertex_color_use_as_albedo = true
		qm.albedo_color = Color(2.0, 2.0, 2.0, 1.0)
		qm.albedo_texture = Fx.soft_texture()
		q.material = qm
	p.draw_pass_1 = q
	return p


## Брызги искр (появление, уход, удар, приземление).
func _burst(at: Vector3, amount: int, spd: float, up := 0.7) -> void:
	var p := _particles(amount, 0.55, 0.035, 0.42, true)
	p.one_shot = true
	p.explosiveness = 0.95
	var m := p.process_material as ParticleProcessMaterial
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.25
	m.direction = Vector3(0, up, 0) if up > 0.0 else Vector3(0, 1, 0)
	m.spread = 80.0
	m.initial_velocity_min = spd * 0.4
	m.initial_velocity_max = spd
	m.gravity = Vector3(0, -16, 0)
	m.damping_min = 1.0
	m.damping_max = 3.0
	world.room.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.2, false).timeout.connect(p.queue_free)


func _ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(_tint, 0.9), Color(_tint, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	return gt


func _std(c: Color, rough: float, metal := 0.0, emit := 0.0, emit_col := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.6
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit
	return m


func _make_materials() -> void:
	var top := ShaderMaterial.new()
	top.shader = _sh("top", TOP_SHADER)
	var led := ShaderMaterial.new()
	led.shader = _sh("led", LED_SHADER)
	var rim := _std(Color(0.5, 0.2, 0.1), 0.22, 0.35)
	rim.clearcoat_enabled = true
	rim.clearcoat = 1.0
	rim.clearcoat_roughness = 0.1
	var batt := _std(Color(0.9, 0.4, 0.1), 0.3)
	batt.clearcoat_enabled = true
	batt.clearcoat = 0.8
	_mats = {
		"hb_top": top,
		"hb_led": led,
		"hb_rim": rim,
		"hb_bottom": _std(Color(0.045, 0.045, 0.06), 0.45, 0.2),
		"hb_grip": _std(Color(0.05, 0.045, 0.065), 0.95),
		"hb_core": _std(Color(0.4, 0.9, 1.0), 0.1, 0.0, 4.0, Color(0.4, 0.9, 1.0)),
		"hb_metal": _std(Color(0.16, 0.16, 0.2), 0.32, 0.85),
		"hb_chrome": _std(Color(0.86, 0.86, 0.9), 0.12, 1.0),
		"hb_copper": _std(Color(0.95, 0.52, 0.26), 0.26, 1.0, 0.0),
		"hb_emit": _std(Color(0.6, 0.9, 1.0), 0.2, 0.0, 7.0, Color(0.6, 0.9, 1.0)),
		"hb_batt": batt,
		"hb_batt_band": _std(Color(0.03, 0.03, 0.04), 0.4),
		"hb_head": _std(Color(1.0, 0.95, 0.85), 0.1, 0.0, 9.0, Color(1.0, 0.94, 0.8)),
		"hb_tail": _std(Color(1.0, 0.2, 0.25), 0.1, 0.0, 7.0, Color(1.0, 0.15, 0.2)),
	}
	var copper: StandardMaterial3D = _mats["hb_copper"]
	copper.emission_enabled = true
	copper.emission_energy_multiplier = 0.0


## Цвет доски — цвет выбранного крохи (Искра — огонь, Стелла — роза, Вольт — лёд).
func _apply_tint() -> void:
	_tint = UiKit.hero_tint()
	var deep := _tint.darkened(0.45)
	for key in ["hb_top", "hb_led"]:
		(_mats[key] as ShaderMaterial).set_shader_parameter("tint", _tint)
	(_mats["hb_rim"] as StandardMaterial3D).albedo_color = deep
	(_mats["hb_batt"] as StandardMaterial3D).albedo_color = _tint.lerp(Color(1, 0.85, 0.3), 0.25)
	(_mats["hb_core"] as StandardMaterial3D).emission = _tint.lerp(Color.WHITE, 0.35)
	(_mats["hb_core"] as StandardMaterial3D).albedo_color = _tint.lerp(Color.WHITE, 0.5)
	(_mats["hb_emit"] as StandardMaterial3D).emission = _tint.lerp(Color.WHITE, 0.45)
	(_mats["hb_copper"] as StandardMaterial3D).emission = _tint
	for sm in _beam_mats:
		sm.set_shader_parameter("tint", _tint)
	_field_mat.set_shader_parameter("tint", _tint)
	_flame_mat.set_shader_parameter("tint", _tint)
	_holo.set_shader_parameter("tint", _tint)
	_under.light_color = _tint.lerp(Color.WHITE, 0.2)
	var all: Array = [_motes, _spray, _wind]
	all.append_array(_jets)
	for p: GPUParticles3D in all:
		(p.process_material as ParticleProcessMaterial).color_ramp = _ramp()


func _set_fx(on: bool) -> void:
	_motes.emitting = on
	_spray.emitting = on
	_wind.emitting = on
	for j in _jets:
		j.emitting = false
	_under.visible = on
	_head.visible = on
	for f in _flames:
		f.visible = false


# ================================================================== можно ли сейчас

func can_toggle() -> bool:
	if busy or not world.active or world.busy:
		return false
	if world.map.is_open or world.stars.is_open or world.main.menu.is_open() or rig.is_cutscene():
		return false
	if world.attractions.ride != "" or hero.riding or hero.carried != null:
		return false
	if not active and (hero.driving or not hero.is_on_floor()):
		return false
	return hero.input_enabled or active


# ================================================================== встать / сойти

func mount() -> void:
	if active or busy:
		return
	busy = true
	active = true
	_yaw = hero.facing_yaw
	_vel = Vector3(hero.velocity.x, 0.0, hero.velocity.z)
	_bank = 0.0
	_pitch = 0.0
	_pitch_v = 0.0
	_boost = 0.0
	_trails = [[], []]
	hero.driving = true
	hero.drive_velocity = _vel
	hero.ride_pose = "board"
	hero.board_lean = 0.0
	hero.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	_probe_ground()
	board.visible = true
	_field.visible = true
	_set_fx(true)
	_zoom_before = rig._zoom_target
	rig._zoom_target = maxf(rig._zoom_target, 10.0)
	_mouse_idle = 0.0
	# голограмма: доска собирается из света под ногами
	for mi in _meshes:
		mi.material_overlay = _holo
	_holo.set_shader_parameter("power", 1.6)
	_lift = 0.0
	_scale = 0.05
	_was_boost = false
	_boost_cd = 0.0
	Sfx.play("hover_on", -4.0)
	_hum.volume_db = -40.0
	_hum.pitch_scale = 0.6
	_hum.play()
	_burst_ring(0.75)
	_spiral(_ground + Vector3.UP * 0.2)
	Fx.flash(world.room, hero.global_position + Vector3.UP * 0.8, _tint, 5.0, 12.0, 0.5)
	rig.shake(0.06, 0.2)
	var tw := create_tween()
	tw.tween_method(func(k: float): _scale = k, 0.05, 1.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(k: float): _lift = k, 0.0, 1.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.08)
	tw.parallel().tween_method(func(k: float): _holo.set_shader_parameter("power", k), 1.6, 0.0, 0.9).set_delay(0.15)
	anim.express("laugh", 1.4)
	await tw.finished
	for mi in _meshes:
		mi.material_overlay = null
	busy = false
	hud.set_riding(true)
	mounted.emit()


## fast — сразу на пол (перед «E»-действием, телепортом, катсценой).
func dismount(fast := false) -> void:
	if not active:
		return
	if busy and not fast:
		return
	active = false
	busy = true
	var keep := Vector3(_vel.x, 0.0, _vel.z) * (0.0 if fast else 0.25)
	hero.driving = false
	hero.drive_velocity = Vector3.ZERO
	hero.drive_jump = 0.0
	hero.drive_gravity = 0.0
	hero.ride_pose = ""
	hero.board_lean = 0.0
	hero.velocity = keep + (Vector3.ZERO if fast else Vector3.UP * 7.0)
	hero.facing_yaw = _yaw
	hero.visual.transform = Transform3D(Basis(Vector3.UP, _yaw), Vector3(0, _height * _lift if not fast else 0.0, 0))
	if fast:
		hero.visual.position = Vector3.ZERO
	else:
		var vt := create_tween()
		vt.tween_property(hero.visual, "position", Vector3.ZERO, 0.22).set_trans(Tween.TRANS_SINE)
	if _zoom_before > 0.0:
		rig._zoom_target = _zoom_before
	hud.set_riding(false)
	var release := create_tween()
	release.tween_property(_hum, "volume_db", -60.0, 0.14)
	release.tween_callback(_hum.stop)
	Sfx.play("hover_off", -10.0 if fast else -5.0)
	_set_fx(false)
	_spray.emitting = false
	var at := board.global_position
	_burst(at, 40, 6.0)
	_burst_ring(0.6)
	for mi in _meshes:
		mi.material_overlay = _holo
	var tw := create_tween()
	tw.tween_method(func(k: float): _holo.set_shader_parameter("power", k), 0.0, 2.0, 0.18)
	tw.parallel().tween_method(func(k: float): _scale = k, 1.0, 0.02, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN).set_delay(0.08)
	var fov_tw := create_tween()
	fov_tw.tween_property(rig.camera, "fov", FOV_BASE, 0.4)
	await tw.finished
	for mi in _meshes:
		mi.material_overlay = null
	board.visible = false
	_field.visible = false
	_trails = [[], []]
	_trail_mesh.clear_surfaces()
	busy = false
	dismounted.emit()


# ================================================================== физика полёта

func _physics_process(delta: float) -> void:
	_bump_cd -= delta
	_boost_cd -= delta
	if not is_inside_tree():
		return
	if not active:
		return
	if not hero.driving or not world.active:   # доску забрал кто-то другой или мир выключен (меню, устройство)
		dismount(true)
		return
	_probe_ground()
	var on_floor := hero.is_on_floor()
	var allow := hero.input_enabled and not busy and not world.busy and not world.map.is_open
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if allow else Vector2.ZERO
	var dir := Basis(Vector3.UP, rig.yaw) * Vector3(inp.x, 0.0, inp.y)
	_boosting = allow and Input.is_action_pressed("boost") and dir.length() > 0.2
	# стена: скорость берём настоящую (скольжение вдоль стены), сильный удар — искры и тряска
	var real := hero.get_real_velocity()
	real.y = 0.0
	if hero.is_on_wall() and _vel.length() > 2.0:
		var lost := _vel.length() - real.length()
		if lost > 12.0 and _bump_cd <= 0.0:
			_bump(lost)
		_vel = real
	var top := BOOST_SPEED if _boosting else MAX_SPEED
	var target := dir * top
	var a := DRAG
	if dir.length_squared() > 0.01:
		a = BOOST_ACCEL if _boosting else ACCEL
		if _vel.dot(target) < 0.0:
			a *= 1.6                 # разворот резче, чем разгон
	if not on_floor:
		a *= AIR_CONTROL
	var before := _vel
	_vel = _vel.move_toward(target, a * delta)
	speed = _vel.length()
	hero.drive_velocity = _vel
	hero.drive_gravity = GRAVITY
	if allow and Input.is_action_just_pressed("jump") and on_floor:
		hero.drive_jump = JUMP
		_pitch_v += 5.5                         # олли: нос вверх
		Sfx.play("hover_jump", -8.0, 0.025)
		_burst_ring(0.45)
	# куда смотрит доска: по скорости, а на месте — по вводу
	var want := _yaw
	if speed > 1.5:
		want = atan2(_vel.x, _vel.z)
	elif dir.length_squared() > 0.04:
		want = atan2(dir.x, dir.z)
	var prev := _yaw
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-TURN * delta))
	_yaw_rate = lerpf(_yaw_rate, wrapf(_yaw - prev, -PI, PI) / maxf(delta, 0.0001), 1.0 - exp(-10.0 * delta))
	hero.facing_yaw = _yaw
	# крен в поворот и наклон от разгона — пружиной
	var k := clampf(speed / MAX_SPEED, 0.0, 1.4)
	var bank_goal := clampf(-_yaw_rate * 0.16 * k, -0.42, 0.42)
	_bank = lerpf(_bank, bank_goal, 1.0 - exp(-6.0 * delta))
	var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var acc := (_vel - before).dot(fwd) / maxf(delta, 0.0001)
	var pitch_goal := clampf(acc * 0.004, -0.12, 0.14)
	if not on_floor:
		pitch_goal = clampf(hero.velocity.y * 0.018, -0.25, 0.22)
	_pitch_v += ((pitch_goal - _pitch) * 90.0 - _pitch_v * 11.0) * delta
	_pitch += _pitch_v * delta
	_boost = move_toward(_boost, 1.0 if _boosting else 0.0, delta * (4.0 if _boosting else 2.5))
	hero.board_lean = clampf(k * 0.45 + _boost * 0.55, 0.0, 1.0)
	if _boosting and not _was_boost:
		_boost_start()
	_was_boost = _boosting
	_was_floor = on_floor


var _was_boost := false


func _probe_ground() -> void:
	var from := hero.global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 5, [hero.get_rid()])
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	_ground_ok = not r.is_empty()
	if _ground_ok:
		_ground = r["position"]
		_ground_n = (r["normal"] as Vector3).normalized()
	else:
		_ground = hero.global_position + Vector3.DOWN * 8.0
		_ground_n = Vector3.UP


func _on_landed(impact: float) -> void:
	if not active:
		return
	if impact > 6.0:
		_pulse = 0.001
		rig.shake(clampf(impact * 0.006, 0.03, 0.14), 0.22)
		_burst(_ground + Vector3.UP * 0.15, int(clampf(impact * 1.5, 10, 40)), 5.0, 0.4)
		Sfx.play("land" + hero.step_surface(), clampf(-18.0 + impact * 0.5, -18.0, -6.0), 0.04, 0.8)
		_pitch_v -= impact * 0.12


func _bump(lost: float) -> void:
	_bump_cd = 0.35
	var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
	Sfx.play("toy_bump", clampf(-13.0 + lost * 0.21, -11.0, -4.0), 0.035)
	Sfx.play("zap", -14.0, 0.1)
	rig.shake(clampf(lost * 0.01, 0.1, 0.35), 0.25)
	_burst(hero.global_position + fwd * 1.3 + Vector3.UP * 0.9, 34, 8.0, 0.3)
	anim.express("surprised", 0.8)
	_pitch_v -= 3.0


func _boost_start() -> void:
	if _boost_cd <= 0.0:
		_boost_cd = 0.43
		Sfx.play("hover_boost", -6.0, 0.025)
	rig.shake(0.08, 0.3)
	var ring := MeshInstance3D.new()
	var pm := QuadMesh.new()
	pm.size = Vector2(1, 1)
	ring.mesh = pm
	var rm := ShaderMaterial.new()
	rm.shader = _sh("ring", RING_SHADER)
	rm.set_shader_parameter("tint", _tint)
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.room.add_child(ring)
	var b := board.global_basis.orthonormalized()
	ring.global_transform = Transform3D(b, board.global_position + b * Vector3(0, -0.1, -1.4))
	var tw := ring.create_tween()
	tw.tween_method(func(x: float):
		rm.set_shader_parameter("t", x)
		ring.scale = Vector3.ONE * (0.6 + x * 3.8), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ring.queue_free)


## Волна по полу (появление, прыжок, уход): кольцо в шейдере поля.
func _burst_ring(strength := 1.0) -> void:
	_pulse = 0.001
	var tw := create_tween()
	tw.tween_method(func(x: float): _pulse = x, 0.001, 1.0, 0.55 * strength + 0.25).set_ease(Tween.EASE_OUT)


## Спираль искр, из которой собирается доска.
func _spiral(at: Vector3) -> void:
	var p := _particles(60, 0.7, 0.035, 0.36, true)
	p.one_shot = true
	p.explosiveness = 0.85
	var m := p.process_material as ParticleProcessMaterial
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_radius = 1.3
	m.emission_ring_inner_radius = 0.9
	m.emission_ring_height = 0.1
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = 2.5
	m.initial_velocity_max = 5.0
	m.radial_velocity_min = -3.0
	m.radial_velocity_max = -1.5
	m.tangential_accel_min = 14.0
	m.tangential_accel_max = 20.0
	m.gravity = Vector3(0, -2.0, 0)
	m.damping_min = 1.0
	m.damping_max = 2.0
	world.room.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.6, false).timeout.connect(p.queue_free)


# ================================================================== картинка

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_idle = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("board") and not event.is_echo() and can_toggle():
		if active:
			dismount()
		else:
			mount()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	_mouse_idle += delta
	if not board.visible:
		return
	var k := clampf(speed / MAX_SPEED, 0.0, 1.5) if active else 0.0
	var p := hero.get_global_transform_interpolated().origin
	# покачивание на магнитной подушке: на скорости доска идёт ровнее
	var bob := (sin(_t * 2.4) * 0.045 + sin(_t * 4.1 + 1.0) * 0.018) * (1.0 - clampf(k, 0.0, 1.0) * 0.6)
	_height = HOVER + bob
	var b := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch) * Basis(Vector3.BACK, _bank)
	var lift := _height * _lift
	if active:
		_anchor = p + Vector3.UP * lift
	else:
		b = board.global_basis.orthonormalized()
	board.global_transform = Transform3D(b.scaled(Vector3.ONE * maxf(_scale, 0.01)), _anchor)
	if active:
		hero.visual.transform = Transform3D(b, Vector3.UP * lift)
	# поле до пола: длина лучей = зазор от линзы до пола под каждой турбиной
	var gy := _ground.y if _ground_ok else p.y - 6.0
	var power := clampf(1.0 - (p.y + lift - gy - HOVER) / 6.0, 0.0, 1.0) * clampf(_lift, 0.0, 1.0)
	_phase += delta * (1.2 + k * 2.2 + _boost * 2.0)
	_led_phase += delta * (0.35 + k * 1.6 + _boost * 2.5)
	_top_phase += delta * (0.45 + k * 1.5 + _boost * 2.0)
	_coil_spin += delta * (2.0 + k * 9.0 + _boost * 10.0)
	for i in _coils.size():
		var c := _coils[i]
		c.rotation.y = _coil_spin * (1.0 if i == 0 else -1.0)
	for i in _beams.size():
		var mi := _beams[i]
		var z: float = mi.get_meta("z")
		var lens := board.global_transform * Vector3(0, LENS_Y, z)
		var gap := clampf(lens.y - gy, 0.05, 1.6)
		var inner: bool = mi.get_meta("inner")
		# луч всегда вертикален — тянется от линзы до пола, даже когда доска наклонена
		mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.0 + _boost * 0.2, gap, 1.0 + _boost * 0.2)), lens + Vector3.DOWN * gap * 0.5)
		var flick := 0.9 + 0.1 * sin(_t * 31.0 + i * 1.7)
		_beam_mats[i].set_shader_parameter("power", power * flick * ((1.3 if inner else 0.9) + _boost * 0.8))
		_beam_mats[i].set_shader_parameter("phase", _phase * (1.4 if inner else 1.0))
	_field.visible = _ground_ok and power > 0.01
	if _field.visible:
		var n := _ground_n
		var f := Vector3(sin(_yaw), 0.0, cos(_yaw))
		f = (f - n * f.dot(n)).normalized()
		var fb := Basis(n.cross(f).normalized(), n, f)
		var fp := p if active else _anchor
		_field.global_transform = Transform3D(fb, Vector3(fp.x, gy + 0.035, fp.z))
		var lv := fb.inverse() * _vel
		_field_mat.set_shader_parameter("power", power * (1.0 + _boost * 0.6))
		_field_mat.set_shader_parameter("phase", _phase)
		_field_mat.set_shader_parameter("drift", Vector2(lv.x, lv.z) * -0.012)
		_field_mat.set_shader_parameter("pulse", _pulse if _pulse < 0.999 else 0.0)
	var led := _mats["hb_led"] as ShaderMaterial
	led.set_shader_parameter("phase", _led_phase * 2.0)
	led.set_shader_parameter("boost", _boost)
	var top := _mats["hb_top"] as ShaderMaterial
	top.set_shader_parameter("phase", _top_phase)
	top.set_shader_parameter("glow", 1.0 + _boost)
	(_mats["hb_emit"] as StandardMaterial3D).emission_energy_multiplier = 6.0 + sin(_t * 9.0) * 1.2 + _boost * 6.0
	(_mats["hb_core"] as StandardMaterial3D).emission_energy_multiplier = 3.0 + sin(_t * 3.3) * 1.2 + _boost * 4.0
	(_mats["hb_copper"] as StandardMaterial3D).emission_energy_multiplier = 0.06 + _boost * 0.5 + k * 0.08
	_under.light_energy = (2.6 + sin(_t * 7.0) * 0.25 + _boost * 2.5) * power
	_under.omni_range = 6.5 + _boost * 2.0
	_head.light_energy = 2.2 * clampf(_lift, 0.0, 1.0)
	# частицы
	_motes.amount_ratio = clampf(0.45 + k * 0.55, 0.0, 1.0) * power
	_motes.global_position = Vector3(p.x, gy + 0.12, p.z)
	_spray.amount_ratio = clampf((k - 0.35) * 1.4, 0.0, 1.0) * power
	_spray.global_position = Vector3(p.x, gy + 0.06, p.z) - Vector3(sin(_yaw), 0, cos(_yaw)) * 0.3
	_wind.amount_ratio = clampf((k - 0.65) * 1.8 + _boost * 0.6, 0.0, 1.0) if active else 0.0
	for i in _jets.size():
		_jets[i].emitting = _boost > 0.15
		_jets[i].amount_ratio = _boost
	for f in _flames:
		f.visible = _boost > 0.02
		if f.visible:
			var sx: float = f.get_meta("x")
			var len := 0.35 + _boost * (0.7 + sin(_t * 47.0 + sx) * 0.12)
			# конус пламени смотрит назад: ось −Y цилиндра -> −Z доски
			var nb := Basis(Vector3.RIGHT, PI * 0.5) * Basis.IDENTITY.scaled(Vector3(1.0, len, 1.0))
			f.transform = Transform3D(nb, Vector3(NOZZLE.x * sx, NOZZLE.y, NOZZLE.z - len * 0.5))
	_flame_mat.set_shader_parameter("power", _boost)
	# камера: шире обзор на скорости, сама заходит за спину, если мышь не трогают
	if active and not rig.is_cutscene():
		var fov_goal := FOV_BASE + clampf(k, 0.0, 1.0) * 9.0 + _boost * 9.0
		rig.camera.fov = lerpf(rig.camera.fov, fov_goal, 1.0 - exp(-4.0 * delta))
		if _mouse_idle > 1.4 and speed > 12.0:
			var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			if absf(inp.x) < 0.3 and inp.y < -0.3:
				rig.yaw = lerp_angle(rig.yaw, _yaw + PI, 1.0 - exp(-1.2 * delta))
	if active:
		# При прыжке уменьшается отражённый от пола гул подушки.
		var drive := 0.76 + k * 0.49 + _boost * 0.28
		var gain := -21.0 + k * 5.4 + _boost * 2.2 + power * 2.3
		_hum.pitch_scale = lerpf(_hum.pitch_scale, drive, 1.0 - exp(-6.0 * delta))
		_hum.volume_db = lerpf(_hum.volume_db, gain, 1.0 - exp(-5.0 * delta))
	_update_trails(delta, k)


func _update_trails(_delta: float, k: float) -> void:
	_trail_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var life := 0.36 + _boost * 0.24
	var width := (0.07 + _boost * 0.04) * clampf(_lift, 0.0, 1.0)
	var bright := clampf(k * 1.1, 0.0, 1.0) * (0.55 + _boost * 0.35)
	for s in 2:
		var pts: Array = _trails[s]
		var local := Vector3(TAIL.x * (1.0 if s == 0 else -1.0), TAIL.y, TAIL.z)
		if active:
			pts.push_front([board.global_transform * local, _t, width, bright])
		while pts.size() > 0 and _t - float(pts[-1][1]) > life:
			pts.pop_back()
		if pts.size() < 2:
			continue
		_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var cp := cam.global_position
		for i in pts.size():
			var pt: Vector3 = pts[i][0]
			var age := (_t - float(pts[i][1])) / life
			var fade := clampf(1.0 - age, 0.0, 1.0)
			var nxt: Vector3 = pts[mini(i + 1, pts.size() - 1)][0]
			var prv: Vector3 = pts[maxi(i - 1, 0)][0]
			var d := (prv - nxt)
			if d.length_squared() < 1e-8:
				d = Vector3(sin(_yaw), 0, cos(_yaw))
			var side := d.cross(cp - pt)
			side = side.normalized() if side.length_squared() > 1e-8 else Vector3.RIGHT
			var w: float = float(pts[i][2]) * (0.35 + 0.65 * fade)
			var c := Color(_tint.lerp(Color.WHITE, 0.35 * fade), fade * fade * float(pts[i][3]))
			_trail_mesh.surface_set_color(c)
			_trail_mesh.surface_set_uv(Vector2(0.0, 0.5))
			_trail_mesh.surface_add_vertex(pt + side * w)
			_trail_mesh.surface_set_color(c)
			_trail_mesh.surface_set_uv(Vector2(1.0, 0.5))
			_trail_mesh.surface_add_vertex(pt - side * w)
		_trail_mesh.surface_end()
	# импульс волны по полу гаснет сам
	if _pulse >= 0.999:
		_pulse = 0.0
