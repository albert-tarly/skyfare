class_name Screenshot
extends CanvasLayer
## F11: the window as it is, saved as a PNG in the player's Pictures/Skyfare (owner, 2026-12-30), in the menu and in cut-ins too.
## A short note says where; it never gets into a picture. One node under the root, outlives scene reloads.

const SHOWN := 2.5          # s the note stays
const LOW := 130.0          # px from the bottom, over the key prompts

static var _started := false

var _note: PanelContainer
var _title: Label
var _where: Label
var _left := 0.0
var _busy := false


static func start(tree: SceneTree) -> void:
	if _started or DisplayServer.get_name() == "headless":
		return
	_started = true
	tree.root.add_child.call_deferred(Screenshot.new())


## Pictures/Skyfare, or the game's own folder where there are no Pictures.
static func folder() -> String:
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	return pictures.path_join("Skyfare") if pictures != "" else ProjectSettings.globalize_path("user://screenshots")


func _ready() -> void:
	name = "Screenshot"
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 111
	_note = HudKit.panel()
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_note)
	var box := HudKit.vbox(2, _note)
	_title = HudKit.label(18, HudKit.INFO, box)
	_where = HudKit.label(14, Color(0.8, 0.84, 0.92, 0.85), box)
	for l: Label in [_title, _where]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.visible = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("screenshot") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_take()


func _process(delta: float) -> void:
	if _note.visible:
		_left -= delta
		_note.visible = _left > 0.0


func _take() -> void:
	if _busy:
		return
	_busy = true
	_note.visible = false
	await RenderingServer.frame_post_draw
	var picture := get_tree().root.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	var now := Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")
	var file := folder().path_join("Skyfare_%s-%03d.png" % [now, Time.get_ticks_msec() % 1000])
	# (packing a PNG takes a good part of a second: not on the main thread)
	WorkerThreadPool.add_task(func() -> void:
		DirAccess.make_dir_recursive_absolute(folder())
		_saved.call_deferred(picture.save_png(file)))


func _saved(error: int) -> void:
	_busy = false
	_title.text = tr("SHOT_SAVED" if error == OK else "SHOT_FAILED")
	_where.text = folder()
	_note.reset_size()
	var screen := get_viewport().get_visible_rect().size
	_note.position = Vector2((screen.x - _note.size.x) * 0.5, screen.y - LOW - _note.size.y)
	_note.visible = true
	_left = SHOWN
	Sfx.play("k/tick_002", -14.0, 1.0, "Interface")
