extends CanvasLayer
## In-flight HUD. Each kind of information has one fixed place and one look (HudKit colours):
##   A  top-left       career: day/clock, money (changes fly in next to it, Crown toll), rating;
##                     lease countdown, strikes, debt, unpaid fines; fatigue / hunger / rage meters
##   D  centre         notices: what just happened (state.say level "feed": slept, refuelled, paid...),
##                     big pale-yellow text centred above the car, max FEED_MAX, gone in FEED_TIME
##   B  top centre     compass (HudKit.Compass: a small ring slice with N/E/S/W turning with the car),
##                     directive (next turn + floors, taxi yellow) while routing; police bar (heat)
##   C  under B        banners: "good" / "warn" / "danger" messages, max 2 at once (more wait their
##                     turn), the same id refreshes one banner; out of fuel / sonar down stay up
##                     while they last
##   F  top-right      job card under the mirror (pick up / drop off / route home)
##   H  right edge     altimeter tape (layers, you, the target floor, home)
##   J  bottom-right   flight cluster: speed (+ limit), floor, layer; fuel, hull, sonar
##   I  bottom centre  key prompts ([T] tow, [V] breathe, [G] repair, ...), max 2, most urgent first
## The phone (phone.gd) and the mirror (rear_view.gd) are their own layers; in the mirror's split
## mode the bottom row sits on the mirror's top edge.

var car: CharacterBody3D
var state: GameState
var fares: Node
var navigator: Node
var needs: Node
var police: Node
var talk: Node                       # RideTalk: its subtitle strip sits between the mirror and the job card
var mirror: CanvasLayer
var depot: Node                      # the counter at the leasing depot (depot.gd)
var garage_prompts: Array[Dictionary] = []   # set by main on the garage pad: {key, text, enabled, note}

const M := 20.0                      # screen margin
const TOP_W := 540.0                 # top centre column and job card width (= the mirror's)
const CAREER_W := 440.0
const GOAL_W := 200.0
const DELTA_SHOWN := 2
const DELTA_TIME := 3.0               # s a money move stays next to the balance
const FEED_TIME := 5.0
const FEED_MAX := 3
const FEED_Y := 0.34                 # notices end this far down the screen (above the car)
const FEED_W := 760.0
const FEED_GAP := 14                 # space between two notices
const BANNER_MAX := 2
const QUEUE_MAX := 4
const BANNER_TIME := {"good": 4.0, "warn": 6.0, "danger": 8.0}
const BANNER_ICON := {"good": "✔", "warn": "⚠", "danger": "✖"}
const MIRROR_INSET_BOTTOM := 205.0   # rear_view.gd INSET rect bottom + frame

# A career
var _career: VBoxContainer
var _day: Label
var _money: Label
var _delta: HBoxContainer            # money moves: "-$12 Fuel", one label each
var _goal_row: HBoxContainer
var _goal_bar: HudKit.Meter
var _goal_text: Label
var _rating: Label
var _toll: Label
var _lease: Label
var _strikes: Label
var _debt: Label
var _fines: Label
var _needs_card: Control
var _meters := {}                    # "fatigue" / "hunger" / "rage" -> HudKit.NeedGauge
var _deltas: Array[Dictionary] = []  # {amount, key, time, label}
# D feed
var _feed_box: VBoxContainer
var _feed: Array[Dictionary] = []    # {label, time}
# B / C top centre
var _top: VBoxContainer
var _compass: HudKit.Compass
var _directive: Label
var _police_panel: PanelContainer
var _police_label: Label
var _bust_row: HBoxContainer
var _bust_label: Label
var _bust_meter: HudKit.Meter
var _banner_box: VBoxContainer
var _banners: Array[Dictionary] = [] # shown: {key, text, level, until, node, label}
var _queue: Array[Dictionary] = []
# F job
var _job: PanelContainer
var _job_head: Label
var _job_name: Label
var _job_addr: Label
var _job_info: Label
var _patience_row: HBoxContainer
var _patience_label: Label
var _patience: HudKit.Meter
var _challenge_row: VBoxContainer
var _challenge_label: Label
var _challenge: HudKit.Meter
# H, J, I
var _tape: HudKit.Tape
var _cluster: PanelContainer
var _speed: Label
var _unit: Label
var _limit: Label
var _floor: Label
var _layer: Label
var _fuel_row: HBoxContainer
var _fuel_label: Label
var _fuel_meter: HudKit.Meter
var _fuel_note: Label
var _hull: Label
var _sonar: Label
var _prompts: HBoxContainer
var _prompt_sig := ""
# police chase: red/blue screen edges
var _edges: Control
var _chase := false
var _was_ceiling := false
var _now := 0.0                      # seconds of HUD time (stops with the tree, unlike the wall clock)


func _ready() -> void:
	layer = 2   # above the mirror inset
	_edges = Control.new()
	_edges.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edges.draw.connect(_draw_edges)
	add_child(_edges)
	_build_career()
	_build_top()
	_build_job()
	_tape = HudKit.Tape.new()
	add_child(_tape)
	_build_cluster()
	_prompts = HudKit.hbox(14, self)
	state.moved.connect(_on_moved)
	state.message.connect(_on_message)
	state.game_over.connect(_on_game_over)


# ---------------------------------------------------------------- building

const NEEDS_GAP := 8.0   # px more between the lease / debt line and the needs card


func _build_career() -> void:
	_career = HudKit.vbox(4, self)
	_career.position = Vector2(M, 14.0)
	var r1 := HudKit.hbox(16, _career)
	_day = HudKit.label(20, HudKit.INFO, r1)
	_money = HudKit.label(22, HudKit.INFO, r1)
	_rating = HudKit.label(20, HudKit.INFO, r1)
	_toll = HudKit.label(17, HudKit.DANGER, r1)
	# Money moves fly in right under the money: their own line, kept even when empty (nothing jumps), which is
	# also the gap between the main line and the goal; the lease / debt line sits under the goal, then a gap
	# before the needs card (owner, 2026-12-21).
	_delta = HudKit.hbox(14, _career)
	_delta.custom_minimum_size.y = 22.0
	_goal_row = HudKit.hbox(10, _career)   # the way to the goal
	_goal_bar = HudKit.Meter.new(GOAL_W, 6.0, 50)
	_goal_row.add_child(_goal_bar)
	_goal_text = HudKit.label(15, HudKit.INFO, _goal_row)   # (white: grey was hard to read, owner 2026-12-21)
	var r2 := HudKit.hbox(16, _career)
	_lease = HudKit.label(16, HudKit.INFO, r2)
	_strikes = HudKit.label(16, HudKit.DANGER, r2)
	_debt = HudKit.label(16, HudKit.WARN, r2)
	_fines = HudKit.label(16, HudKit.DANGER, r2)
	var gap := Control.new()
	gap.custom_minimum_size.y = NEEDS_GAP
	_career.add_child(gap)
	# The driver's needs sit in the same dark card as the flight cluster, with the same bars.
	var needs_card := HudKit.panel(HudKit.BG, Color(1, 1, 1, 0.12), 1, 12.0)
	_needs_card = needs_card
	needs_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_career.add_child(needs_card)
	var r3 := HudKit.hbox(18, needs_card)
	for n in ["fatigue", "hunger", "rage"]:
		var g := HudKit.NeedGauge.new(n)
		r3.add_child(g)
		_meters[n] = g
	needs_card.visible = needs != null
	_feed_box = HudKit.vbox(FEED_GAP, self)


func _build_top() -> void:
	_top = HudKit.vbox(8, self)
	_top.custom_minimum_size.x = TOP_W
	_compass = HudKit.Compass.new()
	_compass.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_top.add_child(_compass)
	_directive =HudKit.label(22, HudKit.JOB, _top)
	_directive.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_police_panel = HudKit.panel(Color(0.14, 0.02, 0.03, 0.85), HudKit.DANGER, 2, 10.0)
	_top.add_child(_police_panel)
	var pv := HudKit.vbox(6, _police_panel)
	_police_label = HudKit.label(20, HudKit.DANGER, pv)
	_police_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bust_row = HudKit.hbox(10, pv)
	_bust_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bust_label = HudKit.label(16, HudKit.INFO, _bust_row)
	_bust_meter = HudKit.Meter.new(200.0)
	_bust_row.add_child(_bust_meter)
	_banner_box = HudKit.vbox(8, _top)


func _build_job() -> void:
	_job = HudKit.panel(HudKit.BG, Color(HudKit.JOB, 0.55), 1, 12.0)
	_job.custom_minimum_size.x = TOP_W
	add_child(_job)
	var v := HudKit.vbox(3, _job)
	_job_head = HudKit.label(15, HudKit.JOB, v)
	_job_name = HudKit.label(22, HudKit.INFO, v)
	_job_addr = HudKit.label(16, HudKit.DIM, v)
	_job_info = HudKit.label(18, HudKit.INFO, v)
	for l: Label in [_job_name, _job_addr, _job_info]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
	_patience_row = HudKit.hbox(10, v)
	_patience_label = HudKit.label(15, HudKit.DIM, _patience_row)
	_patience = HudKit.Meter.new(240.0)
	_patience_row.add_child(_patience)
	_challenge_row = HudKit.vbox(2, v)   # a passenger's open challenge (Shady tail, Streamer dare) until done
	_challenge_label = HudKit.label(16, HudKit.WARN, _challenge_row)
	_challenge = HudKit.Meter.new(TOP_W - 40.0)
	_challenge_row.add_child(_challenge)
	_challenge_row.visible = false


func _build_cluster() -> void:
	_cluster = HudKit.panel(HudKit.BG, Color(1, 1, 1, 0.12), 1, 12.0)
	_cluster.custom_minimum_size.x = 360.0
	add_child(_cluster)
	var v := HudKit.vbox(6, _cluster)
	var r1 := HudKit.hbox(8, v)
	_speed = HudKit.label(44, HudKit.INFO, r1)
	var sv := HudKit.vbox(0, r1)
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	_unit = HudKit.label(14, HudKit.DIM, sv)
	_limit = HudKit.label(14, HudKit.DIM, sv)
	_spacer(r1)
	var fv := HudKit.vbox(0, r1)
	fv.alignment = BoxContainer.ALIGNMENT_CENTER
	_floor = HudKit.label(26, HudKit.INFO, fv)
	_floor.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_layer = HudKit.label(14, HudKit.DIM, fv)
	_layer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fuel_row = HudKit.hbox(8, v)
	_fuel_label = HudKit.label(15, HudKit.DIM, _fuel_row)
	_fuel_meter = HudKit.Meter.new(130.0)
	_fuel_row.add_child(_fuel_meter)
	_fuel_note = HudKit.label(15, HudKit.WARN, _fuel_row)
	var r3 := HudKit.hbox(8, v)
	_hull = HudKit.label(16, HudKit.INFO, r3)
	_spacer(r3)
	_sonar = HudKit.label(16, HudKit.GOOD, r3)


func _spacer(parent: Node) -> void:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	_now += delta
	if not car:
		return
	var vs := get_viewport().get_visible_rect().size
	var now := _now
	var inside := needs != null and bool(needs.get("at_home"))
	var mode: int = int(mirror.get("mode")) if mirror else 0
	var inset := mode == 0
	var split := mode == 1
	var bottom := vs.y * 0.7 - 12.0 if split else vs.y - M

	_update_career(now)
	_feed_box.reset_size()
	_feed_box.position = Vector2((vs.x - FEED_W) / 2.0, vs.y * FEED_Y - _feed_box.size.y)
	_update_feed(now)

	_update_top(now, inside)
	var left := M + CAREER_W + M
	var right := vs.x - M - TOP_W - M
	_top.position = Vector2(left + maxf(0.0, (right - left - TOP_W) / 2.0), 6.0)
	_compass.visible = not inside
	if _compass.visible:
		_update_compass()

	var job_on := not inside and _update_job()
	var job_y := MIRROR_INSET_BOTTOM + 9.0 if inset else 18.0
	if talk:
		job_y += float(talk.call("strip_height"))
	_job.visible = job_on
	_job.reset_size()
	_job.position = Vector2(vs.x - M - TOP_W, job_y)

	_cluster.visible = not inside
	_update_cluster()
	_cluster.reset_size()
	_cluster.position = Vector2(vs.x - M - _cluster.size.x, bottom - _cluster.size.y)

	var tape_top := (job_y + _job.size.y if job_on else (MIRROR_INSET_BOTTOM if inset else 18.0)) + 16.0
	var tape_bottom := _cluster.position.y - 16.0
	_tape.visible = not inside and not split and tape_bottom - tape_top > 140.0
	if _tape.visible:
		_update_tape()
		_tape.position = Vector2(vs.x - M - _tape.custom_minimum_size.x, tape_top)
		_tape.size = Vector2(_tape.custom_minimum_size.x, tape_bottom - tape_top)
		_tape.queue_redraw()

	_update_prompts(inside)
	_prompts.reset_size()
	_prompts.position = Vector2((vs.x - _prompts.size.x) / 2.0, bottom - _prompts.size.y)

	_edges.queue_redraw()


# ---------------------------------------------------------------- A career

func _update_career(now: float) -> void:
	_day.text = tr("HUD_DAY") % [state.day(), state.clock_text()]
	_money.text = Economy.money(state.money)
	_money.add_theme_color_override("font_color", HudKit.DANGER if state.money < 0.0 else HudKit.INFO)
	_rating.text = tr("HUD_RATING") % state.rating()
	_rating.add_theme_color_override("font_color", HudKit.rating_color(state.rating()))

	for e in _deltas.duplicate():
		var left := DELTA_TIME - (now - float(e.time))
		var l: Label = e.label
		if left <= 0.0:
			l.queue_free()
			_deltas.erase(e)
			continue
		var a := float(e.amount)
		l.visible = absf(a) >= 1.0 and _deltas.find(e) >= _deltas.size() - DELTA_SHOWN
		l.text = ("+" if a > 0.0 else "−") + Economy.money(absf(a)) + " " + tr(str(e.key))
		l.modulate.a = clampf(left / 0.6, 0.0, 1.0)

	# What counts towards the goal: the balance less the debt (GameState.earn).
	_goal_row.visible = state.rule("goal")
	var saved := state.money - state.debt
	_goal_bar.set_value(clampf(saved / Economy.GOAL * 100.0, 0.0, 100.0), HudKit.GOOD)
	_goal_text.text = tr("HUD_GOAL") % [Economy.money(saved), Economy.money(Economy.GOAL)]

	var crown := needs != null and bool(needs.call("in_crown"))
	_toll.visible = crown
	_toll.text = "−%s/s" % Economy.money(Economy.CROWN_TOLL_PER_SECOND)

	var left_min := 1440.0 - fposmod(state.total_minutes, 1440.0)
	var due: float = (float(Economy.LEASE) if state.rule("lease") else 0.0) + minf(state.debt, Economy.DEBT_INSTALMENT)
	_lease.visible = due > 0.0
	_lease.text = tr("HUD_LEASE") % [Economy.money(due), "%d:%02d" % [int(left_min / 60.0), int(left_min) % 60]]
	var short := state.money < due
	_lease.add_theme_color_override("font_color", (HudKit.DANGER if left_min < 120.0 else HudKit.WARN) if short else HudKit.INFO)
	_lease.modulate.a = HudKit.pulse() if short and left_min < 120.0 else 1.0
	_strikes.visible = state.strikes > 0
	_strikes.text = tr("HUD_STRIKES_SHORT") % ("●".repeat(state.strikes) + "○".repeat(maxi(0, Economy.MAX_STRIKES - state.strikes)))
	_debt.visible = state.debt > 0.0
	_debt.text = tr("HUD_DEBT_SHORT") % Economy.money(state.debt)
	var warrant := float(police.get("warrant")) if police else 0.0
	_fines.visible = warrant > 0.0
	_fines.text = tr("HUD_FINES") % Economy.money(warrant)

	if needs:
		for n: String in _meters:
			(_meters[n] as HudKit.NeedGauge).set_state(float(needs.get(n)), needs.call("level_of", n))
			(_meters[n] as HudKit.NeedGauge).visible = state.rule(n)
		_needs_card.visible = state.rule("fatigue") or state.rule("hunger") or state.rule("rage")


## Money moved: it flies in next to the balance with what it was for. Several quick ones of a kind (the pump)
## add up; the Crown toll has its own line.
func _on_moved(amount: float, what: String) -> void:
	if what == "BANK_TOLL":
		return
	for e in _deltas:
		if str(e.key) == what and _now - float(e.time) < 0.5:
			e.amount = float(e.amount) + amount
			e.time = _now
			return
	var color := HudKit.GOOD if amount > 0.0 else (HudKit.DANGER if what in HudKit.PENALTIES else HudKit.INFO)
	var l := HudKit.label(17, color, _delta)
	l.visible = false
	_deltas.append({"amount": amount, "key": what, "time": _now, "label": l})


# ---------------------------------------------------------------- D feed, C banners

func _on_message(text: String, level: String, id: String, app: String) -> void:
	if level == "feed":
		_feed_add(text, app)
	else:
		_banner(text, level, id, app)


## A notice: big text, and its hint on a smaller second line: the part after a line break, or a closing
## "(...)" (owner, 2026-12-10: "Navi: Fuel, nearest (0 cancels)" -> "0 cancels" under it).
func _feed_add(text: String, app := "") -> void:
	for f in _feed:   # the same notice again: refresh it instead of stacking a copy
		if str(f.text) == text:
			f.time = _now
			return
	var main := text
	var hint := ""
	var br := text.find("\n")
	if br >= 0:
		main = text.left(br)
		hint = text.substr(br + 1)
	elif text.ends_with(")") and text.rfind(" (") > 0:
		main = text.left(text.rfind(" ("))
		hint = text.substr(text.rfind(" (") + 2).trim_suffix(")")
	var box := HudKit.vbox(0, _feed_box)
	for part in [[main, 26, HudKit.NOTICE, 8], [hint, 19, HudKit.INFO, 6]]:
		if str(part[0]) == "":
			continue
		var l := HudKit.label(int(part[1]), part[2])
		l.text = str(part[0])
		if app != "" and l.text == main:   # its app's icon in front, the two together in the middle
			var row := HudKit.hbox(12, box)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(PhoneIcons.one(app, 24.0, true))
			row.add_child(l)
			l.add_theme_constant_override("outline_size", int(part[3]))
			if l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(part[1])).x > FEED_W - 60.0:
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = FEED_W - 60.0
			continue
		box.add_child(l)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", int(part[3]))
		l.custom_minimum_size.x = FEED_W
	_feed.append({"label": box, "text": text, "time": _now})
	while _feed.size() > FEED_MAX:
		(_feed.pop_front().label as Control).queue_free()


func _update_feed(now: float) -> void:
	for f in _feed.duplicate():
		var age := now - float(f.time)
		if age > FEED_TIME:
			(f.label as Control).queue_free()
			_feed.erase(f)
		else:
			(f.label as Control).modulate.a = clampf(FEED_TIME - age, 0.0, 1.0)


## A banner: shown if there's room (a danger pushes out a lesser one), else it waits its turn.
## The same id (or the same text) again only refreshes it.
func _banner(text: String, level: String, id := "", app := "") -> void:
	var key := id if id != "" else text
	var now := _now
	for b in _banners:
		if b.key == key:
			b.until = now + float(BANNER_TIME[level])
			if b.text != text or b.level != level:
				b.text = text
				b.level = level
				_style_banner(b)
			return
	for b in _queue:
		if b.key == key:
			b.text = text
			b.level = level
			return
	var nb := {"key": key, "text": text, "level": level, "until": 0.0, "app": app, "node": null, "label": null}
	if level == "danger":
		_queue.push_front(nb)
	else:
		_queue.append(nb)
	while _queue.size() > QUEUE_MAX:
		_queue.pop_back()


## What banner `key` says is over: off the screen and out of the queue.
func _drop_banner(key: String) -> void:
	for b in _banners:
		if b.key == key:
			b.until = minf(float(b.until), _now)
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i].key == key:
			_queue.remove_at(i)


func _update_banners(now: float) -> void:
	for b in _banners.duplicate():
		if now > float(b.until):
			(b.node as Node).queue_free()
			_banners.erase(b)
	if not _queue.is_empty() and _queue[0].level == "danger" and _banners.size() >= BANNER_MAX:
		for b in _banners:
			if b.level != "danger":
				(b.node as Node).queue_free()
				_banners.erase(b)
				break
	while _banners.size() < BANNER_MAX and not _queue.is_empty():
		var b: Dictionary = _queue.pop_front()
		b.until = now + float(BANNER_TIME[b.level])
		var p := HudKit.panel()
		var row := HudKit.hbox(12, p)
		if str(b.app) != "":
			row.add_child(PhoneIcons.one(str(b.app), 26.0))
		var l := HudKit.label(19, HudKit.INFO, row)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = TOP_W - 30.0 - (38.0 if str(b.app) != "" else 0.0)
		b.node = p
		b.label = l
		_style_banner(b)
		_banner_box.add_child(p)
		_banners.append(b)
	for b in _banners:
		(b.node as Control).modulate.a = clampf((float(b.until) - now) / 0.4, 0.0, 1.0)


func _style_banner(b: Dictionary) -> void:
	var c: Color = {"good": HudKit.GOOD, "warn": HudKit.WARN, "danger": HudKit.DANGER}[b.level]
	var bg := Color(0.4, 0.04, 0.04, 0.9) if b.level == "danger" else Color(0.03, 0.04, 0.07, 0.85)
	var s := HudKit.style(bg, c, 0, 6, 10.0)
	s.border_width_left = 5
	s.content_margin_left = 14.0
	(b.node as PanelContainer).add_theme_stylebox_override("panel", s)
	var l: Label = b.label
	l.text = str(BANNER_ICON[b.level]) + "  " + str(b.text)
	l.add_theme_color_override("font_color", HudKit.INFO if b.level == "danger" else c)


# ---------------------------------------------------------------- B directive, police

func _update_top(now: float, inside: bool) -> void:
	var text := ""
	var target := _target_floor()
	if target >= 0 and not inside and navigator:
		var parts: Array[String] = []
		var nav: String = navigator.call("hint")
		if nav != "":
			parts.append(nav.left(1).to_upper() + nav.substr(1))
		var floors := target - World.floor_at(car.global_position.y)
		if absi(floors) >= 2:
			parts.append(("↑ %d" if floors > 0 else "↓ %d") % absi(floors))
		if not parts.is_empty():
			text = "▸ " + " · ".join(parts)
	_directive.text = text
	_directive.visible = text != ""

	var info: Dictionary = police.call("hud_info") if police else {}
	var heat := int(info.get("heat", 0))
	_police_panel.visible = heat > 0 and not inside
	_chase = heat >= 2 and not inside
	if heat > 0:
		var stars := "★".repeat(heat) + "☆".repeat(3 - heat)
		if heat == 1:
			_police_label.text = stars + "   " + tr("HUD_PULL_OVER") % ceili(float(info.left))
		else:
			_police_label.text = stars + "   " + tr("HUD_CHASE" if heat == 2 else "HUD_MANHUNT") \
				% [int(info.unseen), int(info.lose)]
		var bust := float(info.bust)
		_bust_row.visible = heat >= 2 and bust > 0.05
		_bust_label.text = tr("HUD_JAIL_IN" if heat >= 3 else "HUD_BUSTED_IN")
		_bust_meter.set_value(bust / float(info.bust_max) * 100.0, HudKit.DANGER)

	# Dangers that last: their banner stays up until they're over.
	if not inside:
		if needs and float(needs.get("fuel")) <= 0.0:
			_banner(tr("MSG_OUT_OF_FUEL") % Economy.money(Economy.TOW_FEE), "danger", "fuel_out")
		if float(car.get("sonar_health")) <= 0.0:
			_banner(tr("MSG_SONAR_BROKEN"), "danger", "sonar_down")
	# ... and no longer: a new car or a repair ends them at once (owner 2026-12-24: still told to go home in the new taxi).
	if float(car.get("sonar_health")) > 0.0:
		_drop_banner("sonar_down")
	if Sonar.band_of(float(car.get("sonar_health"))) == 0:
		_drop_banner("sonar")
	if needs and float(needs.get("fuel")) > 0.0:
		_drop_banner("fuel_out")
	var ceiling := not inside and bool(car.call("at_ceiling"))
	if ceiling and not _was_ceiling:
		_banner(tr("HUD_CEILING"), "warn", "ceiling")
	_was_ceiling = ceiling
	_update_banners(now)


## The floor the route leads to (-1: no route).
func _target_floor() -> int:
	if int(fares.get("stage")) != 0:
		return World.floor_at((fares.call("target") as Vector3).y)
	if navigator and bool(navigator.call("navi_on")):
		return World.floor_at((navigator.call("goal_target") as Vector3).y)
	return -1


func _draw_edges() -> void:
	if not _chase:
		return
	var sz := _edges.size
	var flip := fmod(_now * 2.5, 1.0) < 0.5
	var red := Color(HudKit.DANGER, 0.5)
	var blue := Color(HudKit.POLICE_BLUE, 0.5)
	for i in 3:   # a soft edge: three strips fading inwards
		var w := 4.0 + i * 5.0
		var a := 1.0 - i * 0.3
		_edges.draw_rect(Rect2(0, 0, w, sz.y), Color(red if flip else blue, (red.a) * a * 0.5))
		_edges.draw_rect(Rect2(sz.x - w, 0, w, sz.y), Color(blue if flip else red, (red.a) * a * 0.5))


# ---------------------------------------------------------------- F job card

func _update_job() -> bool:
	var stage := int(fares.get("stage"))
	var p := car.global_position
	var t: Vector3
	if stage == 0:
		if not (navigator and bool(navigator.call("navi_on"))):
			return false
		t = navigator.call("goal_target")
		var away := Economy.distance(Vector2(p.x - t.x, p.z - t.z).length())
		_job_addr.visible = false
		if bool(navigator.get("home")):
			_job_head.text = tr("JOB_HOME")
			_job_name.text = tr("HOME_PANEL") % World.HOME_FLOOR
			_job_info.text = tr("HOME_PANEL_2") % [away, _floors_arrow(t, p)]
		else:
			_job_head.text = tr("JOB_NAVI")
			_job_name.text = str(navigator.call("service_name")) + " · " + tr("FLOOR") % World.floor_at(t.y)
			_job_info.text = tr("NAVI_PANEL_2") % [away, _floors_arrow(t, p)]
		_job_info.add_theme_color_override("font_color", HudKit.INFO)
		_patience_row.visible = false
		_challenge_row.visible = false
		return true
	t = fares.call("target")
	var stop: Dictionary = fares.call("target_info")
	var fare: Dictionary = fares.get("fare")
	var dist := Economy.distance(Vector2(p.x - t.x, p.z - t.z).length())
	_job_name.text = StopNames.display_name(stop)
	_job_addr.visible = true
	_job_addr.text = StopNames.format_address(stop.address) + ", " + tr("FLOOR") % World.floor_at(t.y)
	if stage == 1:
		var wait := float(fares.get("wait_left"))
		_job_head.text = tr("JOB_PICKUP") + _rider(fare)
		_job_info.text = tr("RIDE_PICKUP_2") % [dist, _floors_arrow(t, p), int(wait)]
		_job_info.add_theme_color_override("font_color", HudKit.WARN if wait < 20.0 else HudKit.INFO)
		_patience_row.visible = false
	else:
		var pat := float(fares.get("patience"))
		_job_head.text = tr("JOB_DROPOFF") + _rider(fare)
		_job_info.text = tr("RIDE_DROPOFF_2") % [dist, _floors_arrow(t, p), Economy.money(fare.price)]
		_job_info.add_theme_color_override("font_color", HudKit.INFO)
		_patience_row.visible = true
		_patience_label.text = tr("RIDE_PATIENCE")
		var c := HudKit.JOB if pat > float(Economy.STAR_FROM[3]) else (HudKit.WARN if pat > float(Economy.STAR_FROM[2]) else HudKit.DANGER)   # yellow: 4 stars or more
		_patience.set_value(pat, c)
		_patience.modulate.a = HudKit.pulse() if pat <= float(Economy.STAR_FROM[2]) else 1.0
	var ch: Dictionary = fares.call("challenge") if fares.has_method("challenge") else {}
	_challenge_row.visible = not ch.is_empty()
	if not ch.is_empty():
		_challenge_label.text = str(ch.text)
		_challenge.set_value(clampf(float(ch.share), 0.0, 1.0) * 100.0, HudKit.WARN)
	return true


## "  ·  Olena K.": the rider's name from the Farewell offer (the caller's, for a couple), after the job card's head,
## with their rating.
func _rider(fare: Dictionary) -> String:
	var n := Passengers.name_text(fare.get("name", {})) if fare.has("name") else ""
	return "  ·  %s  ★%.1f" % [n, float(fare.get("passenger_rating", 5.0))] if n != "" else ""


func _floors_arrow(t: Vector3, p: Vector3) -> String:
	var floors := World.floor_at(t.y) - World.floor_at(p.y)
	return "↑ %d" % floors if floors > 0 else ("↓ %d" % -floors if floors < 0 else "=")


# ---------------------------------------------------------------- H tape, J cluster

## Bearings: north is -Z, east +X (car.heading_name: rotation.y 0 = N, +90° = W).
func _update_compass() -> void:
	_compass.heading = fposmod(-rad_to_deg(car.global_rotation.y), 360.0)
	_compass.queue_redraw()


func _update_tape() -> void:
	_tape.floor_now = World.floor_at(car.global_position.y)
	_tape.target = _target_floor()
	_tape.home = World.HOME_FLOOR
	_tape.at_ceiling = bool(car.call("at_ceiling"))


func _update_cluster() -> void:
	var p := car.global_position
	_speed.text = str(int(car.call("speed_kmh")))
	var lvl: int = police.call("speeding_level") if police else 0
	_speed.add_theme_color_override("font_color", HudKit.level_color(lvl))
	_unit.text = tr("HUD_KMH")
	var limit: float = police.call("limit_kmh") if police else 0.0
	_limit.visible = limit > 0.0
	_limit.text = tr("HUD_LIMIT") % int(limit)
	_limit.add_theme_color_override("font_color", HudKit.level_color(lvl) if lvl > 0 else HudKit.DIM)
	_floor.text = tr("HUD_FLOOR_N") % World.floor_at(p.y)
	_layer.text = tr("LAYER_" + World.layer_at(p).to_upper()).to_upper()   # the heading is on the compass

	_fuel_row.visible = needs != null and state.rule("fuel")
	if needs:
		var fuel := float(needs.get("fuel"))
		var fl: int = needs.call("level_of", "fuel")
		_fuel_label.text = tr("HUD_FUEL")
		_fuel_label.add_theme_color_override("font_color", HudKit.DIM if fl == 0 else HudKit.level_color(fl))
		_fuel_meter.set_value(fuel, HudKit.INFO if fl == 0 else HudKit.level_color(fl))
		_fuel_meter.modulate.a = HudKit.pulse() if fl == 2 else 1.0
		if fuel <= 0.0:
			_fuel_note.text = tr("HUD_EMPTY")
			_fuel_note.add_theme_color_override("font_color", HudKit.DANGER)
		elif fl > 0:
			_fuel_note.text = tr("HUD_PUMP") % needs.call("nearest_text", Stations.Type.FUEL)
			_fuel_note.add_theme_color_override("font_color", HudKit.level_color(fl))
		else:
			_fuel_note.text = ""

	var dmg := float(car.get("damage"))
	_hull.text = tr("HUD_HULL") % int(dmg)
	_hull.add_theme_color_override("font_color", HudKit.DANGER if dmg >= 70.0 else (HudKit.WARN if dmg >= 50.0 else HudKit.INFO))
	var sonar := float(car.get("sonar_health"))
	var band := Sonar.band_of(sonar)
	match band:
		0:
			_sonar.text = tr("HUD_SONAR_OK")
		3:
			_sonar.text = tr("HUD_SONAR_OFF")
		_:
			_sonar.text = tr("HUD_SONAR_PCT") % roundi(sonar)
	_sonar.add_theme_color_override("font_color", [HudKit.GOOD, HudKit.WARN, HudKit.DANGER, HudKit.DANGER][band])
	_sonar.modulate.a = HudKit.pulse() if band == 3 else 1.0
	_sonar.visible = state.has("smog")
	if state.auto_sonar() and band < 3:
		_sonar.text += " " + tr("HUD_SONAR_AUTO")


# ---------------------------------------------------------------- I prompts

func _update_prompts(inside: bool) -> void:
	var list: Array[Dictionary] = []
	if not inside:
		list.append_array(garage_prompts)
		if depot:
			list.append_array(depot.call("prompts"))
		if needs:
			list.append_array(needs.call("prompts"))
		# Sonar dead or nearly asleep, no ride: offer the way home.
		var tired := needs != null and float(needs.get("fatigue")) > 80.0
		if navigator and int(fares.get("stage")) == 0 and not bool(navigator.call("navi_on")) \
				and not car.call("is_at_garage") and (float(car.get("sonar_health")) <= 0.0 or tired):
			list.append({"key": "H", "text": tr("PROMPT_HOME"), "prio": 1})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("prio", 9)) < int(b.get("prio", 9)))
	list = list.slice(0, 2)
	var sig := ""
	for pr in list:
		sig += "%s|%s|%s|%s;" % [pr.get("key", ""), pr.get("text", ""), pr.get("enabled", true), pr.get("note", "")]
	if sig == _prompt_sig:
		return
	_prompt_sig = sig
	for c in _prompts.get_children():
		_prompts.remove_child(c)
		c.queue_free()
	for pr in list:
		var chip := HudKit.panel(HudKit.BG, Color(1, 1, 1, 0.15), 1, 8.0)
		chip.add_child(HudKit.keycap(str(pr.get("key", "")), str(pr.get("text", "")), bool(pr.get("enabled", true)),
			18, str(pr.get("note", ""))))
		_prompts.add_child(chip)


## The end-of-career screen is the menu's (menu.gd show_game_over); the HUD just steps aside.
func _on_game_over(_title: String, _text: String) -> void:
	visible = false
