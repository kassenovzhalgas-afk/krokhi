extends Node3D
## Корень игры: окружение, уровень, герой, камера, интерфейс.

@onready var level: Node3D = $Level
@onready var hero: Hero = $Hero
@onready var rig: CameraRig = $CameraRig

var world_env: WorldEnvironment
var hud: Hud
var episode: Episode1


func _ready() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = Visuals.make_environment(Game.quality)
	add_child(world_env)
	rig.attributes = Visuals.make_camera_attributes(Game.quality)
	rig.camera.attributes = rig.attributes

	rig.set_target(hero)
	hero.camera_rig = rig
	if level.has_method("spawn_point"):
		var sp: Transform3D = level.spawn_point()
		hero.place(sp.origin, rad_to_deg(sp.basis.get_euler().y))
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	episode = Episode1.new()
	episode.name = "Episode"
	add_child(episode)
	episode.setup(self)
	if not Dev.is_shooting():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- Хуки для Dev-съёмки -------------------------------------------------

func dev_place_hero(pos: Vector3, yaw_deg: float) -> void:
	hero.place(pos, yaw_deg)


func dev_camera(cam_pos: Vector3, look_pos: Vector3, focus: float) -> void:
	rig.dev_pose(cam_pos, look_pos, focus)


func dev_camera_release() -> void:
	rig.dev_release()


func dev_carry_on() -> void:
	var dummy := Node3D.new()
	dummy.name = "DevCarry"
	add_child(dummy)
	hero.carried = dummy
	($Hero/Animator as HeroAnimator).soldering = false


func dev_solder_on() -> void:
	hero.carried = null
	($Hero/Animator as HeroAnimator).soldering = true


func dev_free_hands() -> void:
	hero.carried = null
	($Hero/Animator as HeroAnimator).soldering = false


func dev_pcb(param: String, value: float) -> void:
	var m := MaterialLibrary.get_material("pcb_mask") as ShaderMaterial
	m.set_shader_parameter(param, value)


func dev_skip(to: String) -> void:
	episode.dev_skip(to)


func dev_say() -> void:
	hud.say(Episode1.LINES["intro"])


func dev_notebook(on := true) -> void:
	hud.skip_all()
	hud.notebook_unlocked = true
	hud.show_notebook(on)


func dev_info() -> void:
	var w := episode.wire
	print("WIRE anchor=", w.anchor, " end=", w.end_point(), " len=", w.length)
	for i in range(0, w.segments + 1, 5):
		print("  p", i, " = ", w.p[i])


func dev_ep(method: String, args := []) -> void:
	episode.callv(method, args)
