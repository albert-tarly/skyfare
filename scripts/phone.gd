extends CanvasLayer
## The Hailr app on the driver's phone: ride offers. Tab opens/closes, 1-3 accepts an offer.

var fares: Node
var car: Node3D

var _panel: PanelContainer
var _label: Label
var _open := true
var _timer := 0.0


func _ready() -> void:
	layer = 2
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.1, 0.88)
	style.border_color = Color(1.0, 0.8, 0.2)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 18)
	_panel.add_child(_label)
	fares.connect("offers_changed", _on_offers_changed)
	_refresh()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("phone"):
		_open = not _open
	_panel.visible = _open
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.2
		_refresh()
	var vs := get_viewport().get_visible_rect().size
	_panel.position = Vector2(20, vs.y - _panel.size.y - 20)


func _on_offers_changed() -> void:
	if not _open and int(fares.get("stage")) == 0 and not (fares.get("offers") as Array).is_empty():
		(fares.get("state") as GameState).say(tr("MSG_NEW_OFFERS"))


func _refresh() -> void:
	var lines: Array[String] = [tr("PHONE_TITLE")]
	if int(fares.get("stage")) != 0:
		lines.append(tr("PHONE_BUSY"))
	else:
		var offers: Array = fares.get("offers")
		if offers.is_empty():
			lines.append(tr("PHONE_SEARCHING"))
		var p := car.global_position
		for i in offers.size():
			var o: Dictionary = offers[i]
			var pickup: Vector3 = o.pickup
			var dropoff: Vector3 = o.dropoff
			var to_pickup := absf(p.x - pickup.x) + absf(p.z - pickup.z)
			var tags := ""
			if pickup.y < World.SMOG_TOP or dropoff.y < World.SMOG_TOP:
				tags += "  " + tr("TAG_SMOG")
			if pickup.y >= World.CROWN_BOTTOM or dropoff.y >= World.CROWN_BOTTOM:
				tags += "  " + tr("TAG_CROWN")
			lines.append(tr("PHONE_OFFER") % [i + 1, Economy.money(o.price),
				StopNames.display_name(o.pickup_info), StopNames.display_name(o.dropoff_info), o.passenger_rating] + tags)
			lines.append("      " + tr("PHONE_OFFER_2") % [Economy.distance(to_pickup), World.floor_at(pickup.y),
				Economy.distance(o.trip)])
		lines.append(tr("PHONE_NEW_IN") % maxi(0, int(fares.get("offer_timer"))))
	lines.append(tr("PHONE_HINT"))
	_label.text = "\n".join(lines)
	_panel.reset_size()   # shrink back when there are fewer lines
