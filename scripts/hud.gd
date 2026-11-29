extends CanvasLayer
## Minimal debug HUD: speed, floor, damage, controls.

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
	_label.text = "SKYFARE  ·  M0 grey box\n" \
		+ "Speed %d km/h   Floor %d   Damage %d%%\n\n" % [car.call("speed_kmh"), car.call("floor_number"), car.get("damage")] \
		+ "W/S throttle · A/D turn · Q/E strafe · Space/Ctrl up/down\n" \
		+ "Shift boost · Backspace reset · Esc quit"
