extends CanvasLayer
## Rear-view mirror: a second camera inside the cab looking back at the passenger and the road behind,
## shown flipped like a real mirror. Its left edge catches a slice of the driver's own face (the right
## eye), as a real mirror does. From 50 % damage the mirror glass is cracked (CarFx.cracked).
## M (gamepad X) cycles the layout: corner inset -> 70/30 split screen -> off.

enum Mode { INSET, SPLIT, OFF }

const DRIVER_SCALE := 0.6       # same size as the passenger
const MIRROR_FOV := 50.0       # deg, up and down (was 62: too wide-angle; owner 2026-12-25)
const MIRROR_TURN := 2.5       # deg the mirror is set towards the driver ...
const MIRROR_DOWN := 3.0       # ... and tipped down, so that the narrower view keeps the passengers' laps
# The middle of the face between the eyes (person space, unscaled): the picture's edge cuts it there (owner: half a face in the
# regular pose), this far (m) from the mirror.
const DRIVER_CUT := Vector3(0.0, 1.655, -0.2)
const DRIVER_FAR := 0.27
const HEAD_TURN_MAX := 1.13    # rad, 65 deg: no further over the shoulder than a neck goes (the wide mirror asks for more)

# The punch (owner 2026-12-24: he never saw the driver hit the top panel): driver_punch.gd moves the arm (the studio's motion,
# tools/render_punch.gd), here come the sparks and an orange flash in the cab where the fist lands. needs.gd starts it
# Needs.PUNCH_SWING before the bang (= DriverPunch.HIT).
const DriverPunch := preload("res://scripts/driver_punch.gd")
# The driver throws themself back as they hit, and comes into the picture: the whole angry face ends up here (m from the mirror:
# to their side, up, to the rear) and no longer dwarfs the fist (owner 2026-12-25).
const PUNCH_FACE := Vector3(0.13, 0.0, -0.25)
const PUNCH_COCK := Vector3(0.28, 0.32, -0.26)
# The hit, in front of them rather than overhead, half as far to the side of the head as at first (owner): m in their own size,
# x from the middle of the body, z from the shoulder sitting upright. The height is worked out for each body:
# the knuckles land at the picture's top edge (PUNCH_EDGE of the way up from the middle).
const PUNCH_X := 0.24
const PUNCH_Z := -0.14
const PUNCH_EDGE := 0.96
const KNUCKLES := Vector3(0.02, 0.12, 0.0)   # from the wrist, the fist up

var car: CharacterBody3D
var _seated: Node3D               # whose _seated_head it is
var _face := Vector3.ZERO          # where the face is now (m, like PUNCH_FACE)
var _seated_head := Transform3D()
var _punch_t := -1.0
var _held := 0.0
var _punch: DriverPunch
var _punch_spot := Vector3.ZERO      # the wrist at the hit, in the mirror camera's space
var _punch_light: OmniLight3D
var mode := Mode.INSET

var _frame: Panel
var _view: TextureRect
var _crack: Control
var _crack_lines: Array[PackedVector2Array] = []
var _viewport: SubViewport
var _cam: Camera3D
var _every_other := false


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
	_cam.fov = MIRROR_FOV
	_cam.near = 0.02   # the driver's face is very close
	_cam.far = 1500.0
	_cam.cull_mask = 0xFFFFF & ~CarFx.LAYERS_OUTSIDE & ~CarFx.LAYER_DRIVER_OUT   # skip render layer 2 (the taxi's own body, roof sign and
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
	_crack.modulate.a = CarFx.CRACK_OPACITY
	_crack.clip_contents = true    # the lines run past the glass: cut them at its edge
	_crack.draw.connect(_draw_crack)
	add_child(_crack)

	get_viewport().size_changed.connect(_apply_mode)
	add_to_group("quality")
	apply_quality()
	_apply_mode()


## Low graphics: a new picture every other frame only (the mirror is the whole city drawn once more).
func apply_quality() -> void:
	_every_other = Career.quality() == "low"
	_apply_mode()


func _process(delta: float) -> void:
	# (not during a cut-in or in the room: the mirror is hidden there)
	# A tap: held, the button is the front view (chase_camera.gd HOLD).
	if Input.is_action_just_pressed("mirror_view"):
		_held = 0.0
	elif Input.is_action_pressed("mirror_view"):
		_held += delta
	if Input.is_action_just_released("mirror_view") and _held < 0.3 and car and not bool(car.get("scripted")):
		mode = ((mode + 1) % 3) as Mode
		_apply_mode()
	if not car or mode == Mode.OFF:
		return
	if _every_other:
		var due := Engine.get_process_frames() % 2 == 0
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if due else SubViewport.UPDATE_DISABLED
	# The mirror is fixed to the (tilting) body: the cab stays still in the frame and the horizon
	# rolls instead. Front of the cab, at head height, looking backwards.
	var body: Node3D = car.call("body")
	var t := body.global_transform
	_cam.global_transform = _straight(t)
	_cam.global_basis = _cam.global_basis.rotated(t.basis.y.normalized(), -deg_to_rad(MIRROR_TURN))
	_cam.rotate_object_local(Vector3.RIGHT, -deg_to_rad(MIRROR_DOWN))
	_place_driver(t)
	_swing_fist(delta)
	var fx: CarFx = car.get("fx")
	var cracked := fx != null and fx.cracked
	if cracked and _crack_lines.is_empty():
		_crack_lines = CarFx.crack_lines(Vector2(randf_range(0.55, 0.85), randf_range(0.3, 0.7)), _crack.size.x / maxf(_crack.size.y, 1.0))
		_crack.queue_redraw()
	elif not cracked and not _crack_lines.is_empty():
		_crack_lines.clear()
		_crack.queue_redraw()


## The mirror's place, looking straight back along the car (before MIRROR_TURN).
func _straight(t: Transform3D) -> Transform3D:
	return Transform3D(t.basis.rotated(t.basis.y.normalized(), PI), t * Vector3(0, float(car.get("mirror_y")), -0.55))


## The driver sits facing the road, head and all (owner 2026-12-25: they used to be turned to the mirror); only glances
## (driver_acting.gd) turn the head to it. At the punch they look up at the panel.
func _place_driver(t: Transform3D) -> void:
	var driver: Node3D = car.get("driver")
	if not driver:
		return
	var side := atan(tan(deg_to_rad(_cam.fov) / 2.0) * float(_viewport.size.x) / float(_viewport.size.y)) + deg_to_rad(MIRROR_TURN)   # the picture's edge
	side += 0.045 * smoothstep(0.9, 1.25, side)   # (the wide mirror stretches its edges: a little further out there)
	var rest := Vector3(sin(side), 0.0, -cos(side)) * DRIVER_FAR
	var still := minf(side, HEAD_TURN_MAX)
	if driver != _seated:
		_seated = driver
		_seated_head = car.call("driver_head")
	# (thrown back at the punch: the whole face comes into the picture)
	_face = rest.lerp(PUNCH_FACE, DriverPunch.lean(_punch_t))
	# They sit (Car._build_driver): frame the eye where it is in the still seated pose, with the head
	# upright as the standing measurement had it. The lean (car.gd poses them every step) then moves
	# the head inside the frame, pivoting at the hips with the knees still.
	var h0: Transform3D = driver.get_meta("head_standing", Transform3D())
	var h1: Transform3D = driver.get_meta("head_seated", Transform3D())
	var eye := _seated_head * (h0.affine_inverse() * DRIVER_CUT)
	var tilt := h1.basis.orthonormalized() * h0.basis.orthonormalized().inverse()
	var hb := t.basis.orthonormalized() * tilt.inverse()
	driver.global_transform = Transform3D(hb.scaled(Vector3.ONE * DRIVER_SCALE), _straight(t) * _face - hb * (eye * DRIVER_SCALE))
	car.set("mirror_turn", still)


## The driver's fist goes for the panel now.
func punch() -> void:
	_punch_t = 0.0


func _swing_fist(delta: float) -> void:
	if _punch_t < 0.0:
		return
	var driver: Node3D = car.get("driver")
	if not driver:
		_punch_t = -1.0
		return
	if not _punch or _punch.person != driver:
		_punch = DriverPunch.new(driver)
		_punch.cock_at = PUNCH_COCK
	if not _punch_light:
		_punch_light = OmniLight3D.new()
		_punch_light.light_color = Color(1.0, 0.6, 0.2)
		_punch_light.omni_range = 1.6
		_punch_light.light_cull_mask = CarFx.LAYER_DRIVER | CarFx.LAYER_PASSENGER
		_cam.add_child(_punch_light)
	if _punch_t == 0.0:
		_aim_punch()
	_punch.spot = driver.global_transform.affine_inverse() * (_cam.global_transform * _punch_spot)
	var was := _punch_t
	_punch_t += delta
	var since := _punch_t - DriverPunch.HIT
	if was < DriverPunch.HIT and since >= 0.0:
		_fist_sparks(_knuckles())
	_punch_light.light_energy = 0.22 * exp(-since * 9.0) * (0.6 + 0.4 * sin(since * 90.0)) if since >= 0.0 else 0.0
	car.set("punch_lean", DriverPunch.lean(_punch_t))
	if not _punch.pose(_punch_t):
		_punch_t = -1.0
		_punch_light.light_energy = 0.0


## Where the fist lands, for this driver leaning as they are now (they aren't thrown back yet).
func _aim_punch() -> void:
	var person := _punch.person.global_transform
	person.origin += _straight((car.call("body") as Node3D).global_transform).basis * (PUNCH_FACE - _face)
	var to_cam := _cam.global_transform.affine_inverse() * person
	var at := Vector3(PUNCH_X, 0.0, _punch.hit_spot().z - _punch.hit_at.z * _punch.reach() + PUNCH_Z)
	at.y = _punch.hit_spot().y - _punch.hit_at.y * _punch.reach()
	for i in 6:
		var k := to_cam * (at + KNUCKLES)
		at.y -= (k.y + k.z * tan(deg_to_rad(_cam.fov) / 2.0) * PUNCH_EDGE) / to_cam.basis.get_scale().y
	_punch_spot = to_cam * at


## Where the fist meets the panel, seen from the mirror.
func _knuckles() -> Vector3:
	return _cam.global_transform.affine_inverse() * (_punch.person.global_transform * (_punch.spot + KNUCKLES))


## Small sparks off the panel, for the mirror alone (the ones outside are Needs._punch's).
func _fist_sparks(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = 70
	p.lifetime = 0.6
	var box := BoxMesh.new()
	box.size = Vector3(0.0014, 0.012, 0.0014)
	box.material = (CarFx._spark_mesh() as BoxMesh).material
	p.mesh = box
	p.layers = CarFx.LAYER_DRIVER
	p.local_coords = true
	p.direction = Vector3(-0.25, -0.35, -1.0)   # (into the cab: the ones coming at the mirror looked like planks)
	p.spread = 50.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.75
	p.gravity = Vector3(0.0, -1.2, 0.0)
	p.particle_flag_align_y = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.7))
	ramp.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	ramp.add_point(0.5, Color(1.0, 0.65, 0.15))
	p.color_ramp = ramp
	_cam.add_child(p)
	p.position = at
	_punch_light.position = at + Vector3(-0.05, 0.0, 0.08)   # (beside the fist, not in it)
	p.emitting = true
	p.finished.connect(p.queue_free)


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
