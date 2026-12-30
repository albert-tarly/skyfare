extends SceneTree
## Makes assets/ui/fonts/keycaps.ttf: one character per key of KeyCaps.KEYS, drawn like a keyboard key: a dark edge, the key's
## front side below, the raised top and the name on it (letters = the UI font's own outlines, Roboto 600). A colour font
## (COLR / CPAL layers), so a key keeps its own colours in any text. Then run --import.
##   & $g --headless --path . --script res://tools/make_keycaps.gd [-- --style=light|dark] [--out=<file>]
const EM := 1000
const LOW := -215          # the key's bottom and top; Roboto's line runs from -244 to 927
const TOP := 905
const ROUND := 190
const EDGE := 50           # the dark edge all round
const FRONT := 170         # the front side seen under the top
const SLOPE := 40          # the top is this much narrower on each side
const FLARE := 65          # the key widens this much on each side towards its bottom (owner, 2026-12-30)
const PAD := 265           # between the name and the key's side
const SIDE := 30           # empty room beside the key's bottom
const LETTER := 0.84       # the name's size against the text around it
const STYLES := {          # edge, front and sides, top, name
	"light": ["#4b556b", "#98a3b8", "#f1f4fa", "#10131b"],
	"dark": ["#a9b4c8", "#333c4d", "#56627a", "#ffffff"],
}

var ts := TextServerManager.get_primary_interface()


func _initialize() -> void:
	var style := "light"
	var path := "res://assets/ui/fonts/keycaps.ttf"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="):
			style = a.get_slice("=", 1)
		elif a.begins_with("--out="):
			path = a.get_slice("=", 1)
	var v := FontVariation.new()
	v.base_font = load("res://assets/ui/fonts/Roboto.ttf")
	v.variation_opentype = {2003265652: 600}
	var rid: RID = v.get_rids()[0]
	var glyphs := [_glyph([], 500)]   # .notdef
	var layers := []
	for key: String in load("res://scripts/key_caps.gd").KEYS:
		var parts := _key(rid, key)
		glyphs.append(parts[0])       # the silhouette: what an outline or a one-colour renderer draws
		layers.append_array(parts)
	var keys := glyphs.size() - 1
	glyphs.append_array(layers)
	var data := _ttf(glyphs, keys, STYLES[style])
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	print("keycaps.ttf: %d keys, %s, %d bytes" % [keys, style, data.size()])
	quit()


## The four layers of a key, back to front.
func _key(rid: RID, key: String) -> Array:
	var letters := []
	var x := 0.0
	var lo := INF
	var hi := -INF
	for ch in key:
		var g := ts.font_get_glyph_index(rid, EM, ch.unicode_at(0), 0)
		var o: Dictionary = ts.font_get_glyph_contours(rid, EM, g)
		var from := 0
		for end in o.contours:
			var c := []
			for i in range(from, end + 1):
				var p: Vector3 = o.points[i]
				var q := Vector2(x + p.x * LETTER, -p.y * LETTER)   # (the engine counts y downwards)
				lo = minf(lo, q.x)
				hi = maxf(hi, q.x)
				c.append([q, int(p.z) == TextServer.CONTOUR_CURVE_TAG_ON])
			letters.append(c)
			from = end + 1
		x += ts.font_get_glyph_advance(rid, EM, g).x * LETTER
	var w := maxf(hi - lo + PAD * 2, float(TOP - LOW) * 0.92)
	var key_box := Rect2(SIDE + FLARE, LOW, w, TOP - LOW)   # without the flare
	var body := key_box.grow(-EDGE)
	var top := Rect2(body.position + Vector2(SLOPE, FRONT), body.size - Vector2(SLOPE * 2, FRONT + 10))
	var shift := top.get_center() - Vector2((lo + hi) / 2.0, 711.0 * LETTER / 2.0)
	for c in letters:
		for p in c:
			p[0] += shift
	var adv := roundi(w) + (SIDE + FLARE) * 2
	return [_glyph([_box(key_box, ROUND, FLARE)], adv), _glyph([_box(body, ROUND - EDGE, FLARE)], adv), _glyph([_box(top, ROUND - EDGE, FLARE * 0.3)], adv), _glyph(letters, adv)]


## A rounded box, `flare` wider on each side at its bottom.
func _box(r: Rect2, round_by: float, flare: float) -> Array:
	var at := [Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x + flare, r.position.y), Vector2(r.position.x - flare, r.position.y)]
	var out := []
	for i in 4:
		var c: Vector2 = at[i]
		out.append_array([[c + c.direction_to(at[(i + 3) % 4]) * round_by, true], [c, false], [c + c.direction_to(at[(i + 1) % 4]) * round_by, true]])
	return out


func _glyph(contours: Array, adv: int) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.big_endian = true
	var pts := []
	var ends := []
	for c in contours:
		for p in c:
			pts.append([Vector2i(p[0].round()), p[1]])
		ends.append(pts.size() - 1)
	if pts.is_empty():
		return {"adv": adv, "data": PackedByteArray(), "pts": 0, "cont": 0, "box": Rect2i()}
	var mn: Vector2i = pts[0][0]
	var mx: Vector2i = pts[0][0]
	for p in pts:
		mn = mn.min(p[0])
		mx = mx.max(p[0])
	for v in [contours.size(), mn.x, mn.y, mx.x, mx.y]:
		b.put_16(v)
	for e in ends:
		b.put_u16(e)
	b.put_u16(0)
	for p in pts:
		b.put_u8(1 if p[1] else 0)
	for axis in 2:
		var last := 0
		for p in pts:
			b.put_16(p[0][axis] - last)
			last = p[0][axis]
	while b.get_size() % 4:
		b.put_u8(0)
	return {"adv": adv, "data": b.data_array, "pts": pts.size(), "cont": contours.size(), "box": Rect2i(mn, mx - mn)}


func _table(values: Array) -> PackedByteArray:   # [size in bytes, value] pairs
	var b := StreamPeerBuffer.new()
	b.big_endian = true
	for v in values:
		match v[0]:
			1: b.put_u8(v[1])
			2: b.put_16(v[1]) if v[1] < 0 else b.put_u16(v[1])
			4: b.put_u32(v[1])
	return b.data_array


func _ttf(glyphs: Array, keys: int, colours: Array) -> PackedByteArray:
	var n := glyphs.size()
	var glyf := PackedByteArray()
	var loca := []
	var hmtx := []
	var wide := 0
	var pts := 0
	var cont := 0
	for g in glyphs:
		loca.append([4, glyf.size()])
		glyf.append_array(g.data)
		hmtx.append_array([[2, g.adv], [2, g.box.position.x]])
		wide = maxi(wide, g.adv)
		pts = maxi(pts, g.pts)
		cont = maxi(cont, g.cont)
	loca.append([4, glyf.size()])
	var first := 0xE100
	var last := first + keys - 1
	var n_col := colours.size()
	var colr := [[2, 0], [2, keys], [4, 14], [4, 14 + 6 * keys], [2, keys * n_col]]
	for i in keys:
		colr.append_array([[2, i + 1], [2, i * n_col], [2, n_col]])
	for i in keys * n_col:
		colr.append_array([[2, 1 + keys + i], [2, i % n_col]])
	var cpal := [[2, 0], [2, n_col], [2, 1], [2, n_col], [4, 14], [2, 0]]
	for c: String in colours:
		var q := Color(c)
		cpal.append_array([[1, q.b8], [1, q.g8], [1, q.r8], [1, 255]])
	var cmap := [[2, 0], [2, 1], [2, 3], [2, 1], [4, 12], [2, 4], [2, 32], [2, 0], [2, 4], [2, 4], [2, 1], [2, 0],
		[2, last], [2, 0xFFFF], [2, 0], [2, first], [2, 0xFFFF], [2, (1 - first) & 0xFFFF], [2, 1], [2, 0], [2, 0]]
	var names := {1: "Skyfare Keycaps", 2: "Regular", 4: "Skyfare Keycaps", 6: "SkyfareKeycaps"}
	var name_head := [[2, 0], [2, names.size()], [2, 6 + 12 * names.size()]]
	var chars := []
	for id in names:
		name_head.append_array([[2, 3], [2, 1], [2, 0x409], [2, id], [2, names[id].length() * 2], [2, chars.size() * 2]])
		for ch in names[id]:
			chars.append([2, ch.unicode_at(0)])
	var os2 := [[2, 4], [2, 700], [2, 500], [2, 5], [2, 0]]
	for i in 10:
		os2.append([2, 0])
	os2.append([2, 0])                       # family class
	for i in 10:
		os2.append([1, 0])                   # panose
	os2.append_array([[4, 0], [4, 1 << 28], [4, 0], [4, 0], [4, 0x20202020], [2, 0x40], [2, first], [2, last], [2, TOP], [2, LOW], [2, 0],
		[2, 927], [2, 244], [4, 1], [4, 0], [2, 528], [2, 711], [2, 0], [2, 32], [2, 0]])
	var tables := {
		"COLR": _table(colr),
		"CPAL": _table(cpal),
		"OS/2": _table(os2),
		"cmap": _table(cmap),
		"glyf": glyf,
		"head": _table([[4, 0x10000], [4, 0x10000], [4, 0], [4, 0x5F0F3CF5], [2, 3], [2, EM], [4, 0], [4, 0], [4, 0], [4, 0], [2, 0], [2, LOW], [2, wide], [2, TOP],
			[2, 0], [2, 8], [2, 2], [2, 1], [2, 0]]),
		"hhea": _table([[4, 0x10000], [2, TOP], [2, LOW], [2, 0], [2, wide], [2, 0], [2, 0], [2, wide], [2, 1], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0], [2, n]]),
		"hmtx": _table(hmtx),
		"loca": _table(loca),
		"maxp": _table([[4, 0x10000], [2, n], [2, pts], [2, cont], [2, 0], [2, 0], [2, 1], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0], [2, 0]]),
		"name": _table(name_head + chars),
		"post": _table([[4, 0x30000], [4, 0], [2, -100], [2, 50], [4, 0], [4, 0], [4, 0], [4, 0], [4, 0]]),
	}
	var count := tables.size()
	var dir := [[4, 0x10000], [2, count], [2, 128], [2, 3], [2, count * 16 - 128]]
	var body := PackedByteArray()
	var start := 12 + 16 * count
	var head_at := 0
	for tag: String in tables:
		var t: PackedByteArray = tables[tag]
		var size := t.size()
		while t.size() % 4:
			t.append(0)
		if tag == "head":
			head_at = start + body.size()
		dir.append_array([[4, tag.to_ascii_buffer().decode_u32(0)], [4, _sum(t)], [4, start + body.size()], [4, size]])
		body.append_array(t)
	var out := PackedByteArray()
	out.append_array(_table(dir))
	for i in count:   # the tags were read as little-endian numbers: turn them back
		for j in 4:
			out[12 + i * 16 + j] = tables.keys()[i].unicode_at(j)
	out.append_array(body)
	var fix := (0xB1B0AFBA - _sum(out)) & 0xFFFFFFFF
	for j in 4:
		out[head_at + 8 + j] = (fix >> (24 - 8 * j)) & 0xFF
	return out


func _sum(t: PackedByteArray) -> int:
	var s := 0
	for i in range(0, t.size(), 4):
		s = (s + ((t[i] << 24) | (t[i + 1] << 16) | (t[i + 2] << 8) | t[i + 3])) & 0xFFFFFFFF
	return s
