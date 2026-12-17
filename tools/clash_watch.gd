extends Node
## `--acting-clash` with `--pax-acting=<TYPE>`: while somebody stands at the car door (Cutscenes), prints what of them and
## of the bag they carry goes through the taxi or its open door, and what of the bag through them: "[clash] in +1.20 ...".
## Spots: car body space (right = +X, front = -Z); times from the hand on the handle (in) or the top step (out).

const Clash := preload("res://tools/clash.gd")
const EVERY := 2
var refs := {}
var _n := 0
var _car_tris := PackedVector3Array()   # car body space, without the doors


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 10000


func _process(_delta: float) -> void:
	var cut: Node = refs.cutscenes
	var car: Node3D = refs.car
	var times: Dictionary = cut.get("_times")
	var p: Variant = cut.get("_person")
	if not times or not times.has("open") and not times.has("close") or not is_instance_valid(p) or not p.is_visible_in_tree():
		return
	var boarding: bool = cut.get("_boarding")
	var at: float = float(cut.get("_t")) - float(times.open if boarding else times.close)
	if at < -0.1 or (float(cut.get("_t")) >= float(times.sit) if boarding else at > 2.5):
		return
	_n += 1
	if _n % EVERY:
		return
	var body: Node3D = car.get("_body")
	var doors: Array = car.get("doors")
	if _car_tris.is_empty():
		var inv := body.global_transform.affine_inverse()
		for v in Clash.thing(body, doors + [car.call("bench"), car.call("passenger")]):
			_car_tris.append(inv * v)
	var x := body.global_transform
	var here := PackedVector3Array()
	for v in _car_tris:
		here.append(x * v)
	var shell := Clash.solid(here)
	var door := Clash.solid(Clash.thing(cut.get("_door")))
	var who: Array = Clash.person(p)
	var inv := x.affine_inverse()
	var t := "car: %s| door: %s" % [Clash.text(Clash.crossings(who[0], shell, who[1]), inv), Clash.text(Clash.crossings(who[0], door, who[1]), inv)]
	var bag: Variant = cut.get("_carry")
	if is_instance_valid(bag) and (bag as Node3D).is_visible_in_tree():
		var b := Clash.thing(bag, [bag.get("_mesh")])   # (not the backpack's straps: they belong on the arms)
		t += "| bag-car: %s| bag-door: %s| bag-person: %s" % [Clash.text(Clash.crossings(b, shell), inv), Clash.text(Clash.crossings(b, door), inv),
			Clash.text(Clash.crossings(b, Clash.solid(who[0]), PackedStringArray(), who[1]), inv)]
	print("[clash] %s %+.2f %s" % ["in" if boarding else "out", at, t])
