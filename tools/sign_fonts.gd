extends SceneTree
## Trial fonts on the city's own neon boards, in the three languages; also which letters a font lacks:
##   & $g --path . --resolution 1500x640 --script res://tools/sign_fonts.gd -- --fonts=<folder of .ttf> --out=<folder>
## <out>/<font>.jpg; "now_*" = the two fonts the signs had before 0.7.3; `--fonts=game` = the signs as they are in the city (`--tall=1` = tall boards). `python tools/make_sign_font_page.py` makes the page.

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯабвгґдеєжзиіїйклмнопрстуфхцчшщьюяЁЪЫЭёъыэ«»'’-&!№"
const SCRIPTS := ["Lobster", "Pacifico"]       # joined letters: only the first one of a word big
const WEIGHT := {"Comfortaa": 700, "Unbounded": 700}
const NAMES := [Vector3i(1, 1, 0), Vector3i(1, 3, 2), Vector3i(1, 5, 4)]
var _args := {"fonts": "export/font_trial", "out": "export/font_trial"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			_args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	var names: GDScript = load("res://scripts/stop_names.gd")
	var gen: GDScript = load("res://scripts/city_gen.gd")
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.03, 0.1)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 26.0
	cam.position.z = 40.0
	world.add_child(cam)
	cam.make_current()
	var board := ShaderMaterial.new()
	board.shader = load("res://shaders/neon_board.gdshader")
	var fonts := {"now_plain": load("res://assets/ui/fonts/ui_font.tres"), "now_fancy": load("res://assets/ui/fonts/neon_font.tres")}
	for f in DirAccess.get_files_at(_args.fonts):
		if f.ends_with(".ttf"):
			var file := FontFile.new()
			file.load_dynamic_font("%s/%s" % [_args.fonts, f])
			var lacks := ""
			for c in LETTERS:
				if not file.has_char(c.unicode_at(0)):
					lacks += c
			print("[font] %s: lacks %s" % [f.get_basename(), lacks if lacks else "nothing"])
			var font := FontVariation.new()
			font.base_font = file
			if WEIGHT.has(f.get_basename()):
				font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): WEIGHT[f.get_basename()]}
			fonts[f.get_basename()] = font
	var city: GDScript = load("res://scripts/city_streamer.gd")
	if _args.fonts == "game":   # the signs exactly as in the city
		fonts = {}
		for i in city.SIGN_FONTS.size():
			fonts["game%d" % i] = city.SIGN_FONTS[i]
	for id: String in fonts:
		var shown := Node3D.new()
		world.add_child(shown)
		for i in 6:
			TranslationServer.set_locale(["en", "uk", "ru"][i % 3])
			var tall: bool = _args.has("tall")
			var at := Vector3((i - 2.5) * 9.6, 0, 0) if tall else Vector3((i % 3 - 1) * 20.0, 6.3 if i < 3 else -6.3, 0)
			var color: Color = gen.NEON[[0, 1, 4, 2, 3, 0][i] % gen.NEON.size()]
			var paint := color.srgb_to_linear()
			paint.a = (i % 4 + 32 * (i % 3)) / 255.0
			var data: RefCounted = gen.CellData.new()
			data.box(Transform3D(Basis(), at), Vector3(5.5, 23.0, 0.5) if tall else Vector3(18.5, 11.0, 0.5), "sign", false, paint)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			var acc: RefCounted = data.surfaces["sign"]
			arrays[Mesh.ARRAY_VERTEX] = acc.verts
			arrays[Mesh.ARRAY_NORMAL] = acc.normals
			arrays[Mesh.ARRAY_COLOR] = acc.colors
			arrays[Mesh.ARRAY_TEX_UV] = acc.uvs
			arrays[Mesh.ARRAY_TEX_UV2] = acc.uv2s
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, board)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			shown.add_child(mi)
			var text: String = names.brand_text(NAMES[(i + i / 3) % 3])
			if id.begins_with("game"):
				text = city.sign_text(text, id.to_int())
			elif id in SCRIPTS:
				text = _big_first(text)
			var l := Label3D.new()
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			l.font = fonts[id]
			l.font_size = 64
			l.outline_size = 14
			l.modulate = Color(1.0, 1.0, 0.95)
			l.outline_modulate = city.sign_rim(color)
			l.position = at + Vector3(0, 0, 0.6)
			shown.add_child(l)
			if tall:
				l.set_meta("brand", [NAMES[0], NAMES[1], NAMES[2], Vector3i(0, 1, 0), Vector3i(0, 3, 0), Vector3i(0, 18, 0)][i])
				l.set_meta("panel", Vector2(3.9, 19.0))
				l.set_meta("home", l.transform)
				city._write_sign(l)
				continue
			var best := 0.0
			for t: String in [text, text.replace(" ", "\n")]:
				var need := l.font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, -1, 64)
				var px := minf(14.4 / need.x, 7.4 / need.y)
				if px > best:
					best = px
					l.text = t
			l.pixel_size = best
		for k in 8:
			await process_frame
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [_args.out, id], 0.92)
		shown.free()
	quit()


func _big_first(text: String) -> String:
	var out := ""
	var first := true
	for c in text:
		out += c.to_upper() if first else c.to_lower()
		first = c in " «-"
	return out
