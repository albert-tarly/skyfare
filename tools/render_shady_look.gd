extends SceneTree
## Review photos of the Shady Client's look (Hoodie: long hoodie on the woman, raised hood) and the sports
## bag (PaxProps.sports_bag) from many angles -> export/shady_look/*.png + export/shady_look.html.
## Needs a window (not --headless):
##   & $g --path . --script res://tools/render_shady_look.gd

const OUT := "res://export/shady_look"
const COLORS := [Color("2b2b2e"), Color("1f2a44")]

var _vp: SubViewport
var _cam: Camera3D
var _stage: Node3D
var _shots: Array = []   # [file, caption]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_vp = SubViewport.new()
	_vp.size = Vector2i(900, 900)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.47, 0.52)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	for d in [[Vector3(-40, -150, 0), 1.2], [Vector3(-25, 40, 0), 0.5], [Vector3(-60, 180, 0), 0.35]]:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = d[0]
		l.light_energy = d[1]
		l.shadow_enabled = d[1] > 1.0   # the key light casts shadows (the hood shading the forehead)
		_vp.add_child(l)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_run.call_deferred()


func _person(model: int, skin: int, hair: int, color: Color) -> Node3D:
	var p := Models.person(Models.make_look(model, skin, hair, 0), "")
	_stage.add_child(p)
	Hoodie.wear(p, color)
	return p


## Camera on a circle round `target` at `deg` (0 = in front of a person facing -Z), `dist` away, `h` up.
func _shot(file: String, caption: String, target: Vector3, deg: float, dist: float, h: float) -> void:
	var a := deg_to_rad(deg)
	var pos := target + Vector3(sin(a) * dist, h, -cos(a) * dist)
	_cam.look_at_from_position(pos, target)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, file]))
	_shots.append([file, caption])


func _clear() -> void:
	if _stage:
		_stage.free()
	_stage = Node3D.new()
	_vp.add_child(_stage)


func _run() -> void:
	var people := [["man", 1, 5, 1, "Man (hoodie model)"], ["woman", 6, 3, 1, "Woman (long hoodie)"]]
	for ci in COLORS.size():
		for pp: Array in people:
			_clear()
			var p := _person(int(pp[1]), int(pp[2]) if ci == 0 else 2, int(pp[3]), COLORS[ci])
			await process_frame
			Models.pose(p, 0.0)
			var tag := "%s_c%d" % [pp[0], ci]
			var cap := "%s, colour %d" % [pp[4], ci + 1]
			var body := Vector3(0, 1.0, 0)
			var head := Vector3(0, 1.66, -0.03)
			if ci == 0:
				for v in [[0, "front"], [35, "three-quarter front"], [90, "side"], [145, "three-quarter back"], [180, "back"]]:
					await _shot("%s_body_%d" % [tag, v[0]], "%s: %s" % [cap, v[1]], body, float(v[0]), 4.2, 0.15)
				for v in [[0, "front"], [30, "three-quarter"], [90, "side"], [150, "three-quarter back"], [-60, "other side, from below"]]:
					await _shot("%s_head_%d" % [tag, v[0]], "%s, head: %s" % [cap, v[1]], head, float(v[0]), 1.1, 0.05 if v[0] != -60 else -0.35)
			else:
				await _shot("%s_body_35" % tag, "%s: three-quarter front" % cap, body, 35.0, 4.2, 0.15)
				await _shot("%s_head_30" % tag, "%s, head: three-quarter" % cap, head, 30.0, 1.1, 0.05)
	# Sitting (as on the back seat): the hem over the thighs.
	for pp: Array in people:
		_clear()
		var p := _person(int(pp[1]), int(pp[2]), int(pp[3]), COLORS[0])
		await process_frame
		Models.pose(p, 1.0, 0.0, 0.3, "Idle_Neutral", 0.4)
		p.position.y = -Models.SIT_DROP
		await process_frame
		var sk := p.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips"))
		var seat := MeshInstance3D.new()   # a bench under the hips, a backrest behind
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 0.1, 0.5)
		seat.mesh = bm
		seat.position = Vector3(0, hips.origin.y - 0.13, hips.origin.z + 0.05)
		_stage.add_child(seat)
		for v in [[25, "sitting, three-quarter front"], [90, "sitting, side"]]:
			await _shot("%s_sit_%d" % [pp[0], v[0]], "%s: %s" % [pp[4], v[1]], Vector3(0, 0.9, 0), float(v[0]), 3.4, 0.3)
	# The bag.
	_clear()
	var bag := PaxProps.sports_bag()
	_stage.add_child(bag)
	for v in [[30, 0.35, "three-quarter"], [0, 0.1, "long side"], [90, 0.1, "end"], [200, 0.6, "from above, back"]]:
		await _shot("bag_%d" % v[0], "Sports bag: %s" % v[2], Vector3(0, 0.2, 0), float(v[0]), 1.9, float(v[1]))
	var guy := _person(1, 5, 1, COLORS[0])
	await process_frame
	Models.pose(guy, 0.0)
	guy.position = Vector3(0.55, 0, 0.1)
	await _shot("bag_scale", "Sports bag next to a person", Vector3(0.3, 0.7, 0), 20.0, 4.0, 0.3)
	_page()
	print("[shady] done, %d shots" % _shots.size())
	quit()


func _page() -> void:
	var cards := ""
	for s: Array in _shots:
		cards += '<figure><img src="shady_look/%s.png"><figcaption>%s</figcaption></figure>\n' % [s[0], s[1]]
	var html := """<!doctype html><meta charset="utf-8"><title>Skyfare: Shady look</title>
<style>body{font:15px system-ui;background:#15161a;color:#ddd;margin:24px}
.g{display:flex;flex-wrap:wrap;gap:12px}figure{margin:0;width:440px}img{width:440px;border-radius:6px}
figcaption{font-size:13px;color:#aaa;padding:4px 0}</style>
<h1>Shady Client: hood up, long hoodie, sports bag</h1><div class="g">%s</div>""" % cards
	var f := FileAccess.open(ProjectSettings.globalize_path("res://export/shady_look.html"), FileAccess.WRITE)
	f.store_string(html)
	f.close()
