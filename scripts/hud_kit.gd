class_name HudKit
extends RefCounted
## The one look of the in-game UI (hud.gd, phone.gd, the police stop, the station dock): colours,
## panels, labels, key caps, segment meters, the choice card and the altimeter tape.
##
## Colours mean the same everywhere: white info, green good / money in, orange warning, red danger,
## red + blue police, taxi yellow only for the job and the route (like the route line and Farewell).

const INFO := Color(0.93, 0.95, 1.0)
const DIM := Color(0.8, 0.84, 0.92, 0.6)
const GOOD := Color(0.42, 0.93, 0.56)
const WARN := Color(1.0, 0.6, 0.18)
const DANGER := Color(1.0, 0.3, 0.25)
const JOB := Color(1.0, 0.82, 0.2)
const NOTICE := Color(1.0, 0.92, 0.55)   # centre notices (what just happened: slept, refuelled, paid...)
## The driver's rating: orange as a warning once it shows below Economy.RATING_LOW.
static func rating_color(rating: float, fine := INFO) -> Color:
	return WARN if snappedf(rating, 0.01) < Economy.RATING_LOW else fine


const POLICE_BLUE := Color(0.3, 0.48, 1.0)
const BG := Color(0.03, 0.04, 0.07, 0.72)
const EMPTY_SEG := Color(1.0, 1.0, 1.0, 0.14)


## 0 fine (white), 1 warning (orange), 2 danger (red).
static func level_color(level: int) -> Color:
	return [INFO, WARN, DANGER][clampi(level, 0, 2)]


## 1 -> 0.45 and back, a couple of times a second: for things that need you now.
static func pulse() -> float:
	return 0.72 + 0.28 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 2.2)


static func style(bg := BG, border := Color(1, 1, 1, 0.1), width := 1, radius := 8, margin := 12.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func panel(bg := BG, border := Color(1, 1, 1, 0.1), width := 1, margin := 12.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", style(bg, border, width, 8, margin))
	return p


static func label(size: int, color := INFO, parent: Node = null) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(l)
	return l


static func hbox(sep := 10, parent: Node = null) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(h)
	return h


static func vbox(sep := 4, parent: Node = null) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(v)
	return v


## A key on a light cap, then what it does: `[G] Repair $340`. Greyed out when not possible;
## `note` (dim) says why or adds a detail.
static func keycap(key: String, text: String, enabled := true, size := 18, note := "") -> HBoxContainer:
	var h := hbox(10)
	if key != "":
		var cap := PanelContainer.new()
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := style(Color(0.95, 0.96, 1.0, 0.92 if enabled else 0.3), Color(0, 0, 0, 0), 0, 5, 0.0)
		s.content_margin_left = 8
		s.content_margin_right = 8
		s.content_margin_top = 1
		s.content_margin_bottom = 1
		cap.add_theme_stylebox_override("panel", s)
		var k := Label.new()
		k.text = key
		k.add_theme_font_size_override("font_size", size - 2)
		k.add_theme_color_override("font_color", Color(0.05, 0.06, 0.1))
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_child(k)
		h.add_child(cap)
	var t := label(size, INFO if enabled else DIM, h)
	t.text = text
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if note != "":
		var n := label(size - 3, DIM, h)
		n.text = note
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return h


## A decision while the game waits: title, a few facts, then the options as key caps.
## `options`: [{key, text, enabled = true, note = ""}].
static func choice_card(title: String, lines: Array, options: Array, accent := JOB) -> PanelContainer:
	var p := panel(Color(0.03, 0.04, 0.08, 0.94), accent, 2, 22.0)
	p.custom_minimum_size.x = 460.0
	var v := vbox(8, p)
	label(24, accent, v).text = title
	for l in lines:
		if str(l) != "":
			label(19, INFO, v).text = str(l)
	var rule := ColorRect.new()
	rule.color = Color(accent, 0.3)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	for o: Dictionary in options:
		v.add_child(keycap(str(o.get("key", "")), str(o.get("text", "")), bool(o.get("enabled", true)), 20,
			str(o.get("note", ""))))
	return p


## THE bar look of the whole HUD (fuel, patience, bust, fatigue/hunger/rage): 0-100 as a row of
## segments with 2 px gaps, lit in colour c, the rest faint.
const BAR_H := 10.0
const BAR_SEGMENTS := 10


static func draw_segments(ci: CanvasItem, r: Rect2, v: float, c: Color, segs := BAR_SEGMENTS) -> void:
	var gap := 2.0
	var w := (r.size.x - gap * (segs - 1)) / segs
	var lit := clampi(ceili(v / 100.0 * segs - 0.01), 0, segs)
	for i in segs:
		ci.draw_rect(Rect2(r.position.x + i * (w + gap), r.position.y, w, r.size.y), c if i < lit else HudKit.EMPTY_SEG)


## A row of segments (0-100), like ■■■■■□□□□□ but drawn.
class Meter extends Control:
	var value := 0.0
	var color := HudKit.INFO
	var segments := 10

	func _init(w := 120.0, h := HudKit.BAR_H, segs := HudKit.BAR_SEGMENTS) -> void:
		custom_minimum_size = Vector2(w, h)
		segments = segs
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_value(v: float, c: Color) -> void:
		if is_equal_approx(v, value) and c == color:
			return
		value = v
		color = c
		queue_redraw()

	func _draw() -> void:
		HudKit.draw_segments(self, Rect2(Vector2.ZERO, size), value, color, segments)


## A driver need as a drawn icon and a segmented bar: "fatigue" (crescent moon), "hunger"
## (noodle bowl with chopsticks), "rage" (flame). Dim when fine, orange / red (pulsing) when not.
class NeedGauge extends Control:
	const ICON := 26.0
	const LABEL_H := 18.0              # the need's name above it (owner, 2026-12-10), from the icon's left edge
	const LABEL_SIZE := 14
	const NAMES := {"fatigue": "HUD_FATIGUE", "hunger": "HUD_HUNGER", "rage": "HUD_RAGE"}
	var kind := "fatigue"
	var value := 0.0
	var level := 0
	var _shapes: Array[PackedVector2Array] = []   # the icon's filled polygons, in a 1 x 1 box

	func _init(what: String, w := 124.0) -> void:
		kind = what
		custom_minimum_size = Vector2(w, LABEL_H + ICON)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_shapes = _icon(what)

	func set_state(v: float, lvl: int) -> void:
		if is_equal_approx(v, value) and lvl == level:
			return
		value = v
		level = lvl
		queue_redraw()

	func _process(_delta: float) -> void:
		if level == 2:
			modulate.a = HudKit.pulse()
		elif modulate.a != 1.0:
			modulate.a = 1.0

	func _draw() -> void:
		var c := Color(HudKit.INFO, 0.75) if level == 0 else HudKit.level_color(level)
		var fill := HudKit.INFO if level == 0 else HudKit.level_color(level)
		var font := get_theme_default_font()
		var at := Vector2(0, LABEL_H - 4.0)
		var name_text := tr(str(NAMES.get(kind, kind)))
		draw_string_outline(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, 4, Color(0, 0, 0, 0.8))
		draw_string(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color(HudKit.INFO, 0.75))
		draw_set_transform(Vector2(0, LABEL_H))
		# Icon, with a dark outline so it reads over a bright sky.
		for poly in _shapes:
			var pts := PackedVector2Array()
			for p in poly:
				pts.append(p * ICON)
			var ring := pts.duplicate()
			ring.append(pts[0])
			draw_polyline(ring, Color(0, 0, 0, 0.7), 2.5, true)
			draw_colored_polygon(pts, c)
		# Bar: the same segments as fuel, patience and the bust meter.
		var x0 := ICON + 8.0
		HudKit.draw_segments(self, Rect2(x0, (ICON - HudKit.BAR_H) / 2.0, size.x - x0, HudKit.BAR_H), value, fill)
		draw_set_transform(Vector2.ZERO)

	static func _icon(what: String) -> Array[PackedVector2Array]:
		var out: Array[PackedVector2Array] = []
		match what:
			"fatigue":   # a crescent moon: a disc minus a shifted disc
				var moon := Geometry2D.clip_polygons(_circle(Vector2(0.48, 0.52), 0.42), _circle(Vector2(0.68, 0.38), 0.36))
				for p in moon:
					out.append(p)
			"hunger":    # a noodle bowl and two chopsticks
				var bowl := PackedVector2Array([Vector2(0.06, 0.52), Vector2(0.94, 0.52)])
				for i in range(1, 12):
					var a := PI * i / 12.0
					bowl.append(Vector2(0.5 + cos(a) * 0.44, 0.52 + sin(a) * 0.4))
				out.append(bowl)
				out.append(_stick(Vector2(0.42, 0.5), Vector2(0.86, 0.04)))
				out.append(_stick(Vector2(0.54, 0.5), Vector2(0.98, 0.12)))
			"rage":      # a flame with a smaller tongue on the left
				out.append(PackedVector2Array([Vector2(0.5, 0.98), Vector2(0.24, 0.9), Vector2(0.1, 0.7),
					Vector2(0.13, 0.46), Vector2(0.27, 0.26), Vector2(0.31, 0.46), Vector2(0.4, 0.38),
					Vector2(0.42, 0.2), Vector2(0.55, 0.0), Vector2(0.64, 0.2), Vector2(0.79, 0.32),
					Vector2(0.9, 0.52), Vector2(0.9, 0.72), Vector2(0.77, 0.9)]))
		return out

	static func _circle(c: Vector2, r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		return pts

	static func _stick(a: Vector2, b: Vector2) -> PackedVector2Array:
		var n := (b - a).normalized().orthogonal() * 0.035
		return PackedVector2Array([a + n, b + n, b - n, a - n])


## The compass: a small slice of a ring at the top of the screen that turns with the car: N/E/S/W
## letters in a dark band, small ticks between them, a fixed white pointer in the middle (where the
## nose points). `heading` is a bearing in degrees, clockwise from north.
class Compass extends Control:
	const R := 300.0     # ring radius: the slice bulges up in the middle, its ends curve down
	const ARC := 22.0    # half the drawn slice, degrees of ring
	const VIEW := 80.0   # half the compass range shown on it, degrees of bearing
	const TOP := 10.0    # y of the ring's top
	const BAND := 20.0   # band thickness
	var heading := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(2.0 * R * sin(deg_to_rad(ARC)) + 12.0,
			TOP + R * (1.0 - cos(deg_to_rad(ARC))) + BAND + 4.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _centre() -> Vector2:
		return Vector2(size.x / 2.0, TOP + R)

	## The point at `rel` degrees of bearing from straight ahead, `r` from the ring's centre.
	func _pt(rel: float, r: float) -> Vector2:
		var phi := deg_to_rad(rel / VIEW * ARC)
		return _centre() + Vector2(sin(phi), -cos(phi)) * r

	func _fade(rel: float) -> float:
		return 1.0 - smoothstep(VIEW * 0.55, VIEW, absf(rel))

	func _draw() -> void:
		var font := get_theme_default_font()
		var a := deg_to_rad(ARC)
		var mid := R - BAND / 2.0
		draw_arc(_centre(), mid, -PI / 2.0 - a, -PI / 2.0 + a, 48, Color(0, 0, 0, 0.4), BAND, true)
		for deg in range(0, 360, 45):
			var rel := wrapf(deg - heading, -180.0, 180.0)
			if absf(rel) > VIEW:
				continue
			var f := _fade(rel)
			if deg % 90 != 0:   # NE, SE, ...: a small tick
				draw_line(_pt(rel, mid - 4.0), _pt(rel, mid + 4.0), Color(HudKit.INFO, 0.5 * f), 1.5, true)
				continue
			var key: String = ["COMPASS_N", "COMPASS_E", "COMPASS_S", "COMPASS_W"][deg / 90]
			var fsize := 16 if deg == 0 else 14
			var text := tr(key)
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			var p := _pt(rel, mid) + Vector2(-w / 2.0, fsize * 0.36)
			draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 3, Color(0, 0, 0, 0.8 * f))
			draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(HudKit.INFO, f))
		var cx := size.x / 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 5, TOP - 8.0), Vector2(cx + 5, TOP - 8.0),
			Vector2(cx, TOP - 1.0)]), HudKit.INFO)


## The altimeter: floors 0-600 top to bottom with the three layers, where you are (white),
## where the job is (yellow diamond) and home (orange). Fixed width, any height.
class Tape extends Control:
	const BAR_X := 72.0
	const BAR_W := 10.0
	var floor_now := 0
	var target := -1
	var home := -1
	var at_ceiling := false

	func _init() -> void:
		custom_minimum_size = Vector2(132, 160)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _y(f: float) -> float:
		return size.y * (1.0 - clampf(f / 600.0, 0.0, 1.0))

	func _draw() -> void:
		var font := get_theme_default_font()
		var bands := [[0.0, 300.0, Color(0.62, 0.5, 0.32, 0.75), tr("LAYER_SMOG")],
			[300.0, 550.0, Color(0.36, 0.52, 0.8, 0.7), tr("LAYER_LANES")],
			[550.0, 600.0, Color(0.95, 0.78, 0.36, 0.8), tr("LAYER_CROWN")]]
		draw_rect(Rect2(BAR_X - 2, -2, BAR_W + 4, size.y + 4), Color(0, 0, 0, 0.45))
		for b in bands:
			var top := _y(b[1])
			var bottom := _y(b[0])
			draw_rect(Rect2(BAR_X, top, BAR_W, bottom - top), b[2])
			var mid := (top + bottom) / 2.0 + 4.0
			var band_name := str(b[3]).to_upper()
			_text(font, Vector2(0, mid), band_name, 11, Color(b[2], 1.0), BAR_X - 6, HORIZONTAL_ALIGNMENT_RIGHT)
		if at_ceiling:
			draw_rect(Rect2(BAR_X - 2, -2, BAR_W + 4, 6), HudKit.DANGER)
		if home >= 0:
			var hy := _y(home)
			draw_rect(Rect2(BAR_X - 4, hy - 1, BAR_W + 8, 3), Color(1.0, 0.6, 0.2))
		if target >= 0:
			var ty := _y(target)
			var c := BAR_X + BAR_W / 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(c, ty - 7), Vector2(c + 7, ty), Vector2(c, ty + 7),
				Vector2(c - 7, ty)]), HudKit.JOB)
			_text(font, Vector2(BAR_X + BAR_W + 22, ty + 5), str(target), 13, HudKit.JOB)
		var y := _y(floor_now)
		var x := BAR_X + BAR_W + 2
		draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + 12, y - 7), Vector2(x + 12, y + 7)]),
			HudKit.INFO)
		if target < 0 or absf(_y(target) - y) > 16.0:
			_text(font, Vector2(x + 16, y + 6), str(floor_now), 16, HudKit.INFO)

	func _text(font: Font, pos: Vector2, text: String, fsize: int, c: Color, width := -1.0,
			align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		draw_string_outline(font, pos, text, align, width, fsize, 4, Color(0, 0, 0, 0.8))
		draw_string(font, pos, text, align, width, fsize, c)
