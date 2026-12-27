class_name SwingBag
extends Node3D
## The VIP woman's handbag (handbag.glb, jeremy, CC-BY: LICENSES.md) cut in two at load: the bag, and its
## handle on a hinge that swings by itself (owner: the handle must not just stick out). On the lap the bag
## stands upright on its bottom, square to the thighs, its front to the knees (owner, 2026-12-24: lying flat it was
## a muddle under the hands), the handle folded forward down its front, jumping with the car's
## bumps and turns; carried in the crook of the
## arm (cutscenes.gd) the whole bag swings under the forearm like a pendulum and the handle stays taut.
##
## `flat` (the couple's shoulder bag; owner 2026-12-27: standing, her folded arms went into it): lying on its back on
## the thighs, the bottom towards her, the clasp up, the handle hanging forward over the knees.
##
## The node itself is the lap frame (PaxActing.lap_spot: origin under the middle of the bag's bottom,
## long side along x, y up off the thighs, -z = the knees); `model` is the mesh in model units (scaled).
## Call step() every frame after moving it.

const MODEL := "res://assets/models/props/handbag.glb"
const UNITS_LONG := 5.51        # the model's long side (z)
const UNITS_THICK := Vector2(-0.325, 2.24)   # its thickness (x)
const UNITS_MID := 2.0          # model y of the bag's middle (bottom 0, handle top 9.98)
const SPLIT_Y := 4.5            # model y: triangles reaching above this are the handle
const LAP_LO := 1.75            # rad: on the lap, a bump lifts the handle at most this far (well past upright: it always falls forward) ...
const LAP_REST := 0.06          # ... and it rests folded forward, its end this much (rad) short of the thighs (_lap_hi)
const LAP_FOLD := 3.0           # rad/s: laid down from the carry (angle 0), it tips over to LAP_LO this fast
const FLAT_BACK := 0.15          # lying flat: this share of its height is behind the lap spot, towards her
const FLAT_DROOP := 0.22        # rad: ... and it droops this much past level with the thighs: they fall away to the knees
const FLAT_UP := 0.7             # rad: lying flat, a bump lifts the handle at most this far off the level
const DAMP := 2.2               # 1/s: how fast its swinging dies down
const SWING_MAX := 0.7          # rad: carried, the bag swings at most this far from hanging straight
const ACC_MAX := 40.0           # m/s2: a jump in position counts as no more than this

static var _body_mesh: ArrayMesh
static var _handle_mesh: ArrayMesh
static var _hinge_at := Vector3.ZERO    # model units: the handle's hinge (its feet on the bag's top)
static var _lap_hi := 2.4                # rad: the handle's rest on the lap, its end on the thighs in front of the bag
static var _top := 9.98                 # model units: the handle's top

var model := Node3D.new()        # model units, scaled to the bag's size
var hinge := Node3D.new()        # turns about model z (the bag's long side)
var size := 0.15                 # m, the long side
var flat := false                # lying on its back on the lap, not standing
var _lo := LAP_LO                # rad: how far a bump lifts the handle on the lap, and where it rests
var _hi := 2.4
var angle := 0.0              # the handle's turn about the hinge: 0 = straight out of the bag (model +y),
var spin := 0.0                  # + = towards model -x (lying on the lap: up, then forward)
var _d := Vector3.DOWN           # carried: from the hang point to the bag
var _v := Vector3.ZERO
var _last := Vector3.INF         # the handle's (or the hang point's) last world spot and speed
var _last_v := Vector3.ZERO
var _last_p := Vector3.INF
var _last_pv := Vector3.ZERO


func _init(long := 0.15, leather := Color(0.05, 0.05, 0.06), lying := false) -> void:
	name = "Handbag"
	size = long
	flat = lying
	if not _body_mesh:
		_split()
	add_child(model)
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh
	model.add_child(body)
	hinge.position = _hinge_at
	model.add_child(hinge)
	var handle := MeshInstance3D.new()
	handle.mesh = _handle_mesh
	handle.position = -_hinge_at
	hinge.add_child(handle)
	for mi: MeshInstance3D in [body, handle]:   # the leather in the look's colour, the clasp stays gold
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m and m.albedo_color.v < 0.5:
				m = m.duplicate()
				m.albedo_color = leather
				m.roughness = 0.5
				mi.set_surface_override_material(s, m)
	model.transform = lap_local()
	_hi = _lap_hi
	if flat:   # (+ = up here: it droops until its end is on the thighs)
		_lo = -asin(clampf((UNITS_THICK.y - _hinge_at.x) / (_top - _hinge_at.y), 0.0, 1.0)) - FLAT_DROOP
		_hi = FLAT_UP
	angle = _lo if flat else _hi


## The model standing upright in the lap frame (model x = thickness -> towards her (+z), y = bottom to handle -> up,
## z = long side -> -x).
func lap_local() -> Transform3D:
	var k := size / UNITS_LONG
	if flat:   # (model x = its back -> down, y = bottom to handle -> towards the knees, z -> x)
		var lying := Basis(Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0))
		return Transform3D(lying.scaled(Vector3.ONE * k), Vector3(0.0, UNITS_THICK.y * k, FLAT_BACK * _body_mesh.get_aabb().end.y * k))
	var b := Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(-1.0, 0.0, 0.0))
	return Transform3D(b.scaled(Vector3.ONE * k), Vector3(0.0, 0.0, -(UNITS_THICK.x + UNITS_THICK.y) * 0.5 * k))


## Its height on the lap (m, unscaled), without the handle: where hands rest on it.
func lap_top() -> float:
	if flat:
		return (UNITS_THICK.y - UNITS_THICK.x) * size / UNITS_LONG
	return _body_mesh.get_aabb().end.y * size / UNITS_LONG


## Carried: where the model goes (world) hanging from `point` (the top of the handle, on the forearm),
## the forearm `along` passing through the handle's arch; `sc` = the person's scale.
func hang_xf(point: Vector3, along: Vector3, sc: float) -> Transform3D:
	var up := -_d
	var z := (along - up * along.dot(up)).normalized()
	if z.length() < 0.5:
		z = up.cross(Vector3.RIGHT).normalized()
	var root := Basis(up.cross(z), up, z)
	# model x (thickness) -> z (the arm goes through the arch), y -> up, z (long side) -> -x
	var b := root * Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(-1.0, 0.0, 0.0))
	var k := size / UNITS_LONG * sc
	var top := Vector3((UNITS_THICK.x + UNITS_THICK.y) * 0.5, _top, 0.0)
	return Transform3D(b.scaled(Vector3.ONE * k), point - b * top * k)


## Carried: the bag swings from `point` (world) like a pendulum, pushed by how the point moves.
func swing(point: Vector3, dt: float, sc: float) -> void:
	if dt <= 0.0:
		return
	var acc := Vector3.ZERO
	if _last_p != Vector3.INF:
		var v := (point - _last_p) / dt
		acc = ((v - _last_pv) / dt).limit_length(ACC_MAX)
		_last_pv = v
	_last_p = point
	var length := (_top - UNITS_MID) * size / UNITS_LONG * sc
	var g := Vector3.DOWN * 9.8 - acc
	var pull := (g - _d * g.dot(_d)) / maxf(length, 0.02)
	_v = (_v + pull * dt) * exp(-DAMP * dt)
	_v -= _d * _v.dot(_d)
	_d = (_d + _v * dt).normalized()
	if _d.angle_to(Vector3.DOWN) > SWING_MAX:   # (into the body or the leg: it stops there)
		var axis := Vector3.DOWN.cross(_d).normalized()
		_d = Vector3.DOWN.rotated(axis, SWING_MAX)
		_v -= _d * _v.dot(_d)
		_v *= 0.3


## The handle's hinge, after the bag was placed this frame. `taut`: it hangs from the handle (carried).
func step(dt: float, taut := false) -> void:
	if dt <= 0.0:
		return
	if taut:
		angle = lerpf(angle, 0.0, 1.0 - exp(-dt * 12.0))
		spin = 0.0
	else:
		var gb := model.global_basis
		var at := hinge.global_position
		var acc := Vector3.ZERO
		if _last != Vector3.INF:
			var v := (at - _last) / dt
			acc = ((v - _last_v) / dt).limit_length(ACC_MAX)
			_last_v = v
		_last = at
		var axis := (gb * Vector3(0.0, 0.0, 1.0)).normalized()
		var r := (gb * (Basis(Vector3(0.0, 0.0, 1.0), angle) * Vector3.UP)).normalized()
		var length := (_top - _hinge_at.y) * 0.55 * gb.y.length()
		var g := Vector3.DOWN * 9.8 - acc
		spin += r.cross(g).dot(axis) / maxf(length, 0.02) * dt
		spin *= exp(-DAMP * dt)
		angle += spin * dt
		if angle < _lo - 0.05 and not flat:   # just let go of (carried: 0): she lays it over
			angle = minf(angle - spin * dt + LAP_FOLD * dt, _lo)
			spin = 0.0
		elif angle < _lo:
			angle = _lo
			spin = -spin * 0.25
		elif angle > _hi:
			angle = _hi
			spin = -spin * 0.25
	hinge.basis = Basis(Vector3(0.0, 0.0, 1.0), angle)
	if taut:
		_last = Vector3.INF


## Cuts the model in two: triangles reaching above SPLIT_Y on its leather surface are the handle; the
## hinge is where the handle meets the bag (its lowest point, the middle of its thickness).
static func _split() -> void:
	var scene: Node = (load(MODEL) as PackedScene).instantiate()
	var src := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	_body_mesh = ArrayMesh.new()
	_handle_mesh = ArrayMesh.new()
	var low := INF
	var xs := Vector2(INF, -INF)
	var top := -INF
	for si in src.get_surface_count():
		var a := src.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var parts := [SurfaceTool.new(), SurfaceTool.new()]   # body, handle
		var used := [false, false]
		for st: SurfaceTool in parts:
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(src.surface_get_material(si))
		for t in range(0, idx.size(), 3):
			var hi := maxf(v[idx[t]].y, maxf(v[idx[t + 1]].y, v[idx[t + 2]].y))
			var which := 1 if hi > SPLIT_Y else 0
			used[which] = true
			for j in 3:
				var i := idx[t + j]
				if which == 1:
					low = minf(low, v[i].y)
					top = maxf(top, v[i].y)
					xs = Vector2(minf(xs.x, v[i].x), maxf(xs.y, v[i].x))
				if not nrm.is_empty():
					parts[which].set_normal(nrm[i])
				if not uv.is_empty():
					parts[which].set_uv(uv[i])
				parts[which].add_vertex(v[i])
		if used[0]:
			(parts[0] as SurfaceTool).commit(_body_mesh)
		if used[1]:
			(parts[1] as SurfaceTool).commit(_handle_mesh)
	_hinge_at = Vector3((xs.x + xs.y) * 0.5, low, 0.0)
	_top = top
	_lap_hi = PI - acos(clampf(low / (top - low), 0.0, 1.0)) - LAP_REST
	scene.free()
