extends SceneTree
## Печатает кости скелета героя: --script res://tools/list_bones.gd -- <id>
func _init() -> void:
	var id := "Iskra"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		id = args[0]
	var m := (load("res://assets/models/krokhi/%s.glb" % id) as PackedScene).instantiate()
	for s: Skeleton3D in m.find_children("*", "Skeleton3D", true, false):
		var out := []
		for i in s.get_bone_count():
			out.append("%d:%s<%d" % [i, s.get_bone_name(i), s.get_bone_parent(i)])
		print(" ".join(out))
		for nm in ["UpperArm.L", "LowerArm.L", "Thigh.L", "UpperLeg.L", "Shin.L", "LowerLeg.L", "Hips"]:
			var b := s.find_bone(nm)
			if b >= 0:
				print(nm, " rest=", s.get_bone_global_rest(b).origin, " basisY=", s.get_bone_global_rest(b).basis.y)
	for ap: AnimationPlayer in m.find_children("*", "AnimationPlayer", true, false):
		print("anims: ", ap.get_animation_list())
	m.free()
	quit()
