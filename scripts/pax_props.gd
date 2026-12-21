class_name PaxProps
## Passenger props made in code (docs/passenger_acting_plan.md section 7). The picked models live in
## assets/models/props; these are the ones no free model fitted.

const BAG_SIZE := Vector3(0.58, 0.38, 0.38)   # long side, height, depth (m)
const SUNGLASSES := "res://assets/models/props/sunglasses.glb"   # J-Toastie, CC-BY (LICENSES.md)
const SUNGLASSES_W := 0.808     # the model's width; its lenses face -Z at z 0, the arms run to +Z
const SUNGLASSES_ROOM := 0.012  # m the lenses sit in front of the eyes
const FILES := [BRIEFCASE, STICK, CUP, TOOLBOX, SUNGLASSES]   # (warm_up.gd loads them)
static var _shades_mat: StandardMaterial3D
const TOOLBOX := "res://assets/models/props/toolbox.glb"   # jeremy, CC-BY (LICENSES.md)
const TOOLBOX_LONG := 0.45      # m, its long side (the model: 9.93 units along z, origin on its bottom)
const TOOLBOX_TOP := 0.26       # m to the top of its handle at that size
const TOOLBOX_LID := 0.2        # m to the flat edge of its lid (a hand resting on it)
## Its lid (measured from the model at that size): a gable along its length, sloping 37 degrees from the
## top of the walls (EAVE: x either side of the middle, y) up to a narrow ridge (RIDGE) under the handle.
## Front and back ends at +-TOOLBOX_LONG / 2 (front = -z).
const TOOLBOX_EAVE := Vector2(0.093, 0.186)
const TOOLBOX_RIDGE := Vector2(0.027, 0.236)


const BRIEFCASE := "res://assets/models/props/briefcase.glb"   # jeremy, CC-BY (LICENSES.md)
const BRIEFCASE_LONG := 0.44    # m, its long side (the model: 14.23 units along z, origin on its bottom)
const BRIEFCASE_TOP := 0.38     # m to the top of its handle at that size (upright)
const BRIEFCASE_BODY := 0.32    # m, the case without the handle
const BRIEFCASE_THICK := 0.125  # m
const HANDBAG_LONG := 0.15      # m, the VIP woman's handbag's long side (SwingBag; owner: half of 0.3)
const CLUTCH_SIZE := Vector3(0.27, 0.035, 0.15)   # m: the man's slim clutch, across, thick, deep
const STICK := "res://assets/models/props/walking_stick.glb"   # Poly by Google, CC-BY (LICENSES.md)
const STICK_LONG := 0.8        # m, tip to the top of its crook (the model: 1.753 units along x)
const CUP := "res://assets/models/props/coffee_cup.glb"   # Poly by Google, CC-BY (LICENSES.md)
const CUP_H := 0.14             # m, a takeaway cup with its lid (the model: 0.962 units tall)
const CUP_R := 0.045            # m, its radius


const BAG_PLAIN := Color(0.3, 0.3, 0.34)   # the VIP's leather when the look doesn't say (black)


## A prop by its PaxActing.BENCH kind (the one carried up the stairs and put on the bench); `leather` = the
## colour of the VIP's bags.
static func make(kind: String, leather := BAG_PLAIN) -> Node3D:
	match kind:
		"toolbox":
			return toolbox()
		"briefcase":
			return briefcase()
		"bag":
			return sports_bag()
		"handbag":   # the VIP's (carried by the cut-ins, not put on the bench)
			return SwingBag.new(HANDBAG_LONG, leather)
		"clutch":
			return lap_clutch(leather)
		"stick":    # the Elder's (carried by the cut-ins, then between the knees)
			return walking_stick()
		"backpack":   # the Tourist's (worn with straps on the stairs: Tourist.worn_pack)
			return Tourist.backpack()
	return null


## How far below the carrying hand's grip the prop's origin hangs (upright, by its handle).
static func carry_top(kind: String) -> float:
	if kind == "bag":
		return BAG_SIZE.y + 0.13
	return BRIEFCASE_TOP if kind == "briefcase" else TOOLBOX_TOP


## Height of the sports bag's top `z` across from its middle (the rounded top corners, sports_bag's _profile).
static func bag_top(z: float) -> float:
	var rt := 0.12
	var flat := BAG_SIZE.z * 0.5 - rt
	var a := absf(z) - flat
	if a <= 0.0:
		return BAG_SIZE.y
	return BAG_SIZE.y - (rt - sqrt(maxf(0.0, rt * rt - a * a)))


## The Exec's briefcase at real size, upright: origin in the middle of its bottom, long side along z,
## the handle on top.
static func briefcase() -> Node3D:
	var holder := Node3D.new()
	holder.name = "Briefcase"
	var box: Node3D = Models._scene(BRIEFCASE).instantiate()
	var k := BRIEFCASE_LONG / 14.234
	box.scale = Vector3.ONE * k
	box.position = Vector3(0.0075 * k, 0.2675 * k, 0.0)
	holder.add_child(box)
	return holder


## The Elder's walking stick: origin at its tip, standing along +y, the crook's end pointing forward (-z).
static func walking_stick() -> Node3D:
	var holder := Node3D.new()
	holder.name = "WalkingStick"
	var m: Node3D = Models._scene(STICK).instantiate()
	var k := STICK_LONG / 1.7534
	m.transform = Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD).scaled(Vector3.ONE * k), Vector3.UP * 0.8444 * k)
	holder.add_child(m)
	return holder


## The man VIP's slim clutch: a flat leather case with a gold clasp, lying flat, origin on its bottom middle.
static func lap_clutch(leather := BAG_PLAIN) -> Node3D:
	var root := Node3D.new()
	var c := CLUTCH_SIZE
	_box(root, c, Vector3(0.0, c.y * 0.5, 0.0), _mat(leather, 0.45))
	_box(root, Vector3(c.x * 1.002, 0.006, c.z * 0.45), Vector3(0.0, c.y + 0.001, -c.z * 0.22), _mat(leather.darkened(0.18), 0.4))
	_box(root, Vector3(0.03, 0.012, 0.012), Vector3(0.0, c.y + 0.004, -c.z * 0.44), _mat(Color(0.85, 0.68, 0.3), 0.25, 1.0))
	return root


const GLOVE_THICK := 0.0035   # m (model units): how far the glove stands off the skin
const GLOVE_HAND := 0.35      # a vertex is gloved when its weights on the hand bones add up to this
static var _gloves := {}      # source mesh -> glove ArrayMesh (built once per body model)


static func shoulder_color(person: Node3D) -> Color:
	return SHOULDER_COLORS[int(person.get_meta("model", 0)) % SHOULDER_COLORS.size()]


## The couple's woman's shoulder bag: the same model as the VIP's handbag, bigger, in a plain leather colour.
const SHOULDER_BAG := 0.24     # m, its long side
const SHOULDER_COLORS := [Color(0.36, 0.2, 0.11), Color(0.16, 0.2, 0.28), Color(0.42, 0.1, 0.12), Color(0.2, 0.24, 0.17)]


## The leather colour of a VIP's bag (Models.person sets it from the look).
static func bag_color(person: Node3D) -> Color:
	return person.get_meta("bag", BAG_PLAIN)


## Gloves on a Models.person: the hands' own skin (every "Skin" triangle weighted to the wrists and fingers),
## pushed out a few millimetres and skinned to the same bones, so they bend with every finger and follow the
## hand scale and arm IK. Added beside each body mesh under the skeleton.
static func wear_gloves(person: Node3D, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35 if color.v < 0.5 else 0.6
	for mi: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
		if not mi.skin or not mi.mesh or mi.name.ends_with("_Gloves"):
			continue
		var key := mi.mesh.get_instance_id()
		if not _gloves.has(key):
			_gloves[key] = _glove_mesh(mi)
		var gm: ArrayMesh = _gloves[key]
		if not gm:
			continue
		var g := MeshInstance3D.new()
		g.name = mi.name + "_Gloves"
		g.mesh = gm
		g.skin = mi.skin
		g.layers = mi.layers
		g.material_override = mat
		g.transform = mi.transform
		mi.get_parent().add_child(g)
		g.skeleton = g.get_path_to(mi.get_node(mi.skeleton)) if not mi.skeleton.is_empty() else NodePath("..")


static func _glove_mesh(mi: MeshInstance3D) -> ArrayMesh:
	var hand_bind := {}
	for bi in mi.skin.get_bind_count():
		var nm := str(mi.skin.get_bind_name(bi))
		if nm == "":
			var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
			if sk and mi.skin.get_bind_bone(bi) >= 0:
				nm = sk.get_bone_name(mi.skin.get_bind_bone(bi))
		for part in ["Wrist", "Thumb", "Index", "Middle", "Ring", "Pinky"]:
			if nm.begins_with(part):
				hand_bind[bi] = true
	if hand_bind.is_empty():
		return null
	var out := ArrayMesh.new()
	for si in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(si)
		if not m or not str(m.resource_name).to_lower().contains("skin"):
			continue
		var arr := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var per := bo.size() / maxi(v.size(), 1)
		var gloved := PackedByteArray()
		gloved.resize(v.size())
		for i in v.size():
			var w := 0.0
			for j in per:
				if hand_bind.has(bo[i * per + j]):
					w += we[i * per + j]
			gloved[i] = 1 if w >= GLOVE_HAND else 0
		# one push direction per spot (flat-shaded faces split vertices; pushing each along its own face
		# normal opened cracks between the faces)
		var smooth := {}
		for i in v.size():
			if gloved[i] and not nrm.is_empty():
				var k := v[i].snapped(Vector3.ONE * 0.0001)
				smooth[k] = (smooth.get(k, Vector3.ZERO) as Vector3) + nrm[i]
		var remap := {}
		var nv := PackedVector3Array()
		var nn := PackedVector3Array()
		var nb := PackedInt32Array()
		var nw := PackedFloat32Array()
		var ni := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if not (gloved[idx[t]] and gloved[idx[t + 1]] and gloved[idx[t + 2]]):
				continue
			for k in 3:
				var i := idx[t + k]
				if not remap.has(i):
					remap[i] = nv.size()
					var n: Vector3 = nrm[i] if not nrm.is_empty() else Vector3.ZERO
					var push: Vector3 = (smooth.get(v[i].snapped(Vector3.ONE * 0.0001), n) as Vector3).normalized()
					nv.append(v[i] + push * GLOVE_THICK)
					nn.append(n)
					for j in per:
						nb.append(bo[i * per + j])
						nw.append(we[i * per + j])
				ni.append(remap[i])
		if ni.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = nv
		a[Mesh.ARRAY_NORMAL] = nn
		a[Mesh.ARRAY_BONES] = nb
		a[Mesh.ARRAY_WEIGHTS] = nw
		a[Mesh.ARRAY_INDEX] = ni
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	return out if out.get_surface_count() > 0 else null


## A phone like the stairs one (Models.give_phone): dark case, lit screen on its +z face, long side y; origin
## in its middle. Real size.
static func phone() -> Node3D:
	var root := Node3D.new()
	root.name = "Phone"
	_box(root, Vector3(0.075, 0.15, 0.012), Vector3.ZERO, _mat(Color(0.06, 0.06, 0.08), 0.3))
	var screen := MeshInstance3D.new()
	var sm := QuadMesh.new()
	sm.size = Vector2(0.065, 0.135)
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(0.55, 0.85, 1.0)
	lit.emission_enabled = true
	lit.emission = Color(0.55, 0.85, 1.0)
	lit.emission_energy_multiplier = 5.0
	sm.material = lit
	screen.mesh = sm
	screen.position.z = 0.0065
	root.add_child(screen)
	return root


## The Streamer's selfie stick, built here (the picked model's long shaft would hit the cab's partition): a rubber
## handle, a short silver shaft, a clamp with the phone in it upright and a small ring light clipped on top. Origin in
## the middle of the handle, the stick along +Y, the screen and the light facing +Z (towards whoever holds it).
## The handle alone is a child "Handle" (StickShape fits the fingers round it).
const SELFIE_HANDLE := Vector2(0.013, 0.13)   # m: radius, length
const SELFIE_SHAFT := 0.2      # m of shaft out of the handle
const SELFIE_RING := 0.063   # (1.5x: owner, to show in the mirror)
static func selfie_stick() -> Node3D:
	var root := Node3D.new()
	root.name = "SelfieStick"
	var rubber := _mat(Color(0.05, 0.05, 0.06), 0.85)
	var steel := _mat(Color(0.7, 0.71, 0.74), 0.3, 0.8)
	var handle := MeshInstance3D.new()
	handle.name = "Handle"
	var hm := CapsuleMesh.new()
	hm.radius = SELFIE_HANDLE.x
	hm.height = SELFIE_HANDLE.y
	hm.radial_segments = 16
	hm.rings = 4
	hm.material = rubber
	handle.mesh = hm
	root.add_child(handle)
	var top := SELFIE_HANDLE.y * 0.5
	var button := MeshInstance3D.new()   # the shutter button, red, on the screen side near the top
	var bm := SphereMesh.new()
	bm.radius = 0.0045
	bm.height = 0.005
	bm.material = _mat(Color(0.8, 0.12, 0.1), 0.5)
	button.mesh = bm
	button.position = Vector3(0, top - 0.035, SELFIE_HANDLE.x - 0.0008)
	button.rotation.x = PI * 0.5
	root.add_child(button)
	var shaft_end := top + SELFIE_SHAFT
	_bar(root, Vector3(0, top - 0.01, 0), Vector3(0, shaft_end, 0), 0.0065, steel)
	_bar(root, Vector3(0, top - 0.005, 0), Vector3(0, top + 0.06, 0), 0.0085, steel)   # the thicker first section
	var knuckle := MeshInstance3D.new()   # the tilt joint
	var km := SphereMesh.new()
	km.radius = 0.011
	km.height = 0.022
	km.material = rubber
	knuckle.mesh = km
	knuckle.position = Vector3(0, shaft_end + 0.006, 0)
	root.add_child(knuckle)
	var phone_mid := Vector3(0, shaft_end + 0.012 + 0.075, 0.016)
	var phone := phone()
	phone.position = phone_mid
	root.add_child(phone)
	# The clamp: a bar behind the phone and two jaws over its sides.
	_box(root, Vector3(0.088, 0.022, 0.01), phone_mid + Vector3(0, -0.02, -0.011), rubber)
	for s: float in [-1.0, 1.0]:
		_box(root, Vector3(0.008, 0.022, 0.024), phone_mid + Vector3(s * 0.0415, -0.02, -0.002), rubber)
	_box(root, Vector3(0.02, 0.06, 0.012), Vector3(0, shaft_end + 0.04, 0.004), rubber)   # its arm down to the knuckle
	# The ring light on a clip over the phone's top edge.
	var ring_mid := phone_mid + Vector3(0, 0.075 + 0.006 + SELFIE_RING, 0.004)
	_box(root, Vector3(0.016, 0.022, 0.02), phone_mid + Vector3(0, 0.076, 0.0), rubber)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var tm := TorusMesh.new()
	tm.inner_radius = SELFIE_RING - 0.009
	tm.outer_radius = SELFIE_RING + 0.009
	tm.rings = 32
	tm.ring_segments = 8
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.96, 0.9)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.95, 0.88)
	glow.emission_energy_multiplier = 1.6
	tm.material = glow
	ring.mesh = tm
	ring.position = ring_mid
	ring.rotation.x = PI * 0.5   # (a torus lies round Y: stood up to face +Z)
	root.add_child(ring)
	_bar(root, ring_mid + Vector3(0, -SELFIE_RING, -0.004), phone_mid + Vector3(0, 0.08, -0.004), 0.003, rubber)
	var lamp := OmniLight3D.new()   # (soft: lights the face it films)
	lamp.name = "Lamp"
	lamp.position = ring_mid + Vector3(0, 0, 0.03)
	lamp.light_color = Color(1.0, 0.95, 0.88)
	lamp.light_energy = 0.12
	lamp.omni_range = 0.7
	lamp.shadow_enabled = false
	root.add_child(lamp)
	return root


## A takeaway coffee cup with its lid at real size: origin in the middle of its bottom.
static func coffee_cup() -> Node3D:
	var holder := Node3D.new()
	holder.name = "CoffeeCup"
	var cup: Node3D = Models._scene(CUP).instantiate()
	var k := CUP_H / 0.962
	cup.scale = Vector3.ONE * k
	cup.position = Vector3(0.013 * k, 0.658 * k, 0.0)
	holder.add_child(cup)
	return holder


## A Bluetooth earpiece in the left ear of a Models.person: a small dark bud on the Head bone with a blue
## light on it. Returns the light's material (PaxActing blinks it), or null.
static func wear_earpiece(person: Node3D) -> StandardMaterial3D:
	var sks := person.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return null
	var sk := sks[0] as Skeleton3D
	var head := head_mesh(sk)
	var hb := sk.find_bone("Head")
	if not head or hb < 0:
		return null
	var hx := Hoodie._head_xf(sk, head)
	# The eyes' height, then the skin's outermost point on the left (+x in the rig) a little below it: the ear.
	var eyes := AABB()
	var first := true
	for si in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(si)
		var nm := mat.resource_name if mat else ""
		if nm == "Eye" or nm == "Brown" or nm.begins_with("Eye_"):   # (F_Suit's eyes are "Brown")
			for v: Vector3 in head.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				eyes = AABB(hx * v, Vector3.ZERO) if first else eyes.expand(hx * v)
				first = false
	if first:
		return null
	var ear := Vector3(-INF, 0.0, 0.0)
	for si in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(si)
		if not mat or not mat.resource_name.begins_with("Skin"):
			continue
		for v: Vector3 in head.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
			var q := hx * v
			if absf(q.y - (eyes.get_center().y - 0.025)) < 0.02 and q.x > ear.x:
				ear = q
	if ear.x == -INF:
		return null
	var at := BoneAttachment3D.new()
	at.name = "Earpiece"
	at.bone_name = "Head"
	sk.add_child(at)
	var bud := Node3D.new()
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.014   # (1.75x the first try: owner)
	cap.height = 0.06
	cap.material = _mat(Color(0.05, 0.05, 0.06), 0.3, 0.5)
	body.mesh = cap
	body.rotation.x = -0.15   # the stem runs down, a little forward (owner: turned ~25 deg clockwise)
	body.position = Vector3(0.0, -0.014, 0.0)
	bud.add_child(body)
	var light := MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.006
	dot.height = 0.012
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.2, 0.5, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.25, 0.6, 1.0)
	glow.emission_energy_multiplier = 0.0
	dot.material = glow
	light.mesh = dot
	light.position = Vector3(0.012, 0.004, 0.0)
	bud.add_child(light)
	for mi: MeshInstance3D in bud.find_children("*", "MeshInstance3D", true, false):
		mi.layers = head.layers
	var place := Transform3D(Basis.IDENTITY, ear + Vector3(0.008, 0.0, 0.0))
	person.set_meta("ear_spot", ear)   # (rest model space: hair_tuck)
	bud.transform = sk.get_bone_global_rest(hb).affine_inverse() * place
	at.add_child(bud)
	return glow


const WATCH_UP := 0.018         # m up the forearm from the wrist joint (0.035 sat too far up: owner)
const WATCH_UP_BY := {2: -0.012}   # per body model (owner: the man's 3 cm nearer the wrist)
const WATCH_R := 0.03           # m, the band's radius (round a person's wrist)
const WATCH_R_BY := {2: 0.038}  # per body model: the man's sleeve hid a 3 cm band


## The Exec's wristwatch: a band round y (the forearm), the face on +z (the back of the wrist).
static func wristwatch(model := -1) -> Node3D:
	var n := Node3D.new()
	n.name = "Watch"
	var rad: float = WATCH_R_BY.get(model, WATCH_R)
	var band := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rad
	c.bottom_radius = rad
	c.height = 0.016
	c.radial_segments = 12
	c.material = _mat(Color(0.08, 0.07, 0.07), 0.5)
	band.mesh = c
	n.add_child(band)
	var face := MeshInstance3D.new()
	var f := CylinderMesh.new()
	f.top_radius = 0.016
	f.bottom_radius = 0.017
	f.height = 0.008
	f.radial_segments = 14
	f.material = _mat(Color(0.75, 0.75, 0.78), 0.25, 0.9)
	face.mesh = f
	face.rotation.x = PI * 0.5
	face.position.z = rad + 0.001
	n.add_child(face)
	var glass := MeshInstance3D.new()
	var g := CylinderMesh.new()
	g.top_radius = 0.013
	g.bottom_radius = 0.013
	g.height = 0.002
	g.radial_segments = 14
	g.material = _mat(Color(0.05, 0.08, 0.12), 0.1, 0.3)
	glass.mesh = g
	glass.rotation.x = PI * 0.5
	glass.position.z = rad + 0.005
	n.add_child(glass)
	return n


## The Worker's metal toolbox at real size: origin in the middle of its bottom, long side along z.
static func toolbox() -> Node3D:
	var holder := Node3D.new()
	holder.name = "Toolbox"
	var box: Node3D = Models._scene(TOOLBOX).instantiate()
	box.scale = Vector3.ONE * (TOOLBOX_LONG / 9.93)
	box.position.y = 0.02 * box.scale.y
	holder.add_child(box)
	return holder


## Puts every mesh of a prop on render `layers`.
static func set_layers(prop: Node3D, layers: int) -> void:
	for mi: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		mi.layers = layers


## The head mesh of a Models.person's skeleton ("Casual_Head", "Suit_Head"...), or null.
static func head_mesh(sk: Skeleton3D) -> MeshInstance3D:
	for c in sk.get_children():
		if c is MeshInstance3D and str(c.name).ends_with("_Head"):
			return c
	return null


## Dark sunglasses on a Models.person: on the Head bone, sized to the face, lenses just in front of the
## eyes, frame and lenses black (owner).
static func wear_sunglasses(person: Node3D) -> void:
	var fit := _face_fit(person)
	if fit.is_empty():
		return
	var sk: Skeleton3D = fit.sk
	var hb: int = fit.bone
	var head: MeshInstance3D = fit.head
	var c: Vector3 = fit.mid
	var half: float = fit.half
	var k := (half * 2.0 + 0.012) / SUNGLASSES_W
	var glasses: Node3D = Models._scene(SUNGLASSES).instantiate()
	if not _shades_mat:
		_shades_mat = StandardMaterial3D.new()
		_shades_mat.albedo_color = Color(0.03, 0.03, 0.035)
		_shades_mat.roughness = 0.15
		_shades_mat.metallic = 0.4
	for mi: MeshInstance3D in glasses.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _shades_mat)
		mi.layers = head.layers
	var at := BoneAttachment3D.new()
	at.name = "Sunglasses"
	at.bone_name = "Head"
	sk.add_child(at)
	# Where it sits at the rest pose (model space), then made relative to the head bone.
	var place := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * k), Vector3(c.x, c.y, float(fit.front) + SUNGLASSES_ROOM))
	glasses.transform = sk.get_bone_global_rest(hb).affine_inverse() * place
	at.add_child(glasses)


## Where glasses go on a Models.person (model space, rest pose): the middle between the eyes, how far forward they
## are, half the face's width at their height. Empty = no eyes found.
static func _face_fit(person: Node3D) -> Dictionary:
	var sks := person.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return {}
	var sk := sks[0] as Skeleton3D
	var head := head_mesh(sk)
	var hb := sk.find_bone("Head")
	if not head or hb < 0:
		return {}
	var hx := Hoodie._head_xf(sk, head)
	var eyes := AABB()
	var face := AABB()
	var first := true
	var first_face := true
	for s in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(s)
		var nm := mat.resource_name if mat else ""
		var vs: PackedVector3Array = head.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		if nm == "Eye" or nm == "Brown" or nm.begins_with("Eye_"):
			for v in vs:
				eyes = AABB(hx * v, Vector3.ZERO) if first else eyes.expand(hx * v)
				first = false
		elif nm.begins_with("Skin"):
			for v in vs:
				face = AABB(hx * v, Vector3.ZERO) if first_face else face.expand(hx * v)
				first_face = false
	if first:
		return {}
	var c := eyes.get_center()
	# As wide as the face at the eyes, a touch more.
	var half := 0.0
	for s in head.mesh.get_surface_count():
		var mat := head.mesh.surface_get_material(s)
		if not mat or not mat.resource_name.begins_with("Skin"):
			continue
		for v: Vector3 in head.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var q := hx * v
			if absf(q.y - c.y) < 0.012:
				half = maxf(half, absf(q.x - c.x))
	return {"sk": sk, "bone": hb, "head": head, "mid": c, "front": eyes.end.z, "half": half, "eyes": eyes}


## An Old-Timer's reading glasses: big round lenses in a thin frame (his dark, hers gold), a little down the nose.
const SPECS_R := 0.029        # m, a lens
const SPECS_WIRE := 0.0022    # m, half the frame's thickness
const SPECS_LOW := 0.005      # m below the eyes' middle
const SPECS_ROOM := 0.010     # m in front of the eyes
const SPECS_EAR := 0.085      # m the arms run back
static func wear_specs(person: Node3D, female: bool) -> void:
	var fit := _face_fit(person)
	if fit.is_empty():
		return
	var eyes: AABB = fit.eyes
	var head: MeshInstance3D = fit.head
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color(0.72, 0.55, 0.25) if female else Color(0.1, 0.07, 0.05)
	rim.metallic = 0.6 if female else 0.1
	rim.roughness = 0.35
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.93, 1.0, 0.06)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	var specs := Node3D.new()
	var add := func(mesh: Mesh, mat: Material, at: Transform3D) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.transform = at
		mi.layers = head.layers
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		specs.add_child(mi)
	var bar := func(from: Vector3, to: Vector3) -> void:
		var box := BoxMesh.new()
		box.size = Vector3(SPECS_WIRE * 2.0, SPECS_WIRE * 2.0, from.distance_to(to))
		var up := Vector3.UP
		add.call(box, rim, Transform3D(Basis.looking_at(to - from, up), (from + to) * 0.5))
	var ring := TorusMesh.new()
	ring.inner_radius = SPECS_R - SPECS_WIRE
	ring.outer_radius = SPECS_R + SPECS_WIRE
	ring.rings = 14
	ring.ring_segments = 5
	var disc := CylinderMesh.new()
	disc.top_radius = SPECS_R
	disc.bottom_radius = SPECS_R
	disc.height = 0.001
	disc.radial_segments = 14
	disc.rings = 0
	var lens_x := maxf(eyes.size.x * 0.5 - 0.011, SPECS_R + 0.006)   # (the eyes are ~2 cm wide)
	var edge := lens_x + SPECS_R + 0.003   # the frame no wider than its lenses, the arms from there to the ears
	var facing := Basis(Vector3.RIGHT, PI / 2)   # the ring's axis forward
	for side: float in [-1.0, 1.0]:
		add.call(ring, rim, Transform3D(facing, Vector3(side * lens_x, 0.0, 0.0)))
		add.call(disc, glass, Transform3D(facing, Vector3(side * lens_x, 0.0, 0.0)))
		var hinge := Vector3(side * edge, 0.007, -0.004)
		bar.call(Vector3(side * (lens_x + SPECS_R), 0.006, 0.0), hinge)
		bar.call(hinge, Vector3(side * maxf(float(fit.half) - 0.004, edge), 0.012, -SPECS_EAR))
	bar.call(Vector3(-(lens_x - SPECS_R), 0.006, 0.0), Vector3(0.0, 0.01, 0.004))
	bar.call(Vector3(0.0, 0.01, 0.004), Vector3(lens_x - SPECS_R, 0.006, 0.0))
	var sk: Skeleton3D = fit.sk
	var at := BoneAttachment3D.new()
	at.name = "Specs"
	at.bone_name = "Head"
	sk.add_child(at)
	var c: Vector3 = fit.mid
	specs.transform = sk.get_bone_global_rest(int(fit.bone)).affine_inverse() * Transform3D(Basis(), Vector3(c.x, c.y - SPECS_LOW, float(fit.front) + SPECS_ROOM))
	at.add_child(specs)


## The Shady Client's sports bag: a bulky, squarish soft holdall, black with grey end panels and piping,
## a dark red band down each long side, a zip with a pull along the top, two carry handles joined by a
## wrap, an end pocket, a blank patch. Origin at the middle of its bottom, long side along X.
static func sports_bag() -> Node3D:
	var n := Node3D.new()
	n.name = "SportsBag"
	var black := _mat(Color(0.07, 0.07, 0.08), 0.8)
	var grey := _mat(Color(0.26, 0.27, 0.29), 0.7)
	var red := _mat(Color(0.48, 0.08, 0.1), 0.75)
	var metal := _mat(Color(0.62, 0.62, 0.64), 0.35, 0.8)
	var hx := BAG_SIZE.x * 0.5
	var prof := _profile(BAG_SIZE.z * 0.5, BAG_SIZE.y, 0.05, 0.12, 32)
	# The soft body: the profile swept along X, bulging a little in the middle.
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations := 10
	var rows: Array = []
	for i in stations + 1:
		var x := lerpf(-hx + 0.022, hx - 0.022, float(i) / stations)
		rows.append(_section(prof, x, _bulge(x, hx)))
	for i in stations:
		for j in prof.size():
			var j2 := (j + 1) % prof.size()
			_quad(body, rows[i][j], rows[i][j2], rows[i + 1][j2], rows[i + 1][j], Vector3((rows[i][j] as Vector3).x, BAG_SIZE.y * 0.5, 0))
	body.generate_normals()
	_add(n, body, black)
	# End panels (grey, a touch proud of the body), piping round them, a zipped pocket on each.
	for sx: float in [-1.0, 1.0]:
		var x0 := sx * (hx - 0.024)
		var x1 := sx * hx
		var a := _section(prof, x0, 1.03)
		var b := _section(prof, x1, 1.03)
		var panel := SurfaceTool.new()
		panel.begin(Mesh.PRIMITIVE_TRIANGLES)
		var mid := Vector3(x1, BAG_SIZE.y * 0.5, 0)
		for j in prof.size():
			var j2 := (j + 1) % prof.size()
			_quad(panel, a[j], a[j2], b[j2], b[j], Vector3(x0, BAG_SIZE.y * 0.5, 0))
			_tri(panel, mid, b[j], b[j2], Vector3(0, BAG_SIZE.y * 0.5, 0))
		panel.generate_normals()
		_add(n, panel, grey)
		var pipe := _section(prof, x0, 1.055)
		for j in pipe.size():
			_bar(n, pipe[j], pipe[(j + 1) % pipe.size()], 0.006, grey)
		var px := x1 + sx * 0.012
		_box(n, Vector3(0.024, 0.17, 0.22), Vector3(px, 0.13, 0), black)
		_bar(n, Vector3(px + sx * 0.013, 0.205, -0.1), Vector3(px + sx * 0.013, 0.205, 0.1), 0.0035, grey)
		_box(n, Vector3(0.006, 0.03, 0.012), Vector3(px + sx * 0.016, 0.19, 0.07), metal)
	# Bottom guard.
	var bottom := _profile(BAG_SIZE.z * 0.5 + 0.004, 0.0, 0.05, 0.05, 32)
	_box(n, Vector3(BAG_SIZE.x - 0.01, 0.016, BAG_SIZE.z + 0.01), Vector3(0, 0.008, 0), grey)
	bottom.clear()
	# Red band down both long sides, following the bulge.
	for sz: float in [-1.0, 1.0]:
		var pts: Array = []
		for i in stations + 1:
			var x := lerpf(-hx + 0.05, hx - 0.05, float(i) / stations)
			pts.append(Vector3(x, BAG_SIZE.y * 0.45, sz * (BAG_SIZE.z * 0.5 * _bulge(x, hx) + 0.003)))
		for i in stations:
			_strap(n, pts[i], pts[i + 1], 0.05, 0.004, red, Vector3.UP)
	# A blank woven patch on one side.
	_box(n, Vector3(0.09, 0.045, 0.004), Vector3(-0.12, BAG_SIZE.y * 0.66, BAG_SIZE.z * 0.5 * _bulge(-0.12, hx) + 0.003), grey)
	# Zip along the top with its pull.
	var top_y := BAG_SIZE.y
	for i in stations:
		var xa := lerpf(-hx + 0.04, hx - 0.04, float(i) / stations)
		var xb := lerpf(-hx + 0.04, hx - 0.04, float(i + 1) / stations)
		_strap(n, Vector3(xa, top_y * _lift(xa, hx) + 0.002, 0), Vector3(xb, top_y * _lift(xb, hx) + 0.002, 0), 0.024, 0.004, grey, Vector3.BACK)
	var pull_x := hx * 0.55
	_box(n, Vector3(0.022, 0.01, 0.016), Vector3(pull_x, top_y * _lift(pull_x, hx) + 0.008, 0), metal)
	_box(n, Vector3(0.012, 0.005, 0.04), Vector3(pull_x, top_y * _lift(pull_x, hx) + 0.009, 0.026), metal)
	# Two carry handles: webbing loops stitched to the top edge of each long side, leaning in so
	# they meet over the zip, held by a wrap.
	for sz: float in [-1.0, 1.0]:
		var foot := sz * BAG_SIZE.z * 0.33
		var loop: Array = []
		for i in 9:
			var u := float(i) / 8.0
			var x := lerpf(-0.13, 0.13, u)
			var lift := sin(u * PI)
			loop.append(Vector3(x, top_y * _lift(x, hx) - 0.02 + 0.13 * lift, lerpf(foot, sz * 0.022, lift)))
		for i in 8:
			_strap(n, loop[i], loop[i + 1], 0.034, 0.006, black, Vector3.BACK)
		for e in [0, 8]:   # stitched tabs
			_box(n, Vector3(0.05, 0.05, 0.006), (loop[e] as Vector3) + Vector3(0, 0.0, sz * 0.012), grey)
	_box(n, Vector3(0.1, 0.036, 0.075), Vector3(0, top_y * _lift(0.0, hx) - 0.02 + 0.13, 0), grey)
	return n


## A rounded rectangle (z, y) half `hz` deep and `h` tall, bottom corners `rb`, top corners `rt`,
## ~`segs` points, going round from the bottom middle.
static func _profile(hz: float, h: float, rb: float, rt: float, segs: int) -> Array:
	var corners := [[Vector2(hz - rb, rb), rb, -90.0], [Vector2(hz - rt, h - rt), rt, 0.0],
		[Vector2(-hz + rt, h - rt), rt, 90.0], [Vector2(-hz + rb, rb), rb, 180.0]]
	var out: Array = []
	var per := segs / 4
	for c: Array in corners:
		for i in per + 1:
			var a := deg_to_rad(float(c[2]) + 90.0 * float(i) / per)
			var cen: Vector2 = c[0]
			out.append(cen + Vector2(cos(a), sin(a)) * float(c[1]))
	return out


## The profile at `x`, puffed by `k` (depth, and height above the bottom).
static func _section(prof: Array, x: float, k: float) -> Array:
	var out: Array = []
	for p: Vector2 in prof:
		out.append(Vector3(x, p.y * (1.0 + (k - 1.0) * 0.5), p.x * k))
	return out


static func _bulge(x: float, hx: float) -> float:
	return 1.0 + 0.04 * cos(clampf(x / hx, -1.0, 1.0) * PI * 0.5)


static func _lift(x: float, hx: float) -> float:
	return 1.0 + (_bulge(x, hx) - 1.0) * 0.5


static func _add(parent: Node3D, st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	st.set_material(mat)
	mi.mesh = st.commit()
	parent.add_child(mi)


## A triangle facing away from `ref` (Godot's front faces are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ref: Vector3) -> void:
	var nrm := (c - a).cross(b - a)
	if nrm.length_squared() < 1e-14:
		return
	if nrm.dot((a + b + c) / 3.0 - ref) < 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ref: Vector3) -> void:
	_tri(st, a, b, c, ref)
	_tri(st, a, c, d, ref)


static func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	mi.mesh = b
	mi.position = pos
	parent.add_child(mi)
	return mi


## A round bar from `a` to `b` (piping, rings).
static func _bar(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	if a.distance_to(b) < 0.0005:
		return
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b) + r
	c.radial_segments = 6
	c.rings = 1
	c.material = mat
	mi.mesh = c
	parent.add_child(mi)
	mi.transform = _along(a, b, Vector3.UP)


## A flat strap (webbing) from `a` to `b`, `w` wide across `wdir`, `t` thick.
static func _strap(parent: Node3D, a: Vector3, b: Vector3, w: float, t: float, mat: Material, wdir: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(w, a.distance_to(b) + 0.002, t)
	bx.material = mat
	mi.mesh = bx
	parent.add_child(mi)
	mi.transform = _along(a, b, wdir)


## A transform at the middle of a..b: Y along it, X as close to `wdir` as it can be.
static func _along(a: Vector3, b: Vector3, wdir: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := wdir - y * wdir.dot(y)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), (a + b) * 0.5)


## Hair over the left ear (the earpiece's, `ear_spot`), to push back behind the ear: {} when no hair
## covers it. The head mesh is this person's own copy from here on (rebuilt by comb).
static func hair_tuck(person: Node3D) -> Dictionary:
	if not person.has_meta("ear_spot"):
		return {}
	var sks := person.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return {}
	var sk := sks[0] as Skeleton3D
	var head := head_mesh(sk)
	if not head or not head.mesh is ArrayMesh:
		return {}
	var ear: Vector3 = person.get_meta("ear_spot")
	var hx := Hoodie._head_xf(sk, head)
	var mesh := head.mesh as ArrayMesh
	var surfaces: Array = []   # [arrays, primitive, material]
	var hair: Array = []
	var covers := false
	for si in mesh.get_surface_count():
		var mat := mesh.surface_get_material(si)
		var arrays := mesh.surface_get_arrays(si)
		surfaces.append([arrays, mesh.surface_get_primitive_type(si), mat])
		if mat and mat.resource_name.begins_with("Hair"):
			hair.append(si)
			for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var q := hx * v
				if q.x > ear.x - 0.005 and absf(q.y - ear.y) < 0.04 and absf(q.z - ear.z) < 0.04:
					covers = true
	if not covers or mesh.get_blend_shape_count() > 0:
		return {}
	return {"head": head, "hx": hx, "ear": ear, "surfaces": surfaces, "hair": hair}


## The fingertips (`tip`, head rest space) combing the hair over the ear back: while `touching`, every
## outer strand round the ear that the fingertip has reached is pushed behind it (and a little in
## against the head) and stays there; once the hand has gone the strands slowly fall back.
static func comb(t: Dictionary, tip: Vector3, touching: bool, delta: float) -> void:
	var hx: Transform3D = t.hx
	var ear: Vector3 = t.ear
	var surfaces: Array = t.surfaces
	if not t.has("push"):
		var push := {}
		var rest := {}
		for si: int in t.hair:
			var vs: PackedVector3Array = (surfaces[si][0] as Array)[Mesh.ARRAY_VERTEX]
			var q := PackedVector3Array()
			q.resize(vs.size())
			for i in vs.size():
				q[i] = hx * vs[i]
			rest[si] = q
			var pa := PackedFloat32Array()
			pa.resize(vs.size())
			push[si] = pa
		t.push = push
		t.rest = rest
	var changed := false
	for si: int in t.hair:
		var q: PackedVector3Array = t.rest[si]
		var pa: PackedFloat32Array = t.push[si]
		for i in q.size():
			var old := pa[i]
			var now := old
			if touching:
				var v := q[i]
				# the outer layer round the ear only (an egg, longer downwards: the strands past the jaw)
				var d := (v - ear) / Vector3(0.06, 0.1 if v.y < ear.y else 0.06, 0.08)
				if v.x > ear.x - 0.025 and d.length() < 1.0:
					# under the fingers: within a finger-width band of the tip's height, near it sideways
					var band := 1.0 - smoothstep(0.03, 0.055, absf(v.y - tip.y))
					band *= 1.0 - smoothstep(0.03, 0.06, absf(v.x - tip.x))
					var want := (v.z - (tip.z - 0.012)) * band   # behind the tip (-z = back in the rig)
					now = maxf(old, clampf(want, 0.0, 0.09))
			else:
				now = maxf(0.0, old - delta * 0.04)
			if now != old:
				pa[i] = now
				changed = true
		t.push[si] = pa
	if not changed:
		return
	var inv := hx.affine_inverse()
	var out := ArrayMesh.new()
	for si in surfaces.size():
		var arrays: Array = (surfaces[si][0] as Array).duplicate()
		if t.push.has(si):
			var q: PackedVector3Array = t.rest[si]
			var pa: PackedFloat32Array = t.push[si]
			var vs: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
			for i in vs.size():
				if pa[i] > 0.0:
					vs[i] = inv * (q[i] + Vector3(-0.25, 0.1, -1.0) * pa[i])
			arrays[Mesh.ARRAY_VERTEX] = vs
		out.add_surface_from_arrays(int(surfaces[si][1]), arrays)
		out.surface_set_material(si, surfaces[si][2])
	(t.head as MeshInstance3D).mesh = out
