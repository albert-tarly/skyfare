extends CanvasLayer
## Minimal debug HUD: speed, floor, layer, heading, damage, controls.

var car: CharacterBody3D
var _label: Label


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(20, 16)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)


func _process(_delta: float) -> void:
	if not car:
		return
	var y := car.global_position.y
	_label.text = "SKYFARE  ·  grey box\n" \
		+ "Speed %d km/h   Floor %d (%s)   Heading %s   Damage %d%%\n\n" % [
			car.call("speed_kmh"), World.floor_at(y), World.layer_name(y), car.call("heading_name"), car.get("damage")] \
		+ ("AIRSPACE CEILING: no flying over the rooftops\n" if car.call("at_ceiling") else "\n") \
		+ "W/S throttle · A/D turn 90° · Q/E strafe · Space/Ctrl up/down\n" \
		+ "Shift boost · R sonar · M mirror view · Backspace reset · Esc quit"
