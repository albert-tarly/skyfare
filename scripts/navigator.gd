extends Node3D
## Navigator: shows the way to the current pickup / drop-off.
## - a thin route line along the street grid
## - arrowheads flowing along the route towards the target (direction is always clear, also up/down)
## - a big guide arrow in front of the taxi pointing at the next corner of the route
## - a plain-words hint for the HUD (turn left / climb 40 floors / ahead 300 m / turn around)
## Advisory only: you don't have to follow it.
## With no ride, H ("home") routes to the home garage instead, with an orange beam over its mouth;
## it switches off on arrival or when a ride is accepted. The phone's Navi app (`route_to`) routes to
## the home garage or to one of the nearest fuel / food / pod stations (`service`, a teal beam); a
## station route ends when the taxi gets there (or a ride starts). Rides can't be taken while one is on.

const CHEVRON_SPACING := 9.0         # metres between flowing arrowheads
const CHEVRON_SPEED := 14.0          # m/s they flow towards the target
const MAX_CHEVRONS := 160
const COLOR := Color(1.0, 0.85, 0.2)
const HOME_COLOR := Color(1.0, 0.6, 0.2)
const CRUISE_Y := World.SMOG_TOP + 90.0     # city <-> suburbs trips cross the city edge at least this high (Lanes)
const IN_STREET := 13.0                   # metres from a street's centre line that count as "in that street"
const TURN_BACK_COST := 120.0             # metres: what turning round is worth when picking the way
const KEEP_BONUS := 30.0                  # metres: keep the way already shown unless another beats it by this
const HOME_FRONT_X :=World.HOME_GARAGE_HALF_LEN + 7.5   # the route ends in the street in front of the garage mouth

var car: Node3D
var fares: Node
var home := false                    # routing to the home garage (H)
var service := {}                    # the station the Navi app routes to (Stations.at), DEPOT (the leasing depot), or {}
## The leasing depot as a "station": its counter, the beam in front of its mouth.
const DEPOT := {"kind": "depot", "type": -1, "pos": Vector3(4.0, World.LEASE_PAD_Y + 1.5, 0.0),
	"beam": Vector3(World.TOWER_FACE + 9.0, World.LEASE_PAD_Y, 0.0)}
var service_rank := 0                # which of the nearest of its type (the same key again: the next one)
var _home_beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
const SERVICE_COLOR := Color(0.31, 0.76, 0.85)   # the Navi app's teal
const NAVI_CHOICES := 3              # the Navi app cycles through this many of each kind
const SERVICE_ARRIVED := 28.0        # metres from the pad: the station route is done (the landing takes over)

var _route: Array[Vector3] = []
var _line: MeshInstance3D
var _chevrons: MultiMeshInstance3D
var _guide: MeshInstance3D
var _line_mat: StandardMaterial3D
var _timer := 0.0
var _phase := 0.0
var _last_entry := Vector3.INF            # the intersection the shown route starts from


func _ready() -> void:
	fares.connect("taxi_moved", _clear)
	_line_mat = _glow_material(0.4)
	_line = MeshInstance3D.new()
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)

	var arrow := PrismMesh.new()      # triangle in XY with its tip at +Y
	arrow.size = Vector3(1.3, 1.6, 0.25)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = arrow
	mm.instance_count = MAX_CHEVRONS
	mm.visible_instance_count = 0
	_chevrons = MultiMeshInstance3D.new()
	_chevrons.multimesh = mm
	_chevrons.material_override = _glow_material(0.9)
	_chevrons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_chevrons)

	var big := PrismMesh.new()
	big.size = Vector3(2.6, 3.2, 0.5)
	_guide = MeshInstance3D.new()
	_guide.mesh = big
	_guide.material_override = _glow_material(0.85)
	_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide.visible = false
	add_child(_guide)

	var beam := CylinderMesh.new()   # like the pickup beams, in the home neon colour
	beam.top_radius = 1.0
	beam.bottom_radius = 1.0
	beam.height = 500.0
	var beam_mat := _glow_material(0.22)
	beam_mat.albedo_color = Color(HOME_COLOR, 0.22)
	beam.material = beam_mat
	_beam_mat = beam_mat
	_home_beam = MeshInstance3D.new()
	_home_beam.mesh = beam
	_home_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_home_beam.visible = false
	add_child(_home_beam)
	_home_beam.global_position = _home_info().pos


func _glow_material(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(COLOR, alpha)
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _process(delta: float) -> void:
	var info: Variant = fares.call("target_info")
	_update_home(info != null)
	if info == null and home:
		info = _home_info()
	elif info == null and not service.is_empty():
		info = _service_info(service)
	_home_beam.visible = info != null and (home or not service.is_empty())
	if _home_beam.visible:
		var at: Vector3 = _home_info().pos if home else (service.get("beam", service.pos) as Vector3)
		_home_beam.global_position = Vector3(at.x, at.y + 250.0 if not home else _home_info().pos.y, at.z)
		_beam_mat.albedo_color = Color(HOME_COLOR if home else SERVICE_COLOR, 0.22)
	if info == null:
		_route.clear()
		_line.mesh = null
		_chevrons.multimesh.visible_instance_count = 0
		_guide.visible = false
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.1
		_route = _plan(car.global_position, info)
		_build_line()
	_phase = fmod(_phase + CHEVRON_SPEED * delta, CHEVRON_SPACING)
	_tint(SERVICE_COLOR if fares.call("target_info") == null and not service.is_empty() else COLOR)
	_place_chevrons()
	_place_guide()


## The route's colour: taxi yellow for rides and the way home, the Navi teal to a station.
func _tint(c: Color) -> void:
	for m: StandardMaterial3D in [_line_mat, _chevrons.material_override, _guide.material_override]:
		if Color(m.albedo_color, 1.0) != c:
			m.albedo_color = Color(c, m.albedo_color.a)


## H toggles the route home (not during a ride); it ends at the garage or when a ride starts.
func _update_home(on_ride: bool) -> void:
	var state: GameState = fares.get("state")
	if on_ride:
		if home:
			home = false
		service = {}
		if Input.is_action_just_pressed("home") and not state.paused:
			state.say(tr("HOME_ROUTE_BUSY"), "feed", "", "navi")
		return
	# 0 = cancel whatever route of our own is on (owner, 2026-12-10: not only in the Navi app)
	if Input.is_action_just_pressed("route_cancel") and navi_on() and not state.paused and not state.over:
		cancel()
		Sfx.ui("k/back_001", -6.0, 1.1)
	if Input.is_action_just_pressed("home") and not state.paused and not state.over:
		home = not home
		service = {}
		state.say(tr("HOME_ROUTE_ON") if home else tr("HOME_ROUTE_OFF"), "feed", "", "navi")
	if not service.is_empty() and (World.at_depot(car.global_position) if service.kind == "depot"
			else car.global_position.distance_to(service.pos) < SERVICE_ARRIVED):
		service = {}
		state.say(tr("NAVI_ARRIVED"), "feed", "", "navi")
	if home and World.at_home_garage(car.global_position):
		home = false
		state.say(tr("HOME_ARRIVED"), "feed", "", "navi")


## The Navi app: route to "home" or to the nearest "fuel" / "food" / "pod" station; asking for the
## same kind again goes to the next nearest (up to NAVI_CHOICES, then round again). Not on a ride.
func route_to(kind: String) -> void:
	var state: GameState = fares.get("state")
	if fares.call("target_info") != null:
		state.say(tr("HOME_ROUTE_BUSY"), "feed", "", "navi")
		return
	if kind == "home":
		service = {}
		home = true
		state.say(tr("HOME_ROUTE_ON"), "feed", "", "navi")
		return
	if kind == "depot":
		service = DEPOT
		service_rank = 0
		home = false
		state.say(tr("NAVI_DEPOT_ON"), "feed", "", "navi")
		return
	var type := kind_type(kind)
	var list := Stations.nearby(type, car.global_position, NAVI_CHOICES)
	if list.is_empty():
		state.say(tr("NAVI_NONE"), "feed", "", "navi")
		return
	var same := not service.is_empty() and int(service.type) == type
	service_rank = (service_rank + 1) % list.size() if same else 0
	service = list[service_rank]
	home = false
	state.say(tr("NAVI_ROUTE_ON") % [tr("NAVI_" + kind.to_upper()), tr("NAVI_RANK_%d" % (service_rank + 1))], "feed", "", "navi")


## Navi off (and the route home).
func cancel() -> void:
	if not navi_on():
		return
	_clear()
	var state: GameState = fares.get("state")
	state.say(tr("NAVI_OFF"), "feed", "", "navi")


func _clear() -> void:
	home = false
	service = {}


## A route of our own is on (home or a station): no rides can be taken meanwhile.
func navi_on() -> bool:
	return home or not service.is_empty()


static func kind_type(kind: String) -> int:
	return {"fuel": Stations.Type.FUEL, "food": Stations.Type.FOOD, "pod": Stations.Type.POD}[kind]


## Route target for a station: wall pads from the street in front of them, rooftops over the roof.
func _service_info(st: Dictionary) -> Dictionary:
	if st.kind == "depot":   # in from the avenue east of the tower
		return {"pos": st.pos, "approach": Vector3(World.BLOCK / 2.0, (st.pos as Vector3).y, 0.0), "ns": true, "kind": "wall"}
	var land := Stations.landing_xf(st).origin
	if st.kind == "roof":
		return {"pos": land, "approach": land, "ns": true, "kind": "roof"}
	var front := Stations.front_dir(st)
	var ap := Stations.takeoff_xf(st).origin
	return {"pos": land, "approach": ap, "ns": absf(front.x) > 0.5, "kind": "wall"}


## Where our own route ends (home garage or the station), for the HUD.
func goal_target() -> Vector3:
	return _home_info().pos if home else (_service_info(service).pos as Vector3)


## What it's called ("Navi leads to ...").
func service_name() -> String:
	return tr("NAVI_DEPOT") if service.kind == "depot" else Stations.display_name(service)


## The taxi backs into the home garage (home.gd): the route home is done.
func arrived() -> void:
	if home:
		home = false
		var state: GameState = fares.get("state")
		state.say(tr("HOME_ARRIVED"), "feed", "", "navi")


## Route target for the home garage: the street in front of its mouth (facing east), reached
## along the street south of the home tower.
func _home_info() -> Dictionary:
	var y := World.HOME_PAD_Y + 1.5
	var z := World.TOWER_FACE + World.HOME_GARAGE_DEPTH / 2.0
	return {"pos": Vector3(HOME_FRONT_X, y, z), "approach": Vector3(HOME_FRONT_X, y, World.HOME_PAD_Z),
		"kind": "home", "ns": false}


## Where the route home ends (the HUD's job card while routing home).
func home_target() -> Vector3:
	return _home_info().pos


## Route along the street grid. Of the intersections at either end of the street the taxi is in,
## it takes the one giving the shortest trip (turning back costs extra, and the last choice is
## kept unless another is clearly better), so it doesn't say "turn around" for a closer corner
## behind you when the way on is ahead.
func _plan(p: Vector3, info: Dictionary) -> Array[Vector3]:
	var best: Array[Vector3] = []
	var best_cost := INF
	var fwd3 := -car.global_transform.basis.z
	var fwd := Vector3(fwd3.x, 0, fwd3.z).normalized()
	for b in _entry_points(p):
		var pts := _plan_from(p, b, info)
		var cost := _length(pts)
		var leg := Vector3(b.x - p.x, 0, b.z - p.z)
		if leg.length() > 6.0 and leg.normalized().dot(fwd) < -0.3:
			cost += TURN_BACK_COST
		if _last_entry.is_finite() and Vector2(b.x - _last_entry.x, b.z - _last_entry.z).length() < 1.0:
			cost -= KEEP_BONUS
		if cost < best_cost:
			best_cost = cost
			best = pts
	_last_entry = best[1] if best.size() > 1 else Vector3.INF
	return best


## Intersections the route may start from: both ends of the street the taxi is in (both streets
## when it's at an intersection), else simply the nearest one.
func _entry_points(p: Vector3) -> Array[Vector3]:
	var sx := World.street_centre(p.x)
	var sz := World.street_centre(p.z)
	var out: Array[Vector3] = []
	var half := World.BLOCK / 2.0
	if World.at_depot(p):   # out by its mouth, not through the glass (_plan_from)
		out.append(Vector3(half, p.y, half))
		out.append(Vector3(half, p.y, -half))
		return out
	if absf(p.z - sz) < IN_STREET:    # in an east-west street
		var x0 := floorf((p.x - half) / World.BLOCK) * World.BLOCK + half
		out.append(Vector3(x0, p.y, sz))
		out.append(Vector3(x0 + World.BLOCK, p.y, sz))
	if absf(p.x - sx) < IN_STREET:    # in a north-south avenue
		var z0 := floorf((p.z - half) / World.BLOCK) * World.BLOCK + half
		out.append(Vector3(sx, p.y, z0))
		out.append(Vector3(sx, p.y, z0 + World.BLOCK))
	if out.is_empty():
		out.append(Vector3(sx, p.y, sz))
	return out


## Route from the taxi `p` through the intersection `b`.
## City <-> suburbs: through the Lanes (climb at the start, cross the city edge at cruising height,
## glide down over the open suburbs), not along the bottom of the smog and the rubble.
func _plan_from(p: Vector3, b: Vector3, info: Dictionary) -> Array[Vector3]:
	var t: Vector3 = info.pos
	var ap: Vector3 = info.approach
	var pts: Array[Vector3] = [p, b]
	if World.at_depot(p):
		if info.kind == "wall" and World.at_depot(t):
			return [p, t]
		pts = [p, Vector3(b.x, p.y, 0.0), b]
	var out_p := p.z > World.CITY_EDGE_Z
	var out_t := t.z > World.CITY_EDGE_Z
	if out_t and not out_p:
		var cruise := maxf(CRUISE_Y, p.y)
		var x := ap.x if info.ns else World.street_centre(t.x)   # the avenue that runs out to it
		pts.append(Vector3(b.x, cruise, b.z))                    # climb out of the smog first
		pts.append(Vector3(x, cruise, b.z))
		pts.append(Vector3(x, cruise, World.CITY_EDGE_Z))       # out past the last towers
		pts.append(Vector3(x, t.y + 25.0, ap.z))                 # glide down over the suburbs
		pts.append(Vector3(x, t.y, ap.z))
		pts.append(ap)
		pts.append(t)
		return _dedup(pts)
	var from := b
	var hold := t.y                       # height of the legs along the streets
	if out_p and not out_t:
		# From the suburbs: climb on the way north, enter the city at cruising height and stay up
		# in the Lanes until over the stop's street.
		from = Vector3(b.x, maxf(CRUISE_Y, t.y), World.CITY_EDGE_Z)
		hold = from.y
		pts.append(from)
	if info.kind == "roof":
		# Along the streets to the corner of the tower, then in over its roof.
		var c: Vector3 = info.get("centre", t)
		var top := t.y + 15.0
		var corner := Vector3(c.x + signf(from.x - c.x + 0.01) * World.BLOCK / 2.0, top,
			c.z + signf(from.z - c.z + 0.01) * World.BLOCK / 2.0)
		pts.append(Vector3(corner.x, top, from.z))
		pts.append(corner)
		pts.append(Vector3(t.x, top, t.z))
	else:
		var turn := Vector3(ap.x, hold, from.z) if info.ns else Vector3(from.x, hold, ap.z)
		pts.append(turn)
		pts.append(Vector3(ap.x, hold, ap.z))   # (same as `ap` unless holding height: then straight down)
		pts.append(ap)
	pts.append(t)
	return _dedup(pts)


## Drops zero-length legs.
static func _dedup(pts: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = [pts[0]]
	for i in range(1, pts.size()):
		if pts[i].distance_to(out[-1]) > 1.0:
			out.append(pts[i])
	return out


static func _length(pts: Array[Vector3]) -> float:
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	return total


func _build_line() -> void:
	var data := CityGen.CellData.new()
	for i in _route.size() - 1:
		var a := _route[i] - Vector3(0, 1.5, 0)
		var c := _route[i + 1] - Vector3(0, 1.5, 0)
		var seg := c - a
		data.box(Transform3D(CityGen._basis_along(seg), (a + c) / 2.0), Vector3(seg.length(), 0.18, 0.18), "route", false)
	var acc: CityGen.Accum = data.surfaces.get("route")
	if acc == null:
		_line.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc.verts
	arrays[Mesh.ARRAY_NORMAL] = acc.normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _line_mat)
	_line.mesh = mesh


## Basis with local +Y along `dir` (the arrow tip) and the flat side facing up where possible.
func _arrow_basis(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var z := Vector3.UP - y * y.dot(Vector3.UP)
	if z.length() < 0.1:
		z = car.global_transform.basis.z   # vertical leg: face the chase camera
		z = z - y * y.dot(z)
	z = z.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


func _place_chevrons() -> void:
	var mm := _chevrons.multimesh
	var count := 0
	var travelled := 0.0
	for i in _route.size() - 1:
		var a := _route[i] - Vector3(0, 1.5, 0)
		var seg := _route[i + 1] - _route[i]
		var length := seg.length()
		var leg_basis := _arrow_basis(seg)
		# Positions along this leg that fall on the global spacing grid (+ moving phase).
		var s := fposmod(_phase - travelled, CHEVRON_SPACING)
		while s < length and count < MAX_CHEVRONS:
			if travelled + s > 6.0:   # nothing right under the taxi
				mm.set_instance_transform(count, Transform3D(leg_basis, a + seg / length * s))
				count += 1
			s += CHEVRON_SPACING
		travelled += length
	mm.visible_instance_count = count


## Big arrow ahead of the taxi, pointing at the first route point more than 15 m away.
func _place_guide() -> void:
	var p := car.global_position
	var next := Vector3.INF
	for i in range(1, _route.size()):
		if _route[i].distance_to(p) > 15.0:
			next = _route[i]
			break
	if next == Vector3.INF:
		_guide.visible = false
		return
	var dir := (next - p).normalized()
	_guide.visible = true
	_guide.global_transform = Transform3D(_arrow_basis(dir), p + Vector3(0, 3.2, 0) + dir * 7.0)


## Plain-words hint for the HUD.
func hint() -> String:
	if _route.size() < 2:
		return ""
	var p := car.global_position
	var next := _route[-1]
	for i in range(1, _route.size()):
		if _route[i].distance_to(p) > 15.0:
			next = _route[i]
			break
	var v := next - p
	var flat := Vector2(v.x, v.z)
	var floors := int(absf(v.y) / World.FLOOR_HEIGHT)
	if absf(v.y) > flat.length() and floors >= 3:
		return (tr("NAV_UP") if v.y > 0.0 else tr("NAV_DOWN")) % Plural.n(floors, "WORD_FLOORS")
	var fwd3 := -car.global_transform.basis.z
	var fwd := Vector2(fwd3.x, fwd3.z).normalized()
	var to := flat.normalized()
	var ahead := fwd.dot(to)
	if ahead > 0.7:
		return tr("NAV_AHEAD") % Economy.distance(flat.length())
	if ahead < -0.7:
		return tr("NAV_BACK")
	# Right of the nose if the 2D cross product is positive (x-z plane, z points south).
	return tr("NAV_RIGHT") if fwd.x * to.y - fwd.y * to.x > 0.0 else tr("NAV_LEFT")
