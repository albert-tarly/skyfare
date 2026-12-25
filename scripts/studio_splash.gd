class_name StudioSplash extends CanvasLayer
## The Perebor Studio splash at launch (owner, 2026-12-21): black screen, the logo + name (assets/ui/studio_splash.png,
## tools/make_splash.py) fades in, then the game loads behind it (main.tscn on the engine's loader thread, then
## WarmUp makes every passenger body), a thin bar under the name shows both, then the logo fades out to black and the
## black fades into the title screen. Started by boot.gd (the first scene); lives under the root, so it outlives the
## scene change. Keys and clicks are held until the menu shows. `--splash` shows it in a --write-movie recording too.

const MAIN := "res://scenes/main.tscn"
const IMAGE := "res://assets/ui/studio_splash.png"
const BAR_Y := 0.59                 # bar centre, share of the image's height (the name ends at ~0.563)
const BAR_W := 0.06                 # share of the image's width
const BAR_COLOR := Color("f0f0f0")  # = make_splash.py INK
const LOAD_SHARE := 0.35            # of the bar: loading main.tscn; the rest is the warm-up
const FADE_IN := 0.8
const HOLD := 1.5                   # s the logo stays up at least, from the end of the fade-in
const FADE_OUT := 0.6
const REVEAL := 0.9                 # s the black takes to fade into the title screen
const BUDGET_US := 40000            # WarmUp's time per frame meanwhile (8 ms normally: the menu must stay smooth)

enum Phase { IN, LOAD, SWITCH, WARM, OUT, REVEAL }

var _phase := Phase.IN
var _t := 0.0            # s in this phase
var _shown := 0.0        # s since the fade-in ended
var _bar := 0.0          # 0..1, only grows
var _bg: ColorRect
var _art: Control        # logo + bar


## A splash at this launch? Not with test flags, reels, headless runs or recordings (unless --splash).
static func wanted() -> bool:
	var rec := Engine.get_write_movie_path() != "" and not "--splash" in OS.get_cmdline_user_args()
	return Career.menu and not Career.reel and DisplayServer.get_name() != "headless" and not rec


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = ColorRect.new()
	_bg.color = Color.BLACK
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bg)
	_art = Control.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.modulate.a = 0.0
	_bg.add_child(_art)
	var pic := TextureRect.new()
	pic.texture = load(IMAGE)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(pic)
	var bar := Control.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_bar.bind(bar))
	_art.add_child(bar)


func _process(delta: float) -> void:
	_t += delta
	if _phase > Phase.IN:
		_shown += delta
	match _phase:
		Phase.IN:
			_art.modulate.a = clampf(_t / FADE_IN, 0.0, 1.0)
			if _t >= FADE_IN:
				ResourceLoader.load_threaded_request(MAIN)
				_go(Phase.LOAD)
		Phase.LOAD:
			var got := []
			var status := ResourceLoader.load_threaded_get_status(MAIN, got)
			_grow(LOAD_SHARE * (float(got[0]) if not got.is_empty() else 0.0))
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				var packed := ResourceLoader.load_threaded_get(MAIN) as PackedScene
				_grow(LOAD_SHARE)
				get_tree().change_scene_to_packed(packed)   # main.gd starts WarmUp in its _ready
				_go(Phase.SWITCH)
		Phase.SWITCH:   # the boot scene is gone once the main one is current
			var now := get_tree().current_scene
			if now and now.scene_file_path == MAIN:
				WarmUp.budget_us = BUDGET_US
				_go(Phase.WARM)
		Phase.WARM:
			_grow(LOAD_SHARE + (1.0 - LOAD_SHARE) * (1.0 if WarmUp.finished else WarmUp.share))
			if WarmUp.finished and _shown >= HOLD:
				WarmUp.budget_us = 8000
				_go(Phase.OUT)
		Phase.OUT:
			_art.modulate.a = 1.0 - clampf(_t / FADE_OUT, 0.0, 1.0)
			if _t >= FADE_OUT:
				_go(Phase.REVEAL)
		Phase.REVEAL:
			_bg.color.a = 1.0 - clampf(_t / REVEAL, 0.0, 1.0)
			if _t >= REVEAL:
				queue_free()


func _exit_tree() -> void:
	if _phase == Phase.LOAD:   # (closed while it loads: not picked up, it would leak)
		ResourceLoader.load_threaded_get(MAIN)


func _go(p: Phase) -> void:
	_phase = p
	_t = 0.0


func _grow(to: float) -> void:
	if to > _bar:
		_bar = to
		_art.get_child(1).queue_redraw()


func _input(event: InputEvent) -> void:
	if _phase < Phase.REVEAL and (event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()   # the menu waits under the logo


## The bar, placed on the image as the TextureRect draws it (16:9 fitted into the window).
func _draw_bar(on: Control) -> void:
	var area := on.size
	var img := Vector2(16.0, 9.0)
	var drawn := img * minf(area.x / img.x, area.y / img.y)
	var origin := (area - drawn) * 0.5
	var w := drawn.x * BAR_W
	var h := maxf(2.0, drawn.y * 0.0025)
	var at := origin + Vector2((drawn.x - w) * 0.5, drawn.y * BAR_Y - h * 0.5)
	on.draw_rect(Rect2(at, Vector2(w, h)), Color(BAR_COLOR, 0.15))
	on.draw_rect(Rect2(at, Vector2(w * _bar, h)), BAR_COLOR)
