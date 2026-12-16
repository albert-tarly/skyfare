class_name FoodShape
extends RefCounted
## The outline of a small thing (a jar, a carton, a bun), read from its meshes: how far out it goes at each height
## and all round. HomeBody fits the fingers to it.

const ROW := 0.003
const AROUND := 36

var low := INF
var high := -INF
var _out := PackedFloat32Array()       # [row * AROUND + sector] -> radius
var _rows := 0


func _init(thing: Node3D) -> void:
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		var x := mi.transform
		var up := mi.get_parent() as Node3D
		while up and up != thing:
			x = up.transform * x
			up = up.get_parent() as Node3D
		tris.append_array(x * mi.mesh.get_faces())
	for v in tris:
		low = minf(low, v.y)
		high = maxf(high, v.y)
	_rows = ceili((high - low) / ROW) + 1
	_out.resize(_rows * AROUND)
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1] - a
		var c := tris[i + 2] - a
		var n := clampi(ceili(maxf(maxf(b.length(), c.length()), (b - c).length()) / 0.0025), 1, 80)
		for j in n + 1:
			for k in n + 1 - j:
				var p := a + b * (float(j) / n) + c * (float(k) / n)
				var at := _cell(p)
				_out[at] = maxf(_out[at], Vector2(p.x, p.z).length())


func _cell(p: Vector3) -> int:
	var row := clampi(int((p.y - low) / ROW), 0, _rows - 1)
	return row * AROUND + posmod(int(floor(atan2(p.z, p.x) / TAU * AROUND)), AROUND)


## How deep `p` (the thing's own space) is in it, m; < 0 = outside.
func depth(p: Vector3) -> float:
	var over := maxf(low - p.y, p.y - high)
	var aside := Vector2(p.x, p.z).length() - _out[_cell(p)]
	return -maxf(over, aside)
