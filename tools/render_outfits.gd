extends SceneTree
## Full-length photos of every Exec suit and every VIP suit / dress, the VIP's with every pair of
## glove and bag colours that can turn up, into export/outfits/<group>_<n>_<gloves>-<bag>.png.
## Needs a window:
##   & $g --path . --script res://tools/render_outfits.gd

const OUT := "res://export/outfits"
const SIZE := Vector2i(300, 560)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	for g: Array in [["exec_m", 2, Models.STYLE_EXEC], ["exec_f", 8, Models.STYLE_EXEC], ["vip_m", 2, Models.STYLE_VIP],
			["vip_dress", 7, Models.STYLE_VIP], ["vip_f", 8, Models.STYLE_VIP]]:
		var model := int(g[1])
		var file := Models.person_file(model)
		var vip := int(g[2]) == Models.STYLE_VIP
		var rows: Array = Models.EXEC_SUITS if not vip else (Models.VIP_DRESSES if file == "F_Formal" else Models.VIP_SUITS)
		for n in rows.size():
			var want := Color(str(rows[n][0] if vip else rows[n]))
			var pairs := [["plain", "plain"]]
			if vip:
				var fits: Array = rows[n][2]
				pairs = []
				for glove: String in fits:
					for bag: String in fits:
						pairs.append([glove, bag])
			for pair: Array in pairs:
				for outfit in range(1, 9999):
					var look := Models.make_look(model, 1 + n % (Models.SKINS.size() - 1), n % 3, outfit, int(g[2]))
					if Models.outfit_colors(look)[0] == want and (not vip or Models.vip_leather(file, outfit) == pair):
						await _photo(look, "%s_%02d_%s-%s" % [g[0], n, pair[0], pair[1]], vip)
						break
	print("[outfits] done")
	quit()


func _photo(look: int, nm: String, vip: bool) -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.33, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.9)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(20.0), 0.0)
	vp.add_child(key)
	var p := Models.person(look, "Idle")
	vp.add_child(p)
	p.rotation.y = PI
	Models.pose(p, 0.0)
	if vip:   # the bag beside the hand, its face to the camera
		var woman := Models.is_female(look)
		var bag := PaxProps.make("handbag" if woman else "clutch", PaxProps.bag_color(p))
		vp.add_child(bag)
		bag.position = Vector3(0.5, 0.72, 0.1)
		bag.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		bag.scale = Vector3.ONE * (1.5 if woman else 1.0)
	var cam := Camera3D.new()
	cam.fov = 26.0
	vp.add_child(cam)
	cam.position = Vector3(0.1, 1.0, 4.3)
	cam.look_at(Vector3(0.1, 0.88, 0.0), Vector3.UP)
	cam.current = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, nm]))
	vp.queue_free()
