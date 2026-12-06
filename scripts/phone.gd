extends CanvasLayer
## The driver's phone, bottom-left. Tab cycles Hailr (ride offers, 1-3 accepts) -> Bank (the statement:
## every charge and payout, GameState.ledger) -> hidden. Hailr folds into a small pill while on a ride
## (Tab then goes Bank <-> hidden), when hidden, or when the mirror takes the bottom of the screen; the
## pill pulses when new offers come in. A second pill shows for a few seconds when money moves.

var fares: Node
var car: Node3D
var mirror: CanvasLayer

const WIDTH := 440.0
const PULSE_TIME := 4.0
const BANK_PILL_TIME := 5.0
const BANK_ROWS := 12
const BANK_GREEN := Color(0.3, 0.85, 0.75)   # the bank app's own accent (Hailr is taxi yellow)

var _panel: PanelContainer
var _text: RichTextLabel
var _pill: PanelContainer
var _pill_label: Label
var _pill_style: StyleBoxFlat
var _open := true
var _app := "hailr"                  # "hailr" / "bank": which app the open phone shows
var _bank_panel: PanelContainer
var _bank_text: RichTextLabel
var _bank_pill: PanelContainer
var _bank_pill_label: Label
var _bank_pill_time := 0.0
var _bank_shown := -1                # ledger size last drawn
var _timer := 0.0
var _pulse := 0.0


func _ready() -> void:
	layer = 2
	_panel = HudKit.panel(Color(0.04, 0.05, 0.08, 0.9), Color(HudKit.JOB, 0.8), 2, 14.0)
	add_child(_panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 16)
	_panel.add_child(_text)
	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill_style = HudKit.style(Color(0.04, 0.05, 0.08, 0.85), Color(HudKit.JOB, 0.6), 2, 14, 8.0)
	_pill_style.content_margin_left = 14.0
	_pill_style.content_margin_right = 14.0
	_pill.add_theme_stylebox_override("panel", _pill_style)
	add_child(_pill)
	_pill_label = HudKit.label(17, HudKit.JOB, _pill)
	_bank_panel = HudKit.panel(Color(0.03, 0.06, 0.07, 0.92), Color(BANK_GREEN, 0.8), 2, 14.0)
	add_child(_bank_panel)
	_bank_text = RichTextLabel.new()
	_bank_text.bbcode_enabled = true
	_bank_text.fit_content = true
	_bank_text.scroll_active = false
	_bank_text.custom_minimum_size.x = WIDTH
	_bank_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bank_text.add_theme_font_size_override("normal_font_size", 15)
	_bank_text.add_theme_font_size_override("bold_font_size", 15)
	_bank_panel.add_child(_bank_text)
	_bank_pill = HudKit.panel(Color(0.03, 0.06, 0.07, 0.88), Color(BANK_GREEN, 0.8), 2, 14.0)
	add_child(_bank_pill)
	_bank_pill_label = HudKit.label(17, BANK_GREEN, _bank_pill)
	fares.connect("offers_changed", _on_offers_changed)
	var st: GameState = fares.get("state")
	if st:
		st.booked.connect(_on_booked)
	_refresh()


func _process(delta: float) -> void:
	var riding := int(fares.get("stage")) != 0
	if Input.is_action_just_pressed("phone"):
		# Hailr -> Bank -> hidden -> Hailr (on a ride Hailr is only the pill: Bank <-> hidden)
		if not _open:
			_open = true
			_app = "bank" if riding else "hailr"
		elif _app == "hailr" and not riding:
			_app = "bank"
		else:
			_open = false
		if _open:
			Sfx.ui("k/select_001", -6.0, 1.2 if _app == "hailr" else 1.35)
		else:
			Sfx.ui("k/back_001", -6.0, 1.1)
	var split := mirror != null and int(mirror.get("mode")) == 1
	var bank := _open and _app == "bank" and not split
	var expanded := _open and _app == "hailr" and not riding and not split
	_panel.visible = expanded
	_bank_panel.visible = bank
	_pill.visible = not expanded and not bank
	_bank_pill_time = maxf(0.0, _bank_pill_time - delta)
	_bank_pill.visible = _bank_pill_time > 0.0 and not bank
	if bank and _bank_shown != _ledger().size():
		_refresh_bank()
	_pulse = maxf(0.0, _pulse - delta)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.2
		_refresh()
		if _bank_panel.visible:   # merged lines (pump, toll) change without a new row
			_refresh_bank()
	var vs := get_viewport().get_visible_rect().size
	var bottom := vs.y * 0.7 - 12.0 if split else vs.y - 20.0
	if expanded:
		_panel.reset_size()
		_panel.position = Vector2(20, bottom - _panel.size.y)
	else:
		var glow := _pulse > 0.0 and fmod(_pulse, 0.6) > 0.3
		_pill_style.border_color = HudKit.JOB if glow else Color(HudKit.JOB, 0.6)
		_pill_style.bg_color = Color(0.3, 0.24, 0.02, 0.9) if glow else Color(0.04, 0.05, 0.08, 0.85)
		_pill.reset_size()
		_pill.position = Vector2(20, bottom - _pill.size.y)
	if bank:
		_bank_panel.reset_size()
		_bank_panel.position = Vector2(20, bottom - _bank_panel.size.y)
	if _bank_pill.visible:
		_bank_pill.modulate.a = clampf(_bank_pill_time, 0.0, 1.0)
		_bank_pill.reset_size()
		var above := _pill if _pill.visible else _panel
		_bank_pill.position = Vector2(20, above.position.y - _bank_pill.size.y - 8.0)


func _on_offers_changed() -> void:
	if int(fares.get("stage")) == 0 and not (fares.get("offers") as Array).is_empty():
		Sfx.play("fs/phone_offer", -6.0)
		_pulse = PULSE_TIME


func _ledger() -> Array:
	var st: GameState = fares.get("state")
	return st.ledger if st else []


## Money moved: a short-lived pill above the phone ("BANK  -$250 Tow").
func _on_booked(e: Dictionary) -> void:
	var a := float(e.a)
	var amount := ""
	if e.has("d"):
		amount = tr("BANK_DEBT_UP") % Economy.money(float(e.d))
	elif absf(a) >= 1.0:
		amount = ("+" if a > 0.0 else "−") + Economy.money(absf(a))
	_bank_pill_label.text = "%s  %s %s   [Tab]" % [tr("BANK_PILL"), amount, tr(str(e.k))]
	_bank_pill_label.add_theme_color_override("font_color", HudKit.GOOD if a > 0.0 else
		(HudKit.WARN if e.has("d") else BANK_GREEN))
	_bank_pill_time = BANK_PILL_TIME
	_bank_shown = -1


## The statement: balance and debt on top, then the newest lines first.
func _refresh_bank() -> void:
	var st: GameState = fares.get("state")
	var rows := _ledger()
	_bank_shown = rows.size()
	var acc := "#" + BANK_GREEN.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var out := "[color=%s][font_size=15]%s[/font_size][/color]" % [acc, _esc(tr("BANK_TITLE"))]
	if st:
		out += "\n[font_size=24]%s[/font_size]" % _esc(tr("BANK_BALANCE") % Economy.money(st.money))
		if st.debt > 0.0:
			out += "   [color=#%s]%s[/color]" % [HudKit.WARN.to_html(false), _esc(tr("BANK_DEBT") % Economy.money(st.debt))]
	if rows.is_empty():
		out += "\n\n[color=%s]%s[/color]" % [dim, _esc(tr("BANK_EMPTY"))]
	else:
		out += "\n[table=4]"
		var n := 0
		for i in range(rows.size() - 1, -1, -1):
			var e: Dictionary = rows[i]
			var a := float(e.a)
			var amount: String
			var col: String
			if e.has("d"):
				amount = tr("BANK_DEBT_UP") % Economy.money(float(e.d))
				col = HudKit.WARN.to_html(false)
			else:
				amount = ("+" if a > 0.0 else "−") + Economy.money(absf(a))
				col = HudKit.GOOD.to_html(false) if a > 0.0 else HudKit.INFO.to_html(false)
			out += "[cell][color=%s]%s  [/color][/cell][cell]%s  [/cell][cell][right][color=#%s][b]%s[/b][/color][/right][/cell][cell][right][color=%s]  %s[/color][/right][/cell]" % [
				dim, _esc(GameState.when_text(float(e.m))), _esc(tr(str(e.k))), col, _esc(amount), dim,
				_esc(Economy.money(float(e.b)))]
			n += 1
			if n >= BANK_ROWS:
				break
		out += "[/table]"
	out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("BANK_HINT"))]
	_bank_text.text = out


func _refresh() -> void:
	var offers: Array = fares.get("offers")
	var stage := int(fares.get("stage"))
	if stage != 0:
		_pill_label.text = tr("PHONE_PILL_RIDE")
	elif offers.is_empty():
		_pill_label.text = tr("PHONE_PILL_EMPTY")
	else:
		_pill_label.text = tr("PHONE_PILL_OFFERS") % offers.size()
	_pill_label.text += "   [Tab]"
	if stage != 0:
		return

	var st: GameState = fares.get("state")
	var job := "#" + HudKit.JOB.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var out := "[color=%s][font_size=15]%s[/font_size][/color]" % [job, _esc(tr("PHONE_TITLE")
		+ ("  ·  " + tr("PHONE_DRIVER") % Career.shown_name(st.driver_name) if st else ""))]
	if offers.is_empty():
		out += "\n\n" + _esc(tr("PHONE_SEARCHING"))
	var p := car.global_position
	for i in offers.size():
		var o: Dictionary = offers[i]
		var pickup: Vector3 = o.pickup
		var dropoff: Vector3 = o.dropoff
		var to_pickup := absf(p.x - pickup.x) + absf(p.z - pickup.z)
		var tags: Array[String] = []
		var layers := [World.layer_at(pickup), World.layer_at(dropoff)]
		if "Smog" in layers:
			tags.append("[color=#d9a066]%s[/color]" % _esc(tr("TAG_SMOG") % Economy.SMOG_MULTIPLIER))
		if "Crown" in layers:
			tags.append("[color=#f2c75c]%s[/color]" % _esc(tr("TAG_CROWN") % Economy.CROWN_MULTIPLIER))
		if "Suburbs" in layers:
			tags.append("[color=#7fd6c8]%s[/color]" % _esc(tr("TAG_SUBURBS") % Economy.SUBURB_MULTIPLIER))
		out += "\n\n[font_size=22][color=%s][b]%d[/b]   %s[/color][/font_size]   [color=%s]★%.1f[/color]   %s" % [
			job, i + 1, Economy.money(o.price), dim, o.passenger_rating, "  ".join(tags)]
		out += "\n" + _esc(StopNames.display_name(o.pickup_info) + "  →  " + StopNames.display_name(o.dropoff_info))
		out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("PHONE_OFFER_2") % [Economy.distance(to_pickup),
			World.floor_at(pickup.y), Economy.distance(o.trip)])]
	out += "\n\n[color=%s]%s   ·   %s[/color]" % [dim, _esc(tr("PHONE_NEW_IN") % maxi(0, int(fares.get("offer_timer")))),
		_esc(tr("PHONE_HINT"))]
	if out != _text.text:
		_text.text = out


## Plain text inside BBCode: a "[" in a name must not start a tag.
static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
