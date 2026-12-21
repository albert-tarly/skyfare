class_name Tourist
## The Tourist's things (docs/passenger_acting_plan.md): a camera that flashes and shows the photo on its
## screen, on a neck strap (Sling); a backpack whose shoulder straps fit each body and come loose (Pack); how a hand
## holds the camera (CamGrips, made by tools/render_grip.gd). Used in the cab (PaxActing: "cam", "snap"...), on the
## stairs (Carry and PackMoves, run by cutscenes.gd) and at the pickup (wait()).

const CAMERA := "res://assets/models/props/camera.glb"       # Poly by Google, CC-BY (LICENSES.md)
const BACKPACK := "res://assets/models/props/backpack.glb"   # Quaternius, CC0 (LICENSES.md)
const CAM_K := 0.14 / 4.83         # 14 cm wide (the model: 4.83 units, the lens to +Z, origin at its bottom)
const CAM_MID := Vector3(0.0, 1.7, -0.8)   # the middle of its body (model units), the origin of Cam
const CAM_SIDE := 0.07           # m from there to its sides,
const CAM_LOW := 0.049             # ... its bottom
const CAM_BACK := 0.036            # ... and its back
const CAM_EYE := 0.036             # ... and how far the viewfinder is above it
const PACK_K := 0.52 / 3.1         # 52 cm tall with the bedroll (owner: 1.3 x bigger)
const PACK_LOW := -1.46            # the model's bottom and back panel (it faces +Z)
const PACK_PANEL := -0.63
const PACK_UP := 0.46              # m from its bottom to the top of the shoulders
const STRAP_W := 0.042
const STRAP_AT := 0.085            # m each strap runs from the middle of the body
const STRAP_PTS := 14
const HOOK := 5                    # the point of a strap that lies on the arm it hangs on
const SLING_W := 0.022             # the camera's neck strap
const SLING_LEN := 0.27            # m it hangs the camera below the collar
const COLLAR := 0.07
static var _photo: ImageTexture
static var _fits := {}             # body model -> _fit()


## The camera: the lens along -Z (as a person faces), origin in the middle of its body.
class Cam extends Node3D:
	const POP := 0.16              # s the flash lasts
	var lit := 0.0                 # s the screen still shows the photo
	var hold_lit := false          # ... or for as long as they look at it
	var _pop := -1.0
	var _light: OmniLight3D
	var _burst: MeshInstance3D
	var _screen: MeshInstance3D

	func _init() -> void:
		name = "Camera"
		var body: Node3D = Models._scene(CAMERA).instantiate()
		body.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * CAM_K), Vector3.ZERO)
		body.position = -(body.basis * CAM_MID)
		add_child(body)
		_screen = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.16, 1.54) * CAM_K
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = Tourist.photo()
		q.material = m
		_screen.mesh = q
		_screen.position = body.transform * Vector3(0.82, 1.3, -1.94)
		add_child(_screen)
		_screen.visible = false
		var top := body.transform * Vector3(0.0, 3.5, 0.2)
		_light = OmniLight3D.new()
		_light.position = top + Vector3(0.0, 0.01, -0.07)
		_light.omni_range = 1.6
		_light.light_color = Color(0.9, 0.95, 1.0)
		_light.visible = false
		add_child(_light)
		_burst = MeshInstance3D.new()
		var b := QuadMesh.new()
		b.size = Vector2(0.2, 0.2)
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bm.billboard_keep_scale = true
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		g.gradient = Gradient.new()
		g.gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
		g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.85), Color(0.8, 0.9, 1.0, 0.18), Color(0.8, 0.9, 1.0, 0.0)])
		bm.albedo_texture = g
		b.material = bm
		_burst.mesh = b
		_burst.position = top + Vector3(0.0, 0.0, -0.03)
		_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_burst.visible = false
		add_child(_burst)

	func flash() -> void:
		_pop = 0.0
		lit = 2.5
		# The shutter (owner's pick 2026-12-21: instant camera, motor cut off). Sfx looked up, not named:
		# the photo tools load this script with --script, before the autoload exists.
		var sfx := get_tree().root.get_node_or_null("Sfx") if is_inside_tree() else null
		if sfx:
			sfx.call("play", "el/camera_shutter", -6.0, randf_range(0.97, 1.03))

	func _process(delta: float) -> void:
		lit = maxf(0.0, lit - delta)
		_screen.visible = hold_lit or (lit > 0.0 and _pop < 0.0)
		if _pop < 0.0:
			return
		_pop += delta
		var k := 1.0 - clampf(_pop / POP, 0.0, 1.0)
		_light.visible = k > 0.0
		_light.light_energy = 1.3 * k * k
		_burst.visible = k > 0.0
		_burst.scale = Vector3.ONE * (0.5 + 0.5 * k)
		if k <= 0.0:
			_pop = -1.0


## What the screen shows: towers against a pink evening (drawn once, no asset).
static func photo() -> ImageTexture:
	if not _photo:
		_photo = _draw_photo()
	return _photo


static func _draw_photo() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var im := Image.create(56, 40, false, Image.FORMAT_RGB8)
	for y in 40:
		for x in 56:
			im.set_pixel(x, y, Color(0.5, 0.4, 0.75).lerp(Color(1.0, 0.65, 0.6), y / 40.0))
	for i in 8:
		var x0 := i * 7
		var top := rng.randi_range(6, 26) if i != 4 else 3
		for y in range(top, 40):
			for x in range(x0, x0 + 6):
				var lamp := x % 2 == 1 and y % 3 == 1 and rng.randf() < 0.5
				im.set_pixel(x, y, Color(1.0, 0.9, 0.55) if lamp else Color(0.2, 0.16, 0.32))
	return ImageTexture.create_from_image(im)


## The backpack: origin in the middle of its bottom edge at the back panel, which faces +Z (its flap looks along
## -Z). Its straps are drawn from where they are now: round the shoulders, over an arm, or hanging loose.
class Pack extends Node3D:
	var _mesh := MeshInstance3D.new()
	var _mat := StandardMaterial3D.new()
	var _key := ""
	var _at := [[], []]            # swing(): each strap's points (world), and where they were
	var _was := [[], []]
	var _long := [0.0, 0.0]        # ... and its length

	func _init() -> void:
		name = "Backpack"
		var pack: Node3D = Models._scene(BACKPACK).instantiate()
		pack.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * PACK_K), Vector3.ZERO)
		pack.position = -(pack.basis * Vector3(0.0, PACK_LOW, PACK_PANEL))
		add_child(pack)
		_mat.albedo_color = Color(0.16, 0.15, 0.09)
		_mat.roughness = 0.9
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		add_child(_mesh)
		loose(0.012)

	## The straps by their own weight (world space): each on `round_body` as far as `on`, over something at `at` as far as
	## `hooked`, the rest hangs from its two ends, swinging, off the panel and off the body (`neck` = its neck, as it
	## faces). Stiff enough to bow out a little, like padded webbing.
	func swing(round_body: Array, on: Array, at: Array, hooked: Array, dt: float, neck: Transform3D) -> void:
		var x := global_transform
		var inv := x.affine_inverse()
		var size := x.basis.get_scale().x
		var body := neck.affine_inverse()
		dt = clampf(dt, 0.0, 0.05)
		var local := [[], []]
		for i in 2:
			var ends := _ends(i)
			var a: Vector3 = x * (ends[0] as Vector3)
			var b: Vector3 = x * (ends[1] as Vector3)
			var pts: Array = _at[i]
			var was: Array = _was[i]
			if pts.is_empty():
				for j in STRAP_PTS:
					var u := j / float(STRAP_PTS - 1)
					pts.append(round_body[i][j] if float(on[i]) > 0.5 else a.lerp(b, u) + x.basis.z * 0.1 * sin(PI * u))
				was.assign(pts)
				for j in STRAP_PTS - 1:
					_long[i] += (round_body[i][j] as Vector3).distance_to(round_body[i][j + 1]) / neck.basis.get_scale().x
			var each: float = _long[i] * size / (STRAP_PTS - 1)
			var steps := maxi(1, ceili(dt / 0.009))
			var h := dt / steps
			var pull := (Vector3.DOWN * 9.8 + x.basis.z.normalized() * 4.5) * h * h
			for n in steps:
				for j in range(1, STRAP_PTS - 1):
					var v := ((pts[j] as Vector3) - (was[j] as Vector3)) * (1.0 - 7.0 * h)
					was[j] = pts[j]
					pts[j] += v.limit_length(4.0 * h) + pull
				for k in 10:
					pts[0] = a
					pts[-1] = b
					for j in STRAP_PTS - 1:
						var d: Vector3 = (pts[j + 1] as Vector3) - (pts[j] as Vector3)
						var off := d * (0.5 * (1.0 - each / maxf(d.length(), 0.0001)))
						pts[j] += off
						pts[j + 1] -= off
					for j in range(1, STRAP_PTS - 1):
						var p: Vector3 = inv * (pts[j] as Vector3)
						if p.z < 0.01 and p.y > -0.02:   # the panel
							p.z = 0.01
							pts[j] = x * p
						var q: Vector3 = body * (pts[j] as Vector3)
						if q.y < -0.04 and float(hooked[i]) + float(on[i]) < 0.01:   # the trunk
							var r := Vector2(q.x / 0.185, (q.z - 0.01) / 0.135)
							if r.length() < 1.0 and r.length() > 0.01:
								r = r.normalized()
								pts[j] = neck * Vector3(r.x * 0.185, q.y, r.y * 0.135 + 0.01)
					if float(hooked[i]) > 0.0:
						pts[HOOK] = (pts[HOOK] as Vector3).lerp(at[i], float(hooked[i]))
			var mine: Array[Vector3] = []
			for j in STRAP_PTS:
				var u := j / float(STRAP_PTS - 1)
				var w := float(on[i]) * smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.88, u)
				if w > 0.0:   # (let go from where it is drawn, as fast as it went)
					var v: Vector3 = (pts[j] as Vector3) - (was[j] as Vector3)
					pts[j] = (pts[j] as Vector3).lerp(round_body[i][j], w)
					was[j] = (pts[j] as Vector3) - v * (1.0 - w)
				mine.append(inv * (pts[j] as Vector3))
			local[i] = mine
		_key = ""
		_sew(local)

	## Where strap `i` hangs lowest (world); before swing(): its end.
	func hangs(i: int) -> Vector3:
		var best: Vector3 = global_transform * (_ends(i)[1] as Vector3)
		for p: Vector3 in _at[i]:
			if p.y < best.y:
				best = p
		return best

	## Round the shoulders, `straps` in this pack's space.
	func worn(straps: Array) -> void:
		draw(straps, [1.0, 1.0], [Vector3.ZERO, Vector3.ZERO], [0.0, 0.0])

	static func _ends(i: int) -> Array:
		var s := -1.0 if i == 0 else 1.0
		return [Vector3(s * STRAP_AT, PACK_UP - 0.05, 0.0), Vector3(s * 0.075, PACK_UP - 0.27, 0.0)]

	func _sew(straps: Array) -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 2:
			var pts: Array = straps[i]
			var outs: Array[Vector3] = []
			for j in STRAP_PTS:   # (away from the middle of the loop)
				outs.append((pts[j] as Vector3) - Vector3((pts[j] as Vector3).x * 0.6, PACK_UP - 0.16, (pts[7] as Vector3).z * 0.5))
			Tourist.ribbon(st, pts, outs, STRAP_W)
		st.set_material(_mat)
		_mesh.mesh = st.commit()

	## Both straps hanging from the panel, `out` m off it at most.
	func loose(out := 0.05) -> void:
		draw([null, null], [0.0, 0.0], [Vector3.ZERO, Vector3.ZERO], [0.0, 0.0], out)

	## Each strap (0 = their right, 1 = their left): `worn` = its points round the body (this pack's space; null = none)
	## and how much it lies there, 0..1; else `hooked` 0..1 over something at `at`, the rest hanging loose.
	func draw(worn: Array, on: Array, at: Array, hooked: Array, out := 0.05) -> void:
		var key := str([on, at, hooked, out, worn[0][5] if worn[0] else 0])
		if key == _key:
			return
		_key = key
		var all := []
		for i in 2:
			var a: Vector3 = _ends(i)[0]
			var b: Vector3 = _ends(i)[1]
			var pts: Array[Vector3] = []
			for j in STRAP_PTS:
				var u := j / float(STRAP_PTS - 1)
				var p := a.lerp(b, u) + Vector3(0.0, -0.05 * sin(PI * u), out * pow(maxf(sin(PI * u), 0.0), 0.7))
				var hook := a.lerp(b, u) + ((at[i] as Vector3) - a.lerp(b, 0.5)) * 4.0 * u * (1.0 - u)
				p = p.lerp(hook, float(hooked[i]))
				if worn[i]:
					p = p.lerp(worn[i][j], float(on[i]) * smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.88, u))
				pts.append(p)
			all.append(pts)
		_sew(all)


## A flat band through `pts`, its face towards `outs`.
static func ribbon(st: SurfaceTool, pts: Array, outs: Array, w: float) -> void:
	var q: Array[Vector3] = []
	var n: Array[Vector3] = []
	var last := Vector3.ZERO
	for i in pts.size():
		var along: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var out: Vector3 = outs[i]
		out = (out - along * out.dot(along)).normalized()
		var side := along.cross(out)
		if last != Vector3.ZERO and side.dot(last) < 0.0:   # (never twisting over)
			side = -side
		last = side
		q.append((pts[i] as Vector3) - side * w * 0.5)
		q.append((pts[i] as Vector3) + side * w * 0.5)
		n.append(out)
	for i in pts.size() - 1:
		for e: Array in [[i * 2, i], [i * 2 + 1, i], [i * 2 + 3, i + 1], [i * 2, i], [i * 2 + 3, i + 1], [i * 2 + 2, i + 1]]:
			st.set_normal(n[e[1]])
			st.add_vertex(q[e[0]])


static func backpack() -> Pack:
	return Pack.new()


## Hand `h` holding the camera at `cam` (person space, the lens along -Z): [wrist, the fingers' way, the palm's way]. The
## left hand has it lying on its palm, the thumb and the fingers up round the lens; the right one has its handle.
static func grip(person: Node3D, h: String, cam: Transform3D) -> Array:
	var x := cam.orthonormalized() * (_held(person, h)[0] as Transform3D).affine_inverse()
	return [x.origin, x.basis.y, x.basis.z]


static func _held(person: Node3D, h: String) -> Array:
	return (CamGrips.GRIPS.get(int(person.get_meta("model", 0)), CamGrips.GRIPS[0]) as Dictionary)[h]


## Person space -> the rig's (it faces +Z), for a direction.
static func rig(d: Vector3) -> Vector3:
	return Vector3(-d.x, d.y, -d.z)


## The camera in a hand as drawn (world): `wrist` = the wrist bone.
static func in_hand(person: Node3D, h: String, wrist: Transform3D) -> Transform3D:
	var neutral: Array = person.get_meta("neutral_globals", [])
	var sk := Models._skeleton(person)
	var n := (neutral[sk.find_bone("Wrist." + h)] as Transform3D).basis.orthonormalized()
	var palm := n.inverse() * -(neutral[sk.find_bone("Middle1." + h)] as Transform3D).basis.z.normalized()
	palm = (palm - Vector3.UP * palm.y).normalized()
	var hand := wrist.basis.orthonormalized() * Basis(Vector3.UP.cross(palm), Vector3.UP, palm)
	var held: Transform3D = _held(person, h)[0]
	var ps := person.global_basis.get_scale().x
	return Transform3D((hand * held.basis).scaled(Vector3.ONE * ps), wrist.origin + hand * held.origin * ps)


## Closes hand `h`'s fingers round the camera, `w` 0..1 (after the IK: HandAim).
static func close(aim: HandAim, person: Node3D, h: String, w: float) -> void:
	var sk := Models._skeleton(person)
	var neutral := Models.neutral(person)
	var turns: Dictionary = _held(person, h)[1]
	for n: String in turns:
		var b := sk.find_bone(n + "." + h)
		if b < 0:
			continue
		if w <= 0.001:
			aim.curls.erase(b)
		else:
			aim.curls[b] = [neutral[b].basis.get_rotation_quaternion() * (turns[n] as Quaternion), w]


## The eyes' middle on the skin's front (Head bone space) and the head's forward and up there.
static func eyes(person: Node3D) -> Array:
	var sk := Models._skeleton(person)
	var rest := sk.get_bone_global_rest(sk.find_bone("Head"))
	var at := rest.origin + Vector3(0.0, 0.06, 0.12)
	var fit := PaxProps._face_fit(person)
	if not fit.is_empty():
		at = Vector3((fit.mid as Vector3).x, (fit.mid as Vector3).y, float(fit.front))
	var inv := rest.affine_inverse()
	return [inv * at, (inv.basis * Vector3.BACK).normalized(), (inv.basis * Vector3.UP).normalized()]


## What is worn, measured on this body standing (the rig's space, "as the chest carries it": chest_xf()): the straps
## round the shoulders, the pack's place, the neck strap's way to the collar, and how far the front of the body reaches.
static func _fit(person: Node3D) -> Dictionary:
	var model := int(person.get_meta("model", -1))
	if not _fits.has(model):
		_fits[model] = _measure(person)
	return _fits[model]


static func _measure(person: Node3D) -> Dictionary:
	var sk := Models._skeleton(person)
	var globals := PartyGlow._standing(person, sk)
	var trunk: Array = []
	for nm in ["Root", "Body", "Hips", "Abdomen", "Torso", "Chest", "Neck", "Shoulder.L", "Shoulder.R"]:
		trunk.append(sk.find_bone(nm))
	var tris := PackedVector3Array()
	for c in sk.get_children():
		if c is MeshInstance3D and c.mesh and c.skin and c != PaxProps.head_mesh(sk):
			tris.append_array(PartyGlow._skinned(c, sk, globals, trunk))
	var neck: Vector3 = globals[sk.find_bone("Neck")].origin
	var lid := neck.y + 0.1
	var top := PartyGlow._top_at(tris, Vector2(neck.x + STRAP_AT + 0.02, neck.z), lid)
	var low := top - PACK_UP
	var back := INF                # the body's rearmost cloth behind the pack
	for v in tris:
		if absf(v.x - neck.x) < 0.11 and v.y > low and v.y < top - 0.08:
			back = minf(back, v.z)
	back -= 0.004
	var fit := {"chest": globals[sk.find_bone("Chest")], "place": Vector3(neck.x, low, back), "neck": neck}
	var straps := []
	var collar := []
	for s: float in [-1.0, 1.0]:
		var x := neck.x + s * STRAP_AT
		var pts: Array[Vector3] = [Vector3(x, top - 0.05, back)]
		var front := _out_at(tris, Vector3(neck.x, top - 0.1, neck.z), Vector3(s * 0.5, 0.0, 1.0).normalized()) * 0.75
		for i in 5:   # over the shoulder
			var z := lerpf(back + 0.02, neck.z + front, i / 4.0)
			var y := PartyGlow._top_at(tris, Vector2(x, z), lid)
			pts.append(Vector3(x, maxf(y, top - 0.09) if y > -INF else top - 0.06, z))
		for i in 8:   # down in front, then under the arm and round to the pack's lower corner
			var u := i / 7.0
			var a := lerpf(0.5, 2.75, u)
			var y := top - 0.11 - 0.16 * u
			var d := Vector3(s * sin(a), 0.0, cos(a))
			pts.append(Vector3(neck.x, y, neck.z) + d * _out_at(tris, Vector3(neck.x, y, neck.z), d))
		for n in 4:
			var was := pts.duplicate()
			for i in range(1, pts.size() - 1):
				pts[i] = (was[i - 1] + was[i] * 2.0 + was[i + 1]) / 4.0
		var mid := Vector3(neck.x, top - 0.16, neck.z)
		for i in pts.size():
			var along := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var out := pts[i] - mid
			out.x *= 0.4
			pts[i] += (out - along * out.dot(along)).normalized() * 0.006
		for i in range(1, pts.size()):   # (smoothing cut the corners: back out onto the cloth, both edges of the strap)
			var p: Vector3 = pts[i]
			if i <= 6:
				for dx: float in [-0.4, 0.0, 0.4]:
					p.y = maxf(p.y, PartyGlow._top_at(tris, Vector2(p.x + dx * STRAP_W, p.z), lid) + 0.008)
			if i >= 5:
				var at := Vector3(neck.x, p.y, neck.z)
				var d := (p - at).normalized()
				var far := _out_at(tris, at, d)
				for dy: float in [-0.4, 0.4]:
					far = maxf(far, _out_at(tris, at + Vector3.UP * dy * STRAP_W, d))
				p = at + d * maxf(p.distance_to(at), far + 0.009)
			pts[i] = p
		straps.append(pts)
		# The neck strap: from the nape over the shoulder's root to the front of the collar.
		var round_neck: Array[Vector3] = []
		for e: Array in [[2.9, 0.035], [2.2, 0.015], [1.5, 0.0], [0.9, -0.03], [0.45, -COLLAR]]:
			var d := Vector3(s * sin(e[0]), 0.0, cos(e[0]))
			var at := Vector3(neck.x, neck.y + float(e[1]), neck.z)
			var p := at + d * minf(_out_at(tris, at, d) + 0.008, 0.11)
			var y := PartyGlow._top_at(tris, Vector2(p.x, p.z), lid)
			if y > p.y:
				p.y = y + 0.006
			round_neck.append(p)
		collar.append(round_neck)
	fit.straps = straps
	fit.collar = collar
	var reach := PackedFloat32Array()   # the front of the body, every 3 cm down from the neck
	for i in 24:
		var y := neck.y - 0.03 * i
		var most := -INF
		for v in tris:
			if absf(v.y - y) < 0.035 and absf(v.x - neck.x) < 0.11:
				most = maxf(most, v.z)
		reach.append(most if most > -INF else reach[-1] if reach.size() > 0 else neck.z + 0.1)
	fit.front = reach
	return fit


static func _front(fit: Dictionary, y: float) -> float:
	var reach: PackedFloat32Array = fit.front
	var i := clampf(((fit.neck as Vector3).y - y) / 0.03, 0.0, reach.size() - 1.001)
	return lerpf(reach[int(i)], reach[int(i) + 1], fmod(i, 1.0))


## How far the body reaches from `at` along the level direction `d`.
static func _out_at(tris: PackedVector3Array, at: Vector3, d: Vector3) -> float:
	var side := Vector3.UP.cross(d)
	var best := 0.06
	for i in range(0, tris.size(), 3):
		var cut: Array[Vector3] = []
		for j in 3:
			var p := tris[i + j] - at
			var q := tris[i + (j + 1) % 3] - at
			if p.y * q.y < 0.0:
				cut.append(p.lerp(q, p.y / (p.y - q.y)))
		if cut.size() < 2:
			continue
		var a := cut[0].dot(side)
		var b := cut[1].dot(side)
		if a * b > 0.0 or is_equal_approx(a, b):
			continue
		best = maxf(best, cut[0].lerp(cut[1], a / (a - b)).dot(d))
	return best


## The straps round the body, in the space of a pack worn in its place.
static func worn_straps(person: Node3D) -> Array:
	var fit := _fit(person)
	var out := []
	for pts: Array in fit.straps:
		var mine: Array[Vector3] = []
		for p: Vector3 in pts:
			mine.append(p - (fit.place as Vector3))
		out.append(mine)
	return out


static func worn_pack(person: Node3D) -> Pack:
	var pack := Pack.new()
	pack.draw(worn_straps(person), [1.0, 1.0], [Vector3.ZERO, Vector3.ZERO], [0.0, 0.0])
	return pack


## The measured body (_fit) -> the world, as the chest bone (`chest` = its global transform) carries it now.
static func chest_xf(person: Node3D, chest: Transform3D) -> Transform3D:
	return chest * (_fit(person).chest as Transform3D).affine_inverse()


## Standing at the pickup: the pack on the back, the camera in the hand that doesn't wave.
static func wait(person: Node3D) -> void:
	var sk := Models._skeleton(person)
	if not sk:
		return
	var at := BoneAttachment3D.new()
	at.bone_name = "Chest"
	sk.add_child(at)
	var pack := worn_pack(person)
	var fit := _fit(person)
	pack.transform = (fit.chest as Transform3D).affine_inverse() * Transform3D(Basis.IDENTITY, fit.place)
	at.add_child(pack)
	var c := Carry.new(person, "L")
	person.add_child(c)
	c.waiting = true


## The camera on its strap round the neck: in the hand when `hold` says so, else it hangs on the chest and swings. Added
## to the person; follows the body as drawn (after the arms' IK).
class Sling extends Node3D:
	var cam := Cam.new()
	var hold := Callable()         # -> the camera's world transform in a hand, or null
	var _person: Node3D
	var _chest := BoneAttachment3D.new()
	var _band := MeshInstance3D.new()
	var _mat := StandardMaterial3D.new()
	var _body: Dictionary
	var _at := Vector3.INF         # the camera, as the chest sees it (_fit's space)
	var _speed := Vector3.ZERO
	var _turn := Quaternion.IDENTITY
	var _dt := 0.0

	func _init(person: Node3D) -> void:
		name = "Sling"
		_person = person
		_body = Tourist._fit(person)
		top_level = true
		add_child(cam)
		add_child(_band)
		_mat.albedo_color = Color(0.62, 0.2, 0.1)
		_mat.roughness = 0.85
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var sk := Models._skeleton(person)
		_chest.bone_name = "Chest"
		sk.add_child(_chest)
		sk.skeleton_updated.connect(_tick)

	func _process(delta: float) -> void:
		_dt += delta

	func _tick() -> void:
		if not is_inside_tree():
			return
		var dt := minf(_dt, 0.1)
		_dt = 0.0
		var x := Tourist.chest_xf(_person, _chest.global_transform)
		var inv := x.affine_inverse()
		var ps := x.basis.get_scale().x
		var held: Variant = hold.call() if hold.is_valid() else null
		if held != null:
			var h := inv * (held as Transform3D)
			if dt > 0.0 and _at != Vector3.INF:
				_speed = _speed.lerp((h.origin - _at) / dt, 0.4).limit_length(1.5)
			_at = h.origin
			_turn = h.basis.get_rotation_quaternion()
		else:
			var down := (inv.basis * Vector3.DOWN).normalized()
			var from: Vector3 = ((_body.collar[0][-1] as Vector3) + (_body.collar[1][-1] as Vector3)) * 0.5
			var to := _clear(from + down * SLING_LEN)
			if _at == Vector3.INF:
				_at = to
			if dt > 0.0:
				var n := maxi(1, ceili(dt / 0.02))
				for i in n:
					_speed += ((to - _at) * 75.0 - _speed * 8.0) * dt / n
					_at = _clear(_at + _speed * dt / n)
			var up := (from - _at).normalized()
			var want := Basis.looking_at((Vector3.BACK - up * up.z).normalized(), up).get_rotation_quaternion()
			_turn = _turn.slerp(want, 1.0 - exp(-dt * 10.0)) if _turn != Quaternion.IDENTITY else want
		global_transform = x
		cam.global_transform = Transform3D((x.basis.orthonormalized() * Basis(_turn)).scaled(Vector3.ONE * ps), x * _at)
		_draw((inv.basis * Vector3.DOWN).normalized())

	## Not inside the body.
	func _clear(p: Vector3) -> Vector3:
		p.z = maxf(p.z, Tourist._front(_body, p.y) + CAM_BACK + 0.01)
		return p

	func _draw(down: Vector3) -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 2:
			var s := -1.0 if i == 0 else 1.0
			var pts: Array = (_body.collar[i] as Array).duplicate()
			var from: Vector3 = pts[-1]
			var lug := cam.transform * Vector3(-s * CAM_SIDE, 0.028, 0.012)
			var gap := from.distance_to(lug)
			var sag := sqrt(maxf(SLING_LEN * SLING_LEN - gap * gap, 0.0)) * 0.6
			for j in range(1, 9):
				var u := j / 8.0
				var p := from.lerp(lug, u) + down * sag * 4.0 * u * (1.0 - u)
				if j < 8:
					p.z = maxf(p.z, Tourist._front(_body, p.y) + 0.006)
				pts.append(p)
			var neck: Vector3 = _body.neck
			var outs := []
			for p: Vector3 in pts:
				outs.append(p - Vector3(neck.x, p.y, neck.z - 0.1))
			Tourist.ribbon(st, pts, outs, SLING_W)
		st.set_material(_mat)
		_band.mesh = st.commit()


## On their feet: the camera in hand `hand`, held in front of the chest and raised to the eye (`raise` 0..1), or let go
## to hang (`free` 1). The arm is always under IK (never faded over the walk's own swing: that's what looked like a rag
## doll).
class Carry extends Node:
	var person: Node3D
	var hand: String
	var cam: Cam
	var sling: Sling
	var free := 0.0                # 1 = the camera hangs on its strap, the arm is someone else's
	var raise := 0.0               # 0 = at the chest, 1 = at the eye
	var waiting := false           # runs by itself (nobody calls step())
	var _sk: Skeleton3D
	var _ik: SkeletonModifier3D
	var _target := Node3D.new()
	var _pole := Node3D.new()
	var _aim := HandAim.new()
	var _at := {}                  # "wrist"/"chest"/"head" -> BoneAttachment3D
	var _eyes: Array
	var _spot: Vector3             # the camera at the chest (Chest bone space)
	var _turn := Quaternion.IDENTITY   # the camera's own turn now (person space)

	func _init(p: Node3D, h: String) -> void:
		name = "TouristCarry"
		person = p
		hand = h
		_sk = Models._skeleton(p)
		p.add_child(_target)
		p.add_child(_pole)
		_ik = Models.arm_ik(p, h, _target, _pole)
		_ik.influence = 1.0
		_sk.add_child(_aim)
		for e: Array in [["wrist", "Wrist." + h], ["chest", "Chest"], ["head", "Head"]]:
			var a := BoneAttachment3D.new()
			a.bone_name = e[1]
			_sk.add_child(a)
			_at[e[0]] = a
		_eyes = Tourist.eyes(p)
		var rest := _sk.get_bone_global_rest(_sk.find_bone("Chest"))
		var s := 1.0 if h == "R" else -1.0
		_spot = rest.affine_inverse() * (rest.origin + Tourist.rig(Vector3(s * 0.04, -0.05, -0.25)))
		sling = Sling.new(p)
		cam = sling.cam
		p.add_child(sling)
		sling.hold = _in_hand

	func _in_hand() -> Variant:
		if free > 0.02 or (person.get_meta("neutral_globals", []) as Array).is_empty():
			return null
		return Tourist.in_hand(person, hand, (_at.wrist as Node3D).global_transform)

	func _process(delta: float) -> void:
		if waiting:
			step(delta)

	func step(delta: float) -> void:
		var inv := person.global_transform.affine_inverse()
		var chest := inv * (_at.chest as Node3D).global_transform
		var head := inv * (_at.head as Node3D).global_transform
		var low := Transform3D(Basis(Vector3.RIGHT, -0.12), chest * _spot)
		var f := (head.basis * (_eyes[1] as Vector3)).normalized()
		var up := (head.basis * (_eyes[2] as Vector3)).normalized()
		var eye := Transform3D(Basis.looking_at(f, up), head * (_eyes[0] as Vector3) + f * (CAM_BACK + 0.012) - up * CAM_EYE)
		var k := smoothstep(0.0, 1.0, raise)
		# (up in front of the chin, not through it)
		var at := low.origin.lerp(eye.origin, k) + Vector3(0.0, 0.0, -0.07) * sin(PI * k)
		var want := low.basis.get_rotation_quaternion().slerp(eye.basis.get_rotation_quaternion(), k)
		_turn = _turn.slerp(want, 1.0 - exp(-delta * 12.0)) if _turn != Quaternion.IDENTITY else want
		var g := Tourist.grip(person, hand, Transform3D(Basis(_turn), at))
		_target.position = g[0]
		var s := 1.0 if hand == "R" else -1.0
		_pole.position = inv * _shoulder() + Vector3(s * 0.3, -0.6, 0.1)
		var mine := 1.0 - smoothstep(0.0, 1.0, free)
		_ik.influence = mine
		var neutral: Array = person.get_meta("neutral_globals", [])
		var w := _sk.find_bone("Wrist." + hand)
		if w < neutral.size():
			_aim.aims[w] = [HandAim.hand_basis(person, (neutral[w] as Transform3D).basis, hand, Tourist.rig(g[1]), Tourist.rig(g[2])), mine]
		Tourist.close(_aim, person, hand, mine)

	func _shoulder() -> Vector3:
		return _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("UpperArm." + hand)).origin
