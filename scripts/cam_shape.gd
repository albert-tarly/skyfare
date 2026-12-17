class_name CamShape
extends FoodShape
## The Tourist's camera (Tourist.Cam's own space, m) as a few boxes and a tube, for fitting the fingers to it
## (HomeBody.fit; tools/render_grip.gd): [lowest corner, highest corner] in the model's units, the lens to +Z.

const BOXES := [
	[Vector3(-2.42, 0.0, -1.87), Vector3(2.42, 2.75, -0.35)],      # the body
	[Vector3(-2.42, 0.0, -0.5), Vector3(-1.2, 2.7, 0.55)],         # the handle in front of it, on their right
	[Vector3(-0.75, 2.6, -1.8), Vector3(1.6, 3.8, 0.4)],           # the viewfinder's hump
]
const LENS := Vector3(0.43, 1.5, 1.44)   # its axis (x, y) and radius
const LENS_END := 2.03


func _init() -> void:
	super(Node3D.new())


func depth(p: Vector3) -> float:
	var q := p.rotated(Vector3.UP, PI) / Tourist.CAM_K + Tourist.CAM_MID
	var most := -INF
	for b: Array in BOXES:
		var lo: Vector3 = b[0]
		var hi: Vector3 = b[1]
		var mid := (lo + hi) * 0.5
		var d := (q - mid).abs() - (hi - lo) * 0.5
		most = maxf(most, -maxf(d.x, maxf(d.y, d.z)))
	var tube := maxf(Vector2(q.x - LENS.x, q.y - LENS.y).length() - LENS.z, maxf(q.z - LENS_END, -0.5 - q.z))
	return maxf(most, -tube) * Tourist.CAM_K
