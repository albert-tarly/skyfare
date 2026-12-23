extends SceneTree
## Slider window for the Exec's coffee cup grip on the stairs (Cutscenes._cup_hold + _carry_frame): the man and the
## woman side by side on the game's own bodies; every finger joint, wrist, arm, cup and camera. 0 = the relaxed hand.
##   & $g --path . --script res://tools/tune_cup_grip.gd
## Copy puts everything on the clipboard (Paste reads it back); the values are kept in OUT between runs.
## For checking the tool: -- --cup-shot [--cup-preset=now|start]  -> export/acting/cup/tuner.png, then quits (saves nothing).

const OUT := "res://export/acting/cup/cup_grip_tune.txt"
const SHOT := "res://export/acting/cup/tuner.png"
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const TURNS := [["bend", "bend to palm"], ["side", "sideways"], ["twist", "twist"]]   # local -X, Z, Y (degrees)
const CUP := [["out", "away from the palm, cm", 0.0, 12.0], ["along", "along the fingers, cm", -10.0, 10.0],
	["across", "to the thumb side, cm", -10.0, 10.0], ["up", "up, cm", -10.0, 10.0],
	["lean", "lean forward, °", -60.0, 60.0], ["roll", "lean sideways, °", -60.0, 60.0], ["turn", "turn round, °", -180.0, 180.0]]
const CAM := [["around", "angle around, °", -180.0, 180.0], ["height", "angle up / down, °", -89.0, 89.0],
	["dist", "distance, cm", 20.0, 250.0], ["zoom", "lens (field of view), °", 8.0, 70.0],
	["aim_side", "aim left / right, cm", -40.0, 40.0], ["aim_up", "aim up / down, cm", -40.0, 40.0]]
const CAM_START := {"around": -101.4, "height": 12.0, "dist": 85.0, "zoom": 24.0, "aim_side": -7.8, "aim_up": 0.0}   # (owner, 2026-12-22)
const CAM_VIEWS := [["Front", -5.0, 10.0], ["Outer side", 85.0, 10.0], ["Inner side", -85.0, 10.0], ["Back", 160.0, 20.0],
	["Above", 0.0, 80.0], ["Below", -10.0, -60.0]]
## The "Suggested start" preset: fingers closed round the cup, the thumb on its other side ([bend, side, twist]).
const START := {
	"Index1": [32, 0, 0], "Index2": [42, 0, 0], "Index3": [28, 0, 0],
	"Middle1": [36, 0, 0], "Middle2": [44, 0, 0], "Middle3": [28, 0, 0],
	"Ring1": [40, 0, 0], "Ring2": [46, 0, 0], "Ring3": [28, 0, 0],
	"Pinky1": [44, 0, 0], "Pinky2": [48, 0, 0], "Pinky3": [28, 0, 0],
	"Thumb1": [40, 0, 0], "Thumb2": [15, 0, 0], "Thumb3": [15, 0, 0],
}
const START_F := {"Thumb1": [30, -35, 0]}   # her thumb rests at another angle

var _people := {}     # "m" / "f" -> {p, sk, cs, cup, cam, neutral}
var _val := {"m": {}, "f": {}}
var _now := {"m": {}, "f": {}}      # the grip in the game
var _cam := CAM_START.duplicate()
var _edit := "both"
var _ctl := {}        # key -> HSlider
var _busy := false    # the sliders are being set by code
var _shot := false
var _note: Label


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_shot = "--cup-shot" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	root.mode = Window.MODE_WINDOWED
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1640, 900)
	root.title = "Coffee cup grip"
	var back := ColorRect.new()
	back.color = Color(0.1, 0.1, 0.13)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(row)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for sex: String in ["m", "f"]:
		_add_person(sex, Passengers.look(rng, "EXEC", sex == "f"), row)
	for i in 3:
		await process_frame
	for sex: String in ["m", "f"]:
		_now[sex] = _game_grip(sex)
		_val[sex] = _now[sex].duplicate()
	_build_panel(row)
	if not _shot and FileAccess.file_exists(OUT):
		_read_text(FileAccess.get_file_as_string(OUT))
	for a in OS.get_cmdline_user_args():
		if a == "--cup-preset=start":
			_preset_start()
	_show_values()
	process_frame.connect(_frame)
	if _shot:
		var before := _text()
		_read_text(before)
		print("[cup] copy -> paste gives the same values: ", _text() == before)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(SHOT)
		quit()
	else:
		root.close_requested.connect(_save)


func _add_person(sex: String, look: int, row: Control) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var name_label := Label.new()
	name_label.text = "  Man" if sex == "m" else "  Woman"
	name_label.add_theme_font_size_override("font_size", 20)
	col.add_child(name_label)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.gui_input.connect(_mouse)
	col.add_child(box)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.47, 0.52)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	vp.add_child(env)
	for r in [Vector3(-45, -35, 0), Vector3(30, 150, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = r
		sun.light_energy = 0.8
		vp.add_child(sun)
	var lens := Camera3D.new()
	lens.near = 0.02
	vp.add_child(lens)
	var p := Models.person(look, "Idle")
	p.scale = Vector3.ONE * Models.size_of(p)
	vp.add_child(p)
	var cs: Node3D = load("res://scripts/cutscenes.gd").new()   # (never in the tree: only its cup code)
	cs.set("_person", p)
	Models.hold_local(p, "phone", cs.call("_cup_hold", sex == "f"))
	Models.pose(p, 0.0, 0.0, 1.0)
	cs.call("_give_cup", p, "R")
	var cup: Node3D = cs.get("_cup")
	cs.remove_child(cup)
	vp.add_child(cup)
	_people[sex] = {"p": p, "sk": Models._skeleton(p), "cs": cs, "cup": cup, "cam": lens, "neutral": Models.neutral(p)}


func _bones() -> Array:
	var out := []
	for f: String in FINGERS:
		for i in [1, 2, 3]:
			out.append("%s%d" % [f, i])
	return out + ["Wrist", "LowerArm", "UpperArm"]


## The grip the game uses now, as slider values (turns from the relaxed hand).
func _game_grip(sex: String) -> Dictionary:
	var who: Dictionary = _people[sex]
	var held: Dictionary = (who.sk.get_node("BoneTweak") as BoneTweak).groups.phone.bones
	var out := {}
	for bone: String in _bones():
		var b: int = who.sk.find_bone(bone + ".R")
		var e := Vector3.ZERO
		if held.has(b):
			var rest: Quaternion = (who.neutral[b] as Transform3D).basis.get_rotation_quaternion()
			e = Basis(rest.inverse() * (held[b] as Quaternion)).get_euler(EULER_ORDER_XYZ)
		out[bone + ".bend"] = snappedf(-rad_to_deg(e.x), 0.1)
		out[bone + ".side"] = snappedf(rad_to_deg(e.z), 0.1)
		out[bone + ".twist"] = snappedf(rad_to_deg(e.y), 0.1)
	var game_cup: Array = ((load("res://scripts/cutscenes.gd") as GDScript).get_script_constant_map().CUP_GRIP as Dictionary)[sex].cup
	for i in CUP.size():
		out["cup." + str(CUP[i][0])] = float(game_cup[i])
	return out


func _frame() -> void:
	for sex: String in _people:
		var who: Dictionary = _people[sex]
		var v: Dictionary = _val[sex]
		var sk: Skeleton3D = who.sk
		var held := {}
		for bone: String in _bones():
			var b := sk.find_bone(bone + ".R")
			if b < 0:
				continue
			var e := Vector3(-deg_to_rad(v[bone + ".bend"]), deg_to_rad(v[bone + ".twist"]), deg_to_rad(v[bone + ".side"]))
			held[b] = (who.neutral[b] as Transform3D).basis.get_rotation_quaternion() * Basis.from_euler(e, EULER_ORDER_XYZ).get_rotation_quaternion()
		(sk.get_node("BoneTweak") as BoneTweak).groups.phone = {"bones": held, "w": 1.0}
		Models.pose(who.p, 0.0, 0.0, 1.0)   # (also has the skeleton run its modifiers again)
		_place_cup(who, v)
		# Both cameras look at the hand, not the cup, so moving the cup shows.
		var at: Vector3 = (who.cs.get("_cup_mid") as Node3D).global_position
		var yaw := deg_to_rad(_cam.around)
		var up := deg_to_rad(_cam.height)
		var dir := Vector3(sin(yaw) * cos(up), sin(up), -cos(yaw) * cos(up))
		var side := Vector3.UP.cross(dir).normalized()
		at += side * float(_cam.aim_side) / 100.0 + Vector3.UP * float(_cam.aim_up) / 100.0
		var lens: Camera3D = who.cam
		lens.fov = _cam.zoom
		lens.look_at_from_position(at + dir * float(_cam.dist) / 100.0, at, Vector3.UP)


## As Cutscenes._carry_frame, plus the offsets: palm / fingers / thumb side are the hand's own directions.
func _place_cup(who: Dictionary, v: Dictionary) -> void:
	var p: Node3D = who.p
	var wrist: Node3D = who.cs.get("_cup_hand")
	var knuckle: Node3D = who.cs.get("_cup_mid")
	var csc := p.scale.x
	var palm := (wrist.global_basis.orthonormalized() * (who.cs.call("_cup_palm") as Vector3)).normalized()
	var along := (knuckle.global_position - wrist.global_position).normalized()
	var across := along.cross(palm).normalized()
	var thumb: Vector3 = p.global_transform * (who.sk as Skeleton3D).get_bone_global_pose(who.sk.find_bone("Thumb1.R")).origin
	if across.dot(thumb - wrist.global_position) < 0.0:
		across = -across
	var cm := csc / 100.0
	var mid := wrist.global_position.lerp(knuckle.global_position, 0.6) + (palm * float(v["cup.out"]) + along * float(v["cup.along"])
		+ across * float(v["cup.across"]) + Vector3.UP * float(v["cup.up"])) * cm
	var turn := Basis(Vector3.UP, p.rotation.y) * Basis(Vector3.RIGHT, -deg_to_rad(v["cup.lean"])) \
		* Basis(Vector3.BACK, deg_to_rad(v["cup.roll"])) * Basis(Vector3.UP, deg_to_rad(v["cup.turn"]))
	(who.cup as Node3D).global_transform = Transform3D(turn.scaled(Vector3.ONE * csc), mid - turn.y * PaxProps.CUP_H * 0.45 * csc)


# ---------------------------------------------------------------- the panel

func _build_panel(row: Control) -> void:
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 600
	row.add_child(side)
	var top := HFlowContainer.new()
	side.add_child(top)
	_text_label("Sliders change:", top)
	var group := ButtonGroup.new()
	for e: Array in [["both", "Both"], ["m", "Man"], ["f", "Woman"]]:
		var b := _button(str(e[1]), top, func() -> void:
			_edit = e[0]
			_show_values())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = e[0] == "both"
	var second := HFlowContainer.new()
	side.add_child(second)
	_button("As in the game now", second, func() -> void:
		for sex: String in _targets():
			_val[sex] = _now[sex].duplicate()
		_show_values())
	_button("Suggested start", second, _preset_start)
	_button("Copy", second, func() -> void:
		DisplayServer.clipboard_set(_text())
		_save()
		_say("Copied: paste it in the chat."))
	_button("Paste", second, func() -> void:
		_say("Values loaded." if _read_text(DisplayServer.clipboard_get()) else "No cup grip values on the clipboard."))
	_note = _text_label("Drag a picture to turn the camera, wheel = closer / further.", side)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)

	var cam := _section("Camera", list, true)
	var views := HFlowContainer.new()
	cam.add_child(views)
	for w: Array in CAM_VIEWS:
		_button(str(w[0]), views, func() -> void:
			_cam.around = w[1]
			_cam.height = w[2]
			_show_values())
	for c: Array in CAM:
		_slider("cam." + str(c[0]), str(c[1]), c[2], c[3], cam)
	var cup := _section("Cup position", list, true)
	for c: Array in CUP:
		_slider("cup." + str(c[0]), str(c[1]), c[2], c[3], cup)
	var wrist := _section("Wrist", list, true)
	for t: Array in TURNS:
		_slider("Wrist." + str(t[0]), str(t[1]) + ", °", -120.0, 120.0, wrist)
	for f: String in FINGERS:
		var sec := _section(f + " finger" if f != "Thumb" else f, list, f in ["Thumb", "Index"])
		for i in [1, 2, 3]:
			for t: Array in TURNS:
				_slider("%s%d.%s" % [f, i, t[0]], "%s: %s, °" % [["knuckle", "middle joint", "tip joint"][i - 1], t[1]], -120.0, 120.0, sec)
	var arm := _section("Arm (elbow, shoulder)", list, false)
	for bone: String in ["LowerArm", "UpperArm"]:
		for t: Array in TURNS:
			_slider("%s.%s" % [bone, t[0]], "%s: %s, °" % ["elbow" if bone == "LowerArm" else "shoulder", t[1]], -150.0, 150.0, arm)


func _section(title: String, parent: Control, open: bool) -> VBoxContainer:
	var head := Button.new()
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.add_theme_font_size_override("font_size", 17)
	parent.add_child(head)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	body.visible = open
	parent.add_child(body)
	head.text = ("▾ " if open else "▸ ") + title
	head.pressed.connect(func() -> void:
		body.visible = not body.visible
		head.text = ("▾ " if body.visible else "▸ ") + title)
	return body


func _slider(key: String, title: String, from: float, to: float, parent: Control) -> void:
	var line := HBoxContainer.new()
	parent.add_child(line)
	_text_label("   " + title, line).custom_minimum_size.x = 235
	var sl := HSlider.new()
	sl.min_value = from
	sl.max_value = to
	sl.step = 0.1
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.scrollable = false   # (the wheel scrolls the list)
	line.add_child(sl)
	var num := SpinBox.new()   # the same value, to type in
	num.custom_minimum_size.x = 95
	line.add_child(num)
	sl.share(num)
	sl.value_changed.connect(_changed.bind(key))
	_ctl[key] = sl


func _changed(x: float, key: String) -> void:
	if _busy:
		return
	if key.begins_with("cam."):
		_cam[key.trim_prefix("cam.")] = x
		return
	for sex: String in _targets():
		_val[sex][key] = x


func _targets() -> Array:
	return ["m", "f"] if _edit == "both" else [_edit]


## The sliders to the values ("Both": the man's; a slider moved then sets both).
func _show_values() -> void:
	_busy = true
	var v: Dictionary = _val["f" if _edit == "f" else "m"]
	for key: String in _ctl:
		(_ctl[key] as HSlider).value = float(_cam[key.trim_prefix("cam.")] if key.begins_with("cam.") else v[key])
	_busy = false


func _preset_start() -> void:
	for sex: String in _targets():
		_val[sex] = _now[sex].duplicate()
		for bone: String in START:
			for i in 3:
				var turns: Array = START_F[bone] if sex == "f" and START_F.has(bone) else START[bone]
				_val[sex]["%s.%s" % [bone, TURNS[i][0]]] = float(turns[i])
	_show_values()


func _mouse(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_cam.around = wrapf(float(_cam.around) + event.relative.x * 0.4, -180.0, 180.0)
		_cam.height = clampf(float(_cam.height) + event.relative.y * 0.4, -89.0, 89.0)
		_show_values()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_cam.dist = clampf(float(_cam.dist) * (0.92 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.087), 20.0, 250.0)
		_show_values()


# ---------------------------------------------------------------- copy, paste, keep

## "cup_grip m | Thumb1 bend,side,twist | ... | cup out,along,... " per body, then the camera.
func _text() -> String:
	var out := PackedStringArray()
	for sex: String in ["m", "f"]:
		var parts := PackedStringArray(["cup_grip " + sex])
		for bone: String in _bones():
			parts.append(bone + " " + _numbers(_val[sex], bone + ".", TURNS))
		parts.append("cup " + _numbers(_val[sex], "cup.", CUP))
		out.append(" | ".join(parts))
	out.append("cup_grip cam | cam " + _numbers(_cam, "", CAM))
	return "\n".join(out)


func _numbers(from: Dictionary, prefix: String, names: Array) -> String:
	var nums := PackedStringArray()
	for n: Array in names:
		nums.append("%.1f" % float(from[prefix + str(n[0])]))
	return ",".join(nums)


func _read_text(text: String) -> bool:
	var found := false
	for line in text.split("\n"):
		var parts := line.strip_edges().split(" | ")
		var who := parts[0].trim_prefix("cup_grip ")
		if not parts[0].begins_with("cup_grip ") or not who in ["m", "f", "cam"]:
			continue
		found = true
		for i in range(1, parts.size()):
			var what := parts[i].get_slice(" ", 0)
			var nums := parts[i].get_slice(" ", 1).split(",")
			var names: Array = CAM if what == "cam" else (CUP if what == "cup" else TURNS)
			for k in mini(nums.size(), names.size()):
				var key := str(names[k][0])
				if who == "cam":
					_cam[key] = nums[k].to_float()
				elif _val[who].has(what + "." + key):
					_val[who][what + "." + key] = nums[k].to_float()
	if found:
		_show_values()
	return found


func _save() -> void:
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f:
		f.store_string(_text())


func _say(text: String) -> void:
	_note.text = text


func _text_label(text: String, parent: Control) -> Label:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	return l


func _button(text: String, parent: Control, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)
	return b
