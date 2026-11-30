class_name BoneTweak
extends SkeletonModifier3D
## Layers fixed bone rotations over a person's animation or pose (Models.hold): a phone held up,
## a hand on a handrail, reaching for a door handle. Groups blend in by weight; each sets the local
## rotation of its bones (relative to their parents, so an arm follows the leaning chest).

var groups := {}   # name -> {"bones": {bone index: Quaternion}, "w": 0..1}


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if not sk:
		return
	for g: Dictionary in groups.values():
		var w: float = g.w
		if w <= 0.001:
			continue
		var bones: Dictionary = g.bones
		for b: int in bones:
			sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(bones[b], minf(w, 1.0)))
