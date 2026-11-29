extends CanvasLayer
## Rear-view mirror: a second camera inside the cab looking back at the passenger and the road behind.
## M (gamepad X) cycles the layout: corner inset -> 70/30 split screen -> off.

enum Mode { INSET, SPLIT, OFF }

var car: CharacterBody3D
var mode := Mode.INSET

var _frame: Panel
var _container: SubViewportContainer
var _viewport: SubViewport
var _cam: Camera3D


func _ready() -> void:
	layer = 1
	_frame = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.06)
	style.set_corner_radius_all(10)
	_frame.add_theme_stylebox_override("panel", style)
	add_child(_frame)

	_container = SubViewportContainer.new()
	_container.stretch = true
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(520, 170)
	_container.add_child(_viewport)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.05
	_cam.far = 1500.0
	_cam.cull_mask = 0xFFFFF & ~2   # skip render layer 2 (the taxi's own roof sign)
	_viewport.add_child(_cam)

	get_viewport().size_changed.connect(_apply_mode)
	_apply_mode()


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("mirror_view"):
		mode = ((mode + 1) % 3) as Mode
		_apply_mode()
	if car and mode != Mode.OFF:
		var t := car.global_transform
		# Front of the cab, at head height, looking backwards.
		_cam.global_transform = Transform3D(t.basis.rotated(t.basis.y, PI), t * Vector3(0, float(car.get("mirror_y")), -0.55))


func _apply_mode() -> void:
	var vs := get_viewport().get_visible_rect().size
	var rect: Rect2
	match mode:
		Mode.INSET:
			rect = Rect2(vs.x - 560.0, 18.0, 540.0, 180.0)
		Mode.SPLIT:
			rect = Rect2(0.0, vs.y * 0.7, vs.x, vs.y * 0.3)
		_:
			rect = Rect2()
	var shown := mode != Mode.OFF
	_frame.visible = shown
	_container.visible = shown
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if not shown:
		return
	var border := 5.0 if mode == Mode.INSET else 0.0
	_frame.position = rect.position - Vector2(border, border)
	_frame.size = rect.size + Vector2(border, border) * 2.0
	_container.position = rect.position
	_container.size = rect.size
