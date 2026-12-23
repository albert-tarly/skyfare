extends SceneTree
## Slider window for the taxi's hover pads: the game's own taxi model (assets/models/cars/skyfare_taxi.glb) with
## its pad materials swapped live, under the game's tone mapping and glow. Ring (the lit torus round the pad),
## dome (the glowing lens under it: a gradient from its rim to a white-hot centre), disc (the flat pad).
##   & $g --path . --script res://tools/tune_pad.gd
## Copy puts a `pad | ...` line on the clipboard: paste it in chat and it goes into tools/logo_taxi3d.gd
## (_game_mat "pod_rim" / "pod_glow" / "pod"), then the taxi is rebuilt. Values are kept in OUT between runs.
## Check the tool: -- --pad-shot  -> export/pad_tuner.png, then quits.

const OUT := "user://pad_tune.txt"
const GLB := "res://assets/models/cars/skyfare_taxi.glb"
## The values in the game now.
const NOW := {
	"ring": "46f2ff", "ring_glow": 5.0,
	"dome": "00bdc1", "dome_mid": "00bdc1", "dome_hot": "ffffff",
	"spread": 0.45, "soft": 0.6, "dome_glow": 5.0, "dome_light": "62dcdf",
	"disc": "14286a", "disc_glow": 0.0,
}
## The sliders: key, label, min, max, step.
const SLIDERS := [
	["ring_glow", "Ring: glow strength (other cars' pads: 5)", 0.0, 8.0, 0.05],
	["spread", "Dome: how far the white centre spreads (0 = a point, 1 = the whole dome)", 0.0, 1.0, 0.01],
	["soft", "Dome: how soft the fade from white to the colour is", 0.0, 2.0, 0.01],
	["dome_glow", "Dome: glow strength", 0.0, 8.0, 0.05],
	["disc_glow", "Disc: glow strength", 0.0, 2.0, 0.05],
]
const COLORS := [["ring", "Ring colour"], ["dome", "Dome colour (its rim)"], ["dome_mid", "Dome colour half-way in"],
	["dome_hot", "Dome centre"], ["dome_light", "Dome glow colour (tints its light)"], ["disc", "Disc colour"]]
const BACKS := [["Dusk", Color("#c88ab8"), Color("#ffd0e0")], ["Night", Color("#120c2a"), Color("#3a2a60")],
	["Smog", Color("#5a5048"), Color("#8a8070")], ["Day", Color("#b8c8e8"), Color("#ffffff")]]

var _v := NOW.duplicate()
var _env: Environment
var _sun: DirectionalLight3D
var _cam: Camera3D
var _car: Node3D
var _rims: Array[MeshInstance3D] = []
var _domes: Array[MeshInstance3D] = []
var _discs: Array[MeshInstance3D] = []
var _ctl := {}
var _orbit := Vector3(35.0, -25.0, 2.2)   # around °, height °, distance m
var _note: Label
var _shot := false
var _frames := 0


func _initialize() -> void:
	_shot = "--pad-shot" in OS.get_cmdline_user_args()
	_load()
	var world := Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 1.0
	_env.glow_bloom = 0.04
	_env.glow_hdr_threshold = 0.85
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.15
	_env.adjustment_contrast = 1.03
	we.environment = _env
	world.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-35, 40, 0)
	world.add_child(_sun)
	_car = (load(GLB) as PackedScene).instantiate()
	world.add_child(_car)
	for mi: MeshInstance3D in _car.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("pod_rim"):
			_rims.append(mi)
		elif n.begins_with("pod_glow"):
			_domes.append(mi)
		elif n.begins_with("pod") and not n.begins_with("pod_drum"):
			_discs.append(mi)
	_cam = Camera3D.new()
	_cam.fov = 35
	world.add_child(_cam)
	_back(0)
	_ui()
	_apply()


## The front pod on the camera's side (the model's nose is +z).
func _target() -> Vector3:
	var best := Vector3.ZERO
	for mi in _domes:
		var p := mi.global_transform.origin
		if p.z > best.z or best == Vector3.ZERO:
			if p.x > 0.0:
				best = p
	return best


func _process(_d: float) -> bool:
	_frames += 1
	var t := _target()
	var a := deg_to_rad(_orbit.x)
	var h := deg_to_rad(_orbit.y)
	_cam.position = t + Vector3(sin(a) * cos(h), sin(h), cos(a) * cos(h)) * _orbit.z
	_cam.look_at(t)
	if _shot and _frames == 20:
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://export/pad_tuner.png"))
		return true
	return false


func _back(i: int) -> void:
	_env.background_color = BACKS[i][1]
	_env.ambient_light_color = BACKS[i][1].lerp(Color.WHITE, 0.3)
	_env.ambient_light_energy = 0.6 if i != 1 else 0.25
	_sun.light_color = BACKS[i][2]
	_sun.light_energy = 1.0 if i != 1 else 0.15


func _apply() -> void:
	var ring := _lit(Color(_v.ring), _v.ring_glow)
	for mi in _rims:
		mi.material_override = ring
	var disc := StandardMaterial3D.new()
	disc.albedo_color = Color(_v.disc)
	disc.metallic = 0.3
	disc.roughness = 0.3
	if _v.disc_glow > 0.0:
		disc.emission_enabled = true
		disc.emission = Color(_v.disc)
		disc.emission_energy_multiplier = _v.disc_glow
	for mi in _discs:
		mi.material_override = disc
	var dome := _lit(Color.WHITE, _v.dome_glow)
	dome.emission = Color(_v.dome_light)
	var tex := GradientTexture2D.new()
	tex.gradient = gradient(_v)
	tex.width = 4
	tex.height = 256
	tex.fill_to = Vector2(0, 1)
	dome.albedo_texture = tex
	dome.emission_texture = tex
	for mi in _domes:
		mi.material_override = dome
	_note.text = line()
	_save()


## The dome's gradient along the sphere's v (1 = its bottom pole, the centre seen from below; only v 0.75..1 shows
## under the disc): the rim colour, then half-way colour, then the hot centre. spread = how far up from the pole
## the white reaches (in that visible quarter), soft = how long the fade is.
static func gradient(v: Dictionary) -> Gradient:
	var hot_from := 1.0 - 0.25 * float(v.spread)          # white from here to the pole
	var fade := 0.25 * float(v.soft) + 0.002
	var col_to := maxf(0.0, hot_from - fade)               # the plain colour up to here
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, col_to, (col_to + hot_from) * 0.5, minf(hot_from, 0.9999), 1.0])
	gr.colors = PackedColorArray([Color(v.dome), Color(v.dome), Color(v.dome_mid), Color(v.dome_hot), Color(v.dome_hot)])
	return gr


func _lit(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func line() -> String:
	return "pad | ring #%s %.2f | dome #%s #%s #%s spread %.2f soft %.2f glow %.2f #%s | disc #%s %.2f" % [
		_v.ring, _v.ring_glow, _v.dome, _v.dome_mid, _v.dome_hot, _v.spread, _v.soft, _v.dome_glow, _v.dome_light, _v.disc, _v.disc_glow]


func _ui() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(430, 0)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Hover pad tuner"
	box.add_child(title)
	for c in COLORS:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = c[1]
		l.custom_minimum_size.x = 250
		row.add_child(l)
		var pick := ColorPickerButton.new()
		pick.custom_minimum_size = Vector2(120, 26)
		pick.edit_alpha = false
		pick.color = Color(_v[c[0]])
		var key: String = c[0]
		pick.color_changed.connect(func(col: Color) -> void:
			_v[key] = col.to_html(false)
			_apply())
		row.add_child(pick)
		box.add_child(row)
		_ctl[key] = pick
	for s in SLIDERS:
		_slider(box, s[1], s[2], s[3], s[4], float(_v[s[0]]), s[0])
	var sep := HSeparator.new()
	box.add_child(sep)
	_slider(box, "Camera: around, °", -180.0, 180.0, 1.0, _orbit.x, "@x")
	_slider(box, "Camera: up / down, °", -85.0, 85.0, 1.0, _orbit.y, "@y")
	_slider(box, "Camera: distance, m", 0.6, 8.0, 0.05, _orbit.z, "@z")
	var backs := HBoxContainer.new()
	for i in BACKS.size():
		var b := Button.new()
		b.text = BACKS[i][0]
		b.pressed.connect(_back.bind(i))
		backs.add_child(b)
	box.add_child(backs)
	var row2 := HBoxContainer.new()
	var copy := Button.new()
	copy.text = "Copy"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(line())
		_note.text = "Copied: " + line())
	row2.add_child(copy)
	var reset := Button.new()
	reset.text = "Back to the game's values"
	reset.pressed.connect(func() -> void:
		_v = NOW.duplicate()
		_refresh())
	row2.add_child(reset)
	box.add_child(row2)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 420
	box.add_child(_note)


func _slider(box: VBoxContainer, label: String, lo: float, hi: float, step: float, val: float, key: String) -> void:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 420
	box.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = val
	sl.custom_minimum_size.x = 420
	var show := func(x: float) -> void: l.text = "%s: %s" % [label, str(snappedf(x, step))]
	show.call(val)
	sl.value_changed.connect(func(x: float) -> void:
		show.call(x)
		if key.begins_with("@"):
			match key:
				"@x": _orbit.x = x
				"@y": _orbit.y = x
				"@z": _orbit.z = x
		else:
			_v[key] = x
			_apply())
	box.add_child(sl)
	_ctl[key] = sl


func _refresh() -> void:
	for k in _v:
		if _ctl.has(k):
			if _ctl[k] is ColorPickerButton:
				(_ctl[k] as ColorPickerButton).color = Color(_v[k])
			else:
				(_ctl[k] as HSlider).value = float(_v[k])
	_apply()


func _save() -> void:
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_v))


func _load() -> void:
	if not FileAccess.file_exists(OUT):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	if d is Dictionary:
		for k in d:
			if _v.has(k):
				_v[k] = d[k]
