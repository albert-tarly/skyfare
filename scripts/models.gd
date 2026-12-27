class_name Models
## Third-party models (Quaternius, CC0, see LICENSES.md) turned into game pieces.
## - car(): a street car without wheels, scaled to a given box, facing -Z, with glowing hover pads.
## - person(): a clothed character playing an idle (or waving) animation.
## Main thread only (loads and instantiates scenes).

const ENABLED := true   # vice-look experiment switch: false = the old box cars and capsule people

## Vehicle models. "yaw" turns the model's nose to -Z. "paint": surfaces that take the traffic paint
## colour (null = every surface except FIXED_SURFACES, [] = keep the model's own colours).
const CARS := {
	"taxi": {"path": "res://assets/models/cars/Taxi.fbx", "yaw": PI, "paint": null},
	"car1": {"path": "res://assets/models/cars/NormalCar1.fbx", "yaw": PI, "paint": null},
	"car2": {"path": "res://assets/models/cars/NormalCar2.fbx", "yaw": PI, "paint": null},
	"suv": {"path": "res://assets/models/cars/SUV.fbx", "yaw": PI, "paint": null},
	"sports": {"path": "res://assets/models/cars/SportsCar.fbx", "yaw": PI, "paint": null},
	"sports2": {"path": "res://assets/models/cars/SportsCar2.fbx", "yaw": PI, "paint": null},
	"bus": {"path": "res://assets/models/cars/Bus.fbx", "yaw": -PI / 2.0, "paint": ["Bottom"]},
	"schoolbus": {"path": "res://assets/models/cars/SchoolBus.fbx", "yaw": -PI / 2.0, "paint": []},
	"ambulance": {"path": "res://assets/models/cars/Ambulance.fbx", "yaw": PI, "paint": []},
	"truck": {"path": "res://assets/models/cars/Truck.glb", "yaw": PI, "paint": []},
}
const PEOPLE := [
	"res://assets/models/people/M_Casual_2.gltf", "res://assets/models/people/M_Casual_Hoodie.gltf",
	"res://assets/models/people/M_Suit.gltf", "res://assets/models/people/M_Beach.gltf",
	"res://assets/models/people/M_Punk.gltf", "res://assets/models/people/M_Worker.gltf",
	"res://assets/models/people/F_Casual.gltf", "res://assets/models/people/F_Formal.gltf",
	"res://assets/models/people/F_Suit.gltf", "res://assets/models/people/F_Punk.gltf",
	"res://assets/models/people/F_Worker.gltf",
]
## A look is one int: model (PEOPLE index) + PEOPLE.size() * (skin + SKINS.size() * hair), so the old
## looks 0..10 (the model's own colours) still mean the same. Skin 0 / hair 0 = the model's own.
## Owner, 2026-12-09: Black, East Asian, Native and other people among drivers and riders.
const SKINS := [
	Color(0, 0, 0, 0),             # 0 the model's own
	Color(0.96, 0.80, 0.69),       # 1 fair
	Color(0.87, 0.67, 0.50),       # 2 light olive / East Asian
	Color(0.76, 0.53, 0.36),       # 3 tan / Latin, Native
	Color(0.58, 0.38, 0.24),       # 4 brown / South Asian, Native
	Color(0.40, 0.25, 0.15),       # 5 dark brown
	Color(0.25, 0.15, 0.09),       # 6 deep brown
]
const HAIRS := [
	Color(0, 0, 0, 0),             # 0 the model's own
	Color(0.05, 0.04, 0.04),       # 1 black
	Color(0.22, 0.13, 0.07),       # 2 dark brown
	Color(0.62, 0.62, 0.62),       # 3 grey (elders)
	Color(0.85, 0.70, 0.40),       # 4 blond
	Color(0.55, 0.22, 0.10),       # 5 auburn / red
	# Dyed (owner, 2026-12-11): driver picker only, passengers keep Passengers.HAIR_DEFAULT.
	Color(0.95, 0.35, 0.65),       # 6 pink
	Color(0.15, 0.45, 0.95),       # 7 electric blue
	Color(0.20, 0.80, 0.35),       # 8 green
	Color(0.55, 0.25, 0.85),       # 9 violet
	Color(0.10, 0.80, 0.80),       # 10 teal
	Color(0.92, 0.92, 0.88),       # 11 platinum
]


## Outfit (owner, 2026-12-11): a seed for the clothes' colours, stored above OUTFIT_STRIDE in the look int
## (look = base + OUTFIT_STRIDE * outfit), so looks without one (the driver, old saves) keep the model's own.
const OUTFIT_STRIDE := 100000
## Style (passenger acting, 2026-12-12): how the person is dressed up on top of the model, stored above
## STYLE_STRIDE (look = ... + STYLE_STRIDE * style). STYLE_HOOD = the Shady Client: hoodie with the hood
## up (Hoodie), dark sunglasses (PaxProps). 0 = as the model comes (every saved look).
const STYLE_STRIDE := 1 << 32
const STYLE_HOOD := 1
const STYLE_EXEC := 2   # sober suits only (EXEC_SUITS)
const STYLE_ELDER := 4  # an old body, posture and walk (ElderBody), quiet clothes
const STYLE_ANDROID := 5  # a ring of light round the head (HeadRing), everyday clothes
const STYLE_PARTIER := 6  # glow sticks (PartyGlow), everyday clothes
const STYLE_VIP := 3    # bright suits and dresses (VIP_SUITS/VIP_DRESSES), gloves and a bag (GLOVES, BAGS)
const _HOODIES := ["242424", "2b2b2e", "1f2a44", "2d3a2d", "3a2230", "33302c"]


## Look int from its parts. `outfit` 0 = the model's own clothes, else a seed for OUTFIT_SLOTS colours.
static func make_look(model: int, skin := 0, hair := 0, outfit := 0, style := 0) -> int:
	return model + PEOPLE.size() * (skin + SKINS.size() * hair) + OUTFIT_STRIDE * outfit + STYLE_STRIDE * style


## {model, skin, hair, outfit, style} of a look.
static func look_parts(look: int) -> Dictionary:
	var n := PEOPLE.size()
	var style := 0
	if look >= STYLE_STRIDE:
		style = look / STYLE_STRIDE
		look = look % STYLE_STRIDE
	var base := posmod(look, OUTFIT_STRIDE)
	var model := base % n
	var rest := base / n
	return {"model": model, "skin": rest % SKINS.size(), "hair": (rest / SKINS.size()) % HAIRS.size(),
		"outfit": maxi(0, look / OUTFIT_STRIDE), "style": style}


## PEOPLE file name (no extension) of a look.
static func person_file(look: int) -> String:
	return str(PEOPLE[int(look_parts(look).model)]).get_file().get_basename()


## Clothes palettes, muted to sit with the models' own flat colours.
const _TOPS := ["b4b4b4", "6e6e6e", "242424", "1f2a44", "8a1f24", "b08a2a", "5a6332", "1f6b6b", "4d3766",
	"a89a80", "5b7fa6", "5a1e2a", "b0582a", "2d4f33", "969083"]
const _PANTS := ["333f47", "5b7088", "242424", "8a7d5a", "555555", "4b5232", "5a4632", "232b3d"]
const _SUITS := ["21282e", "2b2b2b", "1c2440", "5a5a5e", "4a3a2c", "3a2230", "2e3b2e", "a8a088"]
const _TIES := ["494f5a", "8a1f24", "1c2440", "5a1e2a", "2d4f33", "b08a2a", "4d3766"]
const _DRESSES := ["466843", "8a1f24", "1a1a1a", "1c2a55", "5a1e3a", "2a5aa0", "6a2e7a", "b08a2a", "1f6b6b"]
const _SHORTS := ["7d2734", "2a5aa0", "c0632a", "1f8a8a", "c9a82a", "3f7f3a", "b04a7a", "333f47"]
const _PUNK_TEES := ["b4b4b4", "8a1f24", "242424", "6e6e6e", "b08a2a", "4d3766"]
const _PUNK_TOPS := ["681d65", "8a1f24", "1f6b6b", "2a5aa0", "3f7f3a", "b04a7a", "242424"]
const _F_PANTS := ["9e6238", "333f47", "5b7088", "242424", "8a7d5a", "4b5232", "5a1e2a", "a89a80"]
## The Exec's sober suits and quiet ties; the VIP's colourful clothes (owner, 2026-12-15: so the two are
## told apart at a glance). VIP rows: [suit or dress, tie, leathers that go with it].
const EXEC_SUITS := ["1c1c1e", "313235", "585a5d", "151e34", "38281d", "41141a"]
const EXEC_TIES := ["494f5a", "1c2440", "5a1e2a"]
const VIP_SUITS := [["f0eee8", "8a1f24", ["black", "brown", "red"]], ["e6d7b4", "6a2e55", ["brown", "black", "red"]],
	["d98aa6", "5a1e3a", ["white", "black"]], ["dcb542", "3a3a3a", ["black", "brown", "white"]],
	["5fa03c", "d8b84a", ["brown", "white", "black"]], ["9fd0b8", "1f6b6b", ["brown", "black"]],
	["7fb2dc", "24406e", ["white", "brown"]], ["b39ad6", "5a2a7a", ["white", "black"]],
	["e0785c", "1f4a5a", ["white", "brown"]]]
const VIP_DRESSES := VIP_SUITS + [["a81e38", "", ["white", "black"]], ["1f8a5a", "", ["black", "white", "brown"]],
	["c99a2e", "", ["black", "brown", "red"]]]
## Leather colours of the VIP's gloves and of the handbag / clutch, picked apart from each other (the
## same colour may come up: owner); the bags' shades are lighter, so hands lying on one still stand out. The shoes
## take the gloves' colour.
const GLOVES := {"black": Color(0.05, 0.05, 0.06), "brown": Color(0.22, 0.12, 0.06), "white": Color(0.93, 0.9, 0.84),
	"red": Color(0.4, 0.04, 0.07)}
const BAGS := {"black": Color(0.3, 0.3, 0.34), "brown": Color(0.55, 0.34, 0.17), "white": Color(0.72, 0.62, 0.48),
	"red": Color(0.75, 0.1, 0.12)}


## The VIP_SUITS / VIP_DRESSES row of outfit seed `outfit` on model `file`.
static func vip_outfit(file: String, outfit: int) -> Array:
	var rows: Array = VIP_DRESSES if file == "F_Formal" else VIP_SUITS
	return rows[hash([outfit, 0]) % rows.size()]


## [GLOVES name, BAGS name] of a VIP look.
static func vip_leather(file: String, outfit: int) -> Array:
	var fits: Array = vip_outfit(file, outfit)[2]
	return [fits[hash([outfit, 7]) % fits.size()], fits[hash([outfit, 11]) % fits.size()]]


## Per model: which clothes get a colour. [material, mesh filter ("" = every mesh, "Body" = meshes whose
## name has it, "-Feet" = all but those), palette]. Left alone: workers (hi-vis uniform), shoes, the white
## shirts under suits, leather jackets, jewellery. A material shared with shoes or hair is filtered by mesh.
const OUTFIT_SLOTS := {
	"M_Casual_2": [["LightBrown", "", _TOPS], ["LightBlue", "", _PANTS]],
	"M_Casual_Hoodie": [["Purple", "Body", _TOPS], ["LightBlue", "", _PANTS]],
	"M_Suit": [["Suit", "", _SUITS], ["Tie", "", _TIES]],
	"M_Beach": [["LightBrown", "", _TOPS], ["Red_Dark", "Legs", _SHORTS]],
	"M_Punk": [["White", "Body", _PUNK_TEES], ["LightBlue", "", _PANTS]],
	"F_Casual": [["White", "Body", _TOPS], ["Orange", "", _F_PANTS]],
	"F_Formal": [["LimeGreen", "", _DRESSES]],
	"F_Suit": [["Black", "-Feet", _SUITS]],
	"F_Punk": [["Pink", "Body", _PUNK_TOPS]],
}


## The colour outfit seed `outfit` gives material `mat` on mesh `mesh` of model `file`; clear = keep it.
static func _outfit_tint(file: String, outfit: int, mesh: String, mat: String, style := 0) -> Color:
	if outfit <= 0:
		return Color(0, 0, 0, 0)
	if style == STYLE_VIP and mesh.contains("Feet"):   # shoes like the gloves (the skin on that mesh is done by _tint)
		return GLOVES[vip_leather(file, outfit)[0]]
	var slots: Array = OUTFIT_SLOTS.get(file, [])
	for i in slots.size():
		var slot: Array = slots[i]
		if slot[0] != mat:
			continue
		var f: String = slot[1]
		if f.begins_with("-") and mesh.contains(f.substr(1)):
			continue
		if f != "" and not f.begins_with("-") and not mesh.contains(f):
			continue
		return _piece_color(file, style, outfit, i, slot[2])
	return Color(0, 0, 0, 0)


## Slot `i`'s colour with the Exec's and the VIP's own palettes.
static func _piece_color(file: String, style: int, outfit: int, i: int, pal: Array) -> Color:
	if style == STYLE_VIP:
		return Color(str(vip_outfit(file, outfit)[i]))
	if style == STYLE_EXEC:
		pal = EXEC_SUITS if i == 0 else EXEC_TIES
	return _slot_color(outfit, i, pal)


static func _slot_color(outfit: int, i: int, pal: Array) -> Color:
	return Color(str(pal[hash([outfit, i]) % pal.size()]))


## The clothes colours of a look, one per OUTFIT_SLOTS entry (top first); empty = the model's own clothes.
static func outfit_colors(look: int) -> Array:
	var outfit := int(look_parts(look).outfit)
	var out: Array = []
	if outfit <= 0:
		return out
	var slots: Array = OUTFIT_SLOTS.get(person_file(look), [])
	for i in slots.size():
		out.append(_piece_color(person_file(look), int(look_parts(look).style), outfit, i, slots[i][2]))
	return out


## Recolours a person model's skin ("Skin", "Skin_Darker") and hair ("Hair*", "Eyebrows", "Moustache").
## Hair materials with a plain colour name (PEOPLE file -> {material: brightness}), dyed on the head mesh
## only: the same material is also F_Formal's shoes and F_Punk's top.
const HAIR_MATS := {"M_Punk": {"Red": 1.0, "Red_Dark": 0.7}, "F_Formal": {"Red": 1.0}, "F_Punk": {"Pink": 1.0}}


static func _tint(model: Node3D, skin: int, hair: int, file := "", outfit := 0, style := 0) -> void:
	if skin == 0 and hair == 0 and outfit == 0:
		return
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if not m:
				continue
			var nm := m.resource_name
			var tint := Color(0, 0, 0, 0)
			if skin > 0 and nm.begins_with("Skin"):
				tint = SKINS[skin] * (0.85 if nm == "Skin_Darker" else 1.0)
				tint.a = 1.0
			elif hair > 0 and (nm.begins_with("Hair") or nm == "Eyebrows" or nm == "Moustache" or (mi.name.contains("Head") and HAIR_MATS.get(file, {}).has(nm))):
				tint = HAIRS[hair] * float(HAIR_MATS.get(file, {}).get(nm, 1.0))
				tint.a = 1.0
			else:
				tint = _outfit_tint(file, outfit, mi.name, nm, style)
			if tint.a == 0.0:
				continue
			var key := "%s|%s" % [nm, tint.to_html()]
			if not _mats.has(key):
				var copy := m.duplicate() as BaseMaterial3D
				if copy:
					copy.albedo_color = tint
					copy.albedo_texture = null
				if copy and file == "F_Formal" and m.resource_name == "LimeGreen":
					copy.cull_mode = BaseMaterial3D.CULL_DISABLED   # (on the taxi's low seats the dress folds inside out at the lap: a hole)
				_mats[key] = copy if copy else m
			mi.set_surface_override_material(s, _mats[key])


## Car surfaces that keep their own material; every other surface is paint and can be recoloured.
const FIXED_SURFACES := ["Windows", "Black", "Grey", "Headlights", "TailLights"]

static var _scenes := {}
static var _mats := {}


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):   # (kept: a prop dropped after each use was read from the disk every time)
		_scenes[path] = load(path)
	return _scenes[path]


static func _glow(key: String, color: Color, energy: float) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


## Car body fitted into `size` (width, height, length), centred on the origin, nose towards -Z.
## `paint` (optional) recolours the body. Shadow casting is off for cheap traffic (`shadows` false).
static func car(kind: String, size: Vector3, paint: Material = null, shadows := true) -> Node3D:
	var info: Dictionary = CARS[kind]
	var model: Node3D = _scene(info.path).instantiate()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if "Wheel" in str(mi.name):
			mi.get_parent().remove_child(mi)
			mi.free()
	var box := AABB()
	var first := true
	var slots := []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _local_xform(mi, model) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
		slots.append_array(_style_car_mesh(mi, paint, info.paint))
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# holder -> fit (scale, stretch along -Z) -> turn (nose to -Z) -> model (centred on the origin).
	var turn := Node3D.new()
	turn.rotation.y = info.yaw
	turn.add_child(model)
	model.position = -box.get_center()
	var dims := (Basis(Vector3.UP, info.yaw) * box.size).abs()   # model size after turning
	# Uniform scale so it fits the box (a little bulge allowed), then stretch long vehicles to length.
	var k := minf(size.z / dims.z, minf(size.x / dims.x, size.y / dims.y) * 1.15)
	var stretch := clampf(size.z / (dims.z * k), 1.0, 1.35)
	var holder := Node3D.new()
	holder.name = "Model"
	holder.set_meta("paint_slots", slots)
	var fit := Node3D.new()
	fit.scale = Vector3(k, k, k * stretch)   # unrotated, so z is the vehicle's length
	fit.add_child(turn)
	holder.add_child(fit)

	# Hover pads where the wheels were (more pairs on long vehicles).
	var half := dims * Vector3(k, k, k * stretch) * 0.5
	var pairs := 2 if half.z < 4.0 else 3
	for i in pairs:
		var z := lerpf(-half.z * 0.62, half.z * 0.62, float(i) / float(pairs - 1))
		for x in [-1.0, 1.0]:
			hover_pad(holder, Vector3(x * half.x * 0.72, -half.y + 0.02, z), 0.35 * minf(k, 1.6))
	return holder


## A glowing hover thruster disc (used under cars and trailers).
static func hover_pad(parent: Node3D, pos: Vector3, radius: float) -> void:
	var key := "padmesh%.2f" % radius
	if not _mats.has(key):
		var pad := CylinderMesh.new()
		pad.top_radius = radius * 0.9
		pad.bottom_radius = radius
		pad.height = 0.08
		pad.radial_segments = 12
		pad.material = _glow("pad", Color(0.35, 0.95, 1.0), 5.0)
		_mats[key] = pad
	var p := MeshInstance3D.new()
	p.mesh = _mats[key]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)


## Transform of `node` relative to `root` (works before the nodes are in the scene tree).
static func _local_xform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Swaps lights/windows for game materials; returns the paint surfaces as [mesh, surface] pairs.
static func _style_car_mesh(mi: MeshInstance3D, paint: Material, paintable: Variant) -> Array:
	var slots := []
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		var nm := m.resource_name if m else ""
		if nm in ["Headlights", "Lights"]:
			mi.set_surface_override_material(s, _glow("head", Color(1.0, 0.93, 0.75), 4.0))
		elif nm in ["TailLights", "BrakeLight"]:
			mi.set_surface_override_material(s, _glow("tail", Color(1.0, 0.12, 0.2), 4.0))
		elif nm == "Windows":
			mi.set_surface_override_material(s, _window_mat())
		elif (paintable == null and not nm in FIXED_SURFACES) or (paintable is Array and nm in paintable):
			slots.append([mi, s])
			if paint:
				mi.set_surface_override_material(s, paint)
	return slots


## Recolours a car made by car().
static func repaint(car_model: Node3D, mat: Material) -> void:
	for slot in car_model.get_meta("paint_slots", []):
		(slot[0] as MeshInstance3D).set_surface_override_material(slot[1], mat)


static func _window_mat() -> StandardMaterial3D:
	if not _mats.has("win"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.08, 0.1, 0.16)
		m.metallic = 0.8
		m.roughness = 0.08
		m.metallic_specular = 1.0
		_mats["win"] = m
	return _mats["win"]


## Glossy car paint in a given colour (one material per colour is shared by all cars).
static func paint(color: Color) -> StandardMaterial3D:
	var key := "paint_" + color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = 0.35
		m.roughness = 0.28
		m.clearcoat_enabled = true
		m.clearcoat = 0.6
		_mats[key] = m
	return _mats[key]


## Stable character choice for a fare (same person at the pickup and in the back seat).
static func pick_for(shirt: Color) -> int:
	return int(shirt_looks.get(shirt.to_html(), hash(shirt.to_html())))


## Looks chosen for a fare's passenger type (fares.gd), by the fare's shirt colour, so every place that
## shows that passenger (waiting, the stairs, the seat) picks the same person.
static var shirt_looks := {}


## Whether look `pick` (Career.look / the menu's draft) is a woman: female voice takes and word forms.
static func is_female(pick: int) -> bool:
	return person_file(pick).begins_with("F_")


## A person, ~1.8 m tall, feet at the origin, facing -Z. `pick` chooses the character (any int).
## `anim`: "Idle", "Wave" (waves then idles, repeating) or "" (still pose).
## The models' hands are big for their bodies (owner 2026-12-13: about 30 % too big, plainest in the
## cab close-ups): every person's hands are drawn at this size, shrunk towards the wrist.
const HAND_SCALE := 0.77


class HandScale extends SkeletonModifier3D:
	var _wrists: Array[int] = []

	func _process_modification() -> void:
		var sk := get_skeleton()
		if not sk:
			return
		if _wrists.is_empty():
			for h in ["L", "R"]:
				_wrists.append(sk.find_bone("Wrist." + h))
		for w in _wrists:
			if w >= 0:
				sk.set_bone_pose_scale(w, Vector3.ONE * HAND_SCALE)


## The people models' upper arms are short (18-22 cm on a 1.55 m body): every person gets them this
## many times longer (owner, 2026-12-13). The elbow joint moves out along the bone and the upper-arm
## skin is stretched to match (_stretched_mesh); the forearm and hand keep their size.
const UPPER_ARM := 1.5
static var _stretched := {}   # original mesh -> stretched copy


static func _long_arms(model: Node3D) -> void:
	var sk := _skeleton(model)
	if not sk:
		return
	for h in ["L", "R"]:
		var la := sk.find_bone("LowerArm." + h)
		if la < 0:
			continue
		var r := sk.get_bone_rest(la)
		r.origin *= UPPER_ARM
		sk.set_bone_rest(la, r)
		sk.set_bone_pose_position(la, r.origin)
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh and mi.skin:
			mi.mesh = _stretched_mesh(mi.mesh as ArrayMesh, mi.skin, sk)


## A copy of `mesh` whose upper-arm vertices are stretched along the bone by UPPER_ARM (bind space).
## A vertex partly on the forearm already moves with the elbow, so it is stretched only by the rest.
static func _stretched_mesh(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D) -> ArrayMesh:
	if not mesh:
		return mesh
	if _stretched.has(mesh):
		return _stretched[mesh]
	# bind index -> [side, part] (part 0 = upper arm, 1 = below the elbow)
	var role := {}
	var arm := {}   # side -> [shoulder, dir, length]
	for i in skin.get_bind_count():
		var nm := skin.get_bind_name(i)
		var b := sk.find_bone(nm) if nm != "" else skin.get_bind_bone(i)
		if b < 0:
			continue
		for h in ["L", "R"]:
			var ua := sk.find_bone("UpperArm." + h)
			if b == ua:
				role[i] = [h, 0]
				var g := skin.get_bind_pose(i).affine_inverse()
				var la_len := sk.get_bone_rest(sk.find_bone("LowerArm." + h)).origin.length() / UPPER_ARM
				arm[h] = [g.origin, g.basis.y.normalized(), la_len * g.basis.y.length()]
			else:
				var p := sk.get_bone_parent(b)
				while p >= 0 and p != ua:
					p = sk.get_bone_parent(p)
				if p == ua:
					role[i] = [h, 1]
	var out := ArrayMesh.new()
	for bs in mesh.get_blend_shape_count():
		out.add_blend_shape(mesh.get_blend_shape_name(bs))
	out.blend_shape_mode = mesh.blend_shape_mode
	for si in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(si)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:   # (seen in a few headless runs: the engine gives no data back; the next person tries again)
			push_warning("no mesh data for %s" % mesh.resource_path)
			return mesh
		var fmt := mesh.surface_get_format(si)
		var per := 8 if fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		if bones.size() == verts.size() * per and not arm.is_empty():
			for v in verts.size():
				for h in arm:
					var w_up := 0.0
					var w_low := 0.0
					for k in per:
						var rl: Variant = role.get(bones[v * per + k])
						if rl != null and rl[0] == h:
							if rl[1] == 0:
								w_up += weights[v * per + k]
							else:
								w_low += weights[v * per + k]
					if w_up <= 0.0:
						continue
					var a: Array = arm[h]
					var t := clampf((verts[v] - (a[0] as Vector3)).dot(a[1]), 0.0, a[2])
					verts[v] += (a[1] as Vector3) * t * (UPPER_ARM - 1.0) * (1.0 - w_low)
			arrays[Mesh.ARRAY_VERTEX] = verts
		var flags := fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(si), arrays, mesh.surface_get_blend_shape_arrays(si), {}, flags)
		out.surface_set_material(si, mesh.surface_get_material(si))
		out.surface_set_name(si, mesh.surface_get_name(si))
	_stretched[mesh] = out
	return out


## Women are this much smaller all over (owner, 2026-12-16: the pack's men and women are equally tall). It is the
## returned node's own scale: whoever sets a person's scale multiplies by size_of().
const FEMALE_SIZE := 0.92
static func size_of(person_node: Node3D) -> float:
	return float(person_node.get_meta("size", 1.0))


## F_Formal's skirt: the middle of its front hung from the hips and sank when she sat, a V-shaped hole down to the seat.
## Those few points now go with both thighs, as much as the cloth beside them.
static var _laps := {}   # mesh -> copy

static func _lap_cloth(model: Node3D) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.name.contains("Legs") or not mi.mesh or not mi.skin:
			continue
		if not _laps.has(mi.mesh):
			var src := mi.mesh as ArrayMesh
			var out := ArrayMesh.new()
			var sk := mi.get_node(mi.skeleton) as Skeleton3D
			var bind := {}
			for b in mi.skin.get_bind_count():
				var nm := str(mi.skin.get_bind_name(b))
				bind[nm if nm != "" else sk.get_bone_name(mi.skin.get_bind_bone(b))] = b
			for s in src.get_surface_count():
				var a := src.surface_get_arrays(s)
				var m := src.surface_get_material(s)
				if m and m.resource_name == "LimeGreen":
					var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
					var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
					var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
					var per := ids.size() / v.size()
					for i in v.size():
						if absf(v[i].x) > 0.02 or v[i].z < 0.12 or v[i].y > 1.08:
							continue
						var legs := lerpf(0.88, 0.73, smoothstep(0.92, 1.035, v[i].y)) * 0.5
						var new := [["UpperLeg.L", legs], ["UpperLeg.R", legs], ["Body", 1.0 - legs * 2.0]]
						for k in per:
							ids[i * per + k] = int(bind[new[k][0]]) if k < 3 else 0
							ws[i * per + k] = float(new[k][1]) if k < 3 else 0.0
					a[Mesh.ARRAY_BONES] = ids
					a[Mesh.ARRAY_WEIGHTS] = ws
				out.add_surface_from_arrays(src.surface_get_primitive_type(s), a, [], {}, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
				out.surface_set_material(s, m)
			_laps[mi.mesh] = out
		mi.mesh = _laps[mi.mesh]


static func person(pick: int, anim := "Idle") -> Node3D:
	var parts := look_parts(pick)
	var model: Node3D = _scene(PEOPLE[int(parts.model)]).instantiate()
	_long_arms(model)
	if PEOPLE[int(parts.model)].contains("F_Formal"):
		_lap_cloth(model)
	if int(parts.style) == STYLE_ELDER:
		ElderBody.wear(model, int(parts.model) >= 6, int(parts.skin) in ElderBody.CURLY_SKINS, int(parts.outfit))
	_tint(model, int(parts.skin), int(parts.hair), person_file(pick), int(parts.outfit), int(parts.style))
	var holder := Node3D.new()
	holder.name = "Person"
	if int(parts.style) == STYLE_ELDER:
		holder.set_meta("elder", true)
	holder.set_meta("model", int(parts.model))   # PEOPLE index (per-body fixes, e.g. PaxActing's knee hand)
	holder.set_meta("skin", int(parts.skin))     # SKINS index (Mouth: lips and nose)
	holder.set_meta("size", FEMALE_SIZE if is_female(pick) else 1.0)
	holder.scale = Vector3.ONE * size_of(holder)
	holder.add_child(model)
	model.rotation.y = PI
	var hands_sk := _skeleton(holder)
	if hands_sk:   # first in the modifier stack: arm IK and hand holds come after and keep the size
		var hs := HandScale.new()
		hs.name = "HandScale"
		hands_sk.add_child(hs)
	var gun := model.find_child("Pistol", true, false) as Node3D   # one suit model comes armed: empty hands
	if gun:
		gun.visible = false
	if int(parts.style) == STYLE_HOOD:
		Hoodie.wear(holder, Color(str(_HOODIES[posmod(int(parts.outfit), _HOODIES.size())])))
		PaxProps.wear_sunglasses(holder)
	if int(parts.style) == STYLE_ELDER:
		PaxProps.wear_specs(holder, int(parts.model) >= 6)
	if int(parts.style) == STYLE_ANDROID:
		HeadRing.wear(holder)
	if int(parts.style) == STYLE_PARTIER:
		PartyGlow.wear(holder, int(parts.outfit))
	if int(parts.style) == STYLE_VIP:   # gloves on everywhere: waiting, on the stairs, in the cab
		var leather := vip_leather(person_file(pick), int(parts.outfit))
		holder.set_meta("bag", BAGS[leather[1]])
		PaxProps.wear_gloves(holder, GLOVES[leather[0]])
	Mouth.wear(holder, Mouth.lipstick(pick))
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and anim != "":
		ap.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		ap.get_animation("Wave").loop_mode = Animation.LOOP_NONE
		ap.play("Idle")
		ap.seek(randf() * 1.5)
		if anim == "Wave":
			var wave := func() -> void:
				ap.play("Wave")
				ap.queue("Idle")
			wave.call()
			var t := Timer.new()
			t.wait_time = 4.0
			t.autostart = true
			t.timeout.connect(wave)
			holder.add_child(t)
	return holder


## Switches a person() to another looping animation ("Walk", "Idle", "Run"...). Ends a pose() hold.
static func play(person_node: Node3D, anim: String) -> void:
	var ap := person_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation(anim):
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		ap.play(anim, 0.2)


## Holds a person() in a procedural pose, built on one still frame of "Idle_Neutral" (feet side
## by side). Cheap enough to call every frame (the cab passengers are re-posed each physics step).
## - `sit` 0..1: hips and knees bend to sitting, the back and head lean forward, hands go onto the
##   thighs; the feet rise by SIT_DROP * sit, so lower the person by that to keep them on the floor;
## - `duck` 0..1: extra forward lean of the back and head (getting under a car roof);
## - `together` 0..1: feet closer together;
## - `recline` (rad): leans the back and head back instead (a passenger against the backrest);
## - `lean` (rad, person space: x = torso towards their right, y = towards their back): sway in a
##   moving car. Sideways the pelvis rolls on the seat, the thighs hold the knees where they are and
##   the shins swing the other way, the head stays half level; forwards/back only the spine bends.
## - `breath` 0..1: a breath in: the rib cage swells (deeper, a little wider) and lifts, the
##   shoulders rise, the head goes up with them; 0 = breathed out.
## - `extra`: more model-space turns (bone name -> Basis) on top of these (PaxActing: looks, slumps, gestures).
## Model space of the rig: +Y up, the person faces +Z, their left is +X. play() ends the hold.
## Leaves the head bone's transform (person space) in meta "head", every bone's in meta "bones" (Array, by index).
const SIT_DROP := 0.42
static func pose(person_node: Node3D, sit: float, duck := 0.0, together := 0.0, _base_anim := "Idle_Neutral",
		recline := 0.0, lean := Vector2.ZERO, breath := 0.0, extra := {}) -> void:
	var sk := _skeleton(person_node)
	if not sk:
		return
	var ap := person_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var base_pose := neutral(person_node)
	if ap and ap.is_playing():
		ap.pause()
	var elder := person_node.has_meta("elder")
	if elder:
		if not person_node.has_meta("neutral_globals"):
			person_node.set_meta("neutral_globals", _globals(sk, base_pose, {}))
		extra = ElderBody.posture(extra, sit, float(person_node.get_meta("walk_lean", 0.0)))
		base_pose = base_pose.duplicate()
		var bb := sk.find_bone("Body")
		base_pose[bb].origin += (Vector3.DOWN * ElderBody.KNEES + (person_node.get_meta("sway", Vector3.ZERO) as Vector3)) * (1.0 - sit)
		base_pose[bb].origin += Vector3.UP * float((person_node.get_meta("leg_cut") as Array)[0]) * sit   # seated the hips are where everyone's are: on the seat
	var x := Vector3.RIGHT
	var z := Vector3.BACK
	var spread := 0.07 * together
	var knees: Vector2 = person_node.get_meta("knees", Vector2.ZERO) * sit   # (x: thighs up, y: shins forward, rad; Car.SEAT_KNEES: the low seats)
	var bend := 0.25 * sit + 0.35 * duck - recline
	var inward := Vector3.FORWARD   # model -Z: rolls the arms in towards the body
	var turns := {   # model-space rotation for each bone, about its own joint
		"Hips": Basis(z, lean.x),
		"UpperArm.L": Basis(x, -0.4 * sit) * Basis(inward, 0.15 * sit),
		"UpperArm.R": Basis(x, -0.4 * sit) * Basis(inward, -0.15 * sit),
		"LowerArm.L": Basis(x, -0.4 * sit),
		"LowerArm.R": Basis(x, -0.4 * sit),
		"UpperLeg.L": Basis(x, -1.45 * sit - knees.x) * Basis(z, -spread),   # thighs hang off the body root, not the hips: knees stay
		"UpperLeg.R": Basis(x, -1.45 * sit - knees.x) * Basis(z, spread),
		"LowerLeg.L": Basis(z, 0.6 * lean.x) * Basis(x, 1.5 * sit + knees.x - knees.y),
		"LowerLeg.R": Basis(z, 0.6 * lean.x) * Basis(x, 1.5 * sit + knees.x - knees.y),
		"Abdomen": Basis(x, bend - 0.5 * lean.y),
		"Chest": Basis(x, bend - 0.5 * lean.y - BREATH_OPEN * breath),
		"Shoulder.L": Basis(z, BREATH_SHRUG * breath),
		"Shoulder.R": Basis(z, -BREATH_SHRUG * breath),
		"Head": Basis(z, -0.5 * lean.x) * Basis(x, 0.15 * sit + 0.3 * duck + recline * 0.6 + 0.4 * lean.y),
	}
	for bone_name: String in extra:
		turns[bone_name] = (extra[bone_name] as Basis) * (turns.get(bone_name, Basis()) as Basis)
	var globals := _globals(sk, base_pose, turns)
	var feet := _feet_follow(person_node, sk, base_pose, globals)
	if elder:
		ElderBody.legs(person_node, sk, globals, sit)
		feet.append(ElderBody.hang_head(sk, globals))
	for b in sk.get_bone_count():
		var parent := sk.get_bone_parent(b)
		var local := globals[b] if parent < 0 else globals[parent].affine_inverse() * globals[b]
		sk.set_bone_pose_position(b, local.origin if b in feet else base_pose[b].origin)
		sk.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())
	_breathe_chest(sk, base_pose, breath)
	var to_person := _local_xform(sk, person_node)
	var head := sk.find_bone("Head")
	if head >= 0:
		person_node.set_meta("head", to_person * globals[head])
	var bones: Array[Transform3D] = []
	for g in globals:
		bones.append(to_person * g)
	person_node.set_meta("bones", bones)


## The rig's foot bones hang off the root (IK-style), not off the shins: bending the legs would leave
## the feet where they stand and stretch the shoes down to them (out through the car floor). Each foot
## keeps its idle-frame offset from its lower leg instead. Changes `globals`; returns the foot bones
## (their positions change too).
static func _feet_follow(person_node: Node3D, sk: Skeleton3D, base_pose: Array[Transform3D],
		globals: Array[Transform3D]) -> Array[int]:
	if not person_node.has_meta("neutral_globals"):
		person_node.set_meta("neutral_globals", _globals(sk, base_pose, {}))
	var rest: Array[Transform3D] = person_node.get_meta("neutral_globals")
	var out: Array[int] = []
	for side in ["L", "R"]:
		var foot := sk.find_bone("Foot." + side)
		var shin := sk.find_bone("LowerLeg." + side)
		if foot < 0 or shin < 0 or sk.get_bone_parent(foot) == shin:
			continue
		globals[foot] = globals[shin] * (rest[shin].affine_inverse() * rest[foot])
		out.append(foot)
	return out


## The rib cage on a breath (pose): the Chest bone swells and lifts; its children (neck, shoulders)
## take the opposite scale so the head and arms keep their size and only ride up and out with it.
const BREATH_OPEN := 0.05             # rad the chest opens back at a full breath
const BREATH_SHRUG := 0.1             # rad the shoulders lift
const BREATH_SWELL := Vector3(0.03, 0.0, 0.07)   # chest scale added: wider, deeper (model faces +Z)
const BREATH_LIFT := 0.012            # m the chest rises
static func _breathe_chest(sk: Skeleton3D, base_pose: Array[Transform3D], breath: float) -> void:
	var chest := sk.find_bone("Chest")
	if chest < 0:
		return
	var swell := Vector3.ONE + BREATH_SWELL * breath
	sk.set_bone_pose_scale(chest, swell)
	sk.set_bone_pose_position(chest, base_pose[chest].origin + Vector3.UP * BREATH_LIFT * breath)
	for child in sk.get_bone_children(chest):
		sk.set_bone_pose_scale(child, Vector3.ONE / swell)


## The "Idle_Neutral" frame's bone poses (captured once per person; pauses the animation).
static func neutral(person_node: Node3D) -> Array[Transform3D]:
	if not person_node.has_meta("neutral"):
		var sk := _skeleton(person_node)
		var ap := person_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.has_animation("Idle_Neutral"):
			ap.play("Idle_Neutral", 0.0)
			ap.seek(0.5, true)   # apply that frame now
			ap.pause()
		var base: Array[Transform3D] = []
		for b in sk.get_bone_count():
			base.append(sk.get_bone_pose(b))
		if person_node.has_meta("elder"):
			ElderBody.shorten(person_node, sk, base)
		person_node.set_meta("neutral", base)
	return person_node.get_meta("neutral")


## Bone globals (skeleton space) from local poses, with model-space `turns` (bone name -> Basis)
## applied about each turned bone's own joint.
static func _globals(sk: Skeleton3D, base_pose: Array[Transform3D], turns: Dictionary) -> Array[Transform3D]:
	var globals: Array[Transform3D] = []
	for b in sk.get_bone_count():
		var parent := sk.get_bone_parent(b)
		var g: Transform3D = base_pose[b] if parent < 0 else globals[parent] * base_pose[b]
		var bone_name := sk.get_bone_name(b)
		if turns.has(bone_name):
			g.basis = (turns[bone_name] as Basis) * g.basis
		globals.append(g)
	return globals


static func _skeleton(person_node: Node3D) -> Skeleton3D:
	var skels := person_node.find_children("*", "Skeleton3D", true, false)
	return skels[0] as Skeleton3D if not skels.is_empty() else null


## Arm (and head) holds layered on top of whatever the person is doing, walking included, via a
## BoneTweak modifier: e.g. a phone held up in front, a hand on a handrail, reaching for a door.
## `turns` are model-space rotations (as in pose) from the neutral frame; `weight` 0..1 blends in.
static func hold(person_node: Node3D, group: String, turns: Dictionary, weight := 1.0) -> void:
	var sk := _skeleton(person_node)
	if not sk:
		return
	var tw := sk.get_node_or_null("BoneTweak") as BoneTweak
	if not tw:
		tw = BoneTweak.new()
		tw.name = "BoneTweak"
		sk.add_child(tw)
	if not turns.is_empty() or not tw.groups.has(group):
		var base_pose := neutral(person_node)
		var globals := _globals(sk, base_pose, turns)
		var bones := {}
		for bone_name: String in turns:
			var b := sk.find_bone(bone_name)
			if b < 0:
				continue
			var parent := sk.get_bone_parent(b)
			var local := globals[b] if parent < 0 else globals[parent].affine_inverse() * globals[b]
			bones[b] = local.basis.get_rotation_quaternion()
		tw.groups[group] = {"bones": bones, "w": weight}
	else:
		tw.groups[group].w = weight


## As hold(), but `turns` are each bone's own turn from its relaxed (neutral) pose, as the slider tools set them.
static func hold_local(person_node: Node3D, group: String, turns: Dictionary, weight := 1.0) -> void:
	var sk := _skeleton(person_node)
	if not sk:
		return
	var tw := sk.get_node_or_null("BoneTweak") as BoneTweak
	if not tw:
		tw = BoneTweak.new()
		tw.name = "BoneTweak"
		sk.add_child(tw)
	var base_pose := neutral(person_node)
	var bones := {}
	for bone_name: String in turns:
		var b := sk.find_bone(bone_name)
		if b >= 0:
			bones[b] = base_pose[b].basis.get_rotation_quaternion() * (turns[bone_name] as Basis).get_rotation_quaternion()
	tw.groups[group] = {"bones": bones, "w": weight}


## Changes how much of a hold() group shows (0 = off).
static func hold_weight(person_node: Node3D, group: String, weight: float) -> void:
	hold(person_node, group, {}, weight)


## The same hold()/pose turns for the other side of the body (left <-> right).
static func mirrored(turns: Dictionary) -> Dictionary:
	var m := Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK)   # x -> -x
	var out := {}
	for bone_name: String in turns:
		var other := bone_name.replace(".L", ".#").replace(".R", ".L").replace(".#", ".R")
		out[other] = m * (turns[bone_name] as Basis) * m
	return out


## Two-bone IK on one arm (`hand` "L" or "R"), run after the hold() tweaks (call hold() first):
## the wrist goes to `target` and the elbow bends towards `pole` (Node3Ds the caller moves every
## frame). Blend it in with the returned modifier's `influence` (0..1); it starts at 0.
static func arm_ik(person_node: Node3D, hand: String, target: Node3D, pole: Node3D) -> SkeletonModifier3D:
	var sk := _skeleton(person_node)
	if not sk:
		return null
	var ik := TwoBoneIK3D.new()
	ik.name = "ArmIK" + hand
	sk.add_child(ik)
	ik.setting_count = 1
	ik.set_root_bone_name(0, "UpperArm." + hand)
	ik.set_middle_bone_name(0, "LowerArm." + hand)
	ik.set_end_bone_name(0, "Wrist." + hand)
	ik.set_target_node(0, ik.get_path_to(target))
	ik.set_pole_node(0, ik.get_path_to(pole))
	ik.influence = 0.0
	return ik


## A phone in the person's palm (`hand` "R" or "L") with a glowing screen (and a little light on
## their face). `hand_turns`: the hold() turns that bring that hand up (palm up); the phone is laid
## on the palm of that pose, long side pointing ahead, screen tilted towards the face.
static func give_phone(person_node: Node3D, hand_turns: Dictionary, hand := "R") -> Node3D:
	var sk := _skeleton(person_node)
	if not sk:
		return null
	var att := BoneAttachment3D.new()
	att.bone_name = "Wrist." + hand
	sk.add_child(att)
	var phone := Node3D.new()
	phone.name = "Phone"
	att.add_child(phone)
	var globals := _globals(sk, neutral(person_node), hand_turns)
	var wrist: Transform3D = globals[sk.find_bone("Wrist." + hand)]
	var finger: Transform3D = globals[sk.find_bone("Middle1." + hand)]
	var screen_up := Vector3(0, 1, -0.2).normalized()         # up, a little back towards the face (rig faces +Z)
	var along := (Vector3.BACK - screen_up * screen_up.dot(Vector3.BACK)).normalized()
	var want := Basis(along.cross(screen_up), along, screen_up)   # x, y (long side), z (screen)
	# Out towards the fingers and up on top of the palm (centred at the half-way point, its back end
	# sank into the forearm).
	var palm := wrist.origin.lerp(finger.origin, 0.85) + screen_up * 0.035
	phone.transform = wrist.affine_inverse() * Transform3D(want, palm)
	var case := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.075, 0.15, 0.012)
	var case_mat := StandardMaterial3D.new()
	case_mat.albedo_color = Color(0.06, 0.06, 0.08)
	case_mat.roughness = 0.3
	cm.material = case_mat
	case.mesh = cm
	phone.add_child(case)
	var screen := MeshInstance3D.new()
	var sm := QuadMesh.new()
	sm.size = Vector2(0.065, 0.135)
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.55, 0.85, 1.0)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.55, 0.85, 1.0)
	screen_mat.emission_energy_multiplier = 5.0
	sm.material = screen_mat
	screen.mesh = sm
	screen.position.z = 0.0065
	phone.add_child(screen)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.55, 0.85, 1.0)
	glow.light_energy = 1.2
	glow.omni_range = 0.8
	glow.position.z = 0.06
	phone.add_child(glow)
	return phone
