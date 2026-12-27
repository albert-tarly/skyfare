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
const FLAT_BACK := 0.03          # m: lying flat, its bottom edge is this far behind the lap spot, towards her
const FLAT_FORWARD := 0.08       # m: it lies this far towards the knees from the lap spot (PaxActing._place_lap; the hands go with it)
const STRAP_AIR := 0.004        # m: the handle of a bag lying flat is laid over her legs with this much air (over_knees)
const STRAP_AGAIN := 0.003      # m: laid again once a knee has moved this far, STRAP_EVERY s apart at the most
const STRAP_EVERY := 0.1
const FLAT_SLOPE := 0.21        # rad: the tops of the thighs fall this much towards the knees (measured on the couple's three women)
const ROUND_EDGE := 0.02       # m: an arm further in than this from an edge goes over the top (out_of)
const FLAT_UP := 0.35            # rad: lying flat, a bump lifts the handle at most this far off the level
const DAMP := 2.2               # 1/s: how fast its swinging dies down
const SWING_MAX := 0.7          # rad: carried, the bag swings at most this far from hanging straight
const ACC_MAX := 40.0           # m/s2: a jump in position counts as no more than this

static var _body_mesh: ArrayMesh
static var _handle_mesh: ArrayMesh
static var _legs_of := {}       # body model -> leg_points()
static var _fine_arrays := []
static var _handle_fine: ArrayMesh      # the same in short pieces, to bend (lying flat)
static var _hinge_at := Vector3.ZERO    # model units: the handle's hinge (its feet on the bag's top)
static var _lap_hi := 2.4                # rad: the handle's rest on the lap, its end on the thighs in front of the bag
static var _back: Array[Vector2] = [Vector2(2.24, 0.0), Vector2(1.2, 4.5)]   # model units (x, y): its back face's edge at the bottom and at the clasp end
static var _top := 9.98                 # model units: the handle's top

var model := Node3D.new()        # model units, scaled to the bag's size
var hinge := Node3D.new()        # turns about model z (the bag's long side)
var size := 0.15                 # m, the long side
var flat := false                # lying on its back on the lap, not standing
var _lo := LAP_LO                # rad: how far a bump lifts the handle on the lap, and where it rests
var _hi := 2.4
var angle := 0.0              # the handle's turn about the hinge: 0 = straight out of the bag (model +y),
var spin := 0.0                  # + = towards model -x (lying on the lap: up, then forward)
var _strap: MeshInstance3D       # the handle's mesh; lying flat, bent over her legs
var _legs: Array = []            # her legs' vertices: [[bone, weight, spot in the bone's space], ...] each
var _laid := [Vector3.INF, Vector3.INF]   # where the knees were (from the bag) when it was last laid
var _wait := 0.0
var _slope := FLAT_SLOPE         # rad: lying flat, how it lies on her own thighs, and how far above the lap spot (m)
var _lift := 0.0
var cost := 0                    # usec the last laying took (tools/render_couple.gd --pierce)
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
		_find_back()
	add_child(model)
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh
	model.add_child(body)
	hinge.position = _hinge_at
	model.add_child(hinge)
	var handle := MeshInstance3D.new()
	handle.mesh = _fine_handle() if flat else _handle_mesh
	_strap = handle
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
	if flat:   # (+ = up here; laid over the knees by its mesh: over_knees)
		_lo = 0.0
		_hi = FLAT_UP
	angle = _lo if flat else _hi


## The handle of a bag lying on the lap, laid over her legs like a strap: tight over the knees, then down the shins, never
## into them (owner 2026-12-28: a fixed bend went through the knees). `xf` = the lap frame in person space.
func over_knees(person: Node3D, xf: Transform3D, dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	var sk := Models._skeleton(person)
	var bones: Array = person.get_meta("bones")
	var inv := xf.affine_inverse()
	var knees := [inv * (bones[sk.find_bone("LowerLeg.L")] as Transform3D).origin, inv * (bones[sk.find_bone("LowerLeg.R")] as Transform3D).origin]
	if (knees[0] as Vector3).distance_to(_laid[0]) < STRAP_AGAIN and (knees[1] as Vector3).distance_to(_laid[1]) < STRAP_AGAIN:
		return
	var began := Time.get_ticks_usec()
	var first: bool = _laid[0] == Vector3.INF
	_laid = knees
	_wait = STRAP_EVERY
	var body := int(person.get_meta("model", -1))
	if _legs.is_empty():
		warm(person)
		_legs = _legs_of[body]
	var k := size / UNITS_LONG
	# Her legs under the bag and the handle, from the side in the lap frame: x = towards the knees, y = up.
	var side := PackedVector2Array()
	for v: Array in _legs:
		var q := Vector3.ZERO
		for w: Array in v:
			q += (bones[w[0]] as Transform3D) * (w[2] as Vector3) * float(w[1])
		q = inv * q
		side.append(Vector2(-q.z, q.y) if absf(q.x) < size * 0.5 + 0.03 else Vector2(0.0, -9.0))
	_seat(side, 1.0 if first else 0.3)
	model.transform = lap_local()
	var at := model.transform   # model units -> lap frame
	var from := at * _hinge_at
	var start := Vector2(-from.z, from.y)
	for i in range(side.size() - 1, -1, -1):
		if side[i].x < start.x - 0.01 or side[i].y < -1.0:
			side.remove_at(i)
	var hang := (inv.basis * Vector3.DOWN).normalized()   # (straight down, from the side)
	var sag := Vector2(-hang.z, hang.y).angle() + 0.12
	var box := _handle_mesh.get_aabb()
	var hull := Geometry2D.convex_hull(side)
	var fat := Geometry2D.offset_polygon(hull, box.size.x * 0.5 * k + STRAP_AIR, Geometry2D.JOIN_ROUND) if hull.size() > 3 else []
	var way: PackedVector2Array = fat[0] if not fat.is_empty() else PackedVector2Array()
	var long := (_top - _hinge_at.y) * k
	# From corner to corner of what is in its way, the highest still ahead first; then it hangs.
	var way_pts := PackedVector2Array([start])
	var here := start
	var left := long
	var was := 0.6 - sag   # rad above hanging: it only ever bends down, round the outside of the legs (the shins may lean back)
	while left > 0.001:
		var best := Vector2.ZERO
		var ang := 0.0
		for q in way:
			var to := q - here
			var up := wrapf(to.angle() - sag, -PI, PI)
			if to.length() > (0.012 if way_pts.size() == 1 else 0.0005) and up > ang and up < was + 0.001:
				ang = up
				best = to
		if best == Vector2.ZERO:
			best = Vector2.from_angle(sag) * left
		was = ang
		here += best.limit_length(left)
		left -= best.length()
		way_pts.append(here)
	var line := PackedVector2Array([start])
	var leg := 0
	var gone := 0.0
	for i in range(1, STEPS + 1):
		var want := long * i / STEPS
		while leg < way_pts.size() - 2 and gone + way_pts[leg].distance_to(way_pts[leg + 1]) < want:
			gone += way_pts[leg].distance_to(way_pts[leg + 1])
			leg += 1
		line.append(way_pts[leg] + (way_pts[leg + 1] - way_pts[leg]).normalized() * (want - gone))
	_bend(line, at, k)
	cost = Time.get_ticks_usec() - began


const STEPS := 32
const LEG_FRONT := 0.05         # m: bind space, the front of the legs (Skirt.MIDDLE)


## The slow part of over_knees, once per body model: made after the launch (WarmUp), so nobody sits down with a hitch.
static func warm(person: Node3D) -> void:
	var body := int(person.get_meta("model", -1))
	if _legs_of.has(body):
		return
	if not _body_mesh:
		_split()
		_find_back()
	_fine_handle()
	_legs_of[body] = leg_points(Models._skeleton(person))


## Finds how the bag's back face rests on the legs from the side: over everything under it, its middle as low as it gets.
func _seat(side: PackedVector2Array, share: float) -> void:
	var from := -FLAT_BACK
	var to := from + _back[0].distance_to(_back[1]) * size / UNITS_LONG
	var near := PackedVector2Array()
	for q in side:
		if q.y > -1.0 and q.x > from and q.x < to:
			near.append(q)
	var hull := Geometry2D.convex_hull(side)
	for j in hull.size() - 1:   # (and the outline where the bag's two ends are: the vertices are far apart)
		for x: float in [from, to]:
			var a := hull[j]
			var b := hull[j + 1]
			if (a.x - x) * (b.x - x) < 0.0 and minf(a.y, b.y) > -1.0:
				near.append(a.lerp(b, (x - a.x) / (b.x - a.x)))
	if near.size() < 3:
		return
	var mid := (from + to) * 0.5
	var best := Vector2(INF, 0.0)   # (height at the middle, slope)
	for i in 9:   # (never level: with a thick hem under it, it would stick out over the knees)
		var s := 0.14 + i * 0.025
		var h := -INF
		for q in near:
			h = maxf(h, q.y + tan(s) * (q.x - mid))
		if h < best.x:
			best = Vector2(h, s)
	_slope = lerpf(_slope, best.y, share)
	_lift = lerpf(_lift, best.x + tan(best.y) * (mid - from) + 0.001, share)


## The handle cut into short pieces along its length, so it bends round a knee instead of cutting the corner.
static func _fine_handle() -> ArrayMesh:
	if _handle_fine:
		return _handle_fine
	_handle_fine = ArrayMesh.new()
	var most := (_top - _hinge_at.y) / 14.0
	for s in _handle_mesh.get_surface_count():
		var a := _handle_mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var todo := []
		for i in range(0, v.size(), 3):
			todo.append([v[i], v[i + 1], v[i + 2], n[i], n[i + 1], n[i + 2]])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(_handle_mesh.surface_get_material(s))
		while not todo.is_empty():
			var f: Array = todo.pop_back()
			var e := 0   # its tallest edge
			for j in 3:
				if absf(f[j].y - f[(j + 1) % 3].y) > absf(f[e].y - f[(e + 1) % 3].y):
					e = j
			var g := (e + 1) % 3
			var o := (e + 2) % 3
			if absf(f[e].y - f[g].y) <= most:
				for j in 3:
					st.set_normal(f[j + 3])
					st.add_vertex(f[j])
				continue
			var m: Vector3 = (f[e] + f[g]) * 0.5
			var mn: Vector3 = (f[e + 3] + f[g + 3]).normalized()
			todo.append([f[e], m, f[o], f[e + 3], mn, f[o + 3]])
			todo.append([m, f[g], f[o], mn, f[g + 3], f[o + 3]])
		st.index()
		st.commit(_handle_fine)
		_fine_arrays.append(_handle_fine.surface_get_arrays(s))
	return _handle_fine


## Bends the handle's mesh along `line` (lap frame from the side, equal steps from the hinge).
func _bend(line: PackedVector2Array, at: Transform3D, k: float) -> void:
	var inv := at.affine_inverse()
	var spots := PackedVector2Array()   # the same in model units (x = through the bag, y = towards the knees)
	for q in line:
		var m := inv * Vector3(0.0, q.y, -q.x)
		spots.append(Vector2(m.x, m.y))
	var out := ArrayMesh.new()
	_fine_handle()
	for s in _fine_arrays.size():
		var a: Array = (_fine_arrays[s] as Array).duplicate()
		var v := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()   # (or the straight handle itself would bend)
		var n := (a[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		for i in v.size():
			var f := clampf((v[i].y - _hinge_at.y) / (_top - _hinge_at.y), 0.0, 1.0) * STEPS
			var c := mini(floori(f), STEPS - 1)
			var spot := spots[c].lerp(spots[c + 1], f - c)
			var way := (spots[mini(c + 2, STEPS)] - spots[maxi(c - 1, 0)]).normalized()   # (y of the straight handle turns to this)
			spot += Vector2(way.y, -way.x) * (v[i].x - _hinge_at.x)
			v[i] = Vector3(spot.x, spot.y, v[i].z)
			n[i] = n[i].rotated(Vector3(0.0, 0.0, 1.0), Vector2(0.0, 1.0).angle_to(way))
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, _fine_handle().surface_get_material(s))
	_strap.mesh = out


## The vertices on the front of her thighs and shins (the top, seated: all a bag or strap can touch), clothes too (a skirt
## as it lies: Skirt), each as [[bone, weight, spot in the bone's space], ...].
static func leg_points(sk: Skeleton3D) -> Array:
	var out := []
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh or not mi.skin or not mi.visible:
			continue
		var bone := PackedInt32Array()   # per bind
		var is_leg := PackedByteArray()
		for b in mi.skin.get_bind_count():
			var nm := str(mi.skin.get_bind_name(b))
			bone.append(sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b))
			is_leg.append(1 if bone[b] >= 0 and sk.get_bone_name(bone[b]).contains("Leg") else 0)
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_BONES] == null:
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var fronts := vs   # (what is in front is told by the clothes as made)
			if mi.mesh.get_blend_shape_count() > 0 and mi.mesh.get_blend_shape_name(0) == &"seated":
				vs = mi.mesh.surface_get_blend_shape_arrays(s)[0][Mesh.ARRAY_VERTEX]
			var bi := PackedInt32Array(arr[Mesh.ARRAY_BONES])
			var ws := PackedFloat32Array(arr[Mesh.ARRAY_WEIGHTS])
			var per := floori(float(bi.size()) / maxi(vs.size(), 1))
			for i in vs.size():
				if fronts[i].z < LEG_FRONT:
					continue
				var leg := 0.0
				for j in range(i * per, i * per + per):
					leg += ws[j] * is_leg[bi[j]]
				if leg <= 0.5:
					continue
				var v := []
				for j in range(i * per, i * per + per):
					if ws[j] > 0.0 and bone[bi[j]] >= 0:
						v.append([bone[bi[j]], ws[j], mi.skin.get_bind_pose(bi[j]) * vs[i]])
				out.append(v)
	return out


## The model standing upright in the lap frame (model x = thickness -> towards her (+z), y = bottom to handle -> up,
## z = long side -> -x).
func lap_local() -> Transform3D:
	var k := size / UNITS_LONG
	if flat:
		# Its back face, the whole of it, on the thighs (the bag is a wedge: laid level, only its bottom edge touched and the
		# face rose into the air; owner 2026-12-28): from the bottom's edge, `_back[0]`, to the clasp end's, `_back[1]`.
		var face: Vector2 = (_back[1] - _back[0]).normalized()                       # model (x, y)
		var along := Vector3(0.0, -sin(_slope), -cos(_slope))        # lap: towards the knees, down with the thighs
		var into := Vector3(0.0, -cos(_slope), sin(_slope))          # lap: into them
		var lying := Basis(along * face.x + into * face.y, along * face.y - into * face.x, Vector3(1.0, 0.0, 0.0)).scaled(Vector3.ONE * k)
		return Transform3D(lying, Vector3(0.0, _lift, FLAT_BACK) - lying * Vector3(_back[0].x, _back[0].y, 0.0))
	var b := Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(-1.0, 0.0, 0.0))
	return Transform3D(b.scaled(Vector3.ONE * k), Vector3(0.0, 0.0, -(UNITS_THICK.x + UNITS_THICK.y) * 0.5 * k))


## Lying flat: a spot on its upper face in the lap frame, `along` 0 (her end) .. 1 (the clasp's), `across` m to her right; and
## [towards the clasp, straight up off the face] there: where hands lie on it.
func on_top(along: float, across: float) -> Array:
	var y := lerpf(0.4, 3.4, along)
	var at := model.transform
	return [at * Vector3(front_x(y), y, 0.0) + Vector3(across, 0.0, 0.0),
		(at.basis * Vector3(front_x(2.0) - front_x(0.5), 1.5, 0.0)).normalized(), (at.basis * Vector3(-1.5, front_x(2.0) - front_x(0.5), 0.0)).normalized()]


## The upper face's model x at model height y (measured off the mesh: flat, then bending down to the clasp end).
static func front_x(y: float) -> float:
	return lerpf(-0.325, -0.2, clampf((y - 0.5) / 1.5, 0.0, 1.0)) if y < 2.0 else lerpf(-0.2, 0.62, (y - 2.0) / 1.5)


## How deep (m, unscaled) a spot in the lap frame is inside the bag; 0 = outside.
func depth(q: Vector3) -> float:
	var m := model.transform.affine_inverse() * q
	var tall := _body_mesh.get_aabb().end.y
	var far := minf(minf(m.y, tall - m.y), minf(UNITS_LONG * 0.444 - absf(m.z), minf(m.x - front_x(m.y), lerpf(_back[0].x, _back[1].x, clampf(m.y / tall, 0.0, 1.0)) - m.x)))
	return maxf(far, 0.0) * size / UNITS_LONG


## How far (m, unscaled) a spot in the lap frame is above the bag's upper face; INF = not over it.
func gap(q: Vector3) -> float:
	var m := model.transform.affine_inverse() * q
	if m.y < 0.0 or m.y > 3.5 or absf(m.z) > UNITS_LONG * 0.444:
		return INF
	return (front_x(m.y) - m.x) * size / UNITS_LONG


## The shortest way out of the bag lying flat for something `r` thick at `q` (lap frame): up off its face, off an
## end, or back towards her (ArmRoom).
func out_of(q: Vector3, r: float) -> Vector3:
	var k := size / UNITS_LONG
	var m := model.transform.affine_inverse() * q
	var tall := _body_mesh.get_aabb().end.y
	var up := (m.x - front_x(clampf(m.y, 0.0, 3.5))) * k + r
	var end := (UNITS_LONG * 0.444 - absf(m.z)) * k + r
	var back := m.y * k + r
	if up <= 0.0 or end <= 0.0 or back <= 0.0 or m.y > tall or m.x * k > _back[0].x * k + r:
		return Vector3.ZERO
	var b := model.transform.basis.orthonormalized()
	if (up <= end and up <= back) or minf(end, back) > r + ROUND_EDGE:   # (deep in: over the top; her own body is behind it)
		return -b.x * up
	return b.z * signf(m.z) * end if end < back else -b.y * back


## How far up something `r` thick, its middle inside the bag, has to go to be over it (lap frame).
func under(q: Vector3, r: float) -> float:
	var m := model.transform.affine_inverse() * q
	if m.y < 0.0 or m.y > _body_mesh.get_aabb().end.y or absf(m.z) > UNITS_LONG * 0.444 or m.x > _back[0].x:
		return 0.0
	return maxf(0.0, (m.x - front_x(clampf(m.y, 0.0, 3.5))) * size / UNITS_LONG + r)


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


## The back face's two edges off the body's mesh (the clasp's gold left out).
static func _find_back() -> void:
	var tall := _body_mesh.get_aabb().end.y
	var ends: Array[Vector2] = [Vector2(-INF, 0.0), Vector2(-INF, tall)]
	for s in _body_mesh.get_surface_count():
		var m := _body_mesh.surface_get_material(s) as BaseMaterial3D
		if m and m.albedo_color.v >= 0.5:
			continue
		for q: Vector3 in _body_mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			for e in 2:
				if absf(q.y - (0.0 if e == 0 else tall)) < tall * 0.15 and q.x > ends[e].x:
					ends[e] = Vector2(q.x, q.y)
	if ends[0].x > -INF and ends[1].x > -INF:
		_back = ends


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
