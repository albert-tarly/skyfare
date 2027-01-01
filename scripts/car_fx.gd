class_name CarFx
extends Node
## How damage looks on the player's taxi:
## - every contact with a wall or car throws sparks that fall away;
## - a damaging hit leaves a soot stain and scratches on that spot of the body (decals);
## - from 50 % damage the cab partition glass cracks (the rear-view mirror cracks too, see rear_view.gd);
## - from 75 % the driver's face is bloodied, and a passenger gets blood on a hard crash.
## Stains, cracks and blood stay until the car is repaired or replaced (clear()).

const MAX_MARKS := 28
const CRACK_AT := 50.0
const CRACK_OPACITY := 0.7      # on the partition and the mirror (owner, 2026-12-30: too bright, like the carvings)
const BLOOD_AT := 75.0
const LAYER_EXTERIOR := 2       # taxi body (decals touch nothing else)
const LAYER_REAR_DOOR := 1 << 13    # render layers 14 and 15: the taxi's doors, so their marks can swing with them:
const LAYER_FRONT_DOOR := 1 << 14   # a mark on the body leaves the doors alone, each door carries its own copy
const LAYERS_OUTSIDE := LAYER_EXTERIOR | LAYER_REAR_DOOR | LAYER_FRONT_DOOR   # all of the taxi's outside (the cab cameras skip it)
const LAYER_DRIVER := 4         # driver, seen only in the rear-view mirror
const LAYER_PASSENGER := 8      # passenger (so blood only lands on them)
const LAYER_DRIVER_OUT := 1 << 12   # render layer 13: the driver seen from outside (every camera but the mirror)
const BOX := Vector3(2.4, 1.4, 4.8)   # car collider size, for scattering marks on a loaded damaged car
# Face of a Models.person() (holder space, unscaled): between the eyes, on the skin.
const FACE := Vector3(0.0, 1.66, -0.2)

var car: CharacterBody3D
var body: Node3D                # the car's visible body (tilts)
var cracked := false            # read by the rear-view mirror

var _marks: Array[Array] = []   # each stain or scratch: its decal on the body + the copies on the doors it reaches
var _shown_damage := 0.0
var _partition_crack: MeshInstance3D
var _driver_blood: Node3D

static var _tex := {}
static var _mats := {}


func _process(_delta: float) -> void:
	var dmg: float = car.get("damage")
	if dmg - _shown_damage >= 10.0:
		# Damage without a contact point (loaded game, punching the dashboard): random marks.
		scatter(int((dmg - _shown_damage) / 10.0))
	if dmg < _shown_damage:
		_shown_damage = dmg
	if dmg >= CRACK_AT and not cracked:
		_crack()
	if dmg >= BLOOD_AT and not _driver_blood:
		var driver: Node3D = car.get("driver")
		if driver:
			_driver_blood = _blood_decal(driver, LAYER_DRIVER, Vector3(0.05, 0.02, 0.0))


## A contact at `pos` (world) with surface normal `normal` (pointing away from what was hit).
## `damaging`: a real hit (stain + scratches) rather than a scrape (sparks only).
func contact(pos: Vector3, normal: Vector3, velocity: Vector3, strength: float, damaging: bool) -> void:
	var slide := velocity - normal * velocity.dot(normal)
	sparks(pos, (normal + slide.normalized() * 0.6).normalized(), int(lerpf(10.0, 45.0, strength)))
	if not damaging:
		return
	_add_mark(pos, normal, slide, strength)
	_shown_damage = float(car.get("damage"))
	var passenger: Node3D = car.call("passenger")
	if passenger and _shown_damage >= BLOOD_AT and not passenger.has_meta("bloody"):
		passenger.set_meta("bloody", true)
		_blood_decal(passenger, LAYER_PASSENGER, Vector3(-0.03, 0.0, 0.0))


## The hull hits the sea or a pool (Car.splashed, strength ~ m/s): three layers, like a real splash:
## a crown of fast streaking droplets thrown up around the hull that falls back, a puff of soft spray
## mist that swells and drifts, and a white foam ring spreading on the water. Kept close to the car (owner,
## 2026-12-11: the first version threw spray ~16 m up and filled the whole screen).
func splash(strength: float) -> void:
	var k := clampf(strength / 22.0, 0.45, 1.0)
	var surface: float = car.get("water_y")
	var wide: float = car.get("water_wide")
	var at := Vector3(car.global_position.x, surface, car.global_position.z)
	var world := car.get_parent()
	# 1. The crown: thin droplets stretched along their flight (align_y), lit and glossy so they catch
	#    the sky, thrown out of a ring round the hull.
	var drops := CPUParticles3D.new()
	drops.one_shot = true
	drops.explosiveness = 0.92
	drops.amount = int(lerpf(140.0, 320.0, k))
	drops.lifetime = 0.9
	var streak := BoxMesh.new()
	streak.size = Vector3(0.035, 0.22, 0.035)
	streak.material = _splash_mat("drop")
	drops.mesh = streak
	drops.particle_flag_align_y = true
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	drops.emission_ring_axis = Vector3.UP
	drops.emission_ring_radius = 3.4   # just outside the hull (2.4 x 4.8): nothing inside the cab
	drops.emission_ring_inner_radius = 2.7
	drops.emission_ring_height = 0.2
	drops.direction = Vector3.UP
	drops.spread = 22.0
	drops.initial_velocity_min = 2.0 + 1.5 * k
	drops.initial_velocity_max = 3.5 + 3.0 * k   # ~1-2 m high
	drops.radial_accel_min = 0.5
	drops.radial_accel_max = 1.5 + 1.5 * k
	drops.gravity = Vector3(0, -9.8, 0)
	drops.damping_min = 0.2
	drops.damping_max = 0.8
	drops.scale_amount_min = 0.6
	drops.scale_amount_max = 1.2
	var dramp := Gradient.new()
	dramp.set_color(0, Color(0.92, 0.97, 1.0, 0.9))
	dramp.set_color(1, Color(0.85, 0.93, 1.0, 0.0))
	dramp.add_point(0.75, Color(0.9, 0.96, 1.0, 0.75))
	drops.color_ramp = dramp
	_one_shot(drops, world, at + Vector3.UP * 0.4)
	# 2. Spray mist: soft round puffs that swell and fade, drifting up and back.
	var mist := CPUParticles3D.new()
	mist.one_shot = true
	mist.explosiveness = 0.8
	mist.amount = int(lerpf(10.0, 20.0, k))
	mist.lifetime = 1.4
	var puff := QuadMesh.new()
	puff.size = Vector2(1.4, 1.4)
	puff.material = _splash_mat("mist")
	mist.mesh = puff
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 2.0
	mist.direction = Vector3.UP
	mist.spread = 60.0
	mist.initial_velocity_min = 0.4
	mist.initial_velocity_max = 1.0 + 0.8 * k
	mist.gravity = Vector3(0, -1.0, 0)
	mist.damping_min = 1.0
	mist.damping_max = 2.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.2 + 0.4 * k))
	mist.scale_amount_curve = grow
	var mramp := Gradient.new()
	mramp.set_color(0, Color(1, 1, 1, 0.45))
	mramp.set_color(1, Color(0.9, 0.93, 0.97, 0.0))
	mist.color_ramp = mramp
	_one_shot(mist, world, at + Vector3.UP * 0.3)
	# 3. A foam ring on the water, spreading out and thinning.
	var ring := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	plane.material = _splash_mat("ring")
	ring.mesh = plane
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ring)
	ring.global_position = Vector3(at.x, surface + 0.05, at.z)
	ring.scale = Vector3.ONE * minf(3.0, wide * 0.7)
	ring.transparency = 0.0
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3.ONE * minf(5.0 + 2.0 * k, wide), 1.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(ring, "transparency", 1.0, 1.8).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)


func _one_shot(p: CPUParticles3D, parent: Node, pos: Vector3) -> void:
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


## Splash materials, made once: "drop" glossy water, "mist" soft billboard puff, "ring" foam ring.
static func _splash_mat(kind: String) -> Material:
	var key := "splash_" + kind
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match kind:
		"drop":
			m.roughness = 0.08
			m.metallic_specular = 1.0
			m.rim_enabled = true
			m.rim = 0.6
			m.emission_enabled = true   # a little glow so the spray reads against the dark sea too
			m.emission = Color(0.75, 0.82, 0.9)
			m.emission_energy_multiplier = 0.45
		"mist", "ring":
			var g := Gradient.new()
			if kind == "mist":   # soft round puff, densest in the middle
				g.set_color(0, Color(1, 1, 1, 1))
				g.set_color(1, Color(1, 1, 1, 0))
				g.add_point(0.45, Color(1, 1, 1, 0.45))
			else:                # a band of foam: clear inside, white band, fading out
				g.set_color(0, Color(1, 1, 1, 0))
				g.set_color(1, Color(1, 1, 1, 0))
				g.add_point(0.62, Color(1, 1, 1, 0.15))
				g.add_point(0.8, Color(0.95, 0.97, 1.0, 0.85))
				g.add_point(0.9, Color(1, 1, 1, 0.3))
			var tex := GradientTexture2D.new()
			tex.gradient = g
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(1.0, 0.5)
			tex.width = 128
			tex.height = 128
			m.albedo_texture = tex
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if kind == "ring" else BaseMaterial3D.SHADING_MODE_PER_PIXEL
			m.roughness = 1.0
			if kind == "mist":
				m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
				m.albedo_color = Color(0.92, 0.94, 0.97)
			else:
				m.albedo_color = Color(0.9, 0.93, 0.96)
	_mats[key] = m
	return m


## A burst of sparks that falls with gravity (also used by the crash scene).
func sparks(pos: Vector3, dir: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(amount, 4)
	p.lifetime = 1.1
	p.mesh = _spark_mesh()
	p.direction = dir
	p.spread = 55.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 10.0
	p.gravity = Vector3(0, -16.0, 0)
	p.damping_min = 0.5
	p.damping_max = 2.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.7))
	ramp.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	ramp.add_point(0.4, Color(1.0, 0.65, 0.15))
	p.color_ramp = ramp
	car.get_parent().add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


## `count` stains/scratches at random spots of the body.
func scatter(count: int) -> void:
	for i in count:
		var faces := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD, Vector3.UP]
		var n: Vector3 = faces.pick_random()
		var half := BOX / 2.0
		var local := Vector3(randf_range(-half.x, half.x), randf_range(-0.3, half.y), randf_range(-half.z, half.z)) * 0.8
		local = local * (Vector3.ONE - n.abs()) + n * half
		local.y += 0.2
		var xf := body.global_transform
		_add_mark(xf * local, -(xf.basis * n).normalized(), xf.basis * Vector3(randf_range(-1, 1), 0, 1.0), randf_range(0.4, 1.0))
	_shown_damage = float(car.get("damage"))


## Repaired or replaced car: everything goes.
func clear() -> void:
	for m in _marks:
		_free_mark(m)
	_marks.clear()
	if _partition_crack:
		_partition_crack.queue_free()
		_partition_crack = null
	if _driver_blood:
		_driver_blood.queue_free()
		_driver_blood = null
	cracked = false
	_shown_damage = 0.0


# ---------------------------------------------------------------- marks, cracks, blood

func _add_mark(pos: Vector3, normal: Vector3, slide: Vector3, strength: float) -> void:
	var inv := body.global_transform.affine_inverse()
	var local := inv * pos
	var up := -(inv.basis * normal).normalized()     # out of the car; decals project along -Y
	var along := (inv.basis * slide)
	along -= up * along.dot(up)
	if along.length() < 0.01:
		along = up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT)
	along = along.normalized()
	var xf := Transform3D(Basis(along, up, along.cross(up)), local)
	var s := lerpf(0.7, 1.4, strength)
	var soot := _decal(_texture("soot"), Vector3(1.3 * s, 1.2, 1.3 * s), clampf(0.5 + strength, 0.0, 1.0))
	soot.transform = xf.rotated_local(Vector3.UP, randf() * TAU)
	var scratch := _decal(_texture("scratches"), Vector3(1.7 * s, 1.6, 0.55 * s), 0.9)
	scratch.texture_emission = _texture("scratches")   # bare metal glints even on a dark night
	scratch.emission_energy = 0.6
	scratch.transform = xf
	for d: Decal in [soot, scratch]:
		body.add_child(d)
		_marks.append([d] + _on_doors(d))
	while _marks.size() > MAX_MARKS:
		_free_mark(_marks.pop_front())


func _free_mark(parts: Array) -> void:
	for d: Decal in parts:
		d.queue_free()


## The taxi's outer meshes on its doors go on the doors' own render layers (Car, once they are cut).
static func door_layer(pivot: Node3D, layer: int) -> void:
	pivot.set_meta("layer", layer)
	for mi: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		if mi.layers == LAYER_EXTERIOR:
			mi.layers = layer


## A copy of the mark (body space) for each door it reaches, turning with that door.
func _on_doors(mark: Decal) -> Array:
	var out := []
	var reach := mark.transform * AABB(-mark.size / 2.0, mark.size)
	for pivot: Node3D in (car.get("doors") as Array) + (car.get("front_doors") as Array):
		if not pivot.has_meta("layer"):
			continue
		var shut := Transform3D(Basis.IDENTITY, pivot.position)
		var door := AABB(Vector3(-0.45, -0.5, 0.0), Vector3(0.65, 1.2, float(pivot.get_meta("length"))))   # (from the hinge, right side)
		if float(pivot.get_meta("side")) < 0.0:
			door.position.x = -0.2
		if not (shut * door).intersects(reach):
			continue
		var copy := mark.duplicate() as Decal
		copy.cull_mask = int(pivot.get_meta("layer"))
		copy.transform = shut.affine_inverse() * mark.transform
		pivot.add_child(copy)
		out.append(copy)
	return out


func _decal(tex: Texture2D, size: Vector3, alpha: float) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = size
	d.modulate = Color(1, 1, 1, alpha)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.cull_mask = LAYER_EXTERIOR
	return d


## Blood running down from the brow of a Models.person() holder. `shift` moves it on the face.
## It hangs on the head bone, so it turns with the head. Returns what to free.
func _blood_decal(person: Node3D, layer: int, shift: Vector3) -> Node3D:
	var d := Decal.new()
	d.texture_albedo = _texture("blood")
	d.size = Vector3(0.13, 0.5, 0.2)
	d.cull_mask = layer
	d.upper_fade = 0.1
	d.lower_fade = 0.1
	# Projects towards +Z (into the face, which looks along -Z); texture "up" is world up.
	d.rotation.x = -PI / 2.0
	d.position = FACE + shift + Vector3(0, -0.01, 0)
	var sk := person.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var at := BoneAttachment3D.new()
	at.bone_name = "Head"
	sk.add_child(at)
	at.add_child(d)
	d.transform = (Models._local_xform(sk, person) * sk.get_bone_global_rest(sk.find_bone("Head"))).affine_inverse() * d.transform
	return at


func _crack() -> void:
	cracked = true
	if not Models.ENABLED:
		return
	# Over the cab partition glass (TaxiInterior: 1.38 x 0.5 at (0, 0.32, 0.35)), on the mirror's side.
	var quad := QuadMesh.new()
	var tall := 0.5 + TaxiInterior.GLASS_DROP   # (the glass reaches lower in the Skyfare taxi)
	quad.size = Vector2(1.38, tall)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = crack_texture(Vector2(randf_range(0.25, 0.75), randf_range(0.3, 0.7)), 1.38 / tall)
	mat.albedo_color.a = CRACK_OPACITY
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	_partition_crack = MeshInstance3D.new()
	_partition_crack.mesh = quad
	_partition_crack.position = Vector3(0, 0.32 - TaxiInterior.GLASS_DROP * 0.5, 0.343 + TaxiInterior.BENCH_BACK)   # (moved with the bench)
	_partition_crack.rotation.y = PI    # face the mirror camera (it looks back, +Z)
	_partition_crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(_partition_crack)


## Shattered-glass pattern as polylines in 0..1 coordinates: rays from `centre` with branches,
## joined by two broken rings. `aspect` = width / height of the glass, so rays look straight.
static func crack_lines(centre: Vector2, aspect: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var rays := randi_range(9, 13)
	var ends: Array[PackedVector2Array] = []
	for i in rays:
		var angle := TAU * (float(i) + randf_range(-0.3, 0.3)) / rays
		var line := _jagged(centre, angle, aspect, randf_range(0.6, 1.4))
		out.append(line)
		ends.append(line)
		if randf() < 0.6 and line.size() > 3:
			var from := line[randi_range(1, line.size() - 2)]
			out.append(_jagged(from, angle + randf_range(0.4, 0.9) * (1.0 if randf() < 0.5 else -1.0), aspect, 0.35))
	for r in [0.05, 0.13]:
		var ring := PackedVector2Array()
		for i in rays + 1:
			if randf() < 0.25 and ring.size() > 1:
				out.append(ring)
				ring = PackedVector2Array()
				continue
			var a := TAU * float(i) / rays + randf_range(-0.1, 0.1)
			ring.append(centre + Vector2(cos(a) / aspect, sin(a)) * r * randf_range(0.8, 1.2))
		if ring.size() > 1:
			out.append(ring)
	return out


static func _jagged(from: Vector2, angle: float, aspect: float, length: float) -> PackedVector2Array:
	var line := PackedVector2Array([from])
	var p := from
	var travelled := 0.0
	while travelled < length and p.x > -0.05 and p.x < 1.05 and p.y > -0.05 and p.y < 1.05:
		var a := angle + randf_range(-0.35, 0.35)
		var step := randf_range(0.03, 0.08)
		p += Vector2(cos(a) / aspect, sin(a)) * step
		travelled += step
		line.append(p)
	return line


## Crack pattern drawn into a transparent texture (for 3D glass).
static func crack_texture(centre: Vector2, aspect: float) -> ImageTexture:
	var w := 512
	var h := int(w / aspect)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for line in crack_lines(centre, aspect):
		for i in line.size() - 1:
			var a := line[i] * Vector2(w, h)
			var b := line[i + 1] * Vector2(w, h)
			_line(img, a, b, Color(0.85, 0.95, 1.0, 0.35), 3)
			_line(img, a, b, Color(1, 1, 1, 0.9), 1)
	# Frosted spot where it was hit.
	var c := centre * Vector2(w, h)
	for y in range(maxi(0, int(c.y) - 14), mini(h, int(c.y) + 14)):
		for x in range(maxi(0, int(c.x) - 14), mini(w, int(c.x) + 14)):
			var k := 1.0 - Vector2(x, y).distance_to(c) / 14.0
			if k > 0.0:
				var old := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(1, 1, 1, maxf(old.a, k * 0.7)))
	return ImageTexture.create_from_image(img)


static func _line(img: Image, a: Vector2, b: Vector2, color: Color, width: int) -> void:
	var steps := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
	var r := width / 2
	for s in steps + 1:
		var p := a.lerp(b, float(s) / steps)
		for dy in range(-r, width - r):
			for dx in range(-r, width - r):
				var x := int(p.x) + dx
				var y := int(p.y) + dy
				if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
					var old := img.get_pixel(x, y)
					if old.a < color.a:
						img.set_pixel(x, y, color)


# ---------------------------------------------------------------- generated textures

static func _texture(kind: String) -> ImageTexture:
	if _tex.has(kind):
		return _tex[kind]
	var img: Image
	match kind:
		"soot":
			img = _soot_image()
		"scratches":
			img = _scratch_image()
		"blood":
			img = _blood_image()
	img.generate_mipmaps()
	_tex[kind] = ImageTexture.create_from_image(img)
	return _tex[kind]


static func _soot_image() -> Image:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(Vector2(size, size) / 2.0) / (size / 2.0)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - d) * 3.2 * (0.45 + n) - 0.25, 0.0, 0.97)
			# Black core, brown scorched rim.
			img.set_pixel(x, y, Color(0.02, 0.018, 0.015).lerp(Color(0.25, 0.13, 0.05), clampf(1.0 - a * 1.4, 0.0, 1.0)) * Color(1, 1, 1, a))
	return img


static func _scratch_image() -> Image:
	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var slope := randf_range(-0.12, 0.12)
	for i in 14:
		var y0 := randf_range(h * 0.2, h * 0.8)
		var x0 := randf_range(4, w * 0.35)
		var run := randf_range(w * 0.3, w * 0.9)
		var a := Vector2(x0, y0)
		var b := Vector2(minf(x0 + run, w - 2), y0 + run * (slope + randf_range(-0.04, 0.04)))
		var wide := 3 if randf() < 0.4 else 2
		_line(img, a + Vector2(0, wide), b + Vector2(0, wide), Color(0.06, 0.05, 0.05, 0.7), 2)   # groove shadow
		_line(img, a, b, Color(0.85, 0.85, 0.88, randf_range(0.75, 1.0)), wide)                  # bare metal
	return img


static func _blood_image() -> Image:
	var w := 64
	var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var noise := FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = 0.12
	var top := Vector2(w * 0.5, h * 0.2)
	var drips := []
	for i in 4:
		drips.append([randf_range(w * 0.25, w * 0.75), randf_range(h * 0.35, h * 0.85), randf_range(1.5, 3.5)])
	for y in h:
		for x in w:
			var p := Vector2(x, y)
			var blob := 1.0 - p.distance_to(top) / (w * 0.42) + noise.get_noise_2d(x, y) * 0.5
			var a := clampf(blob * 3.0, 0.0, 1.0)
			for d in drips:
				if y > top.y and y < float(d[1]) and absf(x - float(d[0])) < float(d[2]) * (1.0 - (y - top.y) / (float(d[1]) - top.y) * 0.5):
					a = maxf(a, 0.9)
			if a > 0.0:
				var dark := clampf(1.0 - a, 0.0, 1.0) * 0.4
				img.set_pixel(x, y, Color(0.42 - dark * 0.3, 0.015, 0.02, a * 0.92))
	return img


static func _spark_mesh() -> Mesh:
	if not _mats.has("spark"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.disable_fog = true
		var box := BoxMesh.new()
		box.size = Vector3(0.025, 0.22, 0.025)
		box.material = m
		_mats["spark"] = box
	return _mats["spark"]
