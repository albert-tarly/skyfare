class_name PhoneIcons
extends Control
## The collapsed phone's row of app icons (owner's pick B, 2027-01-01): grey = nothing going on, the app's own colour = something
## is, a red badge = new since it was last opened (a number, or a plain dot). phone.gd sets `state`. Icons: assets/ui/phone.

const BANK_GREEN := Color(0.3, 0.85, 0.75)   # the apps' own accents (Farewell is taxi yellow)
const NAVI_TEAL := Color(0.31, 0.76, 0.85)    # (and its route beam's)
const RADIO_PINK := Color(1.0, 0.45, 0.68)
const MAIL_LILAC := Color(0.74, 0.68, 1.0)
const COLORS := {"farewell": HudKit.JOB, "messages": MAIL_LILAC, "bank": BANK_GREEN, "navi": NAVI_TEAL, "radio": RADIO_PINK}

const ICON := 28.0
const GAP := 15.0
const OFF := Color(0.47, 0.5, 0.56)
const RED := Color(0.94, 0.2, 0.235)
const EDGE := Color(0.04, 0.05, 0.08)

var apps: Array = []
var state := {}          # app -> [colour (or OFF), badge: "" none, "." a dot, else the number]
var _pictures := {}


static func path(app: String) -> String:
	return "res://assets/ui/phone/%s.svg" % app


## One app's icon in its colour, for a notice that comes from it. `chip` = on a dark tile (over the open city).
static func one(app: String, px: float, chip := false) -> Control:
	var t := TextureRect.new()
	t.texture = load(path(app))
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.modulate = COLORS[app]
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not chip:
		return t
	var tile := HudKit.panel(Color(0.04, 0.05, 0.08, 0.85), Color(COLORS[app], 0.7), 1, 5.0)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(t)
	return tile


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_state(which: Array, now: Dictionary) -> void:
	if which == apps and now == state:
		return
	apps = which.duplicate()
	state = now
	custom_minimum_size = Vector2(apps.size() * (ICON + GAP) - GAP, ICON)
	queue_redraw()


func _draw() -> void:
	for i in apps.size():
		var app: String = apps[i]
		var at := Vector2(i * (ICON + GAP), (size.y - ICON) * 0.5)
		if not _pictures.has(app):
			_pictures[app] = load(path(app))
		var s: Array = state.get(app, [OFF, ""])
		draw_texture_rect(_pictures[app], Rect2(at, Vector2(ICON, ICON)), false, s[0])
		var badge := str(s[1])
		if badge == ".":
			draw_circle(at + Vector2(ICON - 2.0, 2.0), 7.0, EDGE, true, -1.0, true)
			draw_circle(at + Vector2(ICON - 2.0, 2.0), 5.0, RED, true, -1.0, true)
		elif badge != "":
			var font := get_theme_default_font()
			var w := maxf(0.0, font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x - 9.0)
			var c := at + Vector2(ICON - 1.0, 2.0)
			for r: Array in [[10.5, EDGE], [8.5, RED]]:   # (a long number: the circle drawn out to the right)
				draw_circle(c, r[0], r[1], true, -1.0, true)
				if w > 0.0:
					draw_circle(c + Vector2(w, 0.0), r[0], r[1], true, -1.0, true)
					draw_rect(Rect2(c - Vector2(0.0, r[0]), Vector2(w, float(r[0]) * 2.0)), r[1])
			draw_string(font, c + Vector2(-8.5, 4.6), badge, HORIZONTAL_ALIGNMENT_CENTER, 17.0 + w, 13, Color.WHITE)
