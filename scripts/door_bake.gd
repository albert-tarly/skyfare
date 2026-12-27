extends RefCounted
## The taxi's doors, cut once and kept: assets/models/cars/skyfare_taxi_doors.res. TaxiDoors cuts them out of the
## detailed model triangle by triangle, which took 80 % of every loading (owner, 2026-12-27: the screen hung).
##   & $g --headless --path . --quit-after 5 -- --new-game --bake-doors
## makes the file again: needed after a new taxi model, other door outlines (car.gd TAXI_DOOR...) or a change in
## taxi_doors.gd. An out-of-date file is not used: a warning, and the doors are cut the slow way.
##
## In the file: the cut meshes without their materials, and for each surface whose material goes on it
## ([root, surface] of the model as it was, [] = the door trim), so the model's own materials stay shared.

const FILE := "res://assets/models/cars/skyfare_taxi_doors.res"
static var _kept: Resource      # (stays in memory: the next loading is quicker still)


static func wanted() -> bool:
	return "--bake-doors" in OS.get_cmdline_user_args()


## What the doors were cut from and how.
static func _key(roots: Array, cuts: Array) -> String:
	var out := []
	for mi: MeshInstance3D in roots:
		if not mi.mesh is ArrayMesh:   # (never cut; the fuel cap has a different made-up name every time)
			continue
		var box := mi.mesh.get_aabb()
		var row := [str(mi.name), box.position.snappedf(0.001), box.size.snappedf(0.001)]
		for s in mi.mesh.get_surface_count():
			row.append((mi.mesh as ArrayMesh).surface_get_array_len(s))
		out.append(row)
	for c: Dictionary in cuts:
		var plain := c.duplicate()
		plain["inner"] = (c.inner as Array)[0]
		out.append(plain)
	return str(out).md5_text()


## The cutting code itself; "" in a build, where the scripts' text isn't there (and can't have changed).
static func _code() -> String:
	if not OS.has_feature("editor"):
		return ""
	return FileAccess.get_file_as_string("res://scripts/taxi_doors.gd").replace("\r", "").md5_text()


## Puts the kept doors on the taxi. Returns [pivots, pivots...] like TaxiDoors.build_outline for each of `cuts`
## (furnished), or [] if there is no file for this taxi.
static func fit(body: Node3D, roots: Array, cuts: Array, trim: Material) -> Array:
	if wanted():
		return []
	if not _kept and ResourceLoader.exists(FILE):
		_kept = load(FILE)
	var d: Dictionary = _kept.get_meta("doors") if _kept else {}
	var code := _code()
	if d.is_empty() or str(d.key) != _key(roots, cuts) or (code != "" and code != str(d.code)):
		push_warning("[doors] skyfare_taxi_doors.res is missing or out of date: cutting the doors now (slow). See door_bake.gd")
		return []
	var mats := _materials(roots)
	for i in roots.size():
		var kept: Dictionary = d.roots[i]
		if not kept.is_empty():
			(roots[i] as MeshInstance3D).mesh = _painted(kept, mats, trim)
	var out := []
	for c in cuts.size():
		var pivots := TaxiDoors.hinges(body, cuts[c])
		for p in pivots.size():
			for part: Dictionary in d.pivots[c][p]:
				var mi := MeshInstance3D.new()
				mi.name = part.name
				if part.has("box"):
					var bm := BoxMesh.new()
					bm.size = part.box
					mi.mesh = bm
					mi.material_override = trim
				else:
					mi.mesh = _painted(part, mats, trim)
				mi.layers = part.layers
				mi.cast_shadow = part.shadow
				mi.transform = part.xf
				pivots[p].add_child(mi)
		out.append(pivots)
	return out


## The materials of each root as the model has them (before any cutting).
static func _materials(roots: Array) -> Array:
	var out := []
	for mi: MeshInstance3D in roots:
		var row := []
		for s in mi.mesh.get_surface_count():
			row.append(mi.mesh.surface_get_material(s))
		out.append(row)
	return out


static func _painted(part: Dictionary, mats: Array, trim: Material) -> ArrayMesh:
	var mesh: ArrayMesh = part.mesh
	for s in mesh.get_surface_count():
		var at: Array = part.mats[s]
		mesh.surface_set_material(s, trim if at.is_empty() else mats[at[0]][at[1]])
	return mesh


# ---------------------------------------------------------------- making the file

## Before the cutting: what save() needs to know of the uncut model.
static func before(roots: Array, cuts: Array) -> Dictionary:
	var meshes := []
	for mi: MeshInstance3D in roots:
		meshes.append(mi.mesh)
	return {"key": _key(roots, cuts), "mats": _materials(roots), "meshes": meshes}


static func save(was: Dictionary, roots: Array, pivots: Array, trim: Material) -> void:
	var d := {"key": was.key, "code": _code(), "roots": [], "pivots": []}
	for i in roots.size():
		var mi: MeshInstance3D = roots[i]
		(d.roots as Array).append({} if mi.mesh == was.meshes[i] else _bare(mi.mesh, was.mats, trim))
	for pair: Array in pivots:
		var sides := []
		for pivot: Node3D in pair:
			var parts := []
			for mi: MeshInstance3D in pivot.get_children():
				var part: Dictionary = {"box": (mi.mesh as BoxMesh).size} if mi.mesh is BoxMesh else _bare(mi.mesh, was.mats, trim)
				part.merge({"name": str(mi.name), "layers": mi.layers, "shadow": mi.cast_shadow, "xf": mi.transform})
				parts.append(part)
			sides.append(parts)
		(d.pivots as Array).append(sides)
	var res := Resource.new()
	res.set_meta("doors", d)
	var err := ResourceSaver.save(res, FILE, ResourceSaver.FLAG_COMPRESS)
	print("[doors] %s: %s" % [FILE, error_string(err)])


## A mesh with shared corners (it was one corner per triangle) and without materials.
static func _bare(mesh: Mesh, mats: Array, trim: Material) -> Dictionary:
	var out := ArrayMesh.new()
	var from := []
	for s in mesh.get_surface_count():
		var st := SurfaceTool.new()
		st.create_from(mesh, s)
		st.index()
		out = st.commit(out)
		out.surface_set_material(s, null)
		var m := mesh.surface_get_material(s)
		var at := []
		for i in mats.size():
			if at.is_empty() and m in (mats[i] as Array):
				at = [i, (mats[i] as Array).find(m)]
		if m != trim and at.is_empty():
			push_error("[doors] a surface with a material of its own: %s" % m)
		from.append(at)
	return {"mesh": out, "mats": from}
