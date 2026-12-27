extends CanvasLayer
## Black with "Loading..." while the scene reloads between the menu and a career (menu.gd `_go`): building the city keeps
## the picture still for a moment, and the frozen menu looked like a hang (owner, 2026-12-27). Lives under the root, so
## it outlives the reload; fades away once the new scene has drawn a few frames.

const SETTLE := 4        # frames of the new scene behind it (the first ones are slow: shaders, meshes)
const FADE := 0.35       # s

var _bg: ColorRect
var _frames := 0
var _loaded := false


## Reloads the scene behind the screen; at once in headless runs and recordings (tests, reels).
static func swap(tree: SceneTree) -> void:
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "":
		tree.paused = false
		tree.reload_current_scene()
		return
	var me := (load("res://scripts/loading_screen.gd") as GDScript).new() as CanvasLayer
	tree.root.add_child(me)


func _ready() -> void:
	layer = 119   # (under the studio splash)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = ColorRect.new()
	_bg.color = Color.BLACK
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bg)
	var text := HudKit.label(26, HudKit.INFO, _bg)
	text.text = tr("MENU_LOADING")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_frames += 1
	if not _loaded:
		if _frames >= 3:   # (it has been on the screen: now the picture may stand still)
			_loaded = true
			_frames = 0
			get_tree().paused = false
			get_tree().reload_current_scene()
	elif _frames > SETTLE:
		_bg.modulate.a -= minf(delta, 0.05) / FADE
		if _bg.modulate.a <= 0.0:
			queue_free()


## Nothing pressed meanwhile reaches the menu that is going away or the career coming up.
func _input(event: InputEvent) -> void:
	if _bg.modulate.a >= 1.0 and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
