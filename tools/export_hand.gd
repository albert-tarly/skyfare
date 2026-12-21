extends SceneTree
## Exports the Streamer's two body models (man 1, woman 6) and the selfie stick as GLB files plus each body's
## neutral bone pose (JSON), for the grip slider page (tools/make_grip_page.py -> export/grip_sliders.html).
##   & $g --headless --path . --script res://tools/export_hand.gd

const OUT := "res://export/grip_page"
const MODELS := [1, 6]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var info := {}
	for model: int in MODELS:
		var p := Models.person(Models.make_look(model, 2, 0))
		root.add_child(p)
		var sk := Models._skeleton(p)
		var base: Array[Transform3D] = Models.neutral(p)
		var ap := p.find_child("AnimationPlayer", true, false)
		if ap:
			ap.free()
		for m in sk.get_children():
			if m is SkeletonModifier3D:
				m.free()
		var bones := {}
		for b in sk.get_bone_count():
			sk.set_bone_pose(b, base[b])
			var q := base[b].basis.get_rotation_quaternion()
			bones[sk.get_bone_name(b)] = {"p": [base[b].origin.x, base[b].origin.y, base[b].origin.z], "q": [q.x, q.y, q.z, q.w],
				"s": [base[b].basis.get_scale().x, base[b].basis.get_scale().y, base[b].basis.get_scale().z]}
		info[str(model)] = {"bones": bones, "size": Models.size_of(p), "hand": Models.HAND_SCALE}
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_scene(p, state)
		print("person ", model, " -> ", doc.write_to_filesystem(state, ProjectSettings.globalize_path("%s/person_%d.glb" % [OUT, model])))
		p.free()
	var stick := PaxProps.selfie_stick()
	for l in stick.find_children("*", "Light3D", true, false):
		l.free()
	root.add_child(stick)
	var doc2 := GLTFDocument.new()
	var state2 := GLTFState.new()
	doc2.append_from_scene(stick, state2)
	print("stick -> ", doc2.write_to_filesystem(state2, ProjectSettings.globalize_path(OUT + "/stick.glb")))
	info["handle"] = [PaxProps.SELFIE_HANDLE.x, PaxProps.SELFIE_HANDLE.y]
	var f := FileAccess.open(OUT + "/bones.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	quit()
