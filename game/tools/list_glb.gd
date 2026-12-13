extends SceneTree
## Список верхних узлов glb: godot --headless --path game --script res://tools/list_glb.gd -- res://assets/models/devkit.glb
func _init() -> void:
	var path := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://assets/models/devkit.glb"
	var n := (load(path) as PackedScene).instantiate() as Node3D
	var names := []
	for c in n.get_children():
		var s := "%s(%s)" % [c.name, c.get_class()]
		if c is Node3D:
			s += " @%s" % str((c as Node3D).position.snapped(Vector3(0.1, 0.1, 0.1)))
		if c.get_child_count() > 0:
			s += " [%d ch: %s]" % [c.get_child_count(), c.get_child(0).name]
		names.append(s)
	print("\n".join(names))
	quit()
