class_name Depot
extends CanvasLayer
## The counter at the Fly-By-Night Leasing depot (floor 400): stop in the hall or at its mouth, G opens it. The game waits
## while it's open; 1-3 buy a permit or the auto-sonar (permits.gd; 3 again switches the auto-sonar off and on), G / Enter
## leaves. Not with a passenger on board or the police behind you.
## Also the phone messages: a permit is ready, and once, out of the garage without a sonar, what to do about it.

const TOLD_AFTER := 3.0              # s of quiet flying before a message
const LOOK := 0.5                    # s between two looks at whether there's one to send

var car: CharacterBody3D
var state: GameState
var fares: Node
var needs: Node
var police: Node
var cutscenes: Node
var home: Node

var is_open := false
var _card: PanelContainer
var _quiet := 0.0
var _look := 0.0


func _ready() -> void:
	layer = 4


## The taxi hangs at the counter and nothing else is going on.
func here() -> bool:
	return World.at_depot(car.global_position) and float(car.call("speed_kmh")) < 15.0 and int(fares.get("stage")) != 2 \
		and int(police.get("heat")) == 0 and not bool(cutscenes.get("busy")) and not bool(car.get("scripted")) \
		and not state.paused and not state.over


## The HUD's key prompt.
func prompts() -> Array[Dictionary]:
	if is_open or not here():
		return []
	return [{"key": "G", "text": tr("PROMPT_DEPOT"), "prio": 1}]


func _process(delta: float) -> void:
	if is_open:
		_keys()
		return
	if here() and Input.is_action_just_pressed("use"):
		open()
		return
	_messages(delta)


func open() -> void:
	is_open = true
	state.paused = true
	car.velocity = Vector3.ZERO
	car.set("scripted", true)
	Sfx.ui("k/select_001", -6.0, 1.2)
	_draw_card()


func close() -> void:
	is_open = false
	state.paused = false
	car.set("scripted", false)
	_card.queue_free()
	_card = null
	Sfx.ui("k/back_001", -6.0, 1.1)
	state.save_game()


func _keys() -> void:
	for i in Permits.IDS.size():
		if Input.is_action_just_pressed("pick_%d" % (i + 1)):
			pick(Permits.IDS[i])
			return
	if Input.is_action_just_pressed("use") or Input.is_action_just_pressed("confirm"):
		close()


## Buys it, or switches the auto-sonar once it's there.
func pick(id: String) -> void:
	if id == "auto" and state.has("auto"):
		state.set_auto_sonar(not state.auto_sonar())
		_draw_card()
		return
	if state.has(id) or not state.buy(id):
		Sfx.ui("k/error_003", -6.0)
		return
	Sfx.ui("fs/cash" if id == "crown" else "fs/repair_wrench", -6.0)   # (a permit alone: nothing to fit to the car; owner, 2027-01-01)
	state.say(tr("MSG_FITTED_" + id.to_upper()), "good", "permit")
	_draw_card()


func _draw_card() -> void:
	if _card:
		_card.queue_free()
	_card = HudKit.panel(Color(0.03, 0.04, 0.08, 0.95), HudKit.JOB, 2, 22.0)
	_card.custom_minimum_size.x = 720.0
	var v := HudKit.vbox(6, _card)
	HudKit.label(24, HudKit.JOB, v).text = tr("DEPOT_TITLE")
	HudKit.label(19, HudKit.INFO, v).text = tr("BANK_BALANCE") % Economy.money(state.money)
	for i in Permits.IDS.size():
		var gap := Control.new()
		gap.custom_minimum_size.y = 8.0
		v.add_child(gap)
		_offer(Permits.IDS[i], str(i + 1), v)
	var end := Control.new()
	end.custom_minimum_size.y = 8.0
	v.add_child(end)
	v.add_child(HudKit.keycap("G", tr("DEPOT_LEAVE"), true, 20))
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


## One line of the counter: the key and the name, the price or why not, and what it does.
func _offer(id: String, key: String, v: Node) -> void:
	var up := id.to_upper()
	var cost := Permits.price(id, state.completed)
	var why := Permits.locked(id, state.gear, state.completed)
	var note := ""
	var can := false
	var row := HudKit.hbox(12, v)
	if state.has(id):
		note = tr("DEPOT_HAVE")
		if id == "auto":
			note = tr("DEPOT_AUTO_ON" if state.auto_sonar() else "DEPOT_AUTO_OFF")
			can = true
	elif why == "rides":
		note = tr("DEPOT_AFTER_RIDES") % [Economy.money(cost), Plural.n(Economy.PERMIT_RIDES - state.completed, "WORD_RIDES_MORE")]
	elif why == "smog":
		note = tr("DEPOT_NEEDS_SMOG") % Economy.money(cost)
	else:
		can = state.money >= cost
		note = tr("DEPOT_FREE") if cost == 0 else Economy.money(cost)
		if not can:
			note += " · " + tr("MSG_NO_MONEY")
	row.add_child(HudKit.keycap(key, tr("PERMIT_" + up), can, 20))
	var l := HudKit.label(19, HudKit.GOOD if state.has(id) else (HudKit.JOB if can else HudKit.DIM), row)
	l.text = note
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var text := tr("PERMIT_%s_DESC" % up)
	match id:
		"smog":
			text = text % [Economy.SMOG_MULTIPLIER]
			if cost > 0 and not state.has(id):
				text += " " + tr("PERMIT_SMOG_WAIT") % [Economy.PERMIT_RIDES, state.completed]
		"crown":
			text = text % [Economy.CROWN_MULTIPLIER]
	var d := HudKit.label(16, HudKit.DIM, v)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 670.0
	d.text = text


# ---------------------------------------------------------------- phone messages

func _messages(delta: float) -> void:
	if Career.tutorial or state.over:
		return
	if state.paused or bool(cutscenes.get("busy")) or bool(home.get("inside")) or bool(car.get("scripted")):
		_quiet = 0.0
		return
	_quiet += delta
	_look -= delta
	if _quiet < TOLD_AFTER or _look > 0.0:
		return
	_look = LOOK
	if not state.has("smog") and World.in_smog(car.global_position):
		if state.completed < Economy.PERMIT_RIDES and state.tell("blind"):
			state.say(tr("MSG_NO_SONAR_YET"), "warn", "permit")
			return
	if state.completed < Economy.PERMIT_RIDES:
		return
	for id: String in ["smog", "crown"]:
		if not state.has(id) and state.tell(id):
			Sfx.play("fs/phone_offer", -6.0)
			state.send_permit(id)   # (stays in the phone's Messages app)
			var text := tr("MSG_PERMIT_" + id.to_upper())
			state.say(text if id == "smog" else text % Economy.money(Economy.CROWN_PERMIT_PRICE), "good", "permit_" + id, "messages")
			_quiet = 0.0   # (the other one a little later)
			return
