extends CanvasLayer
## The game's menus (mouse, keyboard and gamepad):
## - Title screen (main.gd's menu mode, over the live city): Continue, Careers (3 slots: play /
##   delete / new), New career, How to play, Controls, Settings,
##   Credits (data: credits.gd), Quit.
## - New career, 4 steps: mode (career / creative), driver (name + look with a 3D preview), strength + flaw,
##   contract or creative rules -> starts the game.
## - In the game (`state` set): Esc / Start opens the pause menu (game paused): Resume, How to play,
##   Controls, Settings, Save & exit to menu, Quit. A finished career shows the end screen.
## Starting or leaving a game sets up Career and reloads the scene (main.gd builds the right mode).

const NeedsScript := preload("res://scripts/needs.gd")
const LOGO_SVG := "res://assets/ui/skyfare_logo.svg"   # also in the export's include_filter (drawn at screen size)
const LOGO := preload("res://assets/ui/skyfare_logo.svg")
const STUTTER_EVERY := Vector2(14.0, 32.0)   # s between the logo's blinks (random in this range)
# One blink: (dim, seconds) steps, the tube dropping out on the two ticks of el/neon_buzz (at ~0.06 s
# and ~0.14 s), then fluttering back while its faint buzz fades
const STUTTER := [Vector2(0.0, 0.06), Vector2(0.6, 0.05), Vector2(0.1, 0.03), Vector2(0.7, 0.06),
		Vector2(0.2, 0.1), Vector2(0.35, 0.06), Vector2(0.1, 0.08)]
const BUZZ_DB := -6.0
const LOGO_HEIGHT := 112.3               # on screen; the width follows the file (imported at 2x for sharpness)

const ACCENT := Color(1.0, 0.36, 0.74)
const CYAN := Color(0.35, 0.9, 1.0)
const TEXT := Color(0.93, 0.93, 0.96)
const DIM := Color(0.62, 0.62, 0.7)
const WIDTH := 760.0
# Random driver names, written the way each language would (same names, same order).
const NAMES := {
	"en": ["Alex", "Sasha", "Kai", "Mira", "Jun", "Lena", "Omar", "Ivy", "Taro", "Nadia", "Leo",
		"Rin", "Bo", "Zara", "Yuri", "Ines", "Max", "Noor", "Eli", "Vera"],
	"uk": ["Алекс", "Саша", "Кай", "Міра", "Джун", "Лена", "Омар", "Айві", "Таро", "Надія", "Лео",
		"Рін", "Бо", "Зара", "Юрій", "Інес", "Макс", "Нур", "Елі", "Віра"],
	"ru": ["Алекс", "Саша", "Кай", "Мира", "Джун", "Лена", "Омар", "Айви", "Таро", "Надя", "Лео",
		"Рин", "Бо", "Зара", "Юра", "Инес", "Макс", "Нур", "Эли", "Вера"],
}
## Who each NAMES entry fits (same order): u = anyone, f = a woman's look, m = a man's.
const NAME_SEX := ["u", "u", "u", "f", "u", "f", "m", "f", "m", "f", "m", "u", "u", "f", "m", "f", "m", "u", "u", "f"]
const OUTFIT_CHOICES := 24   # clothes options in the driver step (distinct colour sets per model, plus "as drawn")
const LANG_NAMES := {"en": "English", "uk": "Українська", "ru": "Русский"}

var state: GameState                 # set in the game; null on the title screen
var cutscenes: Node
var tutorial: Node                   # tutorial.gd while the tutorial runs

var _root: Control
var _box: VBoxContainer
var _side: PanelContainer            # a second panel right of the main one (How to play: the tutorial)
var _side_box: VBoxContainer
const SIDE_WIDTH := 400.0
var _logo: Control
var _current := Callable()           # the screen on show (rebuilt when the language changes)
var _back := Callable()              # what Esc / B does on this screen
var _draft := {}                     # the new career being set up
var _rules_page := 0
var _preview: Node3D                 # the driver turning in the driver step
var _look_last := ""                 # the look arrow pressed last ("skin-1"), focused again after the rebuild
var _focus_pref: Control             # the screen's chosen option, focused first
var _fit_scroll: ScrollContainer
var _inner_scroll: ScrollContainer   # a screen's own scroll box (the key table), sized to fit in _show
const BOTTOM_ROOM := 70.0            # px kept free under the panel (margin + the panel's own border)
var _ask_text := ""                  # the yes/no screen
var _ask_yes := Callable()
var _ask_no := Callable()
var _over_title := ""                # the end-of-career screen
var _over_text := ""
var _leaving := false                # _go(): the scene is about to reload
var cursor_hidden := false           # the mouse cursor shows only on the menu's screens (_cursor)
var _tut_focused := false            # the tutorial button got the focus once (new players)


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # works while the game is paused
	_build_frame()
	if state:
		_root.visible = false
		_logo.visible = false
	elif Career.wizard_slot > 0:
		var s := Career.wizard_slot   # "new career in this slot" after a game over
		Career.wizard_slot = 0
		_start_wizard(s)
	else:
		_show(_screen_title)
	if state == null:
		var check := UpdateCheck.new()
		add_child(check)
		check.found.connect(_update_found)
		check.start()


## A newer version is out (update_check.gd): asked at once on the title, never over another screen. A version the
## player passed on, or one that turned up while they were elsewhere, is only a button on the title.
func _update_found() -> void:
	if _leaving or _current != Callable(self, "_screen_title"):
		return
	_show(_screen_title if Career.update_passed() == UpdateCheck.newer else _screen_update)


func _screen_update() -> void:
	_back = _update_stay
	_label(tr("UPDATE_FOUND") % UpdateCheck.newer, 24)
	_label(tr("UPDATE_HINT"), 17, DIM)
	_gap(2.0)
	_button(tr("UPDATE_GET") % UpdateCheck.newer, _update_get)
	_focus_pref = _button(tr("UPDATE_STAY") % UpdateCheck.current(), _update_stay)   # (tapping Enter on changes nothing)


func _update_get() -> void:
	OS.shell_open(UpdateCheck.link)
	_show(_screen_update_going)


func _screen_update_going() -> void:
	_back = _show.bind(_screen_title)
	_label(tr("UPDATE_GOING"), 24)
	_label(tr("UPDATE_HINT"), 17, DIM)
	_gap(2.0)
	_button(tr("MENU_QUIT"), get_tree().quit)
	_back_button(_show.bind(_screen_title))


func _update_stay() -> void:
	Career.pass_update(UpdateCheck.newer)
	_show(_screen_title)


## The game itself is played without the mouse: no cursor while driving, in cut-ins or at home, only on a menu screen
## (pause, skip a scene?, the end) (owner, 2027-01-01). Set on a change only. The studios in tools/ have sliders: left alone.
func _cursor() -> void:
	var hide_it := state != null and not _root.visible and not _leaving and get_tree().get_script() == null
	if hide_it != cursor_hidden:
		cursor_hidden = hide_it
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hide_it else Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	if cursor_hidden:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	_cursor()
	# A finished career never plays on: whatever closed the end screen or unpaused the game, put it back.
	if state and state.over and _over_title != "" and not _leaving and (not _root.visible or not get_tree().paused):
		push_warning("[menu] the end screen was closed or the game unpaused after the career ended: reopened")
		show_game_over(_over_title, _over_text)
	if is_instance_valid(_preview):
		_preview.rotation.y += delta * 0.6
	if is_instance_valid(_inner_scroll) and _inner_scroll.is_visible_in_tree():   # keys / pad scroll it too
		var v := Input.get_axis("ui_up", "ui_down")
		if v != 0.0:
			_inner_scroll.scroll_vertical += roundi(v * 700.0 * delta)


func _input(event: InputEvent) -> void:
	var pause := event.is_action_pressed("pause")
	var back := event.is_action_pressed("ui_cancel")
	if not pause and not back:
		return
	if state and not _root.visible:
		# In the game: Esc / Start opens the pause menu (a cut-in freezes under it).
		if pause and not state.over:
			_open_pause()
			get_viewport().set_input_as_handled()
		return
	if _root.visible and _back.is_valid():
		_back.call()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _root and _root.visible and _current.is_valid():
		_show(_current)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and _pause_unfocused():
		_open_pause()


## Another window came to the front (owner, 2026-12-29): the same pause menu as Esc, a cut-in freezes under it too.
## Only while somebody plays: tests, bots and films go on in the background (`--test-focus` = pause in a test as well).
func _pause_unfocused() -> bool:
	if state == null or state.over or _leaving or _root == null or _root.visible:
		return false
	if "--test-focus" in OS.get_cmdline_user_args():
		return true
	if Engine.get_write_movie_path() != "" or Career.slot < 1 or Career.slot > Career.TUTORIAL_SLOT:
		return false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test") or a.begins_with("--playtest"):
			return false
	return true


# ---------------------------------------------------------------- frame and helpers

## The logo drawn straight at its on-screen size: the letters are only ~48 px tall there, and shrinking
## the big imported texture 3.5x smears their thin neon rims. Falls back to that texture if the SVG
## isn't in the build.
func _crisp_logo(height: float) -> Texture2D:
	var src := FileAccess.get_file_as_string(LOGO_SVG)
	var img := Image.new()
	if src.is_empty() or img.load_svg_from_string(src, height * 2.0 / LOGO.get_height()) != OK:
		return LOGO
	return ImageTexture.create_from_image(img)


## One blink of the logo with its buzz, then the next one is timed.
func _neon_stutter(logo: TextureRect, mat: ShaderMaterial, timer: Timer) -> void:
	if logo.is_visible_in_tree():
		Sfx.play("el/neon_buzz", BUZZ_DB, randf_range(0.94, 1.06), "Interface")
		var tw := logo.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		for step: Vector2 in STUTTER:
			tw.tween_callback(mat.set_shader_parameter.bind("dim", step.x))
			tw.tween_interval(step.y)
		tw.tween_callback(mat.set_shader_parameter.bind("dim", 0.0))
	timer.start(randf_range(STUTTER_EVERY.x, STUTTER_EVERY.y))


func _build_frame() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = _make_theme()
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.03, 0.7 if state else 0.25)
	_root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 70 if side == "left" else 50)
	if state:
		margin.add_theme_constant_override("margin_top", 170)   # below the HUD's status lines
	_root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(column)
	# Neon logo (assets/ui/skyfare_logo.svg, drawn for the game); now and then it loses contact for a
	# moment with an electric buzz, like a tired neon sign (shaders/neon_flicker.gdshader, _neon_stutter).
	var logo := TextureRect.new()
	logo.texture = _crisp_logo(LOGO_HEIGHT)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.custom_minimum_size = Vector2(LOGO_HEIGHT * LOGO.get_width() / LOGO.get_height(), LOGO_HEIGHT)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var flicker := ShaderMaterial.new()
	flicker.shader = load("res://shaders/neon_flicker.gdshader")
	logo.material = flicker
	var blink := Timer.new()
	blink.one_shot = true
	blink.process_mode = Node.PROCESS_MODE_ALWAYS     # the pause menu shows the logo too
	logo.add_child(blink)
	blink.timeout.connect(_neon_stutter.bind(logo, flicker, blink))
	blink.autostart = true
	blink.wait_time = randf_range(STUTTER_EVERY.x, STUTTER_EVERY.y)
	column.add_child(logo)
	_logo = logo
	var panels := HBoxContainer.new()   # the screen's panel, and a side panel some screens use (_side)
	panels.add_theme_constant_override("separation", 20)
	column.add_child(panels)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = WIDTH
	panels.add_child(panel)
	_side = PanelContainer.new()
	_side.custom_minimum_size.x = SIDE_WIDTH
	_side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_side.visible = false
	panels.add_child(_side)
	_side_box = VBoxContainer.new()
	_side_box.add_theme_constant_override("separation", 10)
	_side.add_child(_side_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true   # keyboard / gamepad: the focused button scrolls into view
	scroll.custom_minimum_size = Vector2(WIDTH - 60.0, 0.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	# A few pixels of room round the content: the focus outline is drawn just outside a button and
	# the scroll area would clip it on full-width buttons.
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 5)
	scroll.add_child(pad)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(_box)
	_fit_scroll = scroll   # grows with its content up to the screen height, then scrolls (_show)
	# Game version (project.godot application/config/version, semantic) in the title screen's corner.
	if not state:
		var ver := Label.new()
		ver.text = "v" + str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
		ver.add_theme_font_size_override("font_size", 16)
		ver.add_theme_color_override("font_color", DIM)
		ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
		ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_root.add_child(ver)


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 22
	# Two different things, two different looks: "chosen" (a toggled tab, language or trait) is a
	# filled pink button; "focused" (where Enter / A goes; follows the mouse too) is only a cyan
	# outline drawn on top of whatever the button looks like.
	var normal := _box_style(Color(0.07, 0.07, 0.11, 0.9), Color(0.3, 0.3, 0.42), 1)
	var hover := _box_style(Color(0.11, 0.11, 0.17, 0.95), Color(0.45, 0.45, 0.6), 1)
	var focus := _box_style(Color(0, 0, 0, 0), CYAN, 2)
	focus.draw_center = false
	focus.set_expand_margin_all(2.0)
	var pressed := _box_style(Color(0.42, 0.1, 0.32, 0.95), ACCENT, 1)
	var disabled := _box_style(Color(0.05, 0.05, 0.07, 0.6), Color(0.2, 0.2, 0.25), 1)
	for type in ["Button"]:
		th.set_stylebox("normal", type, normal)
		th.set_stylebox("hover", type, hover)
		th.set_stylebox("focus", type, focus)
		th.set_stylebox("pressed", type, pressed)
		th.set_stylebox("hover_pressed", type, pressed)
		th.set_stylebox("disabled", type, disabled)
		th.set_color("font_color", type, TEXT)
		th.set_color("font_hover_color", type, Color.WHITE)
		th.set_color("font_focus_color", type, Color.WHITE)
		th.set_color("font_pressed_color", type, Color.WHITE)
		th.set_color("font_disabled_color", type, Color(0.45, 0.45, 0.5))
	th.set_stylebox("panel", "PanelContainer", _box_style(Color(0.03, 0.03, 0.06, 0.86), Color(ACCENT, 0.45), 1, 26))
	th.set_stylebox("normal", "LineEdit", _box_style(Color(0.08, 0.08, 0.12, 0.95), CYAN, 1))
	th.set_stylebox("focus", "LineEdit", _box_style(Color(0.1, 0.08, 0.14, 0.95), ACCENT, 2))
	th.set_color("font_color", "Label", TEXT)
	return th


static func _box_style(bg: Color, border: Color, width: int, pad := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(8)
	if pad > 0:
		sb.set_content_margin_all(pad)
	else:
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 9
		sb.content_margin_bottom = 9
	return sb


## Clears the panel and builds `screen` in it.
func _show(screen: Callable) -> void:
	for box: Node in [_box, _side_box]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_side.visible = false
	_preview = null
	_current = screen
	_back = Callable()
	_focus_pref = null
	_inner_scroll = null
	screen.call()
	_follow_mouse(_box)
	# Fit the panel to its content (scrolls if it's taller than the screen).
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(_fit_scroll):
		return
	# Whatever is left of the screen below the panel's top (logo, margins and the pause menu's HUD gap
	# differ), less a little room at the bottom.
	var room := get_viewport().get_visible_rect().size.y - _fit_scroll.get_global_rect().position.y - BOTTOM_ROOM
	var need := _box.get_combined_minimum_size().y + 10.0   # + the padding
	if is_instance_valid(_inner_scroll):   # that box takes what the rest of the screen leaves, at most its content
		var content := (_inner_scroll.get_child(0) as Control).get_combined_minimum_size().y
		var rest := need - _inner_scroll.get_combined_minimum_size().y
		_inner_scroll.custom_minimum_size.y = clampf(content, 120.0, maxf(120.0, room - rest))
		need = rest + _inner_scroll.custom_minimum_size.y
	_fit_scroll.custom_minimum_size.y = minf(need, room)
	# Start on the chosen option (tab, language, trait) if the screen has one, else the first button.
	if is_instance_valid(_focus_pref):
		_focus_pref.grab_focus()
	else:
		_focus_first(_box)


## Pointing at a button moves the focus there, so only one button ever looks highlighted.
func _follow_mouse(node: Node) -> void:
	for c in node.get_children():
		if c is Button:
			var b := c as Button
			b.mouse_entered.connect(func() -> void:
				if not b.disabled:
					b.grab_focus())
		_follow_mouse(c)


func _focus_first(node: Node) -> bool:
	for c in node.get_children():
		if (c is Button and not (c as Button).disabled) or c is LineEdit:
			(c as Control).grab_focus()
			return true
		if _focus_first(c):
			return true
	return false


func _title(text: String) -> Label:
	var l := _label(text, 34, ACCENT)
	return l


func _label(text: String, font_size := 22, color := TEXT, parent: Node = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200.0
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(parent if parent else _box).add_child(l)
	return l


func _button(text: String, action: Callable, parent: Node = null, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(action)
	(parent if parent else _box).add_child(b)
	return b


## "← Back": compact, on the left, the same on every screen.
func _back_button(action: Callable, parent: Node = null) -> Button:
	var b := _button("←  " + tr("MENU_BACK"), action, parent)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


func _row(parent: Node = null) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	(parent if parent else _box).add_child(r)
	return r


func _gap(h := 8.0) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	_box.add_child(c)


## Back to the menu's root: the title screen, or the pause menu in the game.
func _home() -> void:
	_show(_screen_pause if state else _screen_title)


# ---------------------------------------------------------------- title and careers

func _screen_title() -> void:
	_label(tr("MENU_TAGLINE"), 22, DIM)
	_gap()
	var last := Career.last_slot()
	if last > 0:
		_button(tr("MENU_CONTINUE") + "    " + _slot_line(Career.summary(last)), _play.bind(last))
	_button(tr("MENU_CAREERS"), _show.bind(_screen_careers))   # the slots: play, delete, new career
	var how := _button(tr("MENU_RULES"), _rules_go.bind(0))   # the tutorial lives in there too
	if last == 0 and Career.first_empty() == 1:   # nobody has played yet: learning is the first thing on offer
		_focus_pref = how
	_button(tr("MENU_CONTROLS"), _show.bind(_screen_controls))
	_button(tr("MENU_SETTINGS"), _show.bind(_screen_settings))
	_button(tr("MENU_CREDITS"), _show.bind(_screen_credits))
	if UpdateCheck.newer != "":
		_button(tr("UPDATE_GET") % UpdateCheck.newer, _show.bind(_screen_update))
	_button(tr("MENU_QUIT"), get_tree().quit)


## "Alex · Day 12 · $8,450 · ★4.6" (or how a finished career ended).
func _slot_line(d: Dictionary) -> String:
	var who := Career.shown_name(str(d.get("name", "")))
	if d.get("over", false):
		return who + " · " + tr("MENU_FINISHED") % [str(d.get("ending", "")), Career.day_of(d)]
	var line := who + " · " + tr("MENU_SLOT_LINE") % [Career.day_of(d), Economy.money(float(d.get("money", 0.0))),
		Career.rating_of(d)]
	if d.get("creative", false):
		line += " · " + tr("MENU_CREATIVE_TAG")
	if float(d.get("debt", 0.0)) > 0.0:
		line += " · " + tr("MENU_DEBT") % Economy.money(float(d.get("debt", 0.0)))
	return line


func _screen_careers() -> void:
	_back = _show.bind(_screen_title)
	_title(tr("MENU_CAREERS"))
	for s in range(1, Career.SLOTS + 1):
		var d: Dictionary = Career.summary(s)
		var card := PanelContainer.new()
		_box.add_child(card)
		var col := VBoxContainer.new()
		card.add_child(col)
		_label(tr("MENU_SLOT") % s + ("    " + _slot_line(d) if not d.is_empty() else "    " + tr("MENU_EMPTY")),
			22, CYAN if not d.is_empty() else DIM, col)
		var played := int(float(d.get("played", 0.0)))   # 0: an old save, not played since the menu came in
		if played > 0:
			var when := Time.get_datetime_string_from_unix_time(played, true)
			_label(tr("MENU_PLAYED") % when.substr(0, 16), 18, DIM, col)
		var row := _row(col)
		if d.is_empty():
			_button(tr("MENU_NEW"), _start_wizard.bind(s), row)
		else:
			var who := Career.shown_name(str(d.get("name", "")))
			if d.get("over", false):
				_button(tr("MENU_NEW_HERE"), _start_wizard.bind(s), row)
			else:
				_button(tr("MENU_PLAY"), _play.bind(s), row)
			_button(tr("MENU_RESTART"), _ask_restart.bind(s, _screen_careers), row)
			_button(tr("MENU_DELETE"), _confirm.bind(tr("MENU_DELETE_ASK") % who, _delete.bind(s),
				_show.bind(_screen_careers)), row)
			_button(tr("MENU_STATS"), _show.bind(_screen_stats.bind(d, _screen_careers)), row)
	_gap()
	_back_button(_show.bind(_screen_title))


## The same driver from day 1, in the same slot. `from`: the screen "no" goes back to.
func _ask_restart(s: int, from: Callable) -> void:
	var who := Career.shown_name(str(Career.summary(s).get("name", "")))
	_confirm(tr("MENU_RESTART_ASK") % who, _restart.bind(s), _show.bind(from))


func _restart(s: int) -> void:
	Career.again(s)
	_go()


func _delete(s: int) -> void:
	Career.delete(s)
	_show(_screen_careers)


## A yes / no question; Esc / B means no.
func _confirm(question: String, yes: Callable, no: Callable) -> void:
	_ask_text = question
	_ask_yes = yes
	_ask_no = no
	_show(_screen_ask)


func _screen_ask() -> void:
	_back = _ask_no
	_label(_ask_text, 24)
	var row := _row()
	_button(tr("MENU_NO"), _ask_no, row)
	_button(tr("MENU_YES"), _ask_yes, row)


## The tutorial (tutorial.gd) in its own save slot: `fresh` starts it over, else it goes on from the
## lesson it was left in.
func _start_tutorial(fresh: bool) -> void:
	var saved := Career.tutorial_summary()
	if fresh or saved.is_empty() or saved.get("over", false):
		Career.delete(Career.TUTORIAL_SLOT)
		Career.pending = {"name": "Driver", "look": Passengers.DRIVER_MODELS.pick_random()}
		Career.look = int(Career.pending.look)
	else:
		Career.pending = {}
		Career.look = int(saved.get("look", 0))
	Career.slot = Career.TUTORIAL_SLOT
	Career.tutorial = true
	Career.menu = false
	_go()


## "How to play" on the title screen: the tutorial in a panel on the right (start, continue, restart).
func _tutorial_block() -> void:
	_side.visible = true
	var col := _side_box
	_label(tr("MENU_TUTORIAL"), 28, ACCENT, col)
	_label(tr("MENU_TUTORIAL_DESC"), 18, DIM, col)
	var saved := Career.tutorial_summary()
	var b: Button
	if saved.is_empty():
		b = _button(tr("MENU_TUT_START"), _start_tutorial.bind(true), col)
	elif saved.get("over", false):
		b = _button(tr("MENU_TUT_REPLAY"), _start_tutorial.bind(true), col)
	else:
		b = _button(tr("MENU_TUT_CONTINUE") % [int(saved.get("tutorial_lesson", 1)), 7], _start_tutorial.bind(false), col)
		_button(tr("MENU_TUT_RESTART"), _start_tutorial.bind(true), col)
	_follow_mouse(_side_box)
	b.add_theme_color_override("font_color", ACCENT)
	if not _tut_focused and Career.last_slot() == 0 and Career.first_empty() == 1:
		_tut_focused = true   # once: the rules tabs keep the focus after that
		_focus_pref = b


func _play(s: int) -> void:
	var d: Dictionary = Career.summary(s)
	Career.slot = s
	Career.pending = {}
	Career.look = int(d.get("look", 0))
	Career.menu = false
	_go()


func _go() -> void:
	_leaving = true
	preload("res://scripts/loading_screen.gd").swap(get_tree())   # (paused until then)


# ---------------------------------------------------------------- new career

func _start_wizard(s: int) -> void:
	_draft = {"slot": s, "name": "", "look": 0, "mode": "career",
		"rules": Rules.all_on(), "money": Economy.START_MONEY,
		"strength": NeedsScript.STRENGTHS[0], "flaw": NeedsScript.FLAWS[0]}
	_roll_character()
	_look_last = ""
	_show(_wiz_mode)


## A random driver: model, skin, hair (1 in 4 dyed), clothes and a name that fits the look.
func _roll_character() -> void:
	var model: int = Passengers.DRIVER_MODELS.pick_random()
	var hairs: Array = Passengers.HAIR_DEFAULT
	var hair: int = hairs.pick_random() if randf() < 0.75 else randi_range(6, Models.HAIRS.size() - 1)
	var outfits := _outfit_choices(model)
	_draft.look = Models.make_look(model, randi() % Models.SKINS.size(), hair, outfits.pick_random())
	_draft.name = _any_name(Models.is_female(int(_draft.look)))


## A random name in the current language's spelling that fits a woman's (`female`) or a man's look.
func _any_name(female := false) -> String:
	var lang := TranslationServer.get_locale().substr(0, 2)
	var list: Array = NAMES.get(lang, NAMES["en"])
	var fits: Array = []
	for i in list.size():
		if NAME_SEX[i] == "u" or NAME_SEX[i] == ("f" if female else "m"):
			fits.append(list[i])
	return str(fits.pick_random())


## Outfit seeds for `model` that give different clothes, "as drawn" (0) first.
func _outfit_choices(model: int) -> Array:
	var out := [0]
	var seen := {}
	var outfit := 1
	while out.size() < OUTFIT_CHOICES and outfit < 2000:
		var key := str(Models.outfit_colors(Models.make_look(model, 0, 0, outfit)))
		if not seen.has(key):
			seen[key] = true
			out.append(outfit)
		outfit += 1
	return out


func _wiz_header(step: int, what: String) -> void:
	_title(tr("MENU_NEW"))
	_label(tr("NEW_STEP") % [step, 4] + "  ·  " + what, 22, CYAN)
	_gap(4)


func _wiz_nav(back: Callable, next: Callable, next_text := "") -> void:
	_gap()
	var row := _row()
	_back_button(back, row)
	var b := _button(next_text if next_text != "" else tr("MENU_NEXT"), next, row)
	b.add_theme_color_override("font_color", ACCENT)


## Step 1: a normal career or a creative one (its own rules, picked in the last step).
func _wiz_mode() -> void:
	_back = _show.bind(_screen_title)
	_wiz_header(1, tr("NEW_MODE"))
	var group := ButtonGroup.new()
	for m in ["career", "creative"]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = tr("MODE_" + m.to_upper()) + "\n" + (tr("MODE_CAREER_DESC") % Economy.money(Economy.GOAL)
			if m == "career" else tr("MODE_CREATIVE_DESC"))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		b.button_pressed = _draft.mode == m
		b.pressed.connect(func() -> void: _draft.mode = m)
		_box.add_child(b)
		if b.button_pressed:
			if _focus_pref == null:
				_focus_pref = b
	_wiz_nav(_back, _show.bind(_wiz_driver))


func _set_name(t: String) -> void:
	_draft.name = t


func _name_submitted(_t: String) -> void:
	_wiz_driver_done()


## "Random character": a new look, clothes and a name that fits it.
func _random_character() -> void:
	_roll_character()
	_look_last = "random"
	_show(_wiz_driver)


func _wiz_driver_done() -> void:
	if str(_draft.name).strip_edges() == "":
		_draft.name = _any_name(Models.is_female(int(_draft.look)))
	_draft.name = str(_draft.name).strip_edges()
	_look_last = ""
	_show(_wiz_traits)


## Step 2: the driver: name + "Random character" on top, look below (3D preview, model / skin / hair /
## clothes). Each arrow rebuilds the screen, so the button just pressed gets the focus back (`_look_last`);
## the name lives in `_draft`.
func _wiz_driver() -> void:
	_back = _show.bind(_wiz_mode)
	_wiz_header(2, tr("NEW_DRIVER"))
	var top := _row()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	_label(tr("NEW_NAME"), 20, TEXT, top)
	var edit := LineEdit.new()
	edit.text = str(_draft.name)
	edit.max_length = 18
	edit.custom_minimum_size.x = 220.0
	edit.text_changed.connect(_set_name)
	edit.text_submitted.connect(_name_submitted)
	top.add_child(edit)
	var dice := _button(tr("NEW_RANDOM"), _random_character, top)
	if _look_last == "random":
		_focus_pref = dice
	var row := _row()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var count := Passengers.DRIVER_MODELS.size()
	var parts := Models.look_parts(int(_draft.look))
	_look_arrow("  <  ", "model", -1, row).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_look_preview(int(_draft.look)))
	_look_arrow("  >  ", "model", 1, row).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var n := _label(tr("NEW_LOOK_N") % [maxi(0, Passengers.DRIVER_MODELS.find(int(parts.model))) + 1, count], 20, DIM)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Skin tone, hair colour (Models.SKINS / HAIRS; 0 = the model's own) and clothes (Models.OUTFIT_SLOTS).
	var names := {"skin": "NEW_LOOK_SKIN", "hair": "NEW_LOOK_HAIR", "outfit": "NEW_LOOK_CLOTHES"}
	for what: String in ["skin", "hair", "outfit"]:
		var r := _row()
		r.alignment = BoxContainer.ALIGNMENT_CENTER
		_label(tr(names[what]), 20, TEXT, r).custom_minimum_size.x = 140
		_look_arrow(" < ", what, -1, r)
		var cols: Array = []
		if what == "outfit":
			cols = Models.outfit_colors(int(_draft.look))
		else:
			var c: Color = (Models.SKINS if what == "skin" else Models.HAIRS)[int(parts[what])]
			if c.a > 0.0:
				cols = [c]
		# One swatch per colour (clothes: top + trousers), always 60 px wide so the arrows never move.
		var sw := HBoxContainer.new()
		sw.add_theme_constant_override("separation", 2)
		sw.custom_minimum_size = Vector2(60, 28)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for c: Color in (cols if not cols.is_empty() else [Color(0.5, 0.5, 0.5)]):
			var rect := ColorRect.new()
			rect.color = c
			rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sw.add_child(rect)
		r.add_child(sw)
		_look_arrow(" > ", what, 1, r)
		# Always there and as wide as the name on the left, so the arrows never move.
		_label(tr("NEW_LOOK_OWN") if cols.is_empty() else "", 16, DIM, r).custom_minimum_size.x = 140
	_wiz_nav(_back, _wiz_driver_done)


func _look_arrow(text: String, what: String, step: int, parent: Control) -> Button:
	var b := _button(text, _look_step.bind(what, step), parent)
	if _look_last == "%s%d" % [what, step]:
		_focus_pref = b
	return b


## `what`: "model", "skin", "hair" or "outfit"; `step` +-1.
func _look_step(what: String, step: int) -> void:
	var p := Models.look_parts(int(_draft.look))
	match what:
		"model":
			var models := Passengers.DRIVER_MODELS   # the owner's picks for the driver (no work overalls)
			p.model = models[posmod(maxi(0, models.find(int(p.model))) + step, models.size())]
		"skin":
			p.skin = posmod(int(p.skin) + step, Models.SKINS.size())
		"hair":
			p.hair = posmod(int(p.hair) + step, Models.HAIRS.size())
		"outfit":
			var choices := _outfit_choices(int(p.model))
			p.outfit = choices[posmod(maxi(0, choices.find(int(p.outfit))) + step, choices.size())]
	_draft.look = Models.make_look(int(p.model), int(p.skin), int(p.hair), int(p.outfit))
	_look_last = "%s%d" % [what, step]
	_show(_wiz_driver)


## A little 3D stage of its own (not the city behind the menu) with the driver turning slowly.
func _look_preview(pick: int) -> SubViewportContainer:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(260.0, 270.0)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	holder.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 32.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.6)
	env.ambient_light_energy = 0.8
	cam.environment = env
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.05, 3.9), Vector3(0.0, 0.92, 0.0))
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	key.light_color = Color(1.0, 0.85, 0.8)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15.0, 200.0, 0.0)
	rim.light_color = Color(0.5, 0.8, 1.0)
	rim.light_energy = 0.8
	vp.add_child(rim)
	_preview = Node3D.new()
	vp.add_child(_preview)
	var person := Models.person(pick, "Idle")
	_preview.add_child(person)
	_preview.rotation.y = PI   # Models.person faces -Z: start facing the camera
	return holder


func _wiz_traits() -> void:
	_back = _show.bind(_wiz_driver)
	_wiz_header(3, tr("NEW_TRAITS"))
	var cols := _row()
	for kind in ["strength", "flaw"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		_label(tr("NEW_STRENGTH") if kind == "strength" else tr("NEW_FLAW"), 22, CYAN, col)
		var group := ButtonGroup.new()
		var list: Array = NeedsScript.STRENGTHS if kind == "strength" else NeedsScript.FLAWS
		for id in list:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = group
			b.text = _trait(id) + "\n" + tr("TRAIT_" + id + "_DESC")
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size.x = 320.0
			b.add_theme_font_size_override("font_size", 19)
			b.button_pressed = _draft[kind] == id
			b.pressed.connect(_pick_trait.bind(kind, id))
			col.add_child(b)
			if b.button_pressed and kind == "strength":
				_focus_pref = b
	_wiz_nav(_back, _show.bind(_wiz_rules if _draft.mode == "creative" else _wiz_contract))


func _pick_trait(kind: String, id: String) -> void:
	_draft[kind] = id


## A trait's name in the drafted driver's gender ("Паливний скнара|Паливна скнара").
func _trait(id: String) -> String:
	return Plural.gender(tr("TRAIT_" + id), Models.is_female(int(_draft.look)))


func _wiz_contract() -> void:
	_back = _show.bind(_wiz_traits)
	_wiz_header(4, tr("NEW_CONTRACT"))
	var s := str(_draft.strength)
	var f := str(_draft.flaw)
	_label(tr("NEW_CONTRACT_TEXT") % [str(_draft.name), _trait(s), tr("TRAIT_" + s + "_DESC"),
		_trait(f), tr("TRAIT_" + f + "_DESC"), Economy.money(Economy.START_MONEY),
		Economy.money(Economy.LEASE), Economy.money(Economy.GOAL), Economy.MAX_STRIKES,
		Economy.RATING_FIRE_BELOW, Economy.RATING_MIN_RIDES])
	_wiz_nav(_back, _sign, tr("NEW_SIGN"))


func _sign() -> void:
	var s := int(_draft.slot)
	Career.delete(s)   # replacing a finished (or chosen) career in this slot
	Career.slot = s
	Career.pending = {"name": _draft.name, "look": _draft.look, "strength": _draft.strength, "flaw": _draft.flaw}
	if _draft.mode == "creative":
		Career.pending.rules = _draft.rules
		Career.pending.money = _draft.money
	Career.look = int(_draft.look)
	Career.menu = false
	_go()


# ---------------------------------------------------------------- creative rules

var _focus_id := ""                  # the rules screen rebuilds on every click: keep the focus where it was


## Step 5 of a creative career: presets, starting money and every rule.
func _wiz_rules() -> void:
	_back = _show.bind(_wiz_traits)
	_wiz_header(4, tr("NEW_RULES"))
	_rules_editor(_draft.rules, true)
	_wiz_nav(_back, _sign, tr("NEW_START"))


## In the game (pause menu, creative careers): the same switches, applied at once.
func _screen_live_rules() -> void:
	_back = _home
	_title(tr("PAUSE_RULES"))
	_label(tr("RULES_LIVE_NOTE"), 18, DIM)
	_rules_editor(state.rules, false)
	_gap()
	_back_button(_home)


## Preset buttons, the starting money (new careers only) and a toggle per rule, by group.
## Every click changes `rules` in place and rebuilds the screen (the preset highlight follows).
func _rules_editor(rules: Dictionary, with_money: bool) -> void:
	var money := int(_draft.get("money", Economy.START_MONEY)) if with_money else -1
	var now := Rules.preset_of(rules, money) if with_money else ""
	_label(tr("RULES_PRESETS"), 20, CYAN)
	var row := _row()
	for p: String in Rules.PRESETS:
		var b := _button(tr("PRESET_" + p.to_upper()), _apply_preset.bind(rules, p, with_money), row)
		_mark(b, p == now, "preset_" + p)
	if with_money:
		_label(tr("RULES_START_MONEY"), 20, CYAN)
		var mrow := _row()
		for m: int in Rules.START_MONEY:
			var b := _button(Economy.money(m), _set_start_money.bind(m), mrow)
			_mark(b, m == money, "money_%d" % m)
	for g: String in Rules.GROUPS:
		_label(tr("RULE_GROUP_" + g.to_upper()), 20, CYAN)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		_box.add_child(grid)
		for r: Dictionary in Rules.LIST:
			if r.group != g:
				continue
			var id: String = r.id
			var on := bool(rules.get(id, true))
			var b := _button(("✔  " if on else "✖  ") + tr("RULE_" + id.to_upper()) + "\n" + tr("RULE_" + id.to_upper() + "_DESC"),
				_toggle_rule.bind(rules, id), grid)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = 330.0
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 18)
			if not on:
				b.add_theme_color_override("font_color", DIM)
			_mark(b, on, "rule_" + id)


## Chosen = filled pink (like a picked trait); `id` keeps the focus on it across rebuilds.
func _mark(b: Button, chosen: bool, id: String) -> void:
	if chosen:
		b.add_theme_stylebox_override("normal", _root.theme.get_stylebox("pressed", "Button"))
		b.add_theme_stylebox_override("hover", _root.theme.get_stylebox("pressed", "Button"))
	if id == _focus_id:
		_focus_pref = b


func _apply_preset(rules: Dictionary, p: String, with_money: bool) -> void:
	var pre := Rules.preset(p)
	for id: String in pre:
		rules[id] = pre[id]
	if with_money:
		_draft.money = int(Rules.PRESETS[p].money)
	_focus_id = "preset_" + p
	_rules_changed()


func _set_start_money(m: int) -> void:
	_draft.money = m
	_focus_id = "money_%d" % m
	_show(_current)


func _toggle_rule(rules: Dictionary, id: String) -> void:
	rules[id] = not bool(rules.get(id, true))
	_focus_id = "rule_" + id
	_rules_changed()


func _rules_changed() -> void:
	if state:
		state.save_game()
	_show(_current)


# ---------------------------------------------------------------- rules, controls, settings

const RULES := [
	["RULES_JOB_T", "RULES_JOB"], ["RULES_MONEY_T", "RULES_MONEY"], ["RULES_RATING_T", "RULES_RATING"],
	["RULES_BODY_T", "RULES_BODY"], ["RULES_LAYERS_T", "RULES_LAYERS"], ["RULES_PERMITS_T", "RULES_PERMITS"], ["RULES_RADIO_T", "RULES_RADIO"], ["RULES_COAST_T", "RULES_COAST"],
	["RULES_POLICE_T", "RULES_POLICE"],
]


func _rules_text(i: int) -> String:
	var key: String = RULES[i][1]
	match key:
		"RULES_MONEY":
			return tr(key) % [Economy.money(Economy.LEASE), Plural.n(Economy.MAX_STRIKES, "WORD_PAYMENTS"),
				Economy.money(Economy.GOAL), Economy.money(Economy.TOTALLED_DEBT)]
		"RULES_RATING":
			return tr(key) % [Economy.RATING_FIRE_BELOW, Economy.RATING_MIN_RIDES]
		"RULES_LAYERS":
			return tr(key) % [Economy.SMOG_MULTIPLIER, Economy.CROWN_MULTIPLIER]
		"RULES_PERMITS":
			return tr(key) % [Economy.PERMIT_RIDES, Economy.money(Economy.SMOG_PERMIT_PRICE), Economy.money(Economy.CROWN_PERMIT_PRICE),
				Economy.money(Economy.AUTO_SONAR_PRICE)]
		"RULES_COAST":
			return tr(key) % Economy.SUBURB_MULTIPLIER
		"RULES_POLICE":
			return tr(key) % [Economy.money(Economy.FINE_DAMAGE), Economy.money(Economy.IMPOUND_FEE)]
	return tr(key)


func _rules_go(page: int) -> void:
	_rules_page = page
	_show(_screen_rules)


func _screen_rules() -> void:
	_back = _home
	_title(tr("MENU_RULES"))
	if not state:   # on the title screen the tutorial sits in a panel to the right
		_tutorial_block()
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 8)
	tabs.add_theme_constant_override("v_separation", 8)
	_box.add_child(tabs)
	for i in RULES.size():
		var b := _button(tr(RULES[i][0]), _rules_go.bind(i), tabs)
		if i == _rules_page:
			# The open page: filled pink like a chosen option, and where the focus starts.
			b.add_theme_stylebox_override("normal", _root.theme.get_stylebox("pressed", "Button"))
			b.add_theme_stylebox_override("hover", _root.theme.get_stylebox("pressed", "Button"))
			if _focus_pref == null:
				_focus_pref = b
	_gap(4)
	_label(tr(RULES[_rules_page][0]), 26, CYAN)
	_label(_rules_text(_rules_page))
	_gap()
	_back_button(_home)


const CONTROLS := [
	["CTRL_FLY", "W / S", "RT / LT"], ["CTRL_TURN", "A / D", "L-stick ← →"], ["CTRL_STRAFE", "Q / E", "R-stick ← →"],
	["CTRL_UPDOWN", "Space / Ctrl", "R-stick ↑ ↓"], ["CTRL_BOOST", "Shift", "A"], ["CTRL_SONAR", "R", "Y"],
	["CTRL_PHONE", "Tab / X", "D-pad ↑"], ["CTRL_APPS", "Shift+Tab / Tab", "D-pad ↑ + ← →"], ["CTRL_ACCEPT", "1 / 2 / 3", "D-pad ← ↓ →"], ["CTRL_MIRROR", "M", "X"], ["CTRL_FRONT", "F", "X"],
	["CTRL_NAVI", "1-3, H", "D-pad ← ↓ →, R3"], ["CTRL_NAVI_DEPOT", "4", "L3"], ["CTRL_RADIO_SCAN", "< / >", "D-pad ← →"], ["CTRL_RADIO", "1 / 2 / 3", "D-pad ↓"], ["CTRL_RADIO_VOLUME", "- / +", "—"], ["CTRL_ROUTE_OFF", "0", "—"],
	["CTRL_USE", "G", "B"], ["CTRL_SLEEP", "Z", "RB"], ["CTRL_BREATHE", "V", "LB"], ["CTRL_TOW", "T", "L3"],
	["CTRL_HOME", "H", "R3"], ["CTRL_RESET", "Backspace", "Back"], ["CTRL_SKIP", "Enter", "Start"],
	["CTRL_MENU", "Esc", "Start"], ["CTRL_FPS", "F3", "—"], ["CTRL_SHOT", "F11", "—"], ["CTRL_FULLSCREEN", "Alt + Enter", "—"],
]


func _screen_controls() -> void:
	_back = _home
	_title(tr("MENU_CONTROLS"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	# Only the key table scrolls; the title and Back stay put (_show sizes the box to the screen).
	_inner_scroll = ScrollContainer.new()
	_inner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_inner_scroll)
	_inner_scroll.add_child(grid)
	for h in ["CTRL_ACTION", "CTRL_KEYS", "CTRL_PAD"]:
		var l := Label.new()
		l.text = tr(h)
		l.add_theme_color_override("font_color", CYAN)
		grid.add_child(l)
	for row in CONTROLS:
		for i in 3:
			var l := Label.new()
			l.text = tr(row[0]) if i == 0 else KeyCaps.keys(str(row[i])) if i == 1 else str(row[i])
			l.add_theme_font_size_override("font_size", 20)
			l.add_theme_color_override("font_color", TEXT if i == 0 else Color(1.0, 0.85, 0.5))
			grid.add_child(l)
	_gap()
	_back_button(_home)


func _screen_settings() -> void:
	_back = _home
	_title(tr("MENU_SETTINGS"))
	_label(tr("SET_LANGUAGE"), 22, CYAN)
	var row := _row()
	var group := ButtonGroup.new()
	for lang in GameState.LOCALES:
		var b := Button.new()
		b.text = LANG_NAMES[lang]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = TranslationServer.get_locale().begins_with(lang)
		b.pressed.connect(_set_language.bind(lang))
		row.add_child(b)
		if b.button_pressed:
			if _focus_pref == null:
				_focus_pref = b
	_gap()
	_label(tr("SET_SCREEN"), 22, CYAN)
	var srow := _row()
	var sgroup := ButtonGroup.new()
	for full in [true, false]:
		var b := Button.new()
		b.text = tr("SET_FULLSCREEN" if full else "SET_WINDOWED")
		b.toggle_mode = true
		b.button_group = sgroup
		b.button_pressed = Career.fullscreen() == full
		b.pressed.connect(Career.set_fullscreen.bind(full))
		srow.add_child(b)
	_gap()
	_label(tr("SET_QUALITY"), 22, CYAN)
	var qrow := _row()
	var qgroup := ButtonGroup.new()
	var walls: Array[Button] = []
	for q: String in Career.QUALITIES:
		var b := Button.new()
		b.text = tr("SET_QUALITY_" + q.to_upper())
		b.toggle_mode = true
		b.button_group = qgroup
		b.button_pressed = Career.quality() == q
		b.pressed.connect(_set_quality.bind(q, walls))
		qrow.add_child(b)
	_label(tr("SET_QUALITY_HINT"), 16, DIM)
	_gap()
	_label(tr("SET_WALLS"), 22, CYAN)
	var wrow := _row()
	var wgroup := ButtonGroup.new()
	for detailed in [true, false]:
		var b := Button.new()
		b.text = tr("SET_WALLS_ON" if detailed else "SET_WALLS_OFF")
		b.toggle_mode = true
		b.button_group = wgroup
		b.button_pressed = Career.wall_detail() == detailed
		b.pressed.connect(_set_walls.bind(detailed))
		wrow.add_child(b)
		walls.append(b)
	_gap()
	_label(tr("SET_SCENES"), 22, CYAN)
	var skipped := Career.SCENES.filter(Career.skip_setting).size()
	_button(tr("SET_SCENES_NONE") if skipped == 0 else tr("SET_SCENES_SOME") % [skipped, Career.SCENES.size()], _show.bind(_screen_scenes))
	_gap()
	_label(tr("SET_SOUND"), 22, CYAN)
	for key: String in Sfx.VOLUMES:
		var r := _row()
		var name_label := _label(tr("SET_VOL_" + key.to_upper()), 20, TEXT, r)
		name_label.custom_minimum_size.x = 220
		name_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = Career.volume(key)
		slider.custom_minimum_size = Vector2(280, 28)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(slider)
		var pct := _label("%d %%" % roundi(slider.value * 100.0), 20, DIM, r)
		slider.value_changed.connect(_set_volume.bind(key, pct))
	_gap()
	_back_button(_home)


## A scrolling column for long texts: the title above and the buttons below it stay put.
func _scroll_column() -> VBoxContainer:
	_inner_scroll = ScrollContainer.new()
	_inner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_inner_scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	_inner_scroll.add_child(col)
	return col


func _space(parent: Node, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	parent.add_child(c)


func _screen_credits() -> void:
	_back = _home
	_title(tr("MENU_CREDITS"))
	var col := _scroll_column()
	for row: Array in Credits.TEAM:
		_label(tr(row[0]), 18, CYAN, col)
		_label(tr(row[1]), 28, TEXT, col)
		_space(col, 14)
	_label(tr("CRED_MODELS"), 18, CYAN, col)
	_label("Quaternius", 22, TEXT, col)
	_label("quaternius.com  ·  CC0", 17, DIM, col)
	_space(col, 14)
	_label(tr("CRED_PROPS"), 18, CYAN, col)
	for entry: Array in Credits.CC_BY:
		_label(entry[0], 22, TEXT, col)
		for m: Array in entry[1]:
			var line := "“%s”  ·  %s" % [m[0], m[1]]
			_label(line + ("  ·  " + tr("CRED_CHANGED") if m[2] else ""), 17, DIM, col)
		_space(col, 6)
	_label(tr("CRED_CC_BY") % Credits.CC_BY_URL, 17, DIM, col)
	_space(col, 14)
	_label(tr("CRED_SOUND"), 18, CYAN, col)
	_label("Kenney", 22, TEXT, col)
	_label("kenney.nl  ·  CC0", 17, DIM, col)
	_space(col, 6)
	_label(tr("CRED_FREESOUND"), 22, TEXT, col)
	_label(",  ".join(PackedStringArray(Credits.FREESOUND)), 17, DIM, col)
	_label("freesound.org  ·  CC0", 17, DIM, col)
	_space(col, 14)
	_label(tr("CRED_ENGINE"), 18, CYAN, col)
	_label("Godot Engine", 22, TEXT, col)
	_label("godotengine.org/license", 17, DIM, col)
	_gap(4)
	var buttons := _row()   # side by side: up / down are free to scroll the list
	_back_button(_home, buttons)
	_button(tr("CRED_LICENCES"), _show.bind(_screen_licences), buttons)


func _screen_licences() -> void:
	var back := _show.bind(_screen_credits)
	_back = back
	_title(tr("CRED_LICENCES"))
	var col := _scroll_column()
	for block in Credits.engine_licences():
		_label(block, 15, DIM, col)
		_space(col, 12)
	_gap(4)
	_back_button(back)


func _set_walls(detailed: bool) -> void:
	Career.set_wall_detail(detailed)
	get_tree().call_group("city", "apply_wall_detail")


## Graphics quality; `walls` = the building detail buttons (detailed, plain), which follow it.
func _set_quality(q: String, walls: Array[Button]) -> void:
	Career.set_quality(q)
	Career.apply_quality(get_tree())
	for i in walls.size():
		walls[i].set_pressed_no_signal(Career.wall_detail() == (i == 0))


func _set_volume(v: float, key: String, pct: Label) -> void:
	Career.set_volume(key, v)
	Sfx.apply_volume(key, v)
	pct.text = "%d %%" % roundi(v * 100.0)
	Sfx.ui("k/tick_001", -4.0)


func _set_language(lang: String) -> void:
	Career.set_locale(lang)   # the screen rebuilds itself (_notification)
	if state:
		state.locale = lang


# ---------------------------------------------------------------- in the game

func _open_pause() -> void:
	_root.visible = true
	get_tree().paused = true
	Sfx.ui("k/open_001", -4.0)
	_show(_screen_pause)


func _resume() -> void:
	if state and state.over:
		return
	_root.visible = false
	get_tree().paused = false
	Sfx.ui("k/close_001", -4.0)


## Enter skipped a cut-in scene (Cutscenes.ask_skip; `kind` = Career.SCENES): skip such scenes every time?
func ask_skip(kind: String) -> void:
	_root.visible = true
	get_tree().paused = true
	Sfx.ui("k/open_001", -4.0)
	_show(_screen_ask_skip.bind(kind))


func _screen_ask_skip(kind: String) -> void:
	_label(tr("ASK_SKIP"), 24)
	var never := _check_box(tr("ASK_SKIP_NEVER"))   # (its own setting, saved with whichever answer is given)
	_back = _answer_skip.bind([], never)
	_button(tr("ASK_SKIP_" + kind.to_upper()), _answer_skip.bind([kind], never))
	_button(tr("ASK_SKIP_ALL"), _answer_skip.bind(Career.SCENES, never))
	_focus_pref = _button(tr("ASK_SKIP_ONCE"), _answer_skip.bind([], never))   # (tapping Enter on changes nothing)
	_gap(2.0)
	_box.add_child(never)
	_label(tr("ASK_SKIP_HINT"), 17, DIM)


## A box to tick: no frame of its own, so it doesn't look like one more button.
func _check_box(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.add_theme_constant_override("h_separation", 12)
	for style: String in ["normal", "hover", "pressed", "hover_pressed"]:
		c.add_theme_stylebox_override(style, _box_style(Color.TRANSPARENT, Color.TRANSPARENT, 0))
	for on: bool in [false, true]:
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26"><rect x="2" y="2" width="22" height="22" rx="4" fill="%s" stroke="#%s" stroke-width="2"/>%s</svg>' % [
			"#" + CYAN.to_html(false) if on else "#14141f", CYAN.to_html(false),
			'<path d="M7 13.5 L11.5 18 L19.5 8.5" fill="none" stroke="#0a0a12" stroke-width="3.2"/>' if on else ""])
		c.add_theme_icon_override("checked" if on else "unchecked", ImageTexture.create_from_image(img))
	return c


## `kinds` = skipped from now on ([] = just this time).
func _answer_skip(kinds: Array, never: CheckBox) -> void:
	if not kinds.is_empty():
		Career.set_skip(true, kinds)
	if never.button_pressed:
		Career.stop_asking_skip()
	_resume()


## Settings: which kinds of cut-in scenes are shown.
func _screen_scenes() -> void:
	_back = _show.bind(_screen_settings)
	_title(tr("SET_SCENES"))
	for kind: String in Career.SCENES:
		var row := _row()
		var l := _label(tr("SCENE_" + kind.to_upper()), 20, TEXT, row)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var group := ButtonGroup.new()
		for skip: bool in [false, true]:
			var b := Button.new()
			b.text = tr("SET_CAB_SKIP" if skip else "SET_CAB_SHOW")
			b.toggle_mode = true
			b.button_group = group
			b.button_pressed = Career.skip_setting(kind) == skip
			b.pressed.connect(Career.set_skip.bind(skip, [kind]))
			row.add_child(b)
	_gap()
	var both := _row()
	for skip: bool in [false, true]:
		_button(tr("SET_SCENES_SKIP_ALL" if skip else "SET_SCENES_SHOW_ALL"), func() -> void:
			Career.set_skip(skip, Career.SCENES)
			_show(_screen_scenes), both)
	_gap()
	_back_button(_show.bind(_screen_settings))


func _screen_pause() -> void:
	_back = _resume
	_title(tr("PAUSE_TITLE"))
	_label(tr("PAUSE_LINE") % [Career.shown_name(state.driver_name), state.day(), state.clock_text(),
		Economy.money(state.money)], 20, DIM)
	_gap(4)
	_button(tr("PAUSE_RESUME"), _resume)
	if tutorial:
		_button(tr("PAUSE_TUT_SKIP"), _tutorial_skip)
		_button(tr("MENU_TUT_RESTART"), _start_tutorial.bind(true))
	if state.creative:
		_button(tr("PAUSE_RULES"), _show.bind(_screen_live_rules))
	_button(tr("MENU_RULES"), _rules_go.bind(0))
	_button(tr("MENU_CONTROLS"), _show.bind(_screen_controls))
	_button(tr("MENU_SETTINGS"), _show.bind(_screen_settings))
	if not Career.tutorial:
		_button(tr("MENU_STATS"), _show_live_stats.bind(_screen_pause))
		_button(tr("PAUSE_RESTART"), _ask_restart.bind(Career.slot, _screen_pause))
	_button(tr("PAUSE_TUT_LEAVE") if Career.tutorial else tr("PAUSE_EXIT"), _exit_to_menu)
	_button(tr("PAUSE_QUIT"), _quit_game)


# ---------------------------------------------------------------- career stats (career_stats.gd)

func _show_live_stats(from: Callable) -> void:
	_show(_screen_stats.bind(state.summary(), from))


## `d`: a save, or the running career in the same shape (GameState.summary). `from`: the screen Back goes to.
func _screen_stats(d: Dictionary, from: Callable) -> void:
	var back := _show.bind(from)
	_back = back
	_title(tr("STAT_TITLE") % Career.shown_name(str(d.get("name", ""))))
	var s := CareerStats.from_save(d, Career.day_of(d))
	if int(s.from) > 1:
		_label(tr("STAT_SINCE") % int(s.from), 17, DIM)
	var col := _scroll_column()
	_stat_head(tr("STAT_RIDES"), col)
	_stat(tr("STAT_DAY"), str(Career.day_of(d)), col)
	_stat(tr("STAT_DONE"), str(int(d.get("completed", d.get("rides", 0)))), col)
	_stat(tr("STAT_RATING"), "★%.1f" % Career.rating_of(d), col)
	_stat(tr("STAT_STARS"), "★%.2f" % (float(s.stars) / float(s.rated)) if float(s.rated) > 0.0 else "-", col)
	_stat(tr("STAT_DISTANCE"), Economy.distance(float(s.metres)), col)
	_stat(tr("STAT_BEST_FARE"), Economy.money(float(s.best_fare)), col)
	_stat(tr("STAT_BEST_TIP"), Economy.money(float(s.best_tip)), col)
	_stat(tr("STAT_BEST_DAY"), tr("STAT_BEST_DAY_V") % [Economy.money(float(s.best_day)), int(s.best_day_no)] if int(s.best_day_no) > 0 else "-", col)
	_stat_head(tr("STAT_DAMAGE"), col)
	_stat(tr("STAT_WRECKS"), str(int(s.wrecks)), col)
	_stat(tr("STAT_CRASHES"), "%d %%" % roundi(float(s.damage)), col)
	var avg := CareerStats.per_ten(s)
	_stat(tr("STAT_PER_TEN"), "%d %%" % roundi(avg) if avg >= 0.0 else tr("STAT_LATER"), col)
	_stat(tr("STAT_LAST_TEN"), "%d %%" % roundi(CareerStats.last_ten(s)) if avg >= 0.0 else tr("STAT_LATER"), col)
	_stat(tr("STAT_REPAIRED"), "%d %%" % roundi(float(s.repaired)), col)
	_stat(tr("STAT_REPAIR_COST"), Economy.money(float(s.out.get("BANK_REPAIR", 0.0))), col)
	_stat_head(tr("STAT_POLICE"), col)
	_stat(tr("STAT_STOPS"), str(int(s.stops)), col)
	_stat(tr("STAT_FINES"), Economy.money(float(s.out.get("BANK_FINES", 0.0))), col)
	_stat(tr("STAT_ESCAPED"), str(int(s.escaped)), col)
	_stat(tr("STAT_ARRESTS"), str(int(s.arrests)), col)
	_stat_head(tr("STAT_PAX"), col)
	_stat_list(s.types, func(k: String) -> String: return tr("STAT_PAX_" + k), func(v: float) -> String: return str(int(v)), col)
	for side: String in ["in", "out"]:
		_stat_head(tr("STAT_MONEY_" + side.to_upper()) % Economy.money(CareerStats.total(s[side])), col)
		_stat_list(s[side], func(k: String) -> String: return tr(k), func(v: float) -> String: return Economy.money(v), col)
	_gap(4)
	_back_button(back)


func _stat_head(text: String, col: Node) -> void:
	if col.get_child_count() > 0:
		_space(col, 10)
	_label(text, 20, CYAN, col)


func _stat(what: String, value: String, col: Node) -> void:
	var r := _row(col)
	_label(what, 18, DIM, r)
	var v := _label(value, 18, TEXT, r)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal = Control.SIZE_SHRINK_END
	_space(r, 0)
	r.get_child(-1).custom_minimum_size.x = 10.0   # clear of the scroll bar


## Rows for a {key: number}, the biggest first.
func _stat_list(values: Dictionary, name_of: Callable, text_of: Callable, col: Node) -> void:
	var keys := values.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(values[a]) > float(values[b]))
	for k: String in keys:
		_stat(name_of.call(k), text_of.call(float(values[k])), col)
	if keys.is_empty():
		_stat("-", "", col)


func _tutorial_skip() -> void:
	_resume()
	tutorial.call("skip")


func _exit_to_menu() -> void:
	if not state.over:
		state.save_game()
	Career.menu = true
	if Career.tutorial:
		Career.tutorial = false
		Career.slot = 1   # out of the tutorial's hidden slot 0
	_go()


func _quit_game() -> void:
	state.save_game()
	get_tree().quit()


## The career has ended (win or fired): it stays in its slot as finished.
func show_game_over(title: String, text: String) -> void:
	_over_title = title
	_over_text = text
	_root.visible = true
	get_tree().paused = true
	_show(_screen_over)
	if state and state.won:   # the win's own song, once (owner, 2026-12-30)
		state.won = false
		var song := AudioStreamPlayer.new()
		song.name = "WinSong"
		song.bus = "Music"
		song.volume_db = Radio.LEVEL
		song.stream = Radio._stream(Radio.win_song(state.look))
		add_child(song)
		Sfx.stop_on_exit(song)
		song.play()


func _screen_over() -> void:
	_title(_over_title)
	_label(_over_text, 24)
	_gap()
	if Career.tutorial:   # the tutorial's last lesson: straight on to a real career
		_button(tr("OVER_START_CAREER"), _career_after_tutorial)
	if Career.slot > 0 and not Career.tutorial:
		_button(tr("OVER_RESTART"), _restart.bind(Career.slot))   # (it's over: nothing to lose, nothing to ask)
	if not Career.tutorial:
		_button(tr("MENU_STATS"), _show_live_stats.bind(_screen_over))
	_button(tr("OVER_MENU"), _exit_to_menu)
	if Career.slot > 0 and not Career.tutorial:
		_button(tr("OVER_NEW"), _new_in_this_slot)


func _career_after_tutorial() -> void:
	Career.menu = true
	Career.tutorial = false
	Career.slot = 1
	Career.wizard_slot = Career.first_empty()   # 0 (every slot taken): the title screen, Careers picks one
	_go()


func _new_in_this_slot() -> void:
	Career.menu = true
	Career.wizard_slot = Career.slot
	_go()
