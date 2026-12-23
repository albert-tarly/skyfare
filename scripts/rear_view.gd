extends CanvasLayer
## Rear-view mirror: a second camera inside the cab looking back at the passenger and the road behind,
## shown flipped like a real mirror. Its left edge catches a slice of the driver's own face (the right
## eye), as a real mirror does. From 50 % damage the mirror glass is cracked (CarFx.cracked).
## M (gamepad X) cycles the layout: corner inset -> 70/30 split screen -> off.

enum Mode { INSET, SPLIT, OFF }

const DRIVER_SCALE := 0.6       # same size as the passenger
const DRIVER_DIST := 0.085      # face distance from the mirror camera (close: the eye is big)
# Point on the face (person holder space, unscaled) that sits on the frame edge: eye height,
# a sixth of the face width right of centre, so the right third of the face is in view.
const DRIVER_CUT := Vector3(0.027, 1.655, -0.2)

var car: CharacterBody3D
var mode := Mode.INSET

var _frame: Panel
var _view: TextureRect
var _crack: Control
var _crack_lines: Array[PackedVector2Array] = []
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

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(540, 180)
	add_child(_viewport)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.02   # the driver's face is very close
	_cam.far = 1500.0
	_cam.cull_mask = 0xFFFFF & ~2 & ~CarFx.LAYER_DRIVER_OUT   # skip render layer 2 (the taxi's own body, roof sign and
	# plate) and the driver seen from outside (the mirror has its own, turned to it)
	_viewport.add_child(_cam)
	# Dim dashboard glow on the driver's face (lights only the mirror-only driver layer).
	var face_light := OmniLight3D.new()
	face_light.light_cull_mask = CarFx.LAYER_DRIVER
	face_light.omni_range = 1.2
	face_light.light_energy = 0.3
	face_light.light_color = Color(0.9, 0.93, 1.0)
	face_light.position = Vector3(0.0, 0.15, 0.35)   # above and behind the mirror
	_cam.add_child(face_light)

	_view = TextureRect.new()
	_view.texture = _viewport.get_texture()
	_view.flip_h = true             # a mirror, not a camera: left stays left
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_crack = Control.new()
	_crack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crack.draw.connect(_draw_crack)
	add_child(_crack)

	get_viewport().size_changed.connect(_apply_mode)
	_apply_mode()


func _process(_delta: float) -> void:
	# (not during a cut-in or in the room: the mirror is hidden there)
	if Input.is_action_just_pressed("mirror_view") and car and not bool(car.get("scripted")):
		mode = ((mode + 1) % 3) as Mode
		_apply_mode()
	if not car or mode == Mode.OFF:
		return
	# The mirror is fixed to the (tilting) body: the cab stays still in the frame and the horizon
	# rolls instead. Front of the cab, at head height, looking backwards.
	var body: Node3D = car.call("body")
	var t := body.global_transform
	_cam.global_transform = Transform3D(t.basis.rotated(t.basis.y.normalized(), PI), t * Vector3(0, float(car.get("mirror_y")), -0.55))
	_place_driver(t)
	var fx: CarFx = car.get("fx")
	var cracked := fx != null and fx.cracked
	if cracked and _crack_lines.is_empty():
		_crack_lines = CarFx.crack_lines(Vector2(randf_range(0.55, 0.85), randf_range(0.3, 0.7)), _crack.size.x / maxf(_crack.size.y, 1.0))
		_crack.queue_redraw()
	elif not cracked and not _crack_lines.is_empty():
		_crack_lines.clear()
		_crack.queue_redraw()


## The driver looks into the mirror; the frame's left edge (the right edge of the unflipped image)
## cuts through his face so only its right third, with the right eye, shows.
func _place_driver(t: Transform3D) -> void:
	var driver: Node3D = car.get("driver")
	if not driver:
		return
	var vsz := Vector2(_viewport.size)
	var half_h := tan(deg_to_rad(_cam.fov) / 2.0) * DRIVER_DIST
	var half_w := half_h * vsz.x / vsz.y
	var edge := Vector3(half_w, 0.0, -DRIVER_DIST)
	var edge_world := _cam.global_transform * edge
	var to_cam := -(_cam.global_transform.basis * edge).normalized()
	var b := Basis.looking_at(to_cam, t.basis.y.normalized())   # face (-Z) towards the mirror
	# He sits (Car._build_driver): frame his eye where it is in the still seated pose, with the head
	# turned as the standing measurement had it. The lean (car.gd poses him every step) then moves
	# the head inside the frame, pivoting at the hips with the knees still.
	var h0: Transform3D = driver.get_meta("head_standing", Transform3D())
	var h1: Transform3D = driver.get_meta("head_seated", Transform3D())
	var eye := h1 * (h0.affine_inverse() * DRIVER_CUT)
	var turn := h1.basis.orthonormalized() * h0.basis.orthonormalized().inverse()
	var hb := b * turn.inverse()
	driver.global_transform = Transform3D(hb.scaled(Vector3.ONE * DRIVER_SCALE), edge_world - hb * (eye * DRIVER_SCALE))


func _draw_crack() -> void:
	var sz := _crack.size
	for line in _crack_lines:
		var pts := PackedVector2Array()
		for p in line:
			pts.append(p * sz)
		_crack.draw_polyline(pts, Color(0, 0, 0, 0.4), 3.0, true)
		_crack.draw_polyline(pts, Color(0.95, 0.98, 1.0, 0.85), 1.2, true)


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
	_view.visible = shown
	_crack.visible = shown
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if not shown:
		return
	var border := 5.0 if mode == Mode.INSET else 0.0
	_frame.position = rect.position - Vector2(border, border)
	_frame.size = rect.size + Vector2(border, border) * 2.0
	_viewport.size = Vector2i(rect.size)
	for c: Control in [_view, _crack]:
		c.position = rect.position
		c.size = rect.size
	_crack.queue_redraw()
