extends Node
## The first scene (project.godot run/main_scene = scenes/boot.tscn): small, so the window comes up at once.
## At a normal launch it hands over to StudioSplash (logo fades in, main.tscn loads behind it, out, into the menu);
## with test flags, reels or headless it goes straight to main.tscn.

func _ready() -> void:
	Career.check_args()
	if StudioSplash.wanted():
		get_tree().root.add_child.call_deferred(StudioSplash.new())
	else:
		get_tree().change_scene_to_file.call_deferred(StudioSplash.MAIN)
