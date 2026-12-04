extends CanvasLayer
## HUD: status (day, clock, money, rating, lease strikes, flight data), current ride,
## message toasts and the end-of-game screen (controls help lives in the menu).

var car: CharacterBody3D
var state: GameState
var fares: Node
var navigator: Node
var needs: Node
var police: Node
var garage_hint := ""                # set by main when the taxi is at the garage

var _status: RichTextLabel            # BBCode: the needs gauges are coloured
var _ride: Label
var _toasts: Label
var _toast_layer: CanvasLayer
var _end: PanelContainer
var _end_label: Label
var _messages: Array[Dictionary] = []   # {text, time}


func _ready() -> void:
	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.scroll_active = false
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_theme_font_size_override("normal_font_size", 20)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 6)
	add_child(_status)
	_status.position = Vector2(20, 16)
	_ride = _label(20)
	# Toasts on their own layer above the rear-view mirror (layer 1), so a long one isn't cut off.
	_toast_layer = CanvasLayer.new()
	_toast_layer.layer = 2
	add_child(_toast_layer)
	visibility_changed.connect(func() -> void: _toast_layer.visible = visible)   # hidden with the HUD in cut-ins
	_toasts = _label(20, _toast_layer)
	_toasts.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))

	_end = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.03, 0.05, 0.92)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(40)
	_end.add_theme_stylebox_override("panel", style)
	_end.visible = false
	add_child(_end)
	_end_label = _label(28, _end)
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	state.message.connect(_on_message)
	state.game_over.connect(_on_game_over)


func _label(size: int, parent: Node = self) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	return l


func _process(_delta: float) -> void:
	if not car:
		return
	var vs := get_viewport().get_visible_rect().size
	var y := car.global_position.y

	# The speed (the first %d of HUD_FLIGHT) turns yellow when speeding, red when well over the limit.
	var flight: String = tr("HUD_FLIGHT")
	var cut := flight.find("%d")
	var speed_text := str(int(car.call("speed_kmh")))   # whole km/h, as %d showed it
	var level: int = police.call("speeding_level") if police else 0
	if level > 0:
		speed_text = "[color=%s]%s[/color]" % ["#ff4a3d" if level >= 2 else "#ffd84a", speed_text]
	var lines: Array[String] = [
		tr("HUD_DAY") % [state.day(), state.clock_text()] + "     " + Economy.money(state.money)
			+ "     " + tr("HUD_RATING") % state.rating(),
		flight.left(cut).replace("[", "[lb]") + speed_text
			+ (flight.substr(cut + 2) % [World.floor_at(y), tr("LAYER_" + World.layer_at(car.global_position).to_upper()),
			car.call("heading_name"), car.get("damage")]).replace("[", "[lb]"),
	]
	var raw: Array[int] = [1]   # lines that are already BBCode
	if needs:
		raw.append(lines.size())
		lines.append(needs.call("gauges_text"))
	var sonar := float(car.get("sonar_health"))
	if sonar < 99.5:
		var band := Sonar.band_of(sonar)
		var key: String = ["HUD_SONAR", "HUD_SONAR", "HUD_SONAR_FAILING", "HUD_SONAR_OFFLINE"][band]
		raw.append(lines.size())
		lines.append("[color=%s]%s[/color]" % ["#ff4a3d" if band >= 2 else "#ffd84a",
			(tr(key) % roundi(sonar)).replace("[", "[lb]")])
	if police:
		for l in police.call("hud_lines"):
			raw.append(lines.size())
			lines.append(l)
	if state.debt > 0.0:
		lines.append(tr("HUD_DEBT") % [Economy.money(state.debt), Economy.money(Economy.DEBT_INSTALMENT)])
	if state.strikes > 0:
		lines.append(tr("HUD_STRIKES") % [state.strikes, Economy.MAX_STRIKES])
	if car.call("at_ceiling"):
		lines.append(tr("HUD_CEILING"))
	if garage_hint != "":
		lines.append(garage_hint)
	if needs:
		for h in needs.call("hints"):
			lines.append(h)
	for i in lines.size():   # plain text everywhere else: no stray "[" read as BBCode
		if not i in raw:
			lines[i] = lines[i].replace("[", "[lb]")
	var text := "\n".join(lines)
	if text != _status.text:
		_status.text = text
		_status.reset_size()

	# Ride info sits in the right column, under the rear-view mirror inset.
	_ride.text = _ride_text()
	_ride.reset_size()
	_ride.position = Vector2(vs.x - 560.0, 214.0)

	var now := Time.get_ticks_msec() / 1000.0
	_messages = _messages.filter(func(m: Dictionary) -> bool: return now - float(m.time) < 6.0)
	var texts: Array[String] = []
	for m in _messages:
		texts.append(m.text)
	_toasts.text = "\n".join(texts)
	_toasts.reset_size()
	_toasts.position = Vector2((vs.x - _toasts.size.x) / 2.0, 130)


func _ride_text() -> String:
	var stage := int(fares.get("stage"))
	if stage == 0:
		return navigator.call("home_text") if navigator else ""
	var fare: Dictionary = fares.get("fare")
	var t: Vector3 = fares.call("target")
	var p := car.global_position
	var dist := Vector2(p.x - t.x, p.z - t.z).length()
	var floors := World.floor_at(t.y) - World.floor_at(p.y)
	var arrow := "↑ %d" % floors if floors > 0 else ("↓ %d" % -floors if floors < 0 else "=")
	var stop: Dictionary = fares.call("target_info")
	var where := StopNames.display_name(stop) + "\n" + StopNames.format_address(stop.address) \
		+ ", " + tr("FLOOR") % World.floor_at(t.y)
	var text: String
	if stage == 1:
		text = tr("RIDE_PICKUP") % where + "\n" + tr("RIDE_PICKUP_2") % [Economy.distance(dist), arrow, int(fares.get("wait_left"))]
	else:
		var bar := int(float(fares.get("patience")) / 10.0)
		text = tr("RIDE_DROPOFF") % where + "\n" + tr("RIDE_DROPOFF_2") % [Economy.distance(dist), arrow, Economy.money(fare.price)] \
			+ "\n" + tr("RIDE_PATIENCE") + " [" + "■".repeat(bar) + "·".repeat(10 - bar) + "]"
	if navigator:
		var nav: String = navigator.call("hint")
		if nav != "":
			text += "\n" + tr("NAV_NEXT") + " " + nav
	return text


func _on_message(text: String) -> void:
	_messages.append({"text": text, "time": Time.get_ticks_msec() / 1000.0})
	while _messages.size() > 4:
		_messages.pop_front()


## The end-of-career screen is the menu's (menu.gd show_game_over); the HUD just steps aside.
func _on_game_over(_title: String, _text: String) -> void:
	visible = false
