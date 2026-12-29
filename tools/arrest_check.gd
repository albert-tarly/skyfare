extends SceneTree
## Does the police car go through the taxi in the arrest scene? Plays the real scene (police.gd `_scene_arrest`) at once,
## frame by frame, from many places round the taxi, headings and spots in the street, and measures the bodies.
## godot --headless --path . --script res://tools/arrest_check.gd -- --new-game --spawn-y=1300 --test-slot=24 [--part=0|1|2]
## -> `[arrest]` lines (the bad ones) and a total.

## Stands in for the cut-in player: hands the scene's frames over instead of playing them.
class Stage extends Node:
	var frame: Callable
	var done: Callable
	var busy := false
	func play_custom(_len: float, _cam: Camera3D, f: Callable, d: Callable, _type := "") -> void:
		frame = f
		done = d
	func set_caption(_t: String) -> void: pass
	func set_fade(_a: float) -> void: pass
	func set_alert(_t: String) -> void: pass


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame   # (the Sfx autoload first)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 90:
		await physics_frame
	var police: Node = main.find_children("*", "Node", true, false).filter(func(n: Node) -> bool: return n.has_method("_scene_arrest"))[0]
	var car: Node3D = police.get("car")
	police.set_physics_process(false)
	police.set_process(false)
	car.set_physics_process(false)
	var stage := Stage.new()
	root.add_child(stage)
	police.set("cutscenes", stage)
	var cruisers: Array = police.get("_cruisers")
	var c: Dictionary = cruisers[0]
	(c.node as Node3D).visible = true
	var spots := [["mid street", Vector3(35, 1300, 0), 0.0], ["by the left wall", Vector3(26, 1300, 0), 0.0], ["by the right wall", Vector3(44, 1300, 0), 0.0],
		["turned 45", Vector3(35, 1300, 5), PI / 4.0], ["nose to a wall", Vector3(28, 1300, 0), PI / 2.0], ["nose to the other wall", Vector3(42, 1300, 0), -PI / 2.0]]
	for arg in OS.get_cmdline_user_args():   # --part=0..2: a third of the spots (three runs at once)
		if arg.begins_with("--part="):
			var part := int(arg.get_slice("=", 1))
			spots = spots.slice(part * 2, part * 2 + 2)
	var runs := 0
	var bad := 0
	var least := INF
	for s: Array in spots:
		for a in 12:
			for h: float in [-4.0, 0.0, 3.0]:
				for turn: float in [0.0, 1.6, 3.1]:
					var at: Vector3 = s[1]
					car.global_transform = Transform3D(Basis(Vector3.UP, s[2]), at)
					var node := c.node as Node3D
					node.global_position = at + Vector3(sin(a * PI / 6.0) * 7.0, h, cos(a * PI / 6.0) * 7.0)
					node.rotation = Vector3(0, float(s[2]) + turn, 0)
					police.call("_scene_arrest", c, func() -> void: pass)
					var worst := INF
					var when := 0.0
					var t := 0.0
					while t < 12.0:
						stage.frame.call(t)
						var gap: float = police.call("body_gap", node.global_position, node.rotation.y, car.global_position, car.global_rotation.y)
						if gap < worst:
							worst = gap
							when = t
						t += 1.0 / 20.0
					stage.done.call()
					runs += 1
					least = minf(least, worst)
					if worst < 0.0:
						bad += 1
						print("[arrest] %s, from %d deg, %+.0f m, turned %.1f: %.2f m into each other at %.1f s" % [s[0], a * 30, h, turn, -worst, when])
		await physics_frame
	print("[arrest] %d arrests, %d with the cars in each other, least gap %.2f m" % [runs, bad, least])
	quit(1 if bad else 0)
