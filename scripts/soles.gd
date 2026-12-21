class_name Soles
extends Node
## Child of a standing / walking Models.person(): keeps the shoes on the floor. The models' soles lie up to 1 cm
## under their origin and the Walk animation puts the heels down 1-2 cm below it (measured on all bodies,
## 2026-12-16; owner: the feet looked sunk into the platform), so each frame the body is raised by as much as its
## lowest sole point would be under the floor (the person's own origin).

const SOLE := 0.05            # m, the part of the shoe looked at, from its lowest point up
const ABOVE := 0.003          # m over the floor
const MOST := 0.04
static var _points := {}      # [model, elder] -> {bone: PackedVector3Array in that bone's space}

var _sk: Skeleton3D
var _model: Node3D
var _mine := {}


static func keep(person: Node3D) -> void:
	if Models.ENABLED and person and not person.has_node("Soles"):
		var s := Soles.new()
		s.name = "Soles"
		person.add_child(s)


func _ready() -> void:
	process_priority = 100   # after the animation and the cut-in have posed them
	var person := get_parent() as Node3D
	_sk = Models._skeleton(person)
	_model = person.get_child(0) as Node3D
	if not _sk:
		return
	_mine = measure(person)


func _process(_delta: float) -> void:
	if not _sk or not (get_parent() as Node3D).is_visible_in_tree():
		return
	var to_person := (get_parent() as Node3D).global_transform.affine_inverse() * _sk.global_transform
	var low := 1.0
	for b: int in _mine:
		var x := to_person * _sk.get_bone_global_pose(b)
		for v: Vector3 in _mine[b]:
			low = minf(low, (x * v).y)
	_model.position.y = clampf(ABOVE - (low - _model.position.y), 0.0, MOST)


static func measure(person: Node3D) -> Dictionary:
	var key := [person.get_meta("model", -1), person.has_meta("elder")]
	if not _points.has(key):
		_points[key] = _find(Models._skeleton(person))
	return _points[key]


## The lowest SOLE of the skinned meshes at rest, per bone.
static func _find(sk: Skeleton3D) -> Dictionary:
	var all := []   # [bone, point in its space, height at rest]
	var floor_y := INF
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if not mi.skin or not mi.mesh:
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			if a[Mesh.ARRAY_BONES] == null:
				continue
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var n := bs.size() / vs.size()
			for i in vs.size():
				var best := 0
				for k in n:
					if ws[i * n + k] > ws[i * n + best]:
						best = k
				var bind := bs[i * n + best]
				var bone := mi.skin.get_bind_bone(bind)
				if bone < 0 or mi.skin.get_bind_name(bind) != &"":
					bone = sk.find_bone(mi.skin.get_bind_name(bind))
				var p := mi.skin.get_bind_pose(bind) * vs[i]
				var y := (sk.get_bone_global_rest(bone) * p).y
				if y < 0.3:
					all.append([bone, p, y])
					floor_y = minf(floor_y, y)
	var out := {}
	for e: Array in all:
		if float(e[2]) < floor_y + SOLE:
			var l: PackedVector3Array = out.get(e[0], PackedVector3Array())
			if not l.has(e[1]):
				l.append(e[1])
			out[e[0]] = l
	return out
