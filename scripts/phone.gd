extends CanvasLayer
## The driver's phone, bottom-left. Tab opens it, always on Farewell (owner, 2027-01-01), then goes to the next app, Shift+Tab to the one before, X closes it
## (pad: D-pad up, held with left / right). Apps: Farewell (ride offers, 1-3 accepts), Messages (GameState.inbox:
## they stay there, the unread count on its tab and on its icon), Bank (the statement:
## every charge and payout, GameState.ledger, by day; mouse wheel / PgUp PgDn / pad right scroll it), Navi (the nearest fuel / food / sleep pods / home:
## 1-3 or H sets a route there, the same key again the next nearest, 0 cancels; no rides while a route is on), Radio (< / >
## held = auto scan, a tap = a step by hand; 1 / 2 = the assigned channels, 3 = off; radio.gd).
## Folded (a ride starts, closed, the mirror takes the bottom of the screen) it is a pill: the apps as icons with red badges
## (phone_icons.gd) and a few words on what matters now; the pill pulses when new offers come in. A second pill shows for a few seconds when money moves.

var fares: Node
var car: Node3D
var mirror: CanvasLayer
var navigator: Node
var needs: Node
var radio: Radio

const WIDTH := 476.0   # (the tabs' row: five icons with their names)
const PULSE_TIME := 4.0
const BANK_PILL_TIME := 5.0
const BANK_LINES := 11               # lines of the statement at a time, the days' headings too
const BANK_STEP := 3                 # entries a notch of the wheel
const BANK_PAGE := 8                 # ... PgUp / PgDn, the pad
const BANK_GREEN := PhoneIcons.BANK_GREEN   # the bank app's own accent (Farewell is taxi yellow)
const NAVI_TEAL := PhoneIcons.NAVI_TEAL    # the Navi app's (and its route beam's) accent
const RADIO_PINK := PhoneIcons.RADIO_PINK    # the Radio app's
const MAIL_LILAC := PhoneIcons.MAIL_LILAC    # the Messages app's
const MAIL_LINES := 5                # messages at a time
const NAVI_KINDS := ["fuel", "food", "pod", "depot", "home"]

var _panel: PanelContainer
var _text: RichTextLabel              # Farewell: the driver's profile, then the ride or the lock line
var _offers: RichTextLabel            # Farewell: the ride offers (see-through while Navi leads)
const OFFERS_LOCKED := 0.4            # ... their opacity then
var _pill: PanelContainer
var _pill_label: Label
var _icons := PhoneIcons.new()
var _seen: Array = []                 # offers that were there while Farewell was open: no badge for them
var _fined := false                  # a penalty was taken since the bank app was last open
var _pill_style: StyleBoxFlat
var _open := true
var _app := "farewell"               # which of APPS the open phone shows
const APPS := ["farewell", "navi", "messages", "bank", "radio"]   # (their order; owner, 2027-01-01: Navi second)
var _shift_t := 0.0                  # s Shift has been down
var _shift_back := false             # ... and it has switched an app since
const SHIFT_FRESH := 0.6             # Shift is the boost too: held longer than this while flying, Tab still goes forward
var _pad_held := false               # D-pad up is down...
var _pad_done := false               # ... and has already opened the phone or switched apps: letting go won't close it
var _mail_panel: PanelContainer
var _mail_text: RichTextLabel
var _mail_from := 0                  # messages scrolled past, from the newest
var _mail_new: Array[Dictionary] = []   # first seen since the app was opened: marked "new" until it's left
var _unread := 0
var _radio_panel: PanelContainer
var _radio_text: RichTextLabel
var _navi_panel: PanelContainer
var _navi_text: RichTextLabel
var _navi_lists := {}                 # kind -> nearest stations (Stations.nearby), refreshed NAVI_EVERY
var _navi_timer := 0.0
const NAVI_EVERY := 1.0
var _bank_panel: PanelContainer
var _bank_text: RichTextLabel
var _bank_pill: PanelContainer
var _bank_pill_label: Label
var _bank_pill_time := 0.0
var _bank_from := 0                  # entries scrolled past, from the newest
var _bank_size := 0
var _bank_shown := -1                # ledger size last drawn
var _timer := 0.0
var _pulse := 0.0
var _was_riding := false
var _reopen := false                 # the offers were open when the ride started: open them again after it
var _photo: TextureRect               # the rider's passport photo, once they're on board (Portrait)
var _photo_of := ""                  # which ride the photo is for
const PHOTO := Vector2(96, 120)
var _portrait := Portrait.new()


func _ready() -> void:
	layer = 2
	_panel = HudKit.panel(Color(0.04, 0.05, 0.08, 0.9), Color(HudKit.JOB, 0.8), 2, 14.0)
	add_child(_panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # (the tabs' icons)
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 16)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	var col := HudKit.vbox(0, row)
	col.add_child(_text)
	_offers = _text.duplicate()
	col.add_child(_offers)
	_photo = TextureRect.new()
	_photo.custom_minimum_size = PHOTO
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_photo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.visible = false
	row.add_child(_photo)
	add_child(_portrait)
	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill_style = HudKit.style(Color(0.04, 0.05, 0.08, 0.85), Color(HudKit.JOB, 0.6), 2, 14, 8.0)
	_pill_style.content_margin_left = 14.0
	_pill_style.content_margin_right = 14.0
	_pill.add_theme_stylebox_override("panel", _pill_style)
	add_child(_pill)
	var folded := HudKit.hbox(14, _pill)
	folded.add_child(_icons)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.18)
	line.custom_minimum_size = Vector2(1, 22)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	folded.add_child(line)
	_pill_label = HudKit.label(17, HudKit.JOB, folded)
	_bank_panel = HudKit.panel(Color(0.03, 0.06, 0.07, 0.92), Color(BANK_GREEN, 0.8), 2, 14.0)
	add_child(_bank_panel)
	_bank_text = RichTextLabel.new()
	_bank_text.bbcode_enabled = true
	_bank_text.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bank_text.fit_content = true
	_bank_text.scroll_active = false
	_bank_text.custom_minimum_size.x = WIDTH
	_bank_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bank_text.add_theme_font_size_override("normal_font_size", 15)
	_bank_text.add_theme_font_size_override("bold_font_size", 15)
	_bank_panel.add_child(_bank_text)
	_navi_panel = HudKit.panel(Color(0.03, 0.05, 0.07, 0.92), Color(NAVI_TEAL, 0.8), 2, 14.0)
	add_child(_navi_panel)
	_navi_text = RichTextLabel.new()
	_navi_text.bbcode_enabled = true
	_navi_text.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_navi_text.fit_content = true
	_navi_text.scroll_active = false
	_navi_text.custom_minimum_size.x = WIDTH
	_navi_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_navi_text.add_theme_font_size_override("normal_font_size", 16)
	_navi_text.add_theme_font_size_override("bold_font_size", 20)
	_navi_panel.add_child(_navi_text)
	_radio_panel = HudKit.panel(Color(0.07, 0.04, 0.06, 0.92), Color(RADIO_PINK, 0.8), 2, 14.0)
	add_child(_radio_panel)
	_radio_text = _navi_text.duplicate()
	_radio_panel.add_child(_radio_text)
	_mail_panel = HudKit.panel(Color(0.05, 0.04, 0.08, 0.92), Color(MAIL_LILAC, 0.8), 2, 14.0)
	add_child(_mail_panel)
	_mail_text = _navi_text.duplicate()
	_mail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mail_panel.add_child(_mail_text)
	_bank_pill = HudKit.panel(Color(0.03, 0.06, 0.07, 0.88), Color(BANK_GREEN, 0.8), 2, 14.0)
	add_child(_bank_pill)
	var moved := HudKit.hbox(10, _bank_pill)
	moved.add_child(PhoneIcons.one("bank", 22.0))
	_bank_pill_label = HudKit.label(17, BANK_GREEN, moved)
	fares.connect("offers_changed", _on_offers_changed)
	var st: GameState = fares.get("state")
	if st:
		st.booked.connect(_on_booked)
	_refresh()


func _process(delta: float) -> void:
	var riding := int(fares.get("stage")) != 0
	if riding != _was_riding:   # a ride starts: the open offers fold into the pill (out of the way); ends: back
		_was_riding = riding
		if riding and _open and _app == "farewell":
			_open = false
			_reopen = true
		elif not riding and _reopen:
			_reopen = false
			if not _open:
				_open = true
				_app = "farewell"
	var split := mirror != null and int(mirror.get("mode")) == 1
	_shift_t = _shift_t + delta if Input.is_physical_key_pressed(KEY_SHIFT) else 0.0
	if _shift_t == 0.0:
		_shift_back = false
	_phone_keys(split)
	var bank := _open and _app == "bank" and not split
	var navi := _open and _app == "navi" and not split
	var tuner := _open and _app == "radio" and not split
	var mail := _open and _app == "messages" and not split
	var expanded := _open and _app == "farewell" and not split
	_panel.visible = expanded
	_bank_panel.visible = bank
	_navi_panel.visible = navi
	_radio_panel.visible = tuner
	_mail_panel.visible = mail
	if radio:
		radio.app_open = tuner
	_pill.visible = not expanded and not bank and not navi and not tuner and not mail
	_bank_pill_time = maxf(0.0, _bank_pill_time - delta)
	_bank_pill.visible = _bank_pill_time > 0.0 and not bank
	# The bank app open with a debt: 1 pays part of it, 2 all of it (as far as the money goes).
	var st: GameState = fares.get("state")
	var can_pay := bank and st != null and st.debt > 0.0 and not st.paused and not st.over
	var routing := navigator != null and bool(navigator.call("navi_on"))
	fares.set("keys_taken", bank or navi or tuner or mail or routing)   # no rides taken unseen, or while Navi leads (or picks)
	if _pad_held:   # left / right switch apps now
		can_pay = false
	elif bank and st != null and not st.paused and not st.over:
		_bank_keys()
	if navi and not _pad_held and st != null and not st.paused and not st.over:
		_navi_keys()
	if tuner and not _pad_held and st != null and not st.paused and not st.over:
		_radio_keys(delta)
	else:
		_seek = 0   # (the phone closed or another app with the key still down)
	if mail and st != null and not st.paused and not st.over:
		if Input.is_action_just_pressed("bank_older"):
			_mail_scroll(MAIL_LINES)
		elif Input.is_action_just_pressed("bank_newer"):
			_mail_scroll(-MAIL_LINES)
		elif Input.is_action_just_pressed("fare_3") and not _pad_held:
			_mail_scroll(MAIL_LINES if _mail_from < _mail_last() else -_mail_from)
	if can_pay:
		for i in 2:
			if Input.is_action_just_pressed("fare_%d" % (i + 1)):
				var paid := st.pay_debt(float(Economy.DEBT_PAY_STEP) if i == 0 else st.debt)
				if paid > 0.0:
					Sfx.ui("k/confirmation_001", -6.0)
					st.say(tr("MSG_DEBT_PAID") % [Economy.money(paid), Economy.money(st.debt)], "good", "debt", "bank")
					st.save_game()
				else:
					Sfx.ui("k/error_003", -6.0)
					st.say(tr("MSG_DEBT_NO_MONEY"), "warn", "debt", "bank")
				_bank_shown = -1
	if bank and _bank_shown != _ledger().size():
		_refresh_bank()
	_pulse = maxf(0.0, _pulse - delta)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.2
		_refresh()
		if _bank_panel.visible:   # merged lines (pump, toll) change without a new row
			_refresh_bank()
		if _navi_panel.visible:
			_refresh_navi()
		if _radio_panel.visible:
			_refresh_radio()
		if _mail_panel.visible:
			_refresh_mail()
	var vs := get_viewport().get_visible_rect().size
	var bottom := vs.y * 0.7 - 12.0 if split else vs.y - 20.0
	if expanded:
		_panel.reset_size()
		_panel.position = Vector2(20, bottom - _panel.size.y)
	else:
		var glow := _pulse > 0.0 and fmod(_pulse, 0.6) > 0.3
		var leading := routing and not riding
		var accent := NAVI_TEAL if leading else HudKit.JOB
		_pill_label.add_theme_color_override("font_color", accent)
		_pill_style.border_color = accent if glow else Color(accent, 0.6)
		_pill_style.bg_color = Color(0.3, 0.24, 0.02, 0.9) if glow else Color(0.04, 0.05, 0.08, 0.85)
		_pill.reset_size()
		_pill.position = Vector2(20, bottom - _pill.size.y)
	if bank:
		_bank_panel.reset_size()
		_bank_panel.position = Vector2(20, bottom - _bank_panel.size.y)
	if navi:
		_navi_timer -= delta
		if _navi_timer <= 0.0:
			_navi_timer = NAVI_EVERY
			_find_stations()
			_refresh_navi()
		_navi_panel.reset_size()
		_navi_panel.position = Vector2(20, bottom - _navi_panel.size.y)
	if tuner:
		_radio_panel.reset_size()
		_radio_panel.position = Vector2(20, bottom - _radio_panel.size.y)
	if mail:
		_mail_panel.reset_size()
		_mail_panel.position = Vector2(20, bottom - _mail_panel.size.y)
	if _bank_pill.visible:
		_bank_pill.modulate.a = clampf(_bank_pill_time, 0.0, 1.0)
		_bank_pill.reset_size()
		var above := _pill if _pill.visible else _panel
		_bank_pill.position = Vector2(20, above.position.y - _bank_pill.size.y - 8.0)


## Tab: open (on Farewell), then the next app; Shift+Tab: the one before; X: close (owner, 2027-01-01). The pad has one button for all of it: D-pad up opens at once, but
## closes only when let go, as it may be held to switch apps. Nothing while the mirror covers the phone's place.
func _phone_keys(split: bool) -> void:
	var held := Input.is_action_pressed("phone_pad")
	var pressed := held and not _pad_held
	var let_go := _pad_held and not held
	_pad_held = held
	if split:
		_pad_done = true
		return
	if pressed:
		_pad_done = not _open
	var tab := Input.is_action_just_pressed("phone")
	if not _open:
		if tab or pressed:
			_show_app("farewell", true)
	elif Input.is_action_just_pressed("phone_close") or (let_go and not _pad_done):
		_show_app(_app, false)
	else:
		var by := 0
		if tab:
			by = -1 if _goes_back() else 1
		if held and not pressed:
			by += int(Input.is_action_just_pressed("fare_3")) - int(Input.is_action_just_pressed("fare_1"))
		if by != 0:
			_pad_done = true
			var apps := _apps()
			_show_app(apps[posmod(apps.find(_app) + signi(by), apps.size())], true)


## Is the Shift that is down meant for Tab, or is it the boost?
func _goes_back() -> bool:
	if _shift_t <= 0.0:
		return false
	var flying := false
	for a in ["throttle", "climb", "descend", "strafe_left", "strafe_right"]:
		flying = flying or Input.is_action_pressed(a)
	if flying and _shift_t > SHIFT_FRESH and not _shift_back:
		return false
	_shift_back = true
	return true


func _apps() -> Array:
	return APPS.filter(func(a: String) -> bool: return a != "navi" or navigator != null)


func _show_app(app: String, open: bool) -> void:
	_app = app
	_open = open
	_bank_from = 0
	_bank_shown = -1
	_navi_timer = 0.0
	_mail_from = 0
	_mail_new.clear()
	if open:   # filled before it's seen, not at the next tick (owner, 2027-01-01: the Radio app came up empty)
		match app:
			"messages":
				_refresh_mail()
			"bank":
				_refresh_bank()
			"navi":
				_find_stations()
				_refresh_navi()
			"radio":
				_refresh_radio()
	if open:
		Sfx.ui("k/select_001", -6.0, 1.2 + 0.15 * APPS.find(app))
	else:
		Sfx.ui("k/back_001", -6.0, 1.1)
	_refresh()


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
	if absf(a) >= 1.0:
		amount = ("+" if a > 0.0 else "−") + Economy.money(absf(a))
	if str(e.k) in HudKit.PENALTIES:
		_fined = true
	_bank_pill_label.text = ("%s %s" % [amount, tr(str(e.k))]).strip_edges()
	_bank_pill_label.add_theme_color_override("font_color", HudKit.GOOD if a > 0.0 else BANK_GREEN)
	_bank_pill_time = BANK_PILL_TIME
	_bank_shown = -1


## The statement: the balance on top, then the newest lines first (money moves only: debts are owed
## to the leasing company, the HUD shows them).
func _refresh_bank() -> void:
	var st: GameState = fares.get("state")
	var rows := _ledger()
	_bank_shown = rows.size()
	if _bank_from > 0:   # (what they are reading stays put as new entries come)
		_bank_from += maxi(rows.size() - _bank_size, 0)
	_bank_size = rows.size()
	_bank_from = clampi(_bank_from, 0, _bank_last())
	var acc := "#" + BANK_GREEN.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var out := _tabs("bank")   # balance, goal, debt, statement: each a block of its own with air round it (owner)
	if st:
		out += _gap(12) + "[font_size=24]%s[/font_size]" % _esc(tr("BANK_BALANCE") % Economy.money(st.money))
		if st.rule("goal"):
			var saved := st.money - st.debt
			var lit := clampi(ceili(saved / Economy.GOAL * 30.0 - 0.01), 0, 30)
			out += _gap(4) + "[font_size=14][color=%s]%s[/color][color=#3a4048]%s[/color]  [color=%s]%s[/color][/font_size]" % [
				"#" + HudKit.GOOD.to_html(false), "▬".repeat(lit), "▬".repeat(30 - lit), dim,
				_esc(tr("HUD_GOAL") % [Economy.money(saved), Economy.money(Economy.GOAL)])]
		if st.debt > 0.0:   # owed to the leasing company: pay it off early here
			var warn := "#" + HudKit.WARN.to_html(false)
			out += _gap(12) + "[color=%s]%s[/color]" % [warn, _esc(tr("BANK_DEBT_LINE") % Economy.money(st.debt))]
			out += "\n[font_size=14]%s[/font_size]" % _esc(tr("BANK_DEBT_KEYS") % Economy.money(minf(st.debt, Economy.DEBT_PAY_STEP)))
	out += _gap(16) + "[color=%s]%s[/color]" % [acc, _esc(tr("BANK_TITLE"))] + "\n"
	if rows.is_empty():
		out += "[color=%s]%s[/color]" % [dim, _esc(tr("BANK_EMPTY"))]
	else:
		out += "[table=4]"
		var lines := 0
		var day := -1
		var i := rows.size() - 1 - _bank_from
		while i >= 0:
			var e: Dictionary = rows[i]
			var when := GameState.when_of(float(e.m))
			if lines + (1 if when[0] == day else 2) > BANK_LINES:
				break
			if when[0] != day:   # the day once, over its entries
				day = when[0]
				lines += 1
				out += "[cell padding=0,4,12,4][color=%s]%s[/color][/cell][cell] [/cell][cell] [/cell][cell] [/cell]" % [acc, _esc(tr("BANK_DAY") % day)]
			var a := float(e.a)
			var amount := ("+" if a > 0.0 else "−") + Economy.money(absf(a))
			var col := HudKit.GOOD.to_html(false) if a > 0.0 else HudKit.INFO.to_html(false)
			out += "[cell padding=0,4,12,4][color=%s]%s[/color][/cell][cell padding=0,4,12,4]%s[/cell][cell padding=0,4,0,4][right][color=#%s][b]%s[/b][/color][/right][/cell][cell padding=14,4,0,4][right][color=%s]%s[/color][/right][/cell]" % [
				dim, "%02d:%02d" % [when[1], when[2]], _esc(tr(str(e.k))), col, _esc(amount), dim,
				_esc(Economy.money(float(e.b)))]
			lines += 1
			i -= 1
		out += "[/table]"
	var last := _bank_last()
	if last > 0:
		out += _gap(8) + "[color=%s]%s %s   %s[/color]" % [dim, "▲" if _bank_from > 0 else "△", "▼" if _bank_from < last else "▽", _esc(tr("BANK_SCROLL"))]
	out += _keys_line(_gap(12))
	_bank_text.text = out


## How far the statement scrolls: the entries before the last screenful.
func _bank_last() -> int:
	var rows := _ledger()
	var lines := 0
	var day := -1
	for i in rows.size():   # (the oldest first)
		var d := GameState.when_of(float((rows[i] as Dictionary).m))[0]
		lines += 1 if d == day else 2
		day = d
		if lines > BANK_LINES:
			return rows.size() - i
	return 0


func _bank_scroll(by: int) -> void:
	var to := clampi(_bank_from + by, 0, _bank_last())
	if to != _bank_from:
		_bank_from = to
		Sfx.ui("k/select_001", -14.0, 1.6)
		_refresh_bank()


## PgDn / PgUp a page; the pad's right (free here: 1 and 2 pay a debt) goes on to older ones, round to the newest again.
func _bank_keys() -> void:
	if Input.is_action_just_pressed("bank_older"):
		_bank_scroll(BANK_PAGE)
	elif Input.is_action_just_pressed("bank_newer"):
		_bank_scroll(-BANK_PAGE)
	elif Input.is_action_just_pressed("fare_3"):
		_bank_scroll(BANK_PAGE if _bank_from < _bank_last() else -_bank_from)


func _input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	var st: GameState = fares.get("state") if fares else null
	if b and b.pressed and _bank_panel and _bank_panel.is_visible_in_tree() and st and not st.paused and not st.over:
		if b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_bank_scroll(BANK_STEP)
		elif b.button_index == MOUSE_BUTTON_WHEEL_UP:
			_bank_scroll(-BANK_STEP)
	if b and b.pressed and _mail_panel and _mail_panel.is_visible_in_tree() and st and not st.paused and not st.over:
		if b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_mail_scroll(1)
		elif b.button_index == MOUSE_BUTTON_WHEEL_UP:
			_mail_scroll(-1)


# ---------------------------------------------------------------- Messages

func _mail_last() -> int:
	var st: GameState = fares.get("state")
	return maxi(st.inbox.size() - MAIL_LINES, 0) if st else 0


func _mail_scroll(by: int) -> void:
	var to := clampi(_mail_from + by, 0, _mail_last())
	if to != _mail_from:
		_mail_from = to
		Sfx.ui("k/select_001", -14.0, 1.6)
		_refresh_mail()


## Newest first, each in full: who, when, the text. Those on the screen count as read.
func _refresh_mail() -> void:
	var st: GameState = fares.get("state")
	if st == null:
		return
	_mail_from = clampi(_mail_from, 0, _mail_last())
	var acc := "#" + MAIL_LILAC.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var seen := visible and not st.paused and not st.over
	var out := "\n\n[color=%s][font_size=15]%s[/font_size][/color]" % [acc, _esc(tr("INBOX_TITLE"))]
	if st.inbox.is_empty():
		out += "\n\n[color=%s]%s[/color]" % [dim, _esc(tr("INBOX_EMPTY"))]
	for i in range(st.inbox.size() - 1 - _mail_from, maxi(st.inbox.size() - 1 - _mail_from - MAIL_LINES, -1), -1):
		var e: Dictionary = st.inbox[i]
		if seen and not bool(e.read):
			e.read = true
			_mail_new.append(e)
		var fresh := not bool(e.read) or _mail_new.any(func(n: Dictionary) -> bool: return is_same(n, e))
		var k := str(e.k)
		var args: Array = (e.a as Array).map(func(v: Variant) -> Variant: return v if v is String else Economy.money(float(v)))
		var text := tr("INBOX_" + k)
		out += "\n\n[color=%s][b][font_size=17]%s[/font_size][/b][/color]   [color=%s]%s[/color]" % [acc, _esc(tr(str(e.from))),
			dim, _esc(GameState.when_text(float(e.m)))]
		if fresh:
			out += "   [color=%s]● %s[/color]" % [acc, _esc(tr("INBOX_NEW"))]
		out += "\n" + _esc(text % args if not args.is_empty() else text)
		if k.begins_with("PERMIT_") and st.has(k.trim_prefix("PERMIT_").to_lower()):   # old news by now
			out += "\n[color=#%s]%s[/color]" % [HudKit.GOOD.to_html(false), _esc(tr("DEPOT_HAVE"))]
	var last := _mail_last()
	if last > 0:
		out += _gap(8) + "[color=%s]%s %s   %s[/color]" % [dim, "▲" if _mail_from > 0 else "△", "▼" if _mail_from < last else "▽", _esc(tr("BANK_SCROLL"))]
	out += _keys_line()
	out = _tabs("messages") + out   # (after the reading, so its own count is right)
	if out != _mail_text.text:
		_mail_text.text = out


## A line break with about `px` of empty space (BBCode has no margins: an empty line in a small font).
static func _gap(px: int) -> String:
	return "\n[font_size=%d] [/font_size]\n" % px


## The phone's apps as tabs on top of either screen, the open one lit (_tabs).
## The last line of every app: the phone's own keys.
func _keys_line(before := "\n\n") -> String:
	return before + "[color=#%s]%s[/color]" % [HudKit.DIM.to_html(false), _esc(tr("PHONE_KEYS"))]


func _tabs(active: String) -> String:
	var on := "#" + (PhoneIcons.COLORS[active] as Color).to_html(false)
	var off := "#" + HudKit.DIM.to_html(false)
	var names := {"farewell": "FAREWELL", "bank": "SMOGBANK", "navi": "NAVI", "radio": "RADIO", "messages": "MESSAGES"}
	var st: GameState = fares.get("state")
	var unread := st.unread() if st else 0
	var parts: Array[String] = []
	for app: String in _apps():
		var tab := "[img width=16 height=16 color=%s]%s[/img]\u2060\u00a0[color=%s]%s[/color]" % [
			on if app == active else off, PhoneIcons.path(app), on if app == active else off, ("[b]%s[/b]" if app == active else "%s") % names[app]]
		if app == "messages" and unread > 0:
			tab += " [color=#%s][b]%d[/b][/color]" % [MAIL_LILAC.to_html(false), unread]
		parts.append(tab)
	return "[font_size=13]%s[/font_size]" % "     ".join(parts)


func _refresh() -> void:
	var offers: Array = fares.get("offers")
	var stage := int(fares.get("stage"))
	var routing := navigator != null and bool(navigator.call("navi_on"))
	if stage != 0:
		_pill_label.text = tr("PHONE_PILL_RIDE")
	elif routing:
		_pill_label.text = _goal_text()
	elif offers.is_empty():
		_pill_label.text = tr("PHONE_PILL_EMPTY")
	else:
		_pill_label.text = Plural.n(offers.size(), "WORD_OFFERS")
	var st: GameState = fares.get("state")
	var unread := st.unread() if st else 0
	if unread > _unread:
		_pulse = PULSE_TIME
	_unread = unread
	_badges(offers if stage == 0 else [], stage != 0, routing, unread)
	_pill_label.text += "   " + KeyCaps.cap("Tab")

	var job := "#" + HudKit.JOB.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var out := _tabs("farewell")
	if st:   # the driver's profile: name, rating, rides taken to the drop-off
		out += "\n\n[font_size=20]%s[/font_size]   [color=#%s]★ %.2f[/color]   [color=%s]%s[/color]" % [
			_esc(Career.shown_name(st.driver_name)), HudKit.rating_color(st.rating(), HudKit.JOB).to_html(false),
			st.rating(), dim, _esc(Plural.n(st.completed, "WORD_RIDES"))]
	_offers.visible = stage == 0
	if stage != 0:   # on a ride: the ride itself, no offers until the drop-off
		var fare: Dictionary = fares.get("fare")
		if not fare.is_empty():
			out += "\n\n[font_size=20][color=%s][b]%s[/b][/color][/font_size]" % [job, _esc(tr("PHONE_ON_RIDE"))]
			out += "\n[font_size=22]%s[/font_size]   [color=%s]★%.1f[/color]" % [_esc(Passengers.name_text(fare.get("name", {}))),
				dim, float(fare.get("passenger_rating", 5.0))]
			out += "\n" + _esc(StopNames.display_name(fare.pickup_info) + "  →  " + StopNames.display_name(fare.dropoff_info))
			out += "\n" + _esc(Economy.money(float(fare.price)))
		out += "\n\n[color=%s]%s[/color]" % [dim, _esc(tr("PHONE_ON_RIDE_NOTE"))]
		if stage == 1:
			out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("PHONE_CALL_OFF") % Economy.money(Economy.CALL_OFF_FEE))]
		out += _keys_line()
		_show_photo(fare if stage == 2 else {})
		if out != _text.text:
			_text.text = out
		return
	_show_photo({})
	out += _permit_line(st)
	if routing:   # offers keep coming in, but can't be taken until the route is done or cancelled
		out += "\n\n[color=#%s]%s[/color]" % [NAVI_TEAL.to_html(false), _esc(tr("PHONE_NAVI_LOCK") % _goal_text())]
	if out != _text.text:
		_text.text = out
	_offers.modulate.a = OFFERS_LOCKED if routing else 1.0
	out = "\n[color=%s][font_size=15]%s[/font_size][/color]" % [job, _esc(tr("PHONE_TITLE"))]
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
			tags.append("[color=#d9a066]%s[/color]" % _esc(tr("TAG_SMOG")))
		if "Crown" in layers:
			tags.append("[color=#f2c75c]%s[/color]" % _esc(tr("TAG_CROWN")))
		if "Suburbs" in layers:
			tags.append("[color=#7fd6c8]%s[/color]" % _esc(tr("TAG_SUBURBS")))
		var who := _esc(Passengers.name_text(o.get("name", {})))   # a name, not the type: you see who at the pickup
		out += "\n\n[font_size=22][color=%s]%s   %s[/color][/font_size]   [color=%s]%s  ★%.1f[/color]   %s" % [
			job, KeyCaps.cap(str(i + 1)), Economy.money(o.price), dim, who, o.passenger_rating, "  ".join(tags)]
		out += "\n" + _esc(StopNames.display_name(o.pickup_info) + "  →  " + StopNames.display_name(o.dropoff_info))
		out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("PHONE_OFFER_2") % [Economy.distance(to_pickup),
			World.floor_at(pickup.y), Economy.distance(o.trip)])]
	out += "\n\n[color=%s]%s   ·   %s[/color]" % [dim, _esc(tr("PHONE_NEW_IN") % maxi(0, int(fares.get("offer_timer")))),
		_esc(tr("PHONE_HINT"))] + _keys_line(_gap(8))
	if out != _offers.text:
		_offers.text = out


## Farewell, before the permits: how far the next one is, or that it's waiting at the depot.
func _badges(offers: Array, riding: bool, routing: bool, unread: int) -> void:
	if _panel.visible:
		_seen = offers.duplicate()
	if _bank_panel.visible:
		_fined = false
	var fresh := offers.filter(func(o: Dictionary) -> bool: return not _seen.any(func(s: Dictionary) -> bool: return is_same(o, s))).size()
	var off := PhoneIcons.OFF
	_icons.show_state(_apps(), {
		"farewell": [HudKit.JOB if riding or not offers.is_empty() else off, str(fresh) if fresh > 0 else ""],
		"messages": [MAIL_LILAC if unread > 0 else off, str(unread) if unread > 0 else ""],
		"bank": [BANK_GREEN if _fined else off, "." if _fined else ""],
		"navi": [NAVI_TEAL if routing else off, ""],
		"radio": [RADIO_PINK if radio and radio.on() != "" else off, ""]})


func _permit_line(st: GameState) -> String:
	if st == null or Career.tutorial or (st.has("smog") and st.has("crown")):
		return ""
	var ready := st.completed >= Economy.PERMIT_RIDES
	var text := ""
	if not ready:
		text = tr("PHONE_PERMIT_WAIT_BOTH" if not st.has("smog") else "PHONE_PERMIT_WAIT_CROWN") % [st.completed, Economy.PERMIT_RIDES]
	elif not st.has("smog"):
		text = tr("PHONE_PERMIT_SMOG")
	else:
		text = tr("PHONE_PERMIT_CROWN") % Economy.money(Economy.CROWN_PERMIT_PRICE)
	var now := ready and (not st.has("smog") or st.money >= Economy.CROWN_PERMIT_PRICE)   # (there to be had)
	return "\n\n[color=#%s]%s[/color]" % [(HudKit.GOOD if now else HudKit.DIM).to_html(false), _esc(text)]


## The rider's photo beside the ride card once they're on board (`fare` empty: none). Made once per ride.
func _show_photo(fare: Dictionary) -> void:
	var id := "" if fare.is_empty() else "%s|%s" % [fare.get("name", {}), fare.get("pickup", Vector3.ZERO)]
	_photo.visible = id != "" and _photo.texture != null and _photo_of == id
	_text.custom_minimum_size.x = WIDTH - PHOTO.x - 12.0 if _photo.visible else WIDTH
	if id == "" or _photo_of == id:
		return
	_photo_of = id
	_photo.texture = null
	_portrait.snap(int(fare.get("caller_look", 0)), func(tex: Texture2D) -> void:
		if _photo_of == id:
			_photo.texture = tex)


# ---------------------------------------------------------------- Navi

## 1-3: route to the nearest fuel / food / pods (the same key again: the next nearest). Home is H, phone or no phone
## (navigator.gd; owner 2026-12-26).
## 0 (route_cancel) works without the phone too: navigator.gd.
func _navi_keys() -> void:
	for i in 3:
		if Input.is_action_just_pressed("pick_%d" % (i + 1)):
			navigator.call("route_to", NAVI_KINDS[i])
			Sfx.ui("k/confirmation_001", -8.0)
			_navi_timer = 0.0
	# (4 is the cheap repair on the garage pad, L3 the tow with an empty tank)
	if Input.is_action_just_pressed("navi_depot") and not car.call("is_at_garage") and float(needs.get("fuel")) > 0.0:
		navigator.call("route_to", "depot")
		Sfx.ui("k/confirmation_001", -8.0)
		_navi_timer = 0.0


func _find_stations() -> void:
	var p := car.global_position
	for kind: String in ["fuel", "food", "pod"]:
		_navi_lists[kind] = Stations.nearby(navigator.call("kind_type", kind), p, 3)   # navigator.NAVI_CHOICES


## Where the route leads, for the pill and the Farewell lock line ("Fuel · 380 m").
func _goal_text() -> String:
	var t: Vector3 = navigator.call("goal_target")
	var p := car.global_position
	var d := Economy.distance(Vector2(t.x - p.x, t.z - p.z).length())
	if bool(navigator.get("home")):
		return "%s \u00b7 %s" % [tr("NAVI_HOME"), d]
	return "%s \u00b7 %s" % [navigator.call("service_name"), d]


func _refresh_navi() -> void:
	var teal := "#" + NAVI_TEAL.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var p := car.global_position
	var service: Dictionary = navigator.get("service")
	var on_ride := int(fares.get("stage")) != 0
	var out := _tabs("navi") + "\n\n[color=%s][font_size=15]%s[/font_size][/color]" % [teal, _esc(tr("NAVI_TITLE"))]
	for i in NAVI_KINDS.size():
		var kind: String = NAVI_KINDS[i]
		var st := {}
		var to: Vector3
		var price := ""
		var state_note := ""
		if kind == "home":
			to = navigator.call("home_target")
			price = tr("NAVI_FREE")
		elif kind == "depot":
			st = navigator.DEPOT
			to = st.pos
			price = tr("NAVI_DEPOT_NOTE")
		else:
			var list: Array = _navi_lists.get(kind, [])
			if not service.is_empty() and int(service.type) == navigator.call("kind_type", kind):
				st = service   # the one routed to, even if it's no longer the nearest
			elif not list.is_empty():
				st = list[0]
			if not st.is_empty():
				to = st.pos
			match kind:
				"fuel":
					state_note = tr("NAVI_TANK") % int(float(needs.get("fuel")) / Economy.FUEL_TANK * 100.0)
					price = tr("NAVI_FILL") % Economy.money(maxf(0.0, Economy.FUEL_TANK - float(needs.get("fuel"))) * Economy.FUEL_PRICE)
				"food":
					state_note = tr("NAVI_HUNGER") % int(needs.get("hunger"))
					if not st.is_empty():
						price = Economy.money(Stations.meal_price(to.y))
				"pod":
					state_note = tr("NAVI_FATIGUE") % int(needs.get("fatigue"))
					price = Economy.money(Economy.POD_PRICE)
		var active := (kind == "home" and bool(navigator.get("home"))) or (not st.is_empty() and st == service)
		var head := "[color=%s][b]%s[/b][/color]   [b]%s[/b]" % [teal, KeyCaps.cap("H" if kind == "home" else str(i + 1)), _esc(tr("NAVI_" + kind.to_upper()))]
		if state_note != "":
			head += "  [color=%s]\u00b7 %s[/color]" % [dim, _esc(state_note)]
		if active:
			head += "   [color=%s]\u25c0 %s[/color]" % [teal, _esc(tr("NAVI_ON"))]
		out += "\n\n" + head
		if kind != "home" and st.is_empty():
			out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("NAVI_NONE"))]
			continue
		var d := Economy.distance(Vector2(to.x - p.x, to.z - p.z).length())
		var line := "%s %s \u00b7 %s" % [needs.call("direction_arrow", to), d, needs.call("floor_text", to)]
		if kind == "food":
			line += " \u00b7 " + Stations.display_name(st)
		out += "\n%s   [color=%s]%s[/color]" % [_esc(line), dim, _esc(price)]
	var hint := tr("NAVI_HINT_RIDE") if on_ride else tr("NAVI_HINT")
	out += "\n\n[color=%s]%s[/color]" % [dim, _esc(hint)] + _keys_line(_gap(8))
	if out != _navi_text.text:
		_navi_text.text = out


# ---------------------------------------------------------------- Radio

const RADIO_HOLD := 0.4   # s: held this long = the auto scan
var _seek := 0            # which way is being pressed
var _seek_t := 0.0

## Left / right, as on a car receiver (owner, 2026-12-30): held = the auto scan that way, a tap = one step by hand. 1 / 2 (pad: D-pad down) = a channel, again = off.
func _radio_keys(delta: float) -> void:
	for way: int in [-1, 1]:
		if Input.is_action_just_pressed("radio_up" if way > 0 else "radio_down"):
			_seek = way
			_seek_t = 0.0
	var was := radio.on()
	if was == "mp3" and _seek != 0:   # an MP3: the one before / the next
		radio.skip(_seek)
		_seek = 0
		_refresh_radio()
	if _seek != 0:
		if Input.is_action_pressed("radio_up" if _seek > 0 else "radio_down"):
			_seek_t += delta
			if _seek_t >= RADIO_HOLD:
				radio.scan(_seek)
				_seek = 0
		else:
			radio.nudge(_seek)
			_seek = 0
			_refresh_radio()
	for i in Radio.CHANNELS.size():
		if Input.is_action_just_pressed("radio_%d" % (i + 1)):
			radio.tune(Radio.CHANNELS[i])
	if Input.is_action_just_pressed("radio_next"):
		var all: Array = Radio.CHANNELS + ([] if radio.songs().is_empty() else ["mp3"])
		var at := all.find(was) + 1
		radio.tune(all[at] if at < all.size() else "")
	if Input.is_action_just_pressed("radio_mp3") and not radio.songs().is_empty():
		radio.tune("mp3")
	if Input.is_action_just_pressed("radio_off"):
		radio.switch()
	if radio.on() != was:
		Sfx.ui("k/select_001" if radio.on() != "" else "k/back_001", -8.0, 0.8)
		_refresh_radio()
	elif radio.moving() or Input.is_action_pressed("radio_louder") or Input.is_action_pressed("radio_quieter"):
		_refresh_radio()


## The frequency and what is there; under it the FM band as a strip of ticks: the needle pink, the two channels' places brighter.
func _dial_strip() -> String:
	const TICKS := 33
	var at := radio.frequency()
	var cell := func(f: float) -> int: return clampi(int((f - Radio.FM.x) / (Radio.FM.y - Radio.FM.x) * TICKS), 0, TICKS - 1)
	var homes := Radio.FREQ.values().map(cell)
	var needle: int = cell.call(at) if at > 0.0 else -1
	var out := ""
	for i in TICKS:
		out += "[color=#%s]▮[/color]" % (RADIO_PINK.to_html(false) if i == needle else "aab4c4" if i in homes else "3a4048")
	var words := _esc(_dial_words())
	return ("[b]%s[/b]   %s" % [_esc(tr("RADIO_MHZ") % at), words] if at > 0.0 else "[b]%s[/b]" % words) + "\n[font_size=13]%s[/font_size]" % out


## What the needle is at, in words.
func _dial_words() -> String:
	var id := radio.heard()
	if id == "":
		return tr("RADIO_OFF")
	if id == "mp3":
		return "MP3"
	if radio.moving():
		return tr("RADIO_SCANNING")
	if id != "scanner":
		return tr("RADIO_" + id.to_upper()) if radio.signal_now(id) >= Radio.HEARD else tr("RADIO_STATIC")
	return tr("RADIO_DISTANT" if radio.listening() else "RADIO_STATIC")


## The dial, then the assigned channels: name and signal bars, frequency, what is on, where it can be heard.
func _refresh_radio() -> void:
	var pink := "#" + RADIO_PINK.to_html(false)
	var dim := "#" + HudKit.DIM.to_html(false)
	var out := _tabs("radio") + "\n\n" + _dial_strip()
	if radio.on() != "mp3":   # (what < > do stands by the thing they change; owner, 2027-01-01)
		out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("RADIO_DIAL_HINT"))]
	var loud := roundi(Career.volume("music") * 20.0)
	out += "\n\n%s   [font_size=13][color=%s]%s[/color][color=#3a4048]%s[/color][/font_size]   [color=%s]%s / %s[/color]" % [
		_esc(tr("RADIO_VOLUME") % (loud * 5)), pink, "▮".repeat(ceili(loud * 0.75)), "▮".repeat(15 - ceili(loud * 0.75)), dim, KeyCaps.cap("-"), KeyCaps.cap("+")]
	out += "\n\n[color=%s][font_size=15]%s[/font_size][/color]" % [pink, _esc(tr("RADIO_CHANNELS"))]
	for i in Radio.CHANNELS.size():
		var id: String = Radio.CHANNELS[i]
		var s := radio.signal_now(id)
		var bars := clampi(ceili(s * 5.0 - 0.05), 0, 5)
		var head := "[color=%s][b]%s[/b][/color]   [b]%s[/b]   [font_size=14][color=%s]%s[/color][color=#3a4048]%s[/color][/font_size]" % [
			pink, KeyCaps.cap(str(i + 1)), _esc(tr("RADIO_" + id.to_upper())), pink if bars > 0 else dim, "▮".repeat(bars), "▮".repeat(5 - bars)]
		if radio.on() == id or radio.heard() == id:
			head += "   [color=%s]◀ %s[/color]" % [pink, _esc(tr("RADIO_ON"))]
		out += "\n\n" + head
		var now := radio.program(id)
		var what := tr("RADIO_%s_NOTE" % id.to_upper())
		if s < Radio.HEARD:
			what = tr("RADIO_NO_SIGNAL") + " · " + what
		elif not now.is_empty():
			what = "♪ " + str(Radio.TITLES.get(now.id, now.id)) + " · " + what
		out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("RADIO_MHZ") % float(Radio.FREQ[id]) + " · " + what)]
	var all := radio.songs()
	out += "\n\n[color=%s][b]%s[/b][/color]   [b]MP3[/b]" % [pink, KeyCaps.cap("4")]
	if radio.on() == "mp3":
		out += "   [color=%s]◀ %s[/color]" % [pink, _esc(tr("RADIO_ON"))]
	var note := tr("RADIO_MP3_NONE")
	if not all.is_empty():
		note = "♪ %s · %d / %d · %s" % [Radio.TITLES[radio.song()], all.find(radio.song()) + 1, all.size(), tr("RADIO_MP3_NOTE")]
	out += "\n[color=%s]%s[/color]" % [dim, _esc(note)]
	if radio.on() == "mp3":
		out += "\n[color=%s]%s[/color]" % [dim, _esc(tr("RADIO_MP3_HINT"))]
	out += "\n\n[color=%s]%s[/color]" % [dim, _esc(tr("RADIO_HINT") % tr("RADIO_TURN_ON" if radio.on() == "" else "RADIO_TURN_OFF"))] + _keys_line(_gap(8))
	if out != _radio_text.text:
		_radio_text.text = out


## Plain text inside BBCode: a "[" in a name must not start a tag.
static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
