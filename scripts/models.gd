class_name Models
## Third-party models (Quaternius, CC0, see LICENSES.md) turned into game pieces.
## - car(): a street car without wheels, scaled to a given box, facing -Z, with glowing hover pads.
## - person(): a clothed character playing an idle (or waving) animation.
## Main thread only (loads and instantiates scenes).

const ENABLED := true   # vice-look experiment switch: false = the old box cars and capsule people

const CARS := {
	"taxi": "res://assets/models/cars/Taxi.fbx",
	"car1": "res://assets/models/cars/NormalCar1.fbx",
	"car2": "res://assets/models/cars/NormalCar2.fbx",
	"suv": "res://assets/models/cars/SUV.fbx",
	"sports": "res://assets/models/cars/SportsCar.fbx",
	"sports2": "res://assets/models/cars/SportsCar2.fbx",
}
const PEOPLE := [
	"res://assets/models/people/M_Casual_2.gltf", "res://assets/models/people/M_Casual_Hoodie.gltf",
	"res://assets/models/people/M_Suit.gltf", "res://assets/models/people/M_Beach.gltf",
	"res://assets/models/people/M_Punk.gltf", "res://assets/models/people/M_Worker.gltf",
	"res://assets/models/people/F_Casual.gltf", "res://assets/models/people/F_Formal.gltf",
	"res://assets/models/people/F_Suit.gltf", "res://assets/models/people/F_Punk.gltf",
	"res://assets/models/people/F_Worker.gltf",
]
## Car surfaces that keep their own material; every other surface is paint and can be recoloured.
const FIXED_SURFACES := ["Windows", "Black", "Grey", "Headlights", "TailLights"]

static var _scenes := {}
static var _mats := {}


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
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
	var model: Node3D = _scene(CARS[kind]).instantiate()
	var box := AABB()
	var first := true
	for c in model.get_children():
		if c is MeshInstance3D and "Wheel" in str(c.name):
			model.remove_child(c)
			c.free()
	var slots := []
	for c in model.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var b: AABB = mi.transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
			slots.append_array(_style_car_mesh(mi, paint))
			if not shadows:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Uniform scale so the longest side fits, then centre. The models' nose points to +Z: turn around.
	var k := minf(size.z / box.size.z, minf(size.x / box.size.x, size.y / box.size.y) * 1.15)
	var holder := Node3D.new()
	holder.name = "Model"
	holder.set_meta("paint_slots", slots)
	holder.add_child(model)
	model.scale = Vector3.ONE * k
	model.position = -box.get_center() * k
	holder.rotation.y = PI

	# Hover pads where the wheels were.
	var half := box.size * k * 0.5
	var pad := CylinderMesh.new()
	pad.top_radius = 0.32 * k
	pad.bottom_radius = 0.38 * k
	pad.height = 0.08
	pad.radial_segments = 12
	pad.material = _glow("pad", Color(0.35, 0.95, 1.0), 5.0)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var p := MeshInstance3D.new()
			p.mesh = pad
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			p.position = Vector3(x * half.x * 0.72, -half.y + 0.02, z * half.z * 0.62)
			holder.add_child(p)
	return holder


## Swaps lights/windows for game materials; returns the paint surfaces as [mesh, surface] pairs.
static func _style_car_mesh(mi: MeshInstance3D, paint: Material) -> Array:
	var slots := []
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		var nm := m.resource_name if m else ""
		if nm == "Headlights":
			mi.set_surface_override_material(s, _glow("head", Color(1.0, 0.93, 0.75), 4.0))
		elif nm == "TailLights":
			mi.set_surface_override_material(s, _glow("tail", Color(1.0, 0.12, 0.2), 4.0))
		elif nm == "Windows":
			mi.set_surface_override_material(s, _window_mat())
		elif not nm in FIXED_SURFACES:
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
	return hash(shirt.to_html())


## A person, ~1.8 m tall, feet at the origin, facing -Z. `pick` chooses the character (any int).
## `anim`: "Idle", "Wave" (waves then idles, repeating) or "" (still pose).
static func person(pick: int, anim := "Idle") -> Node3D:
	var model: Node3D = _scene(PEOPLE[posmod(pick, PEOPLE.size())]).instantiate()
	var holder := Node3D.new()
	holder.name = "Person"
	holder.add_child(model)
	model.rotation.y = PI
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
