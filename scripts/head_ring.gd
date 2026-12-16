class_name HeadRing
extends Node3D
## The Android's light (owner, 2026-12-16; a ring on the temple looked like a known game's androids): a ring of
## light floating round the head at the forehead, broken into three arcs. It turns slowly while nothing happens;
## `mode` (PaxActing): "amber" = thinking, spins fast and flickers; "red" = an impact, stops dead and flashes;
## "flash" = data going up, spins up and flickers blue; "send" = blinks a pattern in steps.
## `held` = a finger on it: it stops with an arc under the fingertip (TOUCH).
## Sits on the Head bone, so it comes along everywhere: waiting, on the stairs, in the cab.

const ARCS := 3
const ARC_SHARE := 0.75       # of its third of the circle that an arc fills
const GAP := 0.03             # m between the head (hair included) and the ring
const UP := 0.072             # m above the middle of the eyes
const HALF_HIGH := 0.008      # m, an arc's cross-section
const HALF_THICK := 0.0035
const TOUCH := 68.0           # degrees from straight ahead towards their left: where a fingertip touches it
const BLUE := Color(0.15, 0.55, 1.0)
const AMBER := Color(1.0, 0.5, 0.05)
const RED := Color(1.0, 0.06, 0.04)
const SEND := [1, 1, 0, 1, 0, 0, 1, 0, 1, 1, 1, 0, 0]   # on / off, 0.11 s each
static var _fits := {}        # body model -> [centre, radius] (rest model space)

var mode := ""
var held := false
var on := true                # off while ducking through the car door (it would cut through the frame), eased
var level := 1.0              # 0 dark .. 1 lit
var _arcs: MeshInstance3D
var _mat := StandardMaterial3D.new()
var _t := 0.0
var _spin := 0.5              # rad/s now
var _turn := 0.0


## Puts a ring on a Models.person. Meta "ring" = the HeadRing, "ring_touch" = the touch spot (rest model space).
static func wear(person: Node3D) -> void:
	var sk := Models._skeleton(person)
	var head := PaxProps.head_mesh(sk) if sk else null
	if not head:
		return
	var model := int(person.get_meta("model", -1))
	if not _fits.has(model):
		_fits[model] = _fit(sk, head)
	var mid: Vector3 = _fits[model][0]
	var r: float = _fits[model][1]
	if r <= 0.0:
		return
	var at := BoneAttachment3D.new()
	at.name = "HeadRingAt"
	at.bone_name = "Head"
	sk.add_child(at)
	var frame := Node3D.new()
	frame.transform = sk.get_bone_global_rest(sk.find_bone("Head")).affine_inverse() * Transform3D(Basis.IDENTITY, mid)
	at.add_child(frame)
	var ring := HeadRing.new()
	frame.add_child(ring)
	ring._build(r, head.layers)
	person.set_meta("ring", ring)
	var a := deg_to_rad(TOUCH)
	person.set_meta("ring_touch", mid + Vector3(sin(a), 0.0, cos(a)) * (r + HALF_THICK))


## The ring's middle and radius for this head: the outline of the head mesh (hair too) cut at that height.
static func _fit(sk: Skeleton3D, head: MeshInstance3D) -> Array:
	var hx := Hoodie._head_xf(sk, head)
	var eyes := 0.0
	var n := 0
	for si in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(si)
		var nm := mat.resource_name if mat else ""
		if nm == "Eye" or nm == "Brown" or nm.begins_with("Eye_"):   # (F_Suit's eyes are "Brown")
			for v: Vector3 in head.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				eyes += (hx * v).y
				n += 1
	if n == 0:
		return [Vector3.ZERO, 0.0]
	var y := eyes / n + UP
	var cut: Array[Vector3] = []
	for si in head.mesh.get_surface_count():
		var arrays := head.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			for k in 3:
				var a := hx * vs[idx[i + k]]
				var b := hx * vs[idx[i + (k + 1) % 3]]
				if (a.y - y) * (b.y - y) < 0.0:
					cut.append(a.lerp(b, (y - a.y) / (b.y - a.y)))
	if cut.is_empty():
		return [Vector3.ZERO, 0.0]
	var front := -INF
	var back := INF
	for p in cut:
		front = maxf(front, p.z)
		back = minf(back, p.z)
	var mid := Vector3(0.0, y, (front + back) / 2.0)
	var r := 0.0
	for p in cut:
		r = maxf(r, Vector2(p.x, p.z - mid.z).length())
	return [mid, r + GAP]


func _build(r: float, on_layers: int) -> void:
	_mat.emission_enabled = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ALONG := 28
	const ROUND := 10
	var span := TAU / ARCS * ARC_SHARE
	for arc in ARCS:
		var first := arc * (ALONG + 1) * ROUND
		for i in ALONG + 1:
			var a := TAU * arc / ARCS + span * (float(i) / ALONG - 0.5)
			var out := Vector3(sin(a), 0.0, cos(a))
			var left := minf(i, ALONG - i) / 3.0   # rounded ends
			var size := sqrt(1.0 - pow(1.0 - clampf(left, 0.02, 1.0), 2.0))
			for j in ROUND:
				var w := TAU * j / ROUND
				st.set_normal((out * cos(w) + Vector3.UP * sin(w)).normalized())
				st.add_vertex(out * (r + cos(w) * HALF_THICK * size) + Vector3.UP * sin(w) * HALF_HIGH * size)
		for i in ALONG:
			for j in ROUND:
				var p := first + i * ROUND + j
				var q := first + i * ROUND + (j + 1) % ROUND
				for k: int in [p, p + ROUND, q + ROUND, p, q + ROUND, q]:
					st.add_index(k)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat
	mi.layers = on_layers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_arcs = mi
	_light()


func _process(delta: float) -> void:
	_t += delta
	level = move_toward(level, 1.0 if on else 0.0, delta / (0.5 if on else 0.15))
	if held:   # the nearest arc comes round under the fingertip and waits there
		var step := TAU / ARCS
		var to := deg_to_rad(TOUCH) + roundf((_turn - deg_to_rad(TOUCH)) / step) * step
		_turn = move_toward(_turn, to, delta * 4.0)
		_spin = 0.0
	elif mode == "red":
		_spin = 0.0
	elif mode == "send":   # a click round with every blink
		_spin = 0.0
		_turn += delta * (6.0 if fmod(_t, 0.22) < 0.08 else 0.0)
	else:
		_spin = move_toward(_spin, {"amber": 5.5, "flash": 8.0}.get(mode, 0.5), delta * 9.0)
		_turn += _spin * delta
	rotation.y = _turn
	_light()


func _light() -> void:
	var c := BLUE
	var e := 2.3 + 0.7 * sin(_t * 1.8)   # a slow pulse
	match mode:
		"flash":
			e = 4.5 if fmod(_t, 0.22) < 0.13 else 1.2
		"amber":
			c = AMBER
			e = 2.8 + 0.8 * sin(_t * 23.0) * sin(_t * 7.1)
		"red":
			c = RED
			e = 4.5 if fmod(_t, 0.3) < 0.2 else 1.0
		"send":
			e = 4.0 if int(SEND[int(_t / 0.11) % SEND.size()]) == 1 else 0.4
	_arcs.visible = level > 0.02
	_arcs.transparency = 1.0 - level
	e *= level
	_mat.albedo_color = c * 0.5
	_mat.emission = c
	_mat.emission_energy_multiplier = e
