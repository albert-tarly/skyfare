class_name StickShape
extends FoodShape
## The selfie stick's handle (PaxProps.selfie_stick, its own space) for fitting the fingers round it (HomeBody.fit;
## tools/render_stick.gd).


func _init() -> void:
	var only := Node3D.new()
	var stick := PaxProps.selfie_stick()
	var handle := stick.get_node("Handle") as MeshInstance3D
	stick.remove_child(handle)
	only.add_child(handle)
	super(only)
	only.free()
	stick.free()
