class_name SelfieHold
## The Streamer's selfie stick in the hand: the owner's grip (StickGrips, from the slider page via
## tools/render_stick.gd), worked backwards from where the phone should be and where its screen should face:
## the stick's turn -> the wrist's turn (the grip never changes) -> where the wrist goes -> where the elbow goes
## (owner, 2026-12-18: the elbow bends, the hand keeps its hold, the wrist only a little). The stick itself is put
## on the wrist as drawn, after the arm IK, so it is always in the hand.
## Stick space (PaxProps.selfie_stick): up the stick +Y, the screen and ring light face +Z, origin = the handle's middle.


## [the stick in the wrist's frame (skeleton space, the wrist's scale left out), finger bone name -> turn from neutral]
## for this body (the Streamer's models have their own; any other falls back to the man's or the woman's).
static func grip(person: Node3D, h: String) -> Array:
	var model := int(person.get_meta("model", 1))
	var per: Dictionary = StickGrips.GRIPS.get(model, StickGrips.GRIPS[6 if model >= 6 else 1])
	return per[h]


## The phone's middle in stick space.
static func phone_mid() -> Vector3:
	return Vector3(0.0, PaxProps.SELFIE_HANDLE.y * 0.5 + PaxProps.SELFIE_SHAFT + 0.087, 0.016)


## The stick's turn (person space) for the phone at `phone` with its screen to `screen_to` (a point), the stick
## coming up to the phone from `hand_hint` (a rough wrist spot).
static func stick_basis(phone: Vector3, screen_to: Vector3, hand_hint: Vector3) -> Basis:
	var z := (screen_to - phone).normalized()
	var y := (phone - hand_hint).normalized()
	y = (y - z * z.dot(y)).normalized()
	return Basis(y.cross(z), y, z).orthonormalized()


## The wrist's global turn (skeleton space, unscaled) holding the stick turned `stick` (person space): for HandAim.
static func wrist_basis(person: Node3D, h: String, stick: Basis) -> Basis:
	var to_me := Models._local_xform(Models._skeleton(person), person)
	var off: Transform3D = grip(person, h)[0]
	return (to_me.basis.orthonormalized().inverse() * stick * off.basis.orthonormalized().inverse()).orthonormalized()


## Where the wrist goes (person space) for the phone at `phone` with the wrist turned `wb` (wrist_basis).
static func wrist_spot(person: Node3D, h: String, wb: Basis, phone: Vector3) -> Vector3:
	var to_me := Models._local_xform(Models._skeleton(person), person)
	var off: Transform3D = grip(person, h)[0]
	return phone - to_me.basis * (wb * (off.origin + off.basis.orthonormalized() * phone_mid()))


## The wrist bone's direction along the hand (person space): the forearm should point this way.
static func along(person: Node3D, wb: Basis) -> Vector3:
	var to_me := Models._local_xform(Models._skeleton(person), person)
	return (to_me.basis * wb.y).normalized()


## The fingers closed round the handle: HandAim.curls entries (bone -> [pose rotation, weight]).
static func curls(person: Node3D, h: String, w := 1.0) -> Dictionary:
	var sk := Models._skeleton(person)
	var base: Array[Transform3D] = Models.neutral(person)
	var turns: Dictionary = grip(person, h)[1]
	var out := {}
	for n: String in turns:
		var b := sk.find_bone(n + "." + h)
		if b >= 0:
			out[b] = [base[b].basis.get_rotation_quaternion() * (turns[n] as Quaternion), w]
	return out


## Puts the stick on the drawn wrist (call after the IK, e.g. from Skeleton3D.skeleton_updated).
## `twist` (rad): the stick turned round its own length in the fingers.
static func place(person: Node3D, h: String, stick: Node3D, twist := 0.0) -> void:
	var sk := Models._skeleton(person)
	var w := sk.get_bone_global_pose(sk.find_bone("Wrist." + h))
	stick.global_transform = sk.global_transform * Transform3D(w.basis.orthonormalized(), w.origin) * (grip(person, h)[0] as Transform3D) \
		* Transform3D(Basis(Vector3.UP, twist), Vector3.ZERO)


const THUMB_FOLLOW := 0.18   # the thumb's root swings this share of the stick's twist sideways with it (owner: slightly)
## The thumb going a little sideways round the stick with its twist (`grip` = curls() for this hand, set this frame).
static func thumb_follow(person: Node3D, h: String, aim: HandAim, grip: Dictionary, twist: float) -> void:
	var b := Models._skeleton(person).find_bone("Thumb1." + h)
	if not grip.has(b):
		return
	var e: Array = grip[b]
	var side := 1.0 if h == "R" else -1.0
	aim.curls[b] = [(e[0] as Quaternion) * Quaternion(Vector3.BACK, side * THUMB_FOLLOW * twist), e[1]]


## The pose numbers shared by the cab (PaxActing._sf_spot) and the stairs (Carry), person space from the eyes.
const ELBOW := Vector3(0.55, -0.35, 0.2)   # the stick arm's elbow pole from the shoulder, out to its side (x mirrored)
const ELBOW_OUT := 0.55                    # share of the pole taken from ELBOW (the rest: the forearm in line with the hand)


## The stick on foot (the stairs cut-ins): its own arm IK and wrist turn on hand `hand`. Cutscenes sets `mode` and
## `turn` and calls step() every frame.
class Carry extends Node:
	var person: Node3D
	var hand: String
	var stick: Node3D
	var mode := "self"      # "self" = streaming at arm's length; "tuck" = held close and low (getting in or out of the car)
	var turn := 0.0         # rad, the phone swung round to their left (+) / right (-): showing the chat the view
	var mine := 1.0         # 0 = the arm is the animation's
	var _sk: Skeleton3D
	var _ik: SkeletonModifier3D
	var _target := Node3D.new()
	var _pole := Node3D.new()
	var _aim := HandAim.new()
	var _head: BoneAttachment3D
	var _q := Quaternion.IDENTITY
	var _p := Vector3.ZERO
	var _wb := Basis.IDENTITY
	var _curls := {}

	func _init(p: Node3D, h: String) -> void:
		name = "SelfieCarry"
		person = p
		hand = h
		_sk = Models._skeleton(p)
		p.add_child(_target)
		p.add_child(_pole)
		_ik = Models.arm_ik(p, h, _target, _pole)
		_ik.influence = 1.0
		_sk.add_child(_aim)
		_head = BoneAttachment3D.new()
		_head.bone_name = "Head"
		_sk.add_child(_head)
		stick = PaxProps.selfie_stick()
		p.add_child(stick)
		_sk.skeleton_updated.connect(_place)

	func _place() -> void:
		if _p != Vector3.ZERO:
			SelfieHold.place(person, hand, stick)

	func _bone(n: String) -> Vector3:
		return Models._local_xform(_sk, person) * _sk.get_bone_global_pose(_sk.find_bone(n + "." + hand)).origin

	func step(delta: float) -> void:
		var s := 1.0 if hand == "R" else -1.0
		var head := person.global_transform.affine_inverse() * _head.global_transform
		var eyes := head.origin + Vector3(0.0, 0.0, -0.1)
		var phone := eyes + Vector3(0.15 * s, -0.03, -0.42)
		var from := Vector3(0.03 * s, -0.4, 0.06)
		if mode == "tuck":   # close in front of the chest, upright (the roof, the door frame)
			phone = eyes + Vector3(0.12 * s, -0.22, -0.22)
			from = Vector3(0.0, -0.4, 0.02)
		elif turn != 0.0:   # out round to the side, the back camera at the view, the screen still at them
			var out := Vector3(0.15 * s, -0.03, -0.42).rotated(Vector3.UP, turn)
			phone = eyes + out + Vector3(0.0, 0.06, 0.0)
		var screen := eyes
		var q_to := SelfieHold.stick_basis(phone, screen, phone + from.rotated(Vector3.UP, turn)).get_rotation_quaternion()
		var k := 1.0 - exp(-delta * 6.0)
		_q = q_to if _p == Vector3.ZERO else _q.slerp(q_to, k)
		_p = phone if _p == Vector3.ZERO else _p.lerp(phone, k)
		_wb = SelfieHold.wrist_basis(person, hand, Basis(_q))
		var wrist := SelfieHold.wrist_spot(person, hand, _wb, _p)
		var shoulder := _bone("UpperArm")
		var fore := _bone("Wrist").distance_to(_bone("LowerArm"))
		var reach := shoulder.distance_to(_bone("LowerArm")) + fore
		if wrist.distance_to(shoulder) > reach * 0.97:
			wrist = shoulder + (wrist - shoulder).normalized() * reach * 0.97
		var elbow := wrist - SelfieHold.along(person, _wb) * fore
		_target.position = wrist
		_pole.position = shoulder + ((elbow - shoulder) * 2.0).lerp(SelfieHold.ELBOW * Vector3(s, 1.0, 1.0), SelfieHold.ELBOW_OUT)
		_ik.influence = mine
		_aim.aims[_sk.find_bone("Wrist." + hand)] = [_wb, mine]
		if _curls.is_empty():
			_curls = SelfieHold.curls(person, hand)
		for b: int in _curls:
			_aim.curls[b] = [(_curls[b] as Array)[0], mine]
