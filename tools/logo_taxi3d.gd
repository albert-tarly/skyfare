extends SceneTree
## The logo's taxi as a 3D model, rendered from the camera that matches the reference picture
## (tools/logo_taxi_fit.py). Data: tools/logo_taxi3d.json. Not headless (needs the renderer):
##   godot --path . --script res://tools/logo_taxi3d.gd -- <mode> <out> [scale] [--crop=x,y,w,h] [--data=res://x.json]
## modes: "preview" = the approved logo look (shaded, halo, glow) on the logo's dark background;
## "base" / "rim" / "streak" / "refl --box=<softbox>" = one light of the look alone (vector tracing);
## "shade" = lit and painted on a transparent background; "id" = every part one flat colour (tracing);
## "dir"/"pos" = mirror direction / world position (aiming the softboxes); "glb" = the model as a .glb;
## "game" = the game's taxi as a .glb (level, true size, clean part borders, the yellow body taller).
## The picture is the 2000 x 690 reference frame times `scale`, or the --crop rectangle of it (reference
## px); out = .png, or .rgba = raw pixels for tools/logo_taxi_trace.py. How-to: art/logo/README.md

const DATA := "res://tools/logo_taxi3d.json"
const FONT := "C:/Windows/Fonts/arialbd.ttf"
var SEG := 224         # points round each body cross-section
var SUB := 6           # a lofted quad whose corners fall in different parts is cut SUB x SUB
var SECTIONS := 321    # cross-sections along the body and along the cabin (all three halved for the .glb)

## Part id colours for the "id" pass (and the names the vectoriser uses).
const IDS := {
	"paint": Color8(20, 20, 40), "underside": Color8(0, 0, 255), "gold": Color8(255, 200, 0),
	"glass": Color8(120, 60, 255), "glass_dark": Color8(60, 0, 120), "screen": Color8(80, 40, 160),
	"pillar": Color8(255, 0, 255),
	"roof": Color8(0, 255, 0), "deck": Color8(0, 255, 255),
	"line_cyan": Color8(128, 255, 255), "line_pink": Color8(255, 128, 200),
	"light_red": Color8(255, 0, 0), "light_pink": Color8(255, 0, 128), "light_core": Color8(255, 200, 200),
	"lamp": Color8(255, 255, 0), "lamp_end": Color8(255, 128, 0),
	"text": Color8(64, 32, 0), "pod": Color8(0, 64, 255), "pod_glow": Color8(200, 255, 255),
	"pod_rim": Color8(0, 160, 255), "arch": Color8(40, 0, 60), "arch_rim": Color8(160, 120, 255),
	"pod_drum": Color8(0, 32, 96),
}

var d: Dictionary
var mode := "shade"
var parts := {}          # id -> SurfaceTool
var sparts := {}         # id -> SurfaceTool with its own smooth normals (the lofted body and cabin)
var _env: Environment
var _k := 2.0                     # render scale (1 = the reference's 2000 x 690)
var _to_car := Transform3D()   # world -> the car's own space (the look shader works in car space)


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	mode = a[0]
	var out: String = a[1]
	var k := float(a[2]) if a.size() > 2 and not a[2].begins_with("--") else 2.0
	_k = k
	var data := DATA
	for s in a:
		if s.begins_with("--crop="):
			var c := s.trim_prefix("--crop=").split_floats(",")
			_crop = Rect2(c[0], c[1], c[2], c[3])
		elif s.begins_with("--data="):
			data = s.trim_prefix("--data=")
	d = JSON.parse_string(FileAccess.get_file_as_string(data))
	for s in a:
		if s.begins_with("--box="):
			var boxes: Array = d.get("softboxes", [])
			for i in boxes.size():
				if boxes[i].get("name", "") == s.trim_prefix("--box="):
					_pass_box = i
	if mode == "glb" or mode == "game":
		_export_glb(out)
		quit()
		return
	var frame := _frame()
	var vp := SubViewport.new()
	# id/shade/dir/pos crop with the camera (only that part is rendered); preview renders the whole frame,
	# so the halo's blur sees everything, and is cut afterwards
	var cut := _crop.has_area() and mode != "preview"
	vp.size = Vector2i((_crop.size if cut else frame) * k)
	vp.transparent_bg = mode != "preview"     # preview = the shaded look with glow on the logo's dark background
	vp.msaa_3d = Viewport.MSAA_DISABLED if mode in ["id", "dir", "pos"] else Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	_environment(world)
	var car := _build_car()
	world.add_child(car)
	_camera(world, cut)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if mode == "preview" and d.has("halo"):
		img = await _halo(vp, car, img)
	if _crop.has_area() and not cut:
		img = img.get_region(Rect2i(_crop.position * k, _crop.size * k))
	if out.ends_with(".rgba"):
		# raw pixels for tools/logo_taxi_trace.py (Python without image libraries): width, height, RGBA8
		img.convert(Image.FORMAT_RGBA8)
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_32(img.get_width())
		f.store_32(img.get_height())
		f.store_buffer(img.get_data())
		f.close()
	else:
		img.save_png(out)
	quit()


var _crop := Rect2()     # --crop=x,y,w,h in reference px: render only that part of the frame
var _pass_box := -1      # --box=<softbox name> for the "refl" pass
## Modes that show one light of the look shader alone (tools/logo_taxi_trace.py turns each into shapes)
const PASSES := {"base": 1, "rim": 2, "streak": 3, "refl": 4}


## The picture's frame in reference px: the logo's 2000 x 690 unless view.frame says otherwise
## (another logo format: copy the JSON, change view, render with --data=).
func _frame() -> Vector2:
	var fr: Array = d.view.get("frame", [2000, 690]) if d.has("view") else [2000, 690]
	return Vector2(fr[0], fr[1])


# ------------------------------------------------------------------ model
func _st(id: String) -> SurfaceTool:
	if not parts.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		parts[id] = st
	return parts[id]


func _tri(id: String, p: Array) -> void:
	var st := _st(id)
	for v: Vector3 in p:
		st.add_vertex(v)


## One lofted quad (a, b, c, e) with the surface's own normals, into the part's smooth-shaded mesh.
func _smooth_quad(id: String, q: Array, qn: Array, bend: bool) -> void:
	if not sparts.has(id):
		var nst := SurfaceTool.new()
		nst.begin(Mesh.PRIMITIVE_TRIANGLES)
		sparts[id] = nst
	var st: SurfaceTool = sparts[id]
	var p := q; var nn := qn
	if bend:
		p = []; nn = []
		for k in 4:
			p.append(_bent(q[k])); nn.append(_bend_normal(q[k], qn[k]))
	# the normals must point to the side Godot takes as the front (what generate_normals would give)
	var p0: Vector3 = p[0]; var p1: Vector3 = p[1]; var p2: Vector3 = p[2]
	var nsum: Vector3 = nn[0] + nn[1] + nn[2] + nn[3]
	var flip := 1.0 if (p0 - p2).cross(p0 - p1).dot(nsum) >= 0.0 else -1.0
	for k in [0, 1, 2, 0, 2, 3]:
		var nk: Vector3 = nn[k]
		st.set_normal(nk * flip)
		st.add_vertex(p[k])


## The game build: a lofted quad that falls in several parts, cut exactly along the borders between
## them (the logo's SUB x SUB squares, each one part, made the borders run in steps: invisible in the logo,
## jagged up close in the game). Each small triangle is split where its edges cross a border (found by halving).
func _clean_quad(q: Array, qn: Array, classify: Callable, bend: bool) -> void:
	for u in SUB:
		for w in SUB:
			var c := []; var cn := []
			for k in [[u, w], [u + 1, w], [u + 1, w + 1], [u, w + 1]]:
				var fu := float(k[0]) / SUB; var fw := float(k[1]) / SUB
				c.append(_bilerp(q, fu, fw)); cn.append(_bilerp(qn, fu, fw).normalized())
			_clean_tri([c[0], c[1], c[2]], [cn[0], cn[1], cn[2]], classify, bend, 0)
			_clean_tri([c[0], c[2], c[3]], [cn[0], cn[2], cn[3]], classify, bend, 0)


func _clean_tri(p: Array, n: Array, classify: Callable, bend: bool, depth: int) -> void:
	var ids := []
	for k in 3:
		ids.append(classify.call(p[k], n[k]))
	var mid: Vector3 = (p[0] + p[1] + p[2]) / 3.0
	var mid_n: Vector3 = (n[0] + n[1] + n[2]).normalized()
	if (ids[0] == ids[1] and ids[1] == ids[2]) or depth > 2:
		var id: String = ids[0] if ids[0] == ids[1] and ids[1] == ids[2] else classify.call(mid, mid_n)
		if id != "":
			_smooth_tri(id, p, n, bend)
		return
	# split off the first corner's part: a polygon with points on its two crossing edges
	var a: String = ids[0]
	var inside := []; var inside_n := []; var rest := []; var rest_n := []
	for k in 3:
		var j := (k + 1) % 3
		if ids[k] == a:
			inside.append(p[k]); inside_n.append(n[k])
		else:
			rest.append(p[k]); rest_n.append(n[k])
		if (ids[k] == a) != (ids[j] == a):
			var lo := 0.0; var hi := 1.0   # lo stays on k's side
			for it in 14:
				var m := (lo + hi) * 0.5
				var pm: Vector3 = (p[k] as Vector3).lerp(p[j], m)
				var nm: Vector3 = (n[k] as Vector3).lerp(n[j], m).normalized()
				if (classify.call(pm, nm) == a) == (ids[k] == a):
					lo = m
				else:
					hi = m
			var tt := (lo + hi) * 0.5
			var px: Vector3 = (p[k] as Vector3).lerp(p[j], tt)
			var nx: Vector3 = (n[k] as Vector3).lerp(n[j], tt).normalized()
			inside.append(px); inside_n.append(nx)
			rest.append(px); rest_n.append(nx)
	if a != "":
		for i in range(1, inside.size() - 1):
			_smooth_tri(a, [inside[0], inside[i], inside[i + 1]], [inside_n[0], inside_n[i], inside_n[i + 1]], bend)
	for i in range(1, rest.size() - 1):   # the rest may hold two more parts: again
		_clean_tri([rest[0], rest[i], rest[i + 1]], [rest_n[0], rest_n[i], rest_n[i + 1]], classify, bend, depth + 1)


## One triangle with the surface's own normals, like _smooth_quad.
func _smooth_tri(id: String, tp: Array, tn: Array, bend: bool) -> void:
	if not sparts.has(id):
		var nst := SurfaceTool.new()
		nst.begin(Mesh.PRIMITIVE_TRIANGLES)
		sparts[id] = nst
	var st: SurfaceTool = sparts[id]
	var p := tp; var nn := tn
	if bend:
		p = []; nn = []
		for k in 3:
			p.append(_bent(tp[k])); nn.append(_bend_normal(tp[k], tn[k]))
	var p0: Vector3 = p[0]; var p1: Vector3 = p[1]; var p2: Vector3 = p[2]
	if (p1 - p0).cross(p2 - p0).length() < 1e-12:
		return
	var nsum: Vector3 = nn[0] + nn[1] + nn[2]
	var order := [0, 1, 2] if (p0 - p2).cross(p0 - p1).dot(nsum) >= 0.0 else [0, 2, 1]
	for k in order:
		st.set_normal(nn[k])
		st.add_vertex(p[k])


## The game's taxi: the yellow body 30 % taller (owner, 2026-12-22: room to step in and sit). The body is
## 0.61 m (y 0.14..0.75), so STRETCH_ADD = 0.18 m goes into the band from the top of the wheel arches to the
## belt line (STRETCH_Y), eased in and out over STRETCH_EASE so the shading has no crease. Pods and arches
## (below) stay; the glass cabin, lamp and TAXI letters (above) keep their shape and move up.
const STRETCH_ADD := 0.18
const STRETCH_Y := [0.43, 0.80]
const STRETCH_EASE := 0.05

func _stretch_rate(y: float) -> float:
	var y0: float = STRETCH_Y[0]; var y1: float = STRETCH_Y[1]
	return 1.0 + STRETCH_ADD / (y1 - y0) * smoothstep(y0 - STRETCH_EASE, y0 + STRETCH_EASE, y) \
		* (1.0 - smoothstep(y1 - STRETCH_EASE, y1 + STRETCH_EASE, y))


var _stretch_tab := PackedFloat32Array()

func _stretch_y(y: float) -> float:
	if _stretch_tab.is_empty():   # the integral of the rate, every mm from -1 to 3 m
		var acc := -1.0
		for i in 4001:
			_stretch_tab.append(acc)
			acc += 0.001 * _stretch_rate(-1.0 + (i + 0.5) * 0.001)
	var f := clampf((y + 1.0) / 0.001, 0.0, 3999.999)
	var i0 := int(f)
	return lerpf(_stretch_tab[i0], _stretch_tab[i0 + 1], f - i0)


## Applies the stretch to every mesh (car space) and moves every other direct child (letters, groups) by
## its origin.
func _stretch(car: Node3D) -> void:
	for node in car.find_children("*", "", true, false):
		var n3 := node as Node3D
		if n3 == null or n3.has_meta("shaped"):
			continue
		var xf := Transform3D()
		var up: Node = n3
		while up != car:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		if n3 is MeshInstance3D and (n3 as MeshInstance3D).mesh is ArrayMesh:
			var mi := n3 as MeshInstance3D
			var src := mi.mesh as ArrayMesh
			var out := ArrayMesh.new()
			var inv := xf.affine_inverse()
			var nb := xf.basis.inverse().transposed()
			for s in src.get_surface_count():
				var arr := src.surface_get_arrays(s)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns: Variant = arr[Mesh.ARRAY_NORMAL]
				for i in vs.size():
					var w := xf * vs[i]
					var r := _stretch_rate(w.y)
					if ns != null:
						var wn := (nb * (ns as PackedVector3Array)[i]).normalized()
						wn = Vector3(wn.x, wn.y / r, wn.z).normalized()
						(ns as PackedVector3Array)[i] = (nb.inverse() * wn).normalized()
					vs[i] = inv * Vector3(w.x, _stretch_y(w.y), w.z)
				arr[Mesh.ARRAY_VERTEX] = vs
				if ns != null:
					arr[Mesh.ARRAY_NORMAL] = ns
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				out.surface_set_material(s, src.surface_get_material(s))
			mi.mesh = out
		elif not (n3 is MeshInstance3D):
			# a group or a label: its own meshes are handled above, by their car-space points; a label (no
			# mesh) is moved by where its origin lands
			if n3 is Label3D:
				var gy := xf.origin.y
				n3.position.y += _stretch_y(gy) - gy
		elif n3.get_parent() == car:
			# a primitive (the side lines' bars): moved by where its middle lands
			var gy := xf.origin.y
			n3.position.y += _stretch_y(gy) - gy


func _bilerp(q: Array, fu: float, fw: float) -> Vector3:
	return q[0] * ((1.0 - fu) * (1.0 - fw)) + q[1] * (fu * (1.0 - fw)) + q[2] * (fu * fw) + q[3] * ((1.0 - fu) * fw)


## Smooth curve through the stations (monotone cubic: no bumps between them, no overshoot).
func _interp(zs: Array, vs: Array, z: float) -> float:
	var n := zs.size()
	if z <= float(zs[0]):
		return vs[0]
	if z >= float(zs[n - 1]):
		return vs[n - 1]
	var i := 1
	while z > float(zs[i]):
		i += 1
	var h := float(zs[i]) - float(zs[i - 1])
	var t := (z - float(zs[i - 1])) / h
	var t2 := t * t; var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * float(vs[i - 1]) + (t3 - 2.0 * t2 + t) * h * _tangent(zs, vs, i - 1) 		+ (-2.0 * t3 + 3.0 * t2) * float(vs[i]) + (t3 - t2) * h * _tangent(zs, vs, i)


func _tangent(zs: Array, vs: Array, k: int) -> float:
	var n := zs.size()
	var d0 := 0.0; var d1 := 0.0
	if k > 0:
		d0 = (float(vs[k]) - float(vs[k - 1])) / (float(zs[k]) - float(zs[k - 1]))
	if k < n - 1:
		d1 = (float(vs[k + 1]) - float(vs[k])) / (float(zs[k + 1]) - float(zs[k]))
	if k == 0:
		return d1
	if k == n - 1:
		return d0
	if d0 * d1 <= 0.0:
		return 0.0
	return 2.0 / (1.0 / d0 + 1.0 / d1)


var _slopes := {}

## z on the cabin's front (front = true) or rear slope where the roof is at height y.
func _slope_z(y: float, front: bool) -> float:
	var cab: Dictionary = d.cabin
	var key := "f" if front else "r"
	if not _slopes.has(key):
		var za: float = float(cab.roof_z[1]) if front else float(cab.z[0])
		var zb: float = float(cab.z[-1]) if front else float(cab.roof_z[0])
		var list := []
		for i in 101:
			var z := lerpf(za, zb, i / 100.0)
			list.append(Vector2(z, _interp(cab.z, cab.roof, z)))
		_slopes[key] = list
	var pts: Array = _slopes[key]
	for i in range(1, pts.size()):
		var p0: Vector2 = pts[i - 1]; var p1: Vector2 = pts[i]
		if (p0.y - y) * (p1.y - y) <= 0.0 and p0.y != p1.y:
			return lerpf(p0.x, p1.x, (y - p0.y) / (p1.y - p0.y))
	var last: Vector2 = pts[-1]; var first: Vector2 = pts[0]
	return last.x if front == (y < last.y) else first.x


## Rounded-box cross-section (superellipse), SEG points evenly spaced along it, counter-clockwise
## from the +x side. (Spaced by angle, a squarish superellipse gets only a few points across its flat
## top: big facets that the part colours then cut into jagged steps.)
func _ring(w: float, y0: float, y1: float, n := 5.0, taper := 0.0) -> Array:
	var dense := PackedVector2Array()
	var c := (y0 + y1) * 0.5
	var h := (y1 - y0) * 0.5
	var nd := SEG * 8
	for i in nd:
		var t := TAU * i / nd
		var cx := cos(t); var sy := sin(t)
		var x := w * signf(cx) * pow(absf(cx), 2.0 / n)
		var y := c + h * signf(sy) * pow(absf(sy), 2.0 / n)
		x *= 1.0 - taper * clampf((y - y0) / maxf(y1 - y0, 0.001), 0.0, 1.0)
		dense.append(Vector2(x, y))
	var cum := PackedFloat32Array([0.0])
	for i in range(1, nd + 1):
		cum.append(cum[i - 1] + dense[i % nd].distance_to(dense[i - 1]))
	var pts := []
	var j := 0
	for k in SEG:
		var at := cum[nd] * k / SEG
		while cum[j + 1] < at:
			j += 1
		var f := (at - cum[j]) / maxf(cum[j + 1] - cum[j], 1e-9)
		pts.append(dense[j].lerp(dense[(j + 1) % nd], f))
	return pts


func _loft(sections: Array, classify: Callable, bend := false) -> void:
	if mode == "game":
		return     # the game's body and cabin: _game_shell()
	# sections: [[z, ring], ...]
	# The surface is shaded with its own smooth normals (across the ring x along the car), so the softbox
	# reflections run clean. A quad whose corners fall in different parts is cut SUB x SUB and each piece
	# classified on its own: the borders between parts run smooth instead of in steps.
	var ns := sections.size()
	var vn := []        # [section][i]: outward normal (unbent, as classify sees it)
	var vid := []       # [section][i]: the part at that vertex
	for s in ns:
		var z: float = sections[s][0]; var r: Array = sections[s][1]
		var sp: Array = sections[maxi(s - 1, 0)]; var sn: Array = sections[mini(s + 1, ns - 1)]
		var rp: Array = sp[1]; var rn: Array = sn[1]
		var dz := float(sn[0]) - float(sp[0])
		var nrow := []; var irow := []
		for i in SEG:
			var a: Vector2 = r[(i + 1) % SEG]; var b: Vector2 = r[(i + SEG - 1) % SEG]
			var pn: Vector2 = rn[i]; var pp: Vector2 = rp[i]
			var nv := Vector3(a.x - b.x, a.y - b.y, 0.0).cross(Vector3(pn.x - pp.x, pn.y - pp.y, dz)).normalized()
			nrow.append(nv)
			irow.append(classify.call(Vector3(r[i].x, r[i].y, z), nv))
		vn.append(nrow); vid.append(irow)
	for s in ns - 1:
		var z0: float = sections[s][0]; var z1: float = sections[s + 1][0]
		var r0: Array = sections[s][1]; var r1: Array = sections[s + 1][1]
		for i in SEG:
			var j := (i + 1) % SEG
			var a := Vector3(r0[i].x, r0[i].y, z0); var b := Vector3(r0[j].x, r0[j].y, z0)
			var c := Vector3(r1[j].x, r1[j].y, z1); var e := Vector3(r1[i].x, r1[i].y, z1)
			var n := (b - a).cross(e - a)
			if n.length() < 1e-9:
				n = (c - b).cross(e - a)
			var id: String = classify.call((a + b + c + e) / 4.0, n.normalized())
			var q := [a, b, c, e]
			var qn := [vn[s][i], vn[s][j], vn[s + 1][j], vn[s + 1][i]]
			if vid[s][i] == id and vid[s][j] == id and vid[s + 1][j] == id and vid[s + 1][i] == id:
				if id != "":
					_smooth_quad(id, q, qn, bend)
				continue
			if mode == "game":
				_clean_quad(q, qn, classify, bend)
				continue
			for u in SUB:
				for w in SUB:
					var sq := []; var sqn := []
					for k in [[u, w], [u + 1, w], [u + 1, w + 1], [u, w + 1]]:
						var fu := float(k[0]) / SUB; var fw := float(k[1]) / SUB
						sq.append(_bilerp(q, fu, fw)); sqn.append(_bilerp(qn, fu, fw).normalized())
					var cu := (u + 0.5) / SUB; var cw := (w + 0.5) / SUB
					var cid: String = classify.call(_bilerp(q, cu, cw), _bilerp(qn, cu, cw).normalized())
					if cid != "":
						_smooth_quad(cid, sq, sqn, bend)
	# caps (nose and tail)
	for end in [0, sections.size() - 1]:
		var z: float = sections[end][0]; var r: Array = sections[end][1]
		var ys := 0.0
		for v: Vector2 in r:
			ys += v.y
		var cen := Vector3(0, ys / r.size(), z)
		for i in SEG:
			var p := Vector3(r[i].x, r[i].y, z); var q := Vector3(r[(i + 1) % SEG].x, r[(i + 1) % SEG].y, z)
			var id: String = classify.call((p + q + cen) / 3.0, Vector3(0, 0, -1 if end == 0 else 1))
			if id == "":
				continue
			var cc := _bent(cen) if bend else cen
			if bend:
				p = _bent(p); q = _bent(q)
			if end == 0:
				_tri(id, [cc, q, p])
			else:
				_tri(id, [cc, p, q])


func _build_car() -> Node3D:
	var b: Dictionary = d.body
	var cab: Dictionary = d.cabin
	# body
	var secs := []
	var z0: float = b.z[0]; var z1: float = b.z[-1]
	for i in SECTIONS:
		var z := lerpf(z0, z1, i / float(SECTIONS - 1))
		secs.append([z, _ring(_interp(b.z, b.half_w, z), _interp(b.z, b.bottom, z), _interp(b.z, b.top, z), 6.5)])
	var ar: Dictionary = d.arch
	_loft(secs, func(c: Vector3, n: Vector3) -> String:
		for p in d.pods:
			if signf(c.x) == signf(float(p[0])) and absf(n.x) > 0.25:
				var u := (c.z - float(p[2])) / float(ar.a)
				var w := (c.y - float(ar.y)) / float(ar.b)
				if absf(u) < 1.0 and (w < 0.0 or u * u + w * w < 1.0):
					return ""          # the wheel arch: a hole in the side, lined by _well()
		if n.y < -0.5:
			return "underside"
		if n.y > 0.6:
			if c.z < -1.75:
				return "deck"
			return "paint"
		return "paint", true)
	# cabin (greenhouse): sinks into the body, tapers to the roof. Long raked windscreen towards
	# the nose (+z), short steep rear window
	secs = []
	var cz0: float = cab.z[0]; var cz1: float = cab.z[-1]
	var taper := 1.0 - float(cab.top_w) / float(cab.base_w)
	for i in SECTIONS:
		var z := lerpf(cz0, cz1, i / float(SECTIONS - 1))
		var base := _interp(b.z, b.top, z) - 0.06
		var roof := maxf(_interp(cab.z, cab.roof, z), base + 0.02)
		secs.append([z, _ring(cab.base_w, base - (roof - base), roof, 7.0, taper)])
	var rz: Array = cab.roof_z
	_loft(secs, func(c: Vector3, n: Vector3) -> String:
		var base := _interp(b.z, b.top, c.z) - 0.06
		var roof := maxf(_interp(cab.z, cab.roof, c.z), base + 0.02)
		var y0 := base - (roof - base)
		var t := clampf((c.y - y0) / maxf(roof - y0, 0.001), 0.0, 1.0)
		var edge := absf(c.x) / maxf(float(cab.base_w) * (1.0 - taper * t), 0.001)   # 0 centre .. 1 side
		var frac := (c.y - base) / maxf(roof - base, 0.001)                          # 0 beltline .. 1 roof
		if c.y < base - 0.03:
			return ""            # the lower half only shapes the section; it would poke out under the body
		var on_front := (absf(n.x) <= 0.5 and c.z > float(rz[1])) or c.z > _slope_z(c.y, true) - float(cab.a_pillar_w)
		if on_front and c.y < float(cab.cowl_y) + float(cab.cowl_rise) * clampf((c.x + 0.8) / 1.6, 0.0, 1.0):
			# the cowl in front of the windscreen, across the A-pillars (the game: black trim; the owner read
			# a body-colour cowl as a yellow reflection on the glass)
			return "pillar" if mode == "game" else "paint"
		if absf(n.x) <= 0.5:
			# top faces, split by position along the car (normals alone stripe on a shallow windscreen)
			if c.z > float(rz[1]):
				return "pillar" if edge > float(cab.pillar_edge) else "screen"          # windscreen + A-pillars
			if c.z < float(rz[0]):
				return "pillar" if edge > float(cab.pillar_edge) - 0.1 else "glass_dark"  # rear window + C-pillars
			return "roof"
		if frac < 0.1:
			return "paint"
		if frac > 0.86:
			return "pillar"          # roof rail
		if c.z > float(cab.b_pillar[0]) and c.z < float(cab.b_pillar[1]):
			return "pillar"          # B-pillar
		if c.z > _slope_z(c.y, true) - float(cab.a_pillar_w):
			return "pillar"          # A-pillar: a strip along the windscreen's edge
		if c.z < _slope_z(c.y, false) + float(cab.c_pillar_w):
			return "pillar"          # C-pillar
		return "glass")
	var car := Node3D.new()
	var sc: Array = [1, 1, 1] if mode == "game" else (d.view.car_scale if d.has("view") else (d.camera.get("scale", [1, 1, 1]) if d.camera else [1, 1, 1]))
	car.scale = Vector3(sc[0], sc[1], sc[2])
	if d.has("view") and mode != "game":   # the logo's pose; the game's car stands level
		car.rotation.x = deg_to_rad(float(d.view.get("car_pitch_deg", 0.0)))   # + = nose (+z) down
		car.rotation.z = deg_to_rad(float(d.view.get("car_roll_deg", 0.0)))    # + = roof tips towards the camera (-x)
		# the owner's tilt towards the camera on top of the fitted view (the fit leaves it out: it is a
		# deliberate change from the reference), about the car's middle so the car stays in place
		var mid := car.basis * Vector3(0, 0.75, 0)
		car.rotation.z += deg_to_rad(float(d.view.get("tilt_deg", 0.0)))
		car.position = mid - car.basis * Vector3(0, 0.75, 0)
	_to_car = car.transform.affine_inverse()
	for id in parts:
		var st: SurfaceTool = parts[id]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mat(id)
		car.add_child(mi)
	for id in sparts:
		var st: SurfaceTool = sparts[id]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mat(id)
		car.add_child(mi)
	if mode == "game":
		_game_shell(car)
	_details(car)
	_lamp(car)
	return car


func _part(parent: Node3D, mesh: Mesh, id: String, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _mat(id)
	parent.add_child(mi)


func _box(car: Node3D, id: String, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = _mat(id)
	car.add_child(mi)


## The nose bows forward in plan: the middle of the front sticks out nose_bulge metres further than its
## sides (a parabola across the width), fading in from bulge_from towards the nose. Returns the new z.
func _bend_z(x: float, z: float) -> float:
	var b: Dictionary = d.body
	var w: float = b.half_w.max()
	var k := 1.0 - pow(clampf(x / w, -1.0, 1.0), 2.0)
	return z + float(b.get("nose_bulge", 0.0)) * k * smoothstep(float(b.get("bulge_from", 1.5)), float(b.z[-1]), z)


func _bent(p: Vector3) -> Vector3:
	return Vector3(p.x, p.y, _bend_z(p.x, p.z))


## A surface normal at the unbent point p after the nose bulge (normals take the bend's inverse transpose).
func _bend_normal(p: Vector3, n: Vector3) -> Vector3:
	var h := 0.002
	var gx := (_bend_z(p.x + h, p.z) - _bend_z(p.x - h, p.z)) / (2.0 * h)
	var gz := (_bend_z(p.x, p.z + h) - _bend_z(p.x, p.z - h)) / (2.0 * h)
	return Vector3(n.x - gx * n.z / gz, n.y, n.z / gz).normalized()


## A flat bar between two points of the plan (xz) at height y, pushed `out` metres outwards. On the
## bowed nose it is split into short pieces, each bent onto the curve.
func _bar(car: Node3D, id: String, p0: Vector2, p1: Vector2, y: float, h: float, out := 0.006, depth := 0.02) -> void:
	var n := 1
	if maxf(p0.y, p1.y) > float(d.body.get("bulge_from", 99.0)):
		n = maxi(1, ceili(p0.distance_to(p1) / 0.06))
	for i in n:
		var a := p0.lerp(p1, float(i) / n); var e := p0.lerp(p1, float(i + 1) / n)
		_bar1(car, id, Vector2(a.x, _bend_z(a.x, a.y)), Vector2(e.x, _bend_z(e.x, e.y)), y, h, out, depth)


func _bar1(car: Node3D, id: String, p0: Vector2, p1: Vector2, y: float, h: float, out: float, depth: float) -> void:
	var dlt := p1 - p0
	var nrm := Vector2(dlt.y, -dlt.x).normalized()
	var mid := (p0 + p1) * 0.5
	if nrm.dot(mid) < 0.0:
		nrm = -nrm
	mid += nrm * out
	_box(car, id, Vector3(mid.x, y, mid.y), Vector3(dlt.length(), h, depth), Vector3(0, -atan2(dlt.y, dlt.x), 0))


## How far out the body side is at z and height y (it curves in towards the bottom and the top).
func _side_x(z: float, y: float) -> float:
	var b: Dictionary = d.body
	var bot := _interp(b.z, b.bottom, z); var top := _interp(b.z, b.top, z)
	var v := clampf(absf(y - (bot + top) * 0.5) / ((top - bot) * 0.5), 0.0, 1.0)
	return _interp(b.z, b.half_w, z) * pow(1.0 - pow(v, 6.5), 1.0 / 6.5)


## The side line's height at z (before the stretch): 17 cm under the body's top; on the game's taller body
## 17 cm under its (stretched) top as well, with the checker stripe under it.
func _side_line_y(z: float) -> float:
	var top := _interp(d.body.z, d.body.top, z)
	return _unstretch(_stretch_y(top) - 0.17) if mode == "game" else top - 0.17


## The body side's outline in plan at z (near side: sx = -1).
func _side(sx: float, z: float) -> Vector2:
	return Vector2(sx * _interp(d.body.z, d.body.half_w, z), z)


## The body's outline in plan at height y round a nose corner: along the face from |x| = x0 out to the
## corner, then back along the side to z_end (near side: sx = -1). Not yet bent by the nose bulge.
func _nose_path(sx: float, y: float, x0: float, z_end: float) -> Array:
	var nose: float = d.body.z[-1]
	var xc := _side_x(nose, y)
	var pts := []
	for i in 7:
		pts.append(Vector2(sx * lerpf(x0, xc, i / 6.0), nose))
	for i in range(1, 7):
		var z := lerpf(nose, z_end, i / 6.0)
		pts.append(Vector2(sx * _side_x(z, y), z))
	return pts


## The same along the rear face from |x| x0 out to the corner, then forward along the side to z_end.
func _tail_path(sx: float, y: float, x0: float, z_end: float) -> Array:
	var tail: float = d.body.z[0]
	var xc := _side_x(tail, y)
	var pts := []
	for i in 7:
		pts.append(Vector2(sx * lerpf(x0, xc, i / 6.0), tail))
	for i in range(1, 7):
		var z := lerpf(tail, z_end, i / 6.0)
		pts.append(Vector2(sx * _side_x(z, y), z))
	return pts


func _details(car: Node3D) -> void:
	var b: Dictionary = d.body
	var nose: float = b.z[-1]
	# gold line along the near shoulder, from the tail to the windscreen's foot: the edge between the side
	# and the top, lit by the lamp
	for i in (0 if mode == "game" else 48):
		var gs := -1.0
		var za := lerpf(-2.3, 1.25, i / 48.0); var zb := lerpf(-2.3, 1.25, (i + 1) / 48.0)
		var zm := (za + zb) * 0.5
		var h := (_interp(b.z, b.top, zm) - _interp(b.z, b.bottom, zm)) * 0.5
		var inset := pow(1.0 - pow((h - 0.035) / h, 6.5), 1.0 / 6.5)     # the body's width 3.5 cm under its top
		_bar(car, "gold", _side(gs, za) * Vector2(inset, 1), _side(gs, zb) * Vector2(inset, 1),
			_interp(b.z, b.top, zm) - 0.035, 0.026, 0.004)
	var cab: Dictionary = d.cabin
	var taper := 1.0 - float(cab.top_w) / float(cab.base_w)
	for i in (0 if mode == "game" else 48):
		var gs := -1.0
		var za := lerpf(-1.5, 0.3, i / 48.0); var zb := lerpf(-1.5, 0.3, (i + 1) / 48.0)
		var pa := _cab_edge(za, taper); var pb := _cab_edge(zb, taper)
		_bar(car, "gold", Vector2(gs * pa.x, za), Vector2(gs * pb.x, zb), (pa.y + pb.y) * 0.5, 0.024, 0.004)
	for sx in [-1.0, 1.0]:
		# side line under the shoulder: cyan, pink towards the tail; and a short sill line between the pods
		# (the game: short pieces on the side's own curve at that height: long ones on the plan's widest line
		# stood out and stepped where the body rounds towards the nose)
		var ns := 220 if mode == "game" else 44
		for i in ns:
			var z0 := lerpf(-2.05, 2.1, float(i) / ns); var z1 := lerpf(-2.05, 2.1, float(i + 1) / ns)
			var y := _side_line_y((z0 + z1) * 0.5)
			var a0 := _side(sx, z0); var a1 := _side(sx, z1)
			if mode == "game":
				a0 = Vector2(sx * _side_x(z0, y), z0); a1 = Vector2(sx * _side_x(z1, y), z1)
			_bar(car, ("signal" if mode == "game" else "line_pink") if z0 < -1.45 else "line_cyan", a0, a1, y, 0.022, 0.004)
		for i in 16:
			var z0 := lerpf(-0.45, 1.4, i / 16.0); var z1 := lerpf(-0.45, 1.4, (i + 1) / 16.0)
			_bar(car, "line_cyan", _side(sx, z0), _side(sx, z1), 0.27, 0.018, 0.004)
		# nose: a light bar at each corner of the face, wrapping round it (red on the near side,
		# pink on the far side, as in the reference), white-hot cores
		var lid := "light_red" if sx < 0 else "light_pink"
		var ly := float(d.get("lights_y", 0.63))
		# one piece along the body's outline at its height: the face from |x| 0.4 out to the corner,
		# round it and a little way back along the side
		var path := _nose_path(sx, ly, 0.4, 2.33)
		for i in path.size() - 1:
			var pid := lid
			if mode == "game":   # headlights white, their outer ends the turn signals
				pid = "signal" if absf((path[i] as Vector2).x + (path[i + 1] as Vector2).x) * 0.5 > 0.8 else "head"
			_bar(car, pid, path[i], path[i + 1], ly, 0.065)
		for i in range(1, path.size() - 4):
			_bar(car, "light_core", path[i], path[i + 1], ly, 0.013, 0.019, 0.004)
		# tail: a small pink light low on each rear corner
		if mode == "game":   # one whole light per side, along the rear face and round the corner (as the headlights)
			var tp := _tail_path(sx, 0.52, 0.45, -2.2)
			for i in tp.size() - 1:
				_bar(car, "tail", tp[i], tp[i + 1], 0.52, 0.05)
		else:
			_bar(car, "light_pink", _side(sx, -2.38), _side(sx, -2.2), 0.52, 0.05)
		if mode != "game":
			_bar(car, "light_core", _side(sx, -2.36), _side(sx, -2.24), 0.52, 0.015, 0.019, 0.004)
	# cyan bumper line across the face
	_bar(car, "line_cyan", Vector2(-0.5, nose), Vector2(0.5, nose), float(d.get("lights_y", 0.63)) - 0.2, 0.022, 0.006)
	# wheel arches over the pods: a dark recess on the side with a lit lip, following the side's curve
	var ar: Dictionary = d.arch
	for p in d.pods:
		var sx := signf(float(p[0]))
		_arch(car, sx, float(p[2]), float(ar.y), float(ar.a), float(ar.b))
	# hover pods, as in the reference: a wide glossy drum standing up inside the wheel arch, the pad
	# at its foot (a flat disc a little wider than the drum, with a lit rim), and a narrower domed
	# lens under the disc glowing from a white-hot centre to cyan. Each pod leans very slightly outwards (pod_tilt_deg) and, along the
	# car, tips its lens a little away from the middle: front pods forward, rear pods back
	# (pod_splay_deg). Mirrored left/right.
	var tilt := deg_to_rad(float(d.get("pod_tilt_deg", 0.0)))
	var splay := deg_to_rad(float(d.get("pod_splay_deg", 0.0)))
	var pd: Dictionary = d.pod
	var r := float(pd.r)
	var dh := float(pd.disc_h)
	for p in d.pods:
		var pos := Vector3(p[0], p[1], p[2])
		var pod := Node3D.new()
		pod.position = pos
		var down := Vector3(signf(pos.x) * tan(tilt), -1.0, signf(pos.z) * tan(splay)).normalized()
		var axis := Vector3.DOWN.cross(down)
		if axis.length() > 1e-6:
			pod.basis = Basis(axis.normalized(), Vector3.DOWN.angle_to(down))
		car.add_child(pod)
		_drum(pod, float(pd.drum_r), 0.6, float(ar.a), float(ar.b) - 0.035, float(ar.y) - pos.y)
		var dm := CylinderMesh.new(); dm.top_radius = r; dm.bottom_radius = r * 0.95; dm.height = dh; dm.radial_segments = 64
		_part(pod, dm, "pod", Vector3(0, -dh * 0.5, 0))
		var hr := TorusMesh.new(); hr.inner_radius = r * 0.965; hr.outer_radius = r * 1.035; hr.rings = 64; hr.ring_segments = 12
		_part(pod, hr, "pod_rim", Vector3(0, -0.012, 0))
		var lm := SphereMesh.new(); lm.radius = float(pd.lens_r); lm.height = float(pd.lens_h); lm.radial_segments = 64; lm.rings = 24
		_part(pod, lm, "pod_glow", Vector3(0, -dh * 0.5, 0))


## The pod's drum: a glossy cylinder standing up from the disc into the wheel arch, its top cut
## along the arch's curve so it shows only inside the arch (ea, eb = the arch's half length and
## height, ya = its centre height, all in the pod's own frame).
func _drum(pod: Node3D, rad: float, h: float, ea: float, eb: float, ya: float) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 96
	for i in n:
		var t0 := TAU * i / n; var t1 := TAU * (i + 1) / n
		var p0 := Vector2(cos(t0), sin(t0)) * rad; var p1 := Vector2(cos(t1), sin(t1)) * rad
		var h0 := minf(h, ya + eb * sqrt(maxf(0.0, 1.0 - pow(p0.y / ea, 2.0))))
		var h1 := minf(h, ya + eb * sqrt(maxf(0.0, 1.0 - pow(p1.y / ea, 2.0))))
		var a0 := Vector3(p0.x, 0.0, p0.y); var a1 := Vector3(p1.x, 0.0, p1.y)
		var b0 := Vector3(p0.x, h0, p0.y); var b1 := Vector3(p1.x, h1, p1.y)
		for v in [a0, b0, b1, a0, b1, a1]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = _mat("pod_drum")
	pod.add_child(mi)


## The cabin's side 4 cm under the roof at z: (half width, height).
func _cab_edge(z: float, taper: float) -> Vector2:
	var b: Dictionary = d.body
	var cab: Dictionary = d.cabin
	var base := _interp(b.z, b.top, z) - 0.06
	var roof := maxf(_interp(cab.z, cab.roof, z), base + 0.02)
	var y := roof - 0.04
	var v := (y - base) / (roof - base)
	var y0 := base - (roof - base)
	var w := float(cab.base_w) * (1.0 - taper * (y - y0) / (roof - y0))
	return Vector2(w * pow(1.0 - pow(v, 7.0), 1.0 / 7.0), y)


## A wheel arch on the side sx at z: a dark half-disc recess and a lit lip round its top.
func _arch(car: Node3D, sx: float, zc: float, yc: float, ea: float, eb: float) -> void:
	var lip := SurfaceTool.new(); lip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	# a half ellipse ea long and eb high on the body side, lying on the side's curve
	var at := func(ang: float, grow: float, out: float) -> Vector3:
		var z := zc + cos(ang) * (ea + grow)
		var y := yc + sin(ang) * (eb + grow)
		return Vector3(sx * (_side_x(z, y) + out), y, z)
	for i in n:
		var a0 := PI * i / n; var a1 := PI * (i + 1) / n
		var q0: Vector3 = at.call(a0, 0.025, 0.007); var q1: Vector3 = at.call(a1, 0.025, 0.007)
		var i0: Vector3 = at.call(a0, 0.0, 0.007); var i1: Vector3 = at.call(a1, 0.0, 0.007)
		for v in [i0, q0, q1, i0, q1, i1]:
			lip.add_vertex(v)
	lip.generate_normals()
	if mode != "game":   # (the game's taxi has no lit lip: owner, 2026-12-22)
		var mi := MeshInstance3D.new(); mi.mesh = lip.commit(); mi.material_override = _mat("arch_rim")
		car.add_child(mi)
	_well(car, sx, zc, yc, ea, eb)


## The wheel well behind an arch hole: a dark tunnel from the body side in to x_in, closed there.
func _well(car: Node3D, sx: float, zc: float, yc: float, ea: float, eb: float) -> void:
	var x_in := float(d.arch.get("x_in", 0.3))
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var ybot := 0.145          # just above the underside, which closes the well from below
	var pts := [Vector2(zc - ea, ybot)]
	for i in n + 1:
		var ang := PI - PI * i / n          # rear foot, over the top, front foot
		pts.append(Vector2(zc + cos(ang) * ea, yc + sin(ang) * eb))
	pts.append(Vector2(zc + ea, ybot))
	for k in pts.size() - 1:
		var p0: Vector2 = pts[k]; var p1: Vector2 = pts[k + 1]
		var o0 := Vector3(sx * (_side_x(p0.x, maxf(p0.y, 0.18)) + 0.03), p0.y, p0.x)
		var o1 := Vector3(sx * (_side_x(p1.x, maxf(p1.y, 0.18)) + 0.03), p1.y, p1.x)
		var i0 := Vector3(sx * x_in, p0.y, p0.x); var i1 := Vector3(sx * x_in, p1.y, p1.x)
		for v in [o0, i0, i1, o0, i1, o1]:
			st.add_vertex(v)
		var cc := Vector3(sx * x_in, ybot, zc)
		for v in [cc, i0, i1]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = _mat("arch")
	car.add_child(mi)


func _lamp(car: Node3D) -> void:
	# roof lamp: a rounded pyramid across the roof (long side along x). Its front and back faces and
	# its ends slope in towards a narrower top, every edge and corner rounded. Built from horizontal
	# rounded rectangles stacked from the base (sunk into the roof) to the flat top; TAXI on the
	# front and back faces
	var l := _lamp_d()
	var lz := float(l.z)
	var ly0 := float(l.y0); var ly1 := float(l.y1)
	var lamp := Node3D.new()           # the whole lamp rolls about its base (far end up)
	var pivot := Vector3(0, ly0, lz)
	lamp.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(float(l.get("roll_deg", 0.0)))), pivot) * Transform3D(Basis(), -pivot)
	car.add_child(lamp)
	var rings := []
	var levels := 48
	for i in levels + 1:
		# denser near the top, where the edges round over into the flat top
		var y := ly0 + (ly1 - ly0) * (1.0 - pow(1.0 - float(i) / levels, 1.6))
		rings.append(_lamp_ring(y))
	var face := SurfaceTool.new(); face.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ends := SurfaceTool.new(); ends.begin(Mesh.PRIMITIVE_TRIANGLES)
	# these triangles turn their front (Godot: clockwise) inwards; the logo draws both sides, the game's lamp
	# material only the front, so in the game it showed its inside (owner 2026-12-22): wound the other way there
	var flip := mode == "game"
	for i in levels:
		var r0: Array = rings[i]; var r1: Array = rings[i + 1]
		for j in r0.size():
			var k := (j + 1) % r0.size()
			for tri in [[r0[j], r1[j], r1[k]], [r0[j], r1[k], r0[k]]]:
				var t0: Vector3 = tri[0]; var t1: Vector3 = tri[1]; var t2: Vector3 = tri[2]
				var nrm := (t1 - t0).cross(t2 - t0).normalized()
				var st: SurfaceTool = ends if absf(nrm.x) > 0.7 else face
				for v in ([t0, t2, t1] if flip else tri):
					st.add_vertex(v)
	# the flat top
	var top: Array = rings[levels]
	var tc := Vector3(0, ly1, lz)
	for j in top.size():
		for v in ([tc, top[j], top[(j + 1) % top.size()]] if flip else [tc, top[(j + 1) % top.size()], top[j]]):
			face.add_vertex(v)
	for pair in [[face, "lamp"], [ends, "lamp_end"]]:
		var st: SurfaceTool = pair[0]
		st.index()
		st.generate_normals()
		var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = _mat(pair[1])
		lamp.add_child(mi)
	# TAXI on both faces, lying on their slopes, centred on the part that shows above the roof,
	# text_h tall (capitals) and text_w wide
	var vy0 := float(l.get("vis_y0", ly0))
	var fy := (vy0 + ly1) * 0.5 - 0.012
	var lean := atan((float(l.base_depth) - float(l.top_depth)) / (ly1 - ly0))
	var font := FontFile.new()
	font.load_dynamic_font(FONT)
	var px := float(l.text_h) / 114.6            # Arial Bold capitals are 114.6 px tall at size 160
	for side in [1.0, -1.0]:
		var lab := Label3D.new()
		lab.text = "TAXI"
		lab.font = font
		lab.font_size = 160
		lab.outline_size = 0
		lab.pixel_size = px
		lab.modulate = IDS.text if mode == "id" else (Color.BLACK if PASSES.get(mode, 0) > 1 else Color8(40, 18, 6))
		lab.shaded = false
		lab.double_sided = false
		lab.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lab.position = Vector3(0, fy, lz + side * (_lamp_size(fy).y + 0.012))
		lab.rotation = Vector3(-lean, 0.0 if side > 0 else PI, 0)
		lab.scale = Vector3(float(l.text_w) / (353.0 * px), 1.0, 1.0)     # "TAXI" is 353 px wide at size 160
		lamp.add_child(lab)
	if mode == "game" and d.has("game_lamp"):   # built in the final frame: the stretch must leave it alone
		lamp.set_meta("shaped", true)
		for c in lamp.find_children("*", "", true, false):
			c.set_meta("shaped", true)


## The roof lamp's shape: the game car's own (d.game_lamp, in its final frame) or the logo's.
func _lamp_d() -> Dictionary:
	if mode == "game" and d.has("game_lamp"):
		var l: Dictionary = (d.lamp as Dictionary).duplicate()
		l.merge(d.game_lamp, true)
		return l
	return d.lamp


## The lamp's half length (x) and half depth (y) at height y: straight slopes in from the base,
## rounding over into the flat top over its last top_round metres.
func _lamp_size(y: float) -> Vector2:
	var l := _lamp_d()
	var ly0 := float(l.y0); var ly1 := float(l.y1)
	var t := clampf((y - ly0) / (ly1 - ly0), 0.0, 1.0)
	var rt := float(l.top_round)
	var u := clampf((y - (ly1 - rt)) / rt, 0.0, 1.0)
	var inset := rt * (1.0 - sqrt(1.0 - u * u))
	return Vector2(float(l.half_len) * (1.0 - float(l.end_slope) * t) - inset,
		lerpf(float(l.base_depth), float(l.top_depth), t) - inset)


## One horizontal ring of the lamp at height y: a rectangle with rounded corners (corner_r),
## the same number of points every time so the rings can be joined.
func _lamp_ring(y: float) -> Array:
	var sz := _lamp_size(y)
	var lz := float(_lamp_d().z)
	var rc := minf(float(_lamp_d().corner_r), sz.y * 0.9)
	var pts := []
	var arc := 12; var edge := 10
	var cs := [Vector2(sz.x - rc, sz.y - rc), Vector2(-(sz.x - rc), sz.y - rc), Vector2(-(sz.x - rc), -(sz.y - rc)), Vector2(sz.x - rc, -(sz.y - rc))]
	for c in 4:
		var a0 := PI * 0.5 * c
		for i in arc:
			var a := a0 + PI * 0.5 * i / arc
			pts.append(cs[c] + Vector2(cos(a), sin(a)) * rc)
		# the straight edge to the next corner
		var e0: Vector2 = cs[c] + Vector2(cos(a0 + PI * 0.5), sin(a0 + PI * 0.5)) * rc
		var e1: Vector2 = cs[(c + 1) % 4] + Vector2(cos(a0 + PI * 0.5), sin(a0 + PI * 0.5)) * rc
		for i in edge:
			pts.append(e0.lerp(e1, float(i) / edge))
	var out := []
	for p in pts:
		out.append(Vector3(p.x, y, lz + p.y))
	return out


## 0 at t = 0 rising to 1 at t = 1 along a quarter circle (a rounded corner).
func _round_in(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return 1.0 - sqrt(1.0 - t * t)


# ------------------------------------------------------------------ look
## Neon illustration look (shade pass): flat base colour, lighter where the surface faces up,
## a glowing edge (fresnel) that is violet on surfaces facing forward and blue facing back,
## a deep blue bounce on surfaces facing down. [base, up, down, rim_front, rim_back, rim_power, rim_strength]
const NEON := {
	"paint": ["#010103", "#07061a", "#030510", "#b080ff", "#4a9cff", 9.0, 0.75,
		{"front_col": "#24185a", "front_k": 0.6, "front_y0": 0.3, "front_y1": 0.68, "low_col": "#040c30", "low_k": 0.2,
		"refl_k": 1.0, "refl_f0": 0.35, "refl_bend": 0.6, "refl_bend_y": 0.5,
		"refl_boxes": ["warm", "top", "shoulder"]}],
	"pillar": ["#020207", "#0a0820", "#04061a", "#b080ff", "#a8d8ff", 7.0, 1.0, {"refl_k": 0.8, "refl_f0": 0.35, "refl_boxes": ["warm", "violet", "lamp", "lamp_glow"]}],
	"roof": ["#020207", "#0a0820", "#04040e", "#ffa040", "#ffc860", 7.0, 1.0, {"refl_k": 1.0, "refl_f0": 0.35, "refl_boxes": ["warm", "top", "lamp", "lamp_glow"]}],
	"deck": ["#050410", "#221848", "#060616", "#e090ff", "#6aa8ff", 4.0, 1.0, {"refl_k": 0.9, "refl_f0": 0.35, "refl_boxes": ["shoulder"]}],
	"underside": ["#02030c", "#060c22", "#040a26", "#3a7cff", "#30b0ff", 5.0, 0.55],
	"gold": ["#f09a14", "#ffd040", "#b05a10", "#fff0a0", "#ffb040", 5.0, 0.6],
	"glass": ["#120a2e", "#281860", "#0a0620", "#c8a8ff", "#9080ff", 7.0, 0.35,
		{"streak_k": 0.3, "streak_col": "#9a7ce0", "streak_dir": [0.0, 1.0, 0.0], "streak_at": 1.28, "streak_w": 0.05,
		"grad_col": "#040210", "grad_k": 0.9, "grad_dir": [0.0, -1.0, 0.0], "grad_from": -1.18, "grad_to": -0.92,
		"refl_k": 1.0, "refl_f0": 0.4, "refl_bend": 0.9, "refl_bend_y": 1.05, "refl_boxes": ["violet"]}],
	"glass_dark": ["#05031a", "#0e0a28", "#03020c", "#9070ff", "#6a80ff", 7.0, 0.6,
		{"refl_k": 1.0, "refl_f0": 0.4, "refl_boxes": ["violet"]}],
	"pod": ["#050a24", "#14286a", "#0c2468", "#4a90ff", "#40d0ff", 5.0, 1.0],
	"pod_drum": ["#040818", "#14205a", "#081236", "#6a60ff", "#4a90ff", 3.0, 0.9,
		{"spec_dir": [-0.5, 0.15, 1.0], "spec_pow": 14.0, "spec_k": 0.75, "spec_col": "#8a6cff", "refl_k": 0.6, "refl_f0": 0.3}],
	"screen": ["#020108", "#060418", "#010106", "#c08aff", "#a8d0ff", 10.0, 0.45,
		{"streak_k": 0.12, "streak_col": "#6a50c0", "streak_dir": [0.0, 0.5, 0.87], "streak_at": 1.35, "streak_w": 0.12,
		"refl_k": 0.8, "refl_f0": 0.3, "refl_boxes": ["warm", "top", "lamp", "lamp_glow"]}],
	"arch": ["#020208", "#05051a", "#030616", "#2a3aa0", "#2a50c0", 3.0, 0.4],
	"lamp": ["#ffd21e", "#fff070", "#ffa814", "#fff6c0", "#ffe070", 3.5, 0.9],     # light edges: lit from inside
	"lamp_end": ["#fbb41c", "#ffd848", "#c87010", "#ffe8a0", "#ffd060", 5.0, 0.4],
}
const NEON_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 base : source_color; uniform vec3 up : source_color; uniform vec3 down : source_color;
uniform vec3 rim_front : source_color; uniform vec3 rim_back : source_color;
uniform float rim_power = 2.0; uniform float rim_k = 1.0;
uniform vec3 streak_dir = vec3(0.0, 0.74, 0.67); uniform float streak_at = 1.45; uniform float streak_w = 0.1;
uniform float streak2_at = -99.0; uniform float streak2_w = 0.05;
uniform float streak_k = 0.0; uniform vec3 streak_col : source_color = vec3(1.0);
uniform vec3 front_col : source_color = vec3(0.0); uniform float front_k = 0.0;
uniform vec3 low_col : source_color = vec3(0.0); uniform float low_k = 0.0;
uniform vec3 grad_col : source_color = vec3(0.0); uniform float grad_k = 0.0;
uniform vec3 grad_dir = vec3(0.0, -1.0, 0.0); uniform float grad_from = 0.0; uniform float grad_to = 1.0;
uniform float front_y0 = -10.0; uniform float front_y1 = -9.0;
uniform vec3 spec_dir = vec3(0.0, 0.0, 1.0); uniform float spec_pow = 8.0; uniform float spec_k = 0.0;
uniform vec3 spec_col : source_color = vec3(1.0);
uniform mat4 to_car = mat4(1.0);
// gloss: the part mirrors the hidden softboxes round the car (world space), stronger at grazing angles.
// refl_bend fakes a convex panel for the mirror only (radians of normal per metre of height about
// refl_bend_y), so a flat side shows a band instead of all-or-nothing
uniform float refl_k = 0.0; uniform float refl_f0 = 0.3; uniform vec3 refl_tint : source_color = vec3(1.0);
uniform float refl_bend = 0.0; uniform float refl_bend_y = 0.5;
uniform int box_count = 0;
uniform int box_mask = 255;    // which softboxes this part mirrors (bit i = box i)
uniform int debug_out = 0;     // 1 = the mirror direction, 2 = the world position (to aim the softboxes)
uniform int pass = 0;          // one light alone (for the vector tracer): 1 = base colour, 2 = rim, 3 = streaks + spec, 4 = softbox pass_box
uniform int pass_box = -1;
uniform vec3 box_at[8]; uniform vec3 box_face[8]; uniform vec3 box_u[8]; uniform vec3 box_v[8];
uniform vec2 box_half[8]; uniform vec3 box_col[8]; uniform vec3 box_col2[8]; uniform float box_soft[8];
uniform float box_fade[8];
uniform float box_block[8];    // 1 = this light hides the sheen (rim) behind it where it shows, like the lit lamp
varying vec3 wpos;     // position in the car's own space (metres, nose +z, near side -x)
void vertex() { wpos = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 col = base;
	col = mix(col, up, smoothstep(0.1, 0.95, n.y));
	col = mix(col, down, smoothstep(0.1, 0.9, -n.y));
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), rim_power);
	vec3 rim = mix(rim_back, rim_front, smoothstep(-0.4, 0.4, -n.z));
	float side = smoothstep(0.3, 0.7, abs(n.x));
	col = mix(col, front_col, front_k * side * smoothstep(-0.6, -1.9, wpos.z) * smoothstep(front_y0, front_y1, wpos.y));
	col = mix(col, low_col, low_k * side * smoothstep(0.5, 0.22, wpos.y));
	float band = smoothstep(streak_w, streak_w * 0.4, abs(dot(wpos, normalize(streak_dir)) - streak_at));
	float d2 = abs(dot(wpos, normalize(streak_dir)) - streak2_at);
	band = max(band, 0.8 * smoothstep(streak2_w, streak2_w * 0.4, d2));
	col = mix(col, grad_col, grad_k * smoothstep(grad_from, grad_to, dot(wpos, normalize(grad_dir))));
	vec3 base_col = col;
	vec3 extra = streak_col * band * streak_k + spec_col * spec_k * pow(max(dot(NORMAL, normalize(spec_dir)), 0.0), spec_pow);
	col += extra;
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 vd = normalize(CAMERA_POSITION_WORLD - p);
	vec3 nr = dot(n, vd) < 0.0 ? -n : n;
	nr = normalize(nr + vec3(0.0, refl_bend * (wpos.y - refl_bend_y), 0.0));
	vec3 r = reflect(-vd, nr);
	float cover = 0.0;
	vec3 one = vec3(0.0);
	if (refl_k > 0.0 && box_count > 0) {
		float fr = refl_f0 + (1.0 - refl_f0) * pow(1.0 - clamp(dot(nr, vd), 0.0, 1.0), 5.0);
		vec3 acc = vec3(0.0);
		for (int i = 0; i < box_count; i++) {
			if (((box_mask >> i) & 1) == 0) { continue; }
			float dn = dot(r, box_face[i]);
			if (dn > -0.001) { continue; }
			float t = dot(box_at[i] - p, box_face[i]) / dn;
			if (t <= 0.0) { continue; }
			vec3 q = p + r * t - box_at[i];
			vec2 uv = vec2(dot(q, box_u[i]), dot(q, box_v[i])) / box_half[i];
			float sf = max(box_soft[i], 0.001);
			float m = smoothstep(1.0, 1.0 - sf, abs(uv.x)) * smoothstep(1.0, 1.0 - sf, abs(uv.y));
			float tv = 0.5 + 0.5 * clamp(uv.y, -1.0, 1.0);          // 0 at the box's bottom .. 1 at its top
			vec3 add = mix(box_col[i], box_col2[i], tv) * m * (1.0 - box_fade[i] * (1.0 - tv));
			acc += add;
			if (i == pass_box) { one = add; }
			cover = max(cover, m * box_block[i]);
		}
		col += acc * refl_tint * refl_k * fr;
		one *= refl_tint * refl_k * fr;
	}
	vec3 rim_add = rim * f * rim_k * (1.0 - cover);
	ALBEDO = col + rim_add;
	if (pass == 1) { ALBEDO = base_col; }
	if (pass == 2) { ALBEDO = rim_add; }
	if (pass == 3) { ALBEDO = extra; }
	if (pass == 4) { ALBEDO = one; }
	if (debug_out == 1) { ALBEDO = r * 0.5 + 0.5; }
	if (debug_out == 2) { ALBEDO = p / 8.0 + 0.5; }
}
"""
var _neon_shader: Shader


func _neon(p: Array) -> Material:
	if _neon_shader == null:
		_neon_shader = Shader.new()
		_neon_shader.code = NEON_SHADER
	var m := ShaderMaterial.new()
	m.shader = _neon_shader
	m.set_shader_parameter("base", Color(p[0]))
	m.set_shader_parameter("up", Color(p[1]))
	m.set_shader_parameter("down", Color(p[2]))
	m.set_shader_parameter("rim_front", Color(p[3]))
	m.set_shader_parameter("rim_back", Color(p[4]))
	m.set_shader_parameter("rim_power", p[5])
	m.set_shader_parameter("rim_k", p[6])
	m.set_shader_parameter("to_car", Projection(_to_car))
	m.set_shader_parameter("debug_out", 1 if mode == "dir" else (2 if mode == "pos" else 0))
	m.set_shader_parameter("pass", PASSES.get(mode, 0))
	m.set_shader_parameter("pass_box", _pass_box)
	var bx := _softboxes()
	for k in bx:
		m.set_shader_parameter(k, bx[k])
	var extra: Dictionary = p[7] if p.size() > 7 else {}
	if extra.has("refl_boxes"):
		# refl_boxes: the softboxes (by name) this part mirrors; the rest it ignores (an art call, not optics)
		var mask := 0
		var boxes: Array = d.get("softboxes", [])
		for i in boxes.size():
			if boxes[i].get("name", "") in extra.refl_boxes:
				mask |= 1 << i
		m.set_shader_parameter("box_mask", mask)
	for k in extra:
		if k == "refl_boxes":
			continue
		var v = extra[k]
		m.set_shader_parameter(k, Color(v) if v is String else (Vector3(v[0], v[1], v[2]) if v is Array else v))
	return m


var _boxes := {}


## The hidden studio lights the glossy parts mirror (d.softboxes): rectangles round the car in world
## space (or, with "space": "car", in the car's own space, like the lit roof lamp), each facing its `aim`
## point; size = [level width, height], col x k = brightness. Packed once into the look shader's arrays
## (8 at most).
func _softboxes() -> Dictionary:
	if not _boxes.is_empty():
		return _boxes
	var at := PackedVector3Array(); var face := PackedVector3Array(); var bu := PackedVector3Array()
	var bv := PackedVector3Array(); var half := PackedVector2Array(); var col := PackedVector3Array()
	var col2 := PackedVector3Array()
	var soft := PackedFloat32Array(); var fade := PackedFloat32Array(); var block := PackedFloat32Array()
	var to_world := _to_car.affine_inverse()
	for b: Dictionary in d.get("softboxes", []):
		var c := Vector3(b.at[0], b.at[1], b.at[2])
		var aim := Vector3(b.aim[0], b.aim[1], b.aim[2])
		if b.get("space", "") == "car":
			c = to_world * c
			aim = to_world * aim
		var f := (aim - c).normalized()
		var u := f.cross(Vector3.UP)
		u = Vector3.RIGHT if u.length() < 0.01 else u.normalized()
		var lin := Color(b.col).srgb_to_linear()
		at.append(c); face.append(f); bu.append(u); bv.append(u.cross(f).normalized())
		half.append(Vector2(b.size[0], b.size[1]) * 0.5)
		col.append(Vector3(lin.r, lin.g, lin.b) * float(b.get("k", 1.0)))
		var lin2 := Color(b.get("col2", b.col)).srgb_to_linear()       # col2: the colour at the box's top
		col2.append(Vector3(lin2.r, lin2.g, lin2.b) * float(b.get("k", 1.0)))
		soft.append(float(b.get("soft", 0.3))); fade.append(float(b.get("fade", 0.0)))
		block.append(1.0 if b.get("blocks", false) else 0.0)     # blocks: hides the rim sheen behind it
	var n := at.size()
	while at.size() < 8:
		at.append(Vector3.ZERO); face.append(Vector3.UP); bu.append(Vector3.RIGHT); bv.append(Vector3.BACK)
		half.append(Vector2.ONE); col.append(Vector3.ZERO); col2.append(Vector3.ZERO); soft.append(0.3); fade.append(0.0)
		block.append(0.0)
	_boxes = {"box_count": n, "box_at": at, "box_face": face, "box_u": bu, "box_v": bv, "box_half": half,
		"box_col": col, "box_col2": col2, "box_soft": soft, "box_fade": fade, "box_block": block}
	return _boxes


const LENS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 centre : source_color; uniform vec3 edge : source_color;
uniform float radius = 0.4; uniform float energy = 1.0;
uniform vec3 core = vec3(0.0);       // the hottest point, inside the dome near its base (the lens mesh's own space)
uniform float core_r = 0.14;         // how close a line of sight must pass the core to look white-hot
uniform float core_flat = 2.0;       // the core is squashed along the pod's axis: a wide, flat heart
varying vec3 lp;
varying vec3 cam;
varying float r;
void vertex() {
	lp = VERTEX;
	r = length(VERTEX.xz) / radius;
	cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	// a glow seen through the dome: white where the line of sight passes close to its core, cyan out
	// towards the tip and the rim
	vec3 dir = normalize(lp - cam);
	vec3 oc = core - cam;
	vec3 mv = oc - dir * dot(oc, dir);
	float miss = length(mv * vec3(1.0, core_flat, 1.0));
	vec3 c = mix(edge, centre, 1.0 - smoothstep(core_r * 0.4, core_r, miss));
	c = mix(c, edge * 0.72, smoothstep(0.8, 0.97, r));
	ALBEDO = mix(c, edge * 0.4, smoothstep(0.975, 1.0, r)) * energy;     // a darker ring where it meets the housing
}
"""


const HALO_SHADER := """
shader_type canvas_item;
render_mode blend_add;
uniform sampler2D all_parts : filter_linear;
uniform sampler2D body : filter_linear_mipmap; uniform sampler2D pods : filter_linear_mipmap;
uniform sampler2D lamp : filter_linear_mipmap;
uniform float k = 1.0;                  // render scale: the radii are in reference pixels
uniform vec2 span = vec2(0.0, 1.0);     // the car's top and bottom (UV y): the body glow grows downwards
uniform vec3 body_col; uniform float body_k; uniform float body_r; uniform float body_top_k;
uniform vec3 pod_col; uniform float pod_k; uniform float pod_r;
uniform vec3 pod2_col; uniform float pod2_k; uniform float pod2_r;
uniform vec3 lamp_col; uniform float lamp_k; uniform float lamp_r;
uniform float fog_k = 0.15;             // the lights' glow also veils the car itself (the fog in front of it)

// Gaussian blur of a mask (sigma in screen pixels): 9 x 9 taps on the mip level whose texels are
// about the tap spacing, so every tap is already an average of its patch
float gblur(sampler2D t, vec2 uv, float sigma) {
	vec2 px = 1.0 / vec2(textureSize(t, 0));
	float st = sigma * 0.75;
	float lod = max(log2(st), 0.0);
	float acc = 0.0;
	float ws = 0.0;
	for (int i = -4; i <= 4; i++) {
		for (int j = -4; j <= 4; j++) {
			vec2 o = vec2(float(i), float(j)) * st;
			float w = exp(-dot(o, o) / (2.0 * sigma * sigma));
			acc += w * textureLod(t, uv + o * px, lod).r;
			ws += w;
		}
	}
	return acc / ws;
}

void fragment() {
	float outside = 1.0 - texture(all_parts, UV).a;
	float b = gblur(body, UV, body_r * k) * mix(body_top_k, 1.0, smoothstep(span.x, span.y, UV.y));
	vec3 e = pod_col * gblur(pods, UV, pod_r * k) * pod_k;
	e += pod2_col * gblur(pods, UV, pod2_r * k) * pod2_k;
	float on_lamp = textureLod(lamp, UV, 0.0).r;      // the lamp as seen: its glow stays off it
	e += lamp_col * gblur(lamp, UV, lamp_r * k) * lamp_k * (1.0 - on_lamp);
	COLOR = vec4(body_col * b * body_k * outside + e * mix(fog_k, 1.0, outside), 1.0);
}
"""


## The painting's soft glows, as light in a thin fog round the car: a blue haze round the hull (mostly
## under it), cyan round the pod lenses and an orange one round the roof lamp. Renders masks of those
## parts as the camera sees them (each part painted white or black by the look id its material carries,
## so hidden pieces like the lamp's sunken base cast no false shadows), blurs them on the GPU and adds
## them over the picture (the SVG will do the same with blurred copies of the outlines).
func _halo(vp: SubViewport, car: Node3D, img: Image) -> Image:
	var h: Dictionary = d.halo
	vp.transparent_bg = true
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.glow_enabled = false
	var all_mask := await _snap(vp)             # alpha = the car's silhouette
	vp.transparent_bg = false
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	var lamp_ids := ["lamp", "lamp_end", "lamp_text"]
	_paint_mask(car, func(id: String) -> bool: return not id in lamp_ids)
	var body_mask := await _snap(vp)
	_paint_mask(car, func(id: String) -> bool: return id in ["pod_glow", "pod_rim"])
	var pod_mask := await _snap(vp)
	_paint_mask(car, func(id: String) -> bool: return id in lamp_ids)
	var lamp_mask := await _snap(vp)
	var cv := SubViewport.new()
	cv.size = vp.size
	cv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(cv)
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.size = Vector2(vp.size)
	cv.add_child(tr)
	var sh := Shader.new(); sh.code = HALO_SHADER
	var m := ShaderMaterial.new(); m.shader = sh
	m.set_shader_parameter("all_parts", ImageTexture.create_from_image(all_mask))
	m.set_shader_parameter("body", _mipmapped(body_mask))
	m.set_shader_parameter("pods", _mipmapped(pod_mask))
	m.set_shader_parameter("lamp", _mipmapped(lamp_mask))
	m.set_shader_parameter("k", _k)
	var used := all_mask.get_used_rect()
	m.set_shader_parameter("span", Vector2(float(used.position.y), float(used.end.y)) / float(vp.size.y))
	for g in ["body", "pod", "pod2", "lamp"]:
		var c := Color(h[g + "_col"])
		m.set_shader_parameter(g + "_col", Vector3(c.r, c.g, c.b))
		m.set_shader_parameter(g + "_k", float(h[g + "_k"]))
		m.set_shader_parameter(g + "_r", float(h[g + "_r"]))
	m.set_shader_parameter("body_top_k", float(h.body_top_k))
	m.set_shader_parameter("fog_k", float(h.get("fog_k", 0.15)))
	var cr := ColorRect.new()
	cr.size = Vector2(vp.size)
	cr.material = m
	cv.add_child(cr)
	return await _snap(cv)


## Paints every piece of the car flat white if its look id passes the test, else flat black (the TAXI
## letters count as "lamp_text"), so a render is a mask of those pieces as the camera sees them.
func _paint_mask(node: Node, keep: Callable) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if not mi.has_meta("look_id"):
				mi.set_meta("look_id", str(mi.material_override.get_meta("id", "")) if mi.material_override else "")
			mi.material_override = _flat(Color.WHITE if keep.call(str(mi.get_meta("look_id"))) else Color.BLACK)
		elif c is Label3D:
			var white: bool = keep.call("lamp_text")
			(c as Label3D).modulate = Color.WHITE if white else Color.BLACK
			(c as Label3D).outline_modulate = (c as Label3D).modulate
		_paint_mask(c, keep)


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	return m


func _snap(v: SubViewport) -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return v.get_texture().get_image()


func _mipmapped(mask: Image) -> ImageTexture:
	var im := mask.duplicate() as Image
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## The pod lens: white-hot in the middle fading to cyan at the rim.
func _lens() -> Material:
	var sh := Shader.new(); sh.code = LENS_SHADER
	var m := ShaderMaterial.new(); m.shader = sh
	m.set_shader_parameter("centre", Color8(225, 255, 255))
	m.set_shader_parameter("edge", Color8(0, 205, 255))
	m.set_shader_parameter("radius", float(d.pod.lens_r))
	# the lens sits at the disc's mid-height, so the disc's underside is at -disc_h / 2 in its own space
	m.set_shader_parameter("core", Vector3(0, -float(d.pod.disc_h) * 0.5 - 0.01, 0))
	m.set_shader_parameter("core_r", 0.22)
	m.set_shader_parameter("energy", 1.25)
	return m


func _mat(id: String) -> Material:
	var m := _mat_for(id)
	m.set_meta("id", id)
	return m


func _mat_for(id: String) -> Material:
	if mode == "game":
		return _game_mat(id)
	if mode == "glb":
		return _glb_mat(id)
	if PASSES.get(mode, 0) > 1 and not NEON.has(id):
		return _flat(Color.BLACK)        # one light of the look shader alone: everything else is black
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if mode == "id":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = IDS[id]
		return m
	var glow := {"line_cyan": [Color8(60, 230, 255), 2.0], "line_pink": [Color8(255, 80, 200), 2.0],
		"light_red": [Color8(255, 30, 60), 1.6], "light_pink": [Color8(255, 70, 200), 1.6],
		"light_core": [Color8(255, 190, 200), 1.4], "pod_rim": [Color8(70, 170, 255), 1.6],
		"arch_rim": [Color8(40, 70, 180), 0.9]}
	if id == "pod_glow":
		return _lens()
	if glow.has(id):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = glow[id][0] * glow[id][1]
		return m
	if NEON.has(id):
		return _neon(NEON[id])
	match id:
		"paint", "underside", "pillar", "roof", "deck":
			m.albedo_color = Color8(22, 20, 46)
			m.metallic = 0.15
			m.roughness = 0.35
			m.metallic_specular = 0.9
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.08
		"gold":
			m.albedo_color = Color8(255, 176, 30)
			m.metallic = 0.4
			m.roughness = 0.35
		"glass":
			m.albedo_color = Color8(70, 40, 150)
			m.metallic = 0.9
			m.roughness = 0.08
			m.emission_enabled = true
			m.emission = Color8(110, 60, 220)
			m.emission_energy_multiplier = 1.0
		"glass_dark":
			m.albedo_color = Color8(30, 20, 66)
			m.metallic = 0.3
			m.roughness = 0.1
			m.emission_enabled = true
			m.emission = Color8(40, 24, 90)
			m.emission_energy_multiplier = 0.6
		"lamp":
			m.albedo_color = Color8(255, 214, 40)
			m.emission_enabled = true
			m.emission = Color8(255, 190, 20)
			m.emission_energy_multiplier = 0.55
		"lamp_end":
			m.albedo_color = Color8(230, 130, 20)
			m.emission_enabled = true
			m.emission = Color8(200, 100, 10)
			m.emission_energy_multiplier = 0.4
		"pod":
			m.albedo_color = Color8(20, 40, 110)
			m.metallic = 0.6
			m.roughness = 0.3
	return m


func _environment(world: Node3D) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_CLEAR_COLOR
	if mode == "preview":
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#000216")
		env.glow_enabled = true
		env.glow_intensity = 0.4
		env.glow_strength = 1.0
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.15
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		for lv in 7:
			env.set_glow_level(lv, [0.0, 1.0, 0.9, 0.35, 0.12, 0.0, 0.0][lv])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(40, 40, 110)
	env.ambient_light_energy = 0.0 if mode == "id" else 1.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)
	if mode == "id":
		return
	# key: violet light from the trail side (front left, above)
	var key := DirectionalLight3D.new()
	key.light_color = Color8(190, 110, 255)
	key.light_energy = 4.0
	key.look_at_from_position(Vector3(-3, 3, -4), Vector3.ZERO)
	world.add_child(key)
	# rim: blue from behind and above (lights the deck, roof edge, tail)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color8(80, 170, 255)
	rim.light_energy = 4.5
	rim.look_at_from_position(Vector3(1, 4, 5), Vector3.ZERO)
	world.add_child(rim)
	# warm lamp glow on the roof
	var warm := OmniLight3D.new()
	warm.light_color = Color8(255, 160, 40)
	warm.light_energy = 6.0
	warm.omni_range = 1.6
	warm.position = Vector3(0, 1.75, -0.1)
	world.add_child(warm)
	# cyan from the pods underneath
	for p in d.pods:
		var o := OmniLight3D.new()
		o.light_color = Color8(40, 200, 255)
		o.light_energy = 5.0
		o.omni_range = 1.4
		o.position = Vector3(p[0], float(p[1]) - 0.3, p[2])
		world.add_child(o)


## Where the logo's camera stands and how it is turned (view in the JSON).
func _view_transform() -> Transform3D:
	var v: Dictionary = d.view
	var t := Vector3(v.target[0], v.target[1], v.target[2])
	var yaw := deg_to_rad(v.yaw_deg); var el := deg_to_rad(v.elev_deg)
	# yaw 0 = looking from +z (the nose); the logo view sits front-left, near side -x
	var dir := Vector3(sin(yaw) * cos(el), sin(el), cos(yaw) * cos(el))
	var eye := t + dir * float(v.dist)
	var b3 := Basis.looking_at(t - eye, Vector3.UP)
	return Transform3D(b3 * Basis(Vector3.BACK, deg_to_rad(v.roll_deg)), eye)


func _camera(world: Node3D, cut := false) -> void:
	var cam := Camera3D.new()
	cam.near = 0.5
	cam.far = 500.0
	world.add_child(cam)
	cam.current = true
	if d.has("view"):
		var v: Dictionary = d.view
		cam.transform = _view_transform()
		# the lens points straight at the car and the picture is shifted so the car lands at centre_px
		# (turning the camera instead stretches the car like the edge of a wide-angle shot)
		var frame := _frame()
		var f := frame.y * 0.5 / tan(deg_to_rad(float(v.fov)) * 0.5)    # focal length in reference px
		var npx := cam.near / f                                          # one reference px on the near plane
		cam.projection = Camera3D.PROJECTION_FRUSTUM
		cam.size = frame.y * npx
		cam.frustum_offset = Vector2(frame.x * 0.5 - float(v.centre_px[0]), float(v.centre_px[1]) - frame.y * 0.5) * npx
		if cut:
			# only the crop rectangle: a smaller window on the same near plane, moved to the crop's centre
			var cc := _crop.get_center()
			cam.size = _crop.size.y * npx
			cam.frustum_offset += Vector2(cc.x - frame.x * 0.5, frame.y * 0.5 - cc.y) * npx
		return
	var c: Dictionary = d.camera
	cam.position = Vector3(c.pos[0], c.pos[1], c.pos[2])
	cam.rotation = Vector3(c.pitch, c.yaw, c.roll)
	cam.fov = c.fov


# ------------------------------------------------------------------ the model as a file

## Saves the taxi as a .glb for Blender and other 3D programs (other logo formats, posters): every part
## a named mesh with a plain PBR stand-in for its look (the neon look itself is this script's shaders),
## TAXI as real letter geometry, and the logo's camera. The camera is aimed at the car's middle: the logo
## frame also shifts the picture so the car lands at view.centre_px, which a .glb camera can't store.
func _export_glb(out: String) -> void:
	SEG /= 2; SECTIONS = SECTIONS / 2 + 1; SUB /= 2      # a quarter of the triangles: ~5 MB instead of 60
	var top := Node3D.new()
	top.name = "skyfare_logo_taxi"
	var car := _build_car()
	car.name = "taxi"
	top.add_child(car)
	if mode == "game":
		_stretch(car)
		_merge_parts(car)
	_glb_names(car, {})
	if d.has("view") and mode != "game":
		var cam := Camera3D.new()
		cam.name = "logo_camera"
		cam.fov = float(d.view.fov)
		cam.near = 0.5
		cam.far = 500.0
		cam.transform = _view_transform()
		top.add_child(cam)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(top, state)
	if err == OK:
		err = doc.write_to_filesystem(state, out)
	print("glb %s: %s" % [out, error_string(err)])
	top.free()


## The game build: the details' many small pieces (each side line alone was 220 bars) become one mesh per
## part: one draw call each instead of hundreds.
func _merge_parts(car: Node3D) -> void:
	var groups := {}
	for c in car.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.has_meta("shaped") or mi.material_override == null:
			continue
		var id := str(mi.material_override.get_meta("id", ""))
		if id == "":
			continue
		if not groups.has(id):
			groups[id] = []
		groups[id].append(mi)
	for id in groups:
		var list: Array = groups[id]
		if list.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi: MeshInstance3D in list:
			for s in mi.mesh.get_surface_count():
				st.append_from(mi.mesh, s, mi.transform)
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = (list[0] as MeshInstance3D).material_override
		out.set_meta("shaped", true)
		for mi: MeshInstance3D in list:
			car.remove_child(mi)
			mi.free()
		car.add_child(out)


## Names every mesh after its part (paint, glass, lamp ... numbered when a part has several pieces) and
## swaps the TAXI labels for TextMesh letters (a .glb can't hold a Label3D).
func _glb_names(node: Node, seen: Dictionary) -> void:
	for c in node.get_children():
		if c is Label3D:
			var lab := c as Label3D
			var tm := TextMesh.new()
			tm.text = lab.text
			tm.font = lab.font
			tm.font_size = lab.font_size
			tm.pixel_size = lab.pixel_size
			tm.depth = 0.002
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color8(40, 18, 6)
			tm.material = lm
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			mi.transform = lab.transform
			mi.name = _glb_name("taxi_letters", seen)
			node.remove_child(lab)
			lab.free()
			node.add_child(mi)
			continue
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var id := str(mi.material_override.get_meta("id", "part")) if mi.material_override else "part"
			mi.name = _glb_name(id, seen)
			if mi.mesh is ArrayMesh:
				var st := SurfaceTool.new()      # shared corners once, not once per triangle
				st.create_from(mi.mesh, 0)
				st.index()
				mi.mesh = st.commit()
		_glb_names(c, seen)


func _glb_name(id: String, seen: Dictionary) -> String:
	seen[id] = int(seen.get(id, 0)) + 1
	return id if seen[id] == 1 else "%s_%d" % [id, seen[id]]


## A part's plain PBR stand-in in the .glb: its main colour, glossy paint and glass, lights as emitters.
func _glb_mat(id: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lit := {"lamp": ["#ffd21e", 2.0], "lamp_end": ["#fbb41c", 1.2], "pod_glow": ["#78e6ff", 3.0],
		"pod_rim": ["#46aaff", 1.6], "line_cyan": ["#3ce6ff", 2.0], "line_pink": ["#ff50c8", 2.0],
		"light_red": ["#ff1e3c", 1.6], "light_pink": ["#ff46c8", 1.6], "light_core": ["#ffbec8", 1.4],
		"arch_rim": ["#2846b4", 0.9]}
	if lit.has(id):
		m.albedo_color = Color(lit[id][0])
		m.emission_enabled = true
		m.emission = Color(lit[id][0])
		m.emission_energy_multiplier = lit[id][1]
		return m
	var glassy := id in ["glass", "glass_dark", "screen"]
	m.albedo_color = Color(NEON[id][1]) if NEON.has(id) else Color8(22, 20, 46)
	m.metallic = 0.6 if id == "gold" else (0.1 if glassy else 0.3)
	m.roughness = 0.05 if glassy else 0.3
	return m


# ------------------------------------------------------------------ the game's taxi: a clean shell
## The game build (mode "game") makes the body and the cabin again from the logo's own stations, as smooth
## surfaces sampled on a parameter grid (along the car x round the section). Every border between parts
## (glass, pillars, checker squares, the opening under the cabin, the wheel arches) is cut where it really
## runs (found by halving along the grid's edges), the normals come from the surface itself, every painted
## panel has a dark lining G_LINING inside, and the cabin is open down into the body, with a floor, seats,
## a dashboard and a partition. Built in the logo's frame (nose +z), the taller body (_stretch_y) included.

const G_LINED := ["paint", "check", "underside", "roof", "pillar"]
const G_LINING := 0.012
const G_SQ := 0.12             # checker squares (owner: 9 on each side, 5 in the top row, 4 in the bottom)
const G_COLS := 9
var G_CHECK_Y := 0.0           # the stripe's foot (final height): set in _game_shell, just under the side line
const G_CHECK_Z := -0.25       # its middle along the car
const SEAT_DROP := 0.1         # the front seats lower (owner 2026-12-22, with the back bench: TaxiInterior.BENCH_DROP)
const G_FLOOR := 0.45          # the cabin floor (height before the stretch)
const G_SEAM := 0.004          # half the width of the door seams
var _gst := {}                 # part -> SurfaceTool
var _probe := OS.get_environment("TAXI_PROBE") != ""
var _gcache := {}              # Vector2(u, v) -> [point, normal] for the current patch
var _gb_tab := PackedFloat32Array()   # body: even steps round the section -> superellipse angle
var _gc_tab := PackedFloat32Array()   # cabin: the same


func _g_st(id: String) -> SurfaceTool:
	if not _gst.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_gst[id] = st
	return _gst[id]


## A point in the logo's frame -> the game's: the nose bulge, then the taller body.
func _g_final(p: Vector3) -> Vector3:
	var q := _bent(p)
	return Vector3(q.x, _stretch_y(q.y), q.z)


## The rounded section (superellipse) by the angle t of a ray from its middle (the logo's cos^(2/e) form
## is flat-footed: its derivative is infinite at the sides' middles, where a grid then bunched).
func _se_pt(w: float, y0: float, y1: float, e: float, taper: float, t: float) -> Vector2:
	var c := (y0 + y1) * 0.5
	var h := (y1 - y0) * 0.5
	var cx := cos(t)
	var sy := sin(t)
	var r := pow(pow(absf(cx) / w, e) + pow(absf(sy) / h, e), -1.0 / e)
	var x := r * cx
	var y := c + r * sy
	x *= 1.0 - taper * clampf((y - y0) / maxf(y1 - y0, 0.001), 0.0, 1.0)
	return Vector2(x, y)


## The ray angle (on the +x side, -PI/2 .. 0) where the section is dy under its middle.
func _se_t_at(w: float, h: float, e: float, dy: float) -> float:
	if dy <= -h:
		return -PI * 0.5
	var lo := -PI * 0.5
	var hi := 0.0
	for i in 40:
		var m := (lo + hi) * 0.5
		if _se_pt(w, -h, h, e, 0.0, m).y < dy:
			lo = m
		else:
			hi = m
	return (lo + hi) * 0.5


## s (0..1, even steps along the curve) -> the superellipse angle t, from t0 to t1.
func _arc_table(w: float, y0: float, y1: float, e: float, taper: float, t0: float, t1: float) -> PackedFloat32Array:
	var nd := 6000
	var cum := PackedFloat32Array([0.0])
	var prev := _se_pt(w, y0, y1, e, taper, t0)
	for i in range(1, nd + 1):
		var p := _se_pt(w, y0, y1, e, taper, lerpf(t0, t1, float(i) / nd))
		cum.append(cum[i - 1] + p.distance_to(prev))
		prev = p
	var out := PackedFloat32Array()
	var j := 0
	for k in 2001:
		var at := cum[nd] * k / 2000.0
		while j < nd - 1 and cum[j + 1] < at:
			j += 1
		var f := clampf((at - cum[j]) / maxf(cum[j + 1] - cum[j], 1e-9), 0.0, 1.0)
		out.append(lerpf(lerpf(t0, t1, float(j) / nd), lerpf(t0, t1, float(j + 1) / nd), f))
	return out


func _tab(tab: PackedFloat32Array, s: float) -> float:
	var f := clampf(s, 0.0, 1.0) * (tab.size() - 1)
	var i := mini(int(f), tab.size() - 2)
	return lerpf(tab[i], tab[i + 1], f - i)


func _tab_inv(tab: PackedFloat32Array, t: float) -> float:
	var lo := 0
	var hi := tab.size() - 1
	if t <= tab[0]:
		return 0.0
	if t >= tab[hi]:
		return 1.0
	while hi - lo > 1:
		var m := (lo + hi) / 2
		if tab[m] < t:
			lo = m
		else:
			hi = m
	return (lo + (t - tab[lo]) / maxf(tab[hi] - tab[lo], 1e-9)) / (tab.size() - 1)


# ---- the body: z along the car, v round the section (0 = the +x side's middle, counter-clockwise)

func _gb(z: float, v: float) -> Vector3:
	var b: Dictionary = d.body
	var q := _se_pt(_interp(b.z, b.half_w, z), _interp(b.z, b.bottom, z), _interp(b.z, b.top, z), 6.5, 0.0, _tab(_gb_tab, v))
	return Vector3(q.x, q.y, z)


## The body's outward normal before the bend and stretch (what the part rules read).
func _gb_n(z: float, v: float) -> Vector3:
	var dz := (_gb(z + 0.002, v) - _gb(z - 0.002, v))
	var dv := (_gb(z, v + 0.001) - _gb(z, v - 0.001))
	var n := dv.cross(dz).normalized()
	var p := _gb(z, v)
	var b: Dictionary = d.body
	var mid := (_interp(b.z, b.bottom, z) + _interp(b.z, b.top, z)) * 0.5
	return n if n.dot(Vector3(p.x, p.y - mid, 0.0)) >= 0.0 else -n


## The cabin's width at its foot: the logo's base_w, narrower where the cabin is low over the body (its two
## ends: there the full width stood out over the body's rounded shoulders as a lip with ears).
func _cab_w(h: float) -> float:
	return float(d.cabin.base_w) * lerpf(0.8, 1.0, smoothstep(0.03, 0.2, h))


## The cabin's half width at height y (before the stretch) at z; -1 = no cabin there.
func _cab_x(y: float, z: float) -> float:
	var cab: Dictionary = d.cabin
	if z <= float(cab.z[0]) or z >= float(cab.z[-1]):
		return -1.0
	var base := _interp(d.body.z, d.body.top, z) - 0.06
	var roof := maxf(_interp(cab.z, cab.roof, z), base + 0.02)
	var h := roof - base
	var vv := absf(y - base) / h
	if vv >= 1.0 or y < base - 0.06:
		return -1.0
	var taper := 1.0 - float(cab.top_w) / float(cab.base_w)
	var y0 := base - h
	var w := _cab_w(h) * (1.0 - taper * clampf((y - y0) / (roof - y0), 0.0, 1.0))
	return w * pow(1.0 - pow(vv, 7.0), 1.0 / 7.0)


## The game car's own doors (d.game_doors: the owner's marks) instead of the logo's.
func _game_doors() -> bool:
	return mode == "game" and d.has("game_doors")


## The B-pillar [z0, z1] (logo frame).
func _bp() -> Array:
	return d.game_doors.b_pillar if _game_doors() else d.cabin.b_pillar


## The window frames beside the doors' outer edges, [[z0, z1], ...] (the game car only).
func _frames() -> Array:
	return d.game_doors.frames if _game_doors() else []


## The rear door's outline in the side view (logo frame, before the stretch): [z front, z back, y sill].
## The front door: from the windscreen's foot to the B-pillar.
func _door_lines() -> Dictionary:
	var cab: Dictionary = d.cabin
	if _game_doors():
		var gd: Dictionary = d.game_doors
		return {"rear": [float(gd.b_pillar[0]), float(gd.rear)], "front": [float(gd.front), float(gd.b_pillar[0])], "sill": 0.445}
	return {"rear": [float(cab.b_pillar[0]), -1.95], "front": [0.45, float(cab.b_pillar[0])], "sill": 0.445}


func _gb_label(z: float, v: float) -> String:
	var c := _gb(z, v)
	var n := _gb_n(z, v)
	var ar: Dictionary = d.arch
	for p in d.pods:
		if signf(c.x) == signf(float(p[0])) and absf(n.x) > 0.25:
			var u := (c.z - float(p[2])) / float(ar.a)
			var w := (c.y - float(ar.y)) / float(ar.b)
			if absf(u) < 1.0 and (w < 0.0 or u * u + w * w < 1.0):
				return ""                  # the wheel arch: a hole in the side, lined by _well()
	if _cab_x(c.y, c.z) > absf(c.x):
		return ""                          # under the cabin: open into the cabin
	if n.y < -0.5:
		return "underside"
	if absf(n.x) > 0.35:
		# door seams on the side (below the belt line: above it the pillars are the seams)
		var dl := _door_lines()
		var top := _interp(d.body.z, d.body.top, c.z)
		if c.y > float(dl.sill) - G_SEAM and c.y < top - 0.02:
			for zz in [dl.rear[0], dl.rear[1], dl.front[0]]:
				if absf(c.z - float(zz)) < G_SEAM:
					return "seam"
		if absf(c.y - float(dl.sill)) < G_SEAM and c.z < float(dl.front[0]) + G_SEAM and c.z > float(dl.rear[1]) - G_SEAM:
			return "seam"
		var yf := _stretch_y(c.y)
		var z0 := G_CHECK_Z - G_COLS * G_SQ * 0.5
		if c.z > z0 and c.z < z0 + G_COLS * G_SQ and yf > G_CHECK_Y and yf < G_CHECK_Y + 2.0 * G_SQ:
			var kx := floori((c.z - z0) / G_SQ)
			var ky := floori((yf - G_CHECK_Y) / G_SQ)
			if (kx + ky) % 2 == 1:
				return "check"
	return "paint"


func _gb_surf(z: float, v: float) -> Array:
	var p := _g_final(_gb(z, v))
	var dz := _g_final(_gb(z + 0.002, v)) - _g_final(_gb(z - 0.002, v))
	var dv := _g_final(_gb(z, v + 0.001)) - _g_final(_gb(z, v - 0.001))
	var n := dv.cross(dz).normalized()
	if n.dot(_gb_n(z, v)) < 0.0:
		n = -n
	return [p, n]


# ---- the cabin: z along the car, v from the +x side's foot over the roof to the -x side's foot

func _gc(z: float, v: float) -> Vector3:
	var cab: Dictionary = d.cabin
	var base := _interp(d.body.z, d.body.top, z) - 0.06
	var roof := maxf(_interp(cab.z, cab.roof, z), base + 0.02)
	var h := roof - base
	var lo := _se_t_at(_cab_w(h), h, 7.0, -0.06)     # where the section is 6 cm under its base
	var s0 := _tab_inv(_gc_tab, lo)
	var s1 := _tab_inv(_gc_tab, PI - lo)
	var taper := 1.0 - float(cab.top_w) / float(cab.base_w)
	var q := _se_pt(_cab_w(h), base - h, roof, 7.0, taper, _tab(_gc_tab, lerpf(s0, s1, v)))
	return Vector3(q.x, q.y, z)


func _gc_n(z: float, v: float) -> Vector3:
	var dz := (_gc(z + 0.002, v) - _gc(z - 0.002, v))
	var dv := (_gc(z, v + 0.001) - _gc(z, v - 0.001))
	var n := dv.cross(dz).normalized()
	var p := _gc(z, v)
	var base := _interp(d.body.z, d.body.top, z) - 0.06
	return n if n.dot(Vector3(p.x, p.y - base, 0.0)) >= 0.0 else -n


func _gc_label(z: float, v: float) -> String:
	var c := _gc(z, v)
	var n := _gc_n(z, v)
	var cab: Dictionary = d.cabin
	var rz: Array = cab.roof_z
	var taper := 1.0 - float(cab.top_w) / float(cab.base_w)
	var base := _interp(d.body.z, d.body.top, c.z) - 0.06
	var roof := maxf(_interp(cab.z, cab.roof, c.z), base + 0.02)
	var y0 := base - (roof - base)
	var t := clampf((c.y - y0) / maxf(roof - y0, 0.001), 0.0, 1.0)
	var edge := absf(c.x) / maxf(_cab_w(roof - base) * (1.0 - taper * t), 0.001)
	var frac := (c.y - base) / maxf(roof - base, 0.001)
	var on_front := (absf(n.x) <= 0.5 and c.z > float(rz[1])) or c.z > _slope_z(c.y, true) - float(cab.a_pillar_w)
	if on_front and c.y < float(cab.cowl_y) + float(cab.cowl_rise) * clampf((c.x + 0.8) / 1.6, 0.0, 1.0):
		# the cowl in front of the windscreen: black like the glass's frame (the logo's rise to one side
		# came from its pose: level here)
		if c.y < float(cab.cowl_y) + float(cab.cowl_rise) * 0.5:
			return "pillar" if edge > float(cab.pillar_edge) else "screen"   # owner: glassy black like the windscreen
	if absf(n.x) <= 0.5:
		if c.z > float(rz[1]):
			return "pillar" if edge > float(cab.pillar_edge) else "screen"
		if c.z < float(rz[0]):
			return "pillar" if edge > float(cab.pillar_edge) - 0.1 else "glass_dark"
		return "roof"
	if frac < 0.1:
		return "paint"
	if frac > 0.86:
		return "pillar"
	var bp := _bp()
	if c.z > float(bp[0]) and c.z < float(bp[1]):
		return "pillar"
	for fr in _frames():   # thin window frames at the doors' outer edges (they split the long side window)
		if c.z > float(fr[0]) and c.z < float(fr[1]):
			return "pillar"
	if c.z > _slope_z(c.y, true) - float(cab.a_pillar_w):
		return "pillar"
	if c.z < _slope_z(c.y, false) + float(cab.c_pillar_w):
		return "pillar"
	return "glass"


func _gc_surf(z: float, v: float) -> Array:
	var p := _g_final(_gc(z, v))
	var dz := _g_final(_gc(z + 0.002, v)) - _g_final(_gc(z - 0.002, v))
	var dv := _g_final(_gc(z, v + 0.001)) - _g_final(_gc(z, v - 0.001))
	var n := dv.cross(dz).normalized()
	if n.dot(_gc_n(z, v)) < 0.0:
		n = -n
	return [p, n]


# ---- the mesher

## A patch of a surface over the grid us x vs: each cell's two triangles, cut along the borders between
## parts. surf(u, v) -> [point, normal] (final), label(u, v) -> part ("" = a hole).
func _g_patch(surf: Callable, label: Callable, us: PackedFloat32Array, vs: PackedFloat32Array) -> void:
	_gcache = {}
	var nv := vs.size()
	var labs := []
	for i in us.size():
		for j in nv:
			labs.append(label.call(us[i], vs[j]))
	for i in us.size() - 1:
		for j in nv - 1:
			var a := Vector2(us[i], vs[j])
			var b := Vector2(us[i + 1], vs[j])
			var c := Vector2(us[i + 1], vs[j + 1])
			var e := Vector2(us[i], vs[j + 1])
			var la: String = labs[i * nv + j]
			var lb: String = labs[(i + 1) * nv + j]
			var lc: String = labs[(i + 1) * nv + j + 1]
			var le: String = labs[i * nv + j + 1]
			_g_tri([a, b, c], [la, lb, lc], surf, label, 0)
			_g_tri([a, c, e], [la, lc, le], surf, label, 0)


func _g_tri(p: Array, ids: Array, surf: Callable, label: Callable, depth: int) -> void:
	var same: bool = ids[0] == ids[1] and ids[1] == ids[2]
	if same and depth == 0:
		# three corners on a square's borders all read "outside" while the square fills the triangle: ask the middle
		var cm: Vector2 = ((p[0] as Vector2) + p[1] + p[2]) / 3.0
		same = label.call(cm.x, cm.y) == ids[0]
	if not same:
		# a corner on a border (the grid has lines on the squares' and seams' edges) belongs to the part on
		# this triangle's side of it: read each corner a hair towards the middle (else a square lost a corner)
		var mid: Vector2 = ((p[0] as Vector2) + p[1] + p[2]) / 3.0
		ids = []
		for k in 3:
			var q: Vector2 = (p[k] as Vector2).lerp(mid, 0.003)
			ids.append(label.call(q.x, q.y))
	if depth == 0 and not (ids[0] == ids[1] and ids[1] == ids[2]):
		# a mixed triangle: halve it first, so a border that enters and leaves through one edge (or two
		# parts that touch at a corner, the checker's) is caught
		var m01: Vector2 = (p[0] as Vector2).lerp(p[1], 0.5)
		var m12: Vector2 = (p[1] as Vector2).lerp(p[2], 0.5)
		var m20: Vector2 = (p[2] as Vector2).lerp(p[0], 0.5)
		for tri in [[p[0], m01, m20], [m01, p[1], m12], [m20, m12, p[2]], [m01, m12, m20]]:
			_g_tri(tri, [label.call(tri[0].x, tri[0].y), label.call(tri[1].x, tri[1].y), label.call(tri[2].x, tri[2].y)], surf, label, 1)
		return
	if (ids[0] == ids[1] and ids[1] == ids[2]) or depth > 3:
		var id: String = ids[0]
		if not (ids[0] == ids[1] and ids[1] == ids[2]):
			id = label.call(((p[0] as Vector2) + p[1] + p[2]).x / 3.0, ((p[0] as Vector2) + p[1] + p[2]).y / 3.0)
		if id != "":
			_g_emit(id, p, surf)
		return
	var a: String = ids[0]
	var inside := []
	var rest := []
	var rest_ids := []
	var centre: Vector2 = ((p[0] as Vector2) + p[1] + p[2]) / 3.0
	for k in 3:
		var j := (k + 1) % 3
		if ids[k] == a:
			inside.append(p[k])
		else:
			rest.append(p[k])
			rest_ids.append(ids[k])
		if (ids[k] == a) != (ids[j] == a):
			var lo := 0.0
			var hi := 1.0
			for it in 16:
				var m := (lo + hi) * 0.5
				# read a hair inside the triangle too: an edge that lies on a border (a grid line on a
				# square's edge) has no side of its own
				var pm: Vector2 = (p[k] as Vector2).lerp(p[j], m).lerp(centre, 0.003)
				if (label.call(pm.x, pm.y) == a) == (ids[k] == a):
					lo = m
				else:
					hi = m
			var px: Vector2 = (p[k] as Vector2).lerp(p[j], (lo + hi) * 0.5)
			inside.append(px)
			rest.append(px)
			rest_ids.append("?")
	if a != "":
		for i in range(1, inside.size() - 1):
			_g_emit(a, [inside[0], inside[i], inside[i + 1]], surf)
	for i in range(1, rest.size() - 1):
		var tri := [rest[0], rest[i], rest[i + 1]]
		var tid := []
		for q: Vector2 in tri:
			tid.append(label.call(q.x, q.y))
		_g_tri(tri, tid, surf, label, depth + 1)


func _g_eval(surf: Callable, q: Vector2) -> Array:
	if not _gcache.has(q):
		_gcache[q] = surf.call(q.x, q.y)
	return _gcache[q]


func _g_emit(id: String, uv: Array, surf: Callable) -> void:
	var pts := []
	var nrm := []
	for q: Vector2 in uv:
		var r := _g_eval(surf, q)
		pts.append(r[0])
		nrm.append(r[1])
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var p2: Vector3 = pts[2]
	if (p1 - p0).cross(p2 - p0).length() < 1e-11:
		return
	var nsum: Vector3 = nrm[0] + nrm[1] + nrm[2]
	var order := [0, 1, 2] if (p0 - p2).cross(p0 - p1).dot(nsum) >= 0.0 else [0, 2, 1]
	if _probe and (id == "check" or id == "paint"):
		var cen := (p0 + p1 + p2) / 3.0
		if cen.x > 0.5 and cen.z > -0.575 and cen.z < -0.545 and cen.y > 0.66 and cen.y < 0.72:
			print("[tri] %s %s / %s / %s" % [id, Vector2(p0.z, p0.y), Vector2(p1.z, p1.y), Vector2(p2.z, p2.y)])
	var st := _g_st(id)
	for k in order:
		st.set_normal(nrm[k])
		st.add_vertex(pts[k])
	# the lining only where it can be seen from inside: above the floor (and never under the car)
	if (id in G_LINED or id == "seam") and id != "underside" and (p0.y + p1.y + p2.y) / 3.0 > _stretch_y(G_FLOOR) - 0.03:
		var ln := _g_st("lining")
		for k in [order[0], order[2], order[1]]:
			ln.set_normal(-(nrm[k] as Vector3))
			ln.add_vertex((pts[k] as Vector3) - (nrm[k] as Vector3) * G_LINING)


## Grid steps from a to b about `step` apart, finer (`fine`) within `near` of either end, plus every
## value of `keep` inside (borders that should lie on a grid line).
func _g_steps(a: float, b: float, step: float, fine: float, near: float, keep: Array) -> PackedFloat32Array:
	var vals := [a]
	var x := a
	while x < b:
		var s := fine if (x - a < near or b - x < near) else step
		x = minf(x + s, b)
		vals.append(x)
	# a kept value replaces the regular steps right next to it (merged the other way, the border fell
	# between grid lines again)
	var keeps := []
	for k in keep:
		if float(k) > a + 1e-4 and float(k) < b - 1e-4:
			keeps.append(float(k))
	var kept := []
	for v in vals:       # regular steps right next to a kept value go (the kept values all stay)
		var clear := true
		for kv: float in keeps:
			var near_s := fine if (kv - a < near or b - kv < near) else step
			if absf(float(v) - kv) < near_s * 0.35 and float(v) != a and float(v) != b:
				clear = false
		if clear:
			kept.append(v)
	vals = kept + keeps
	vals.sort()
	var out := PackedFloat32Array()
	for v in vals:
		if out.is_empty() or float(v) - out[out.size() - 1] > 0.0005:
			out.append(float(v))
	return out


func _game_shell(car: Node3D) -> void:
	var b: Dictionary = d.body
	var cab: Dictionary = d.cabin
	_gb_tab = _arc_table(0.93, 0.14, 0.75, 6.5, 0.0, 0.0, TAU)
	G_CHECK_Y = _stretch_y(_side_line_y(0.0)) - 0.011 - 0.012 - 2.0 * G_SQ    # 12 mm under the line's bar
	print("[game] stripe from y %.3f, side line at %.3f, door sill at %.4f" % [G_CHECK_Y, _stretch_y(_side_line_y(0.0)), _stretch_y(0.445)])
	var taper := 1.0 - float(cab.top_w) / float(cab.base_w)
	_gc_tab = _arc_table(float(cab.base_w), 0.69 - 0.71, 1.4, 7.0, taper, -PI * 0.5, PI * 1.5)
	# body grid: lines on the checker squares' edges and the door seams
	var keep_z := []
	var z0c := G_CHECK_Z - G_COLS * G_SQ * 0.5
	for k in G_COLS + 1:
		keep_z.append(z0c + k * G_SQ)
	var dl := _door_lines()
	for zz in [dl.rear[0], dl.rear[1], dl.front[0]]:
		keep_z.append(float(zz) - G_SEAM)
		keep_z.append(float(zz))
		keep_z.append(float(zz) + G_SEAM)
	var zs := _g_steps(float(b.z[0]), float(b.z[-1]), 0.04, 0.01, 0.3, keep_z)
	var keep_v := []
	for row in 3:   # the rows' edges on both sides, where the body is straight along the car (z -1.2 .. 1.4)
		var yu := _unstretch(G_CHECK_Y + row * G_SQ)
		for side in [0.0, 0.5]:
			keep_v.append(_v_at_y(yu, side))
	for yy in [float(dl.sill) - G_SEAM, float(dl.sill), float(dl.sill) + G_SEAM]:
		for side in [0.0, 0.5]:
			keep_v.append(_v_at_y(yy, side))
	var vs := _g_steps(0.0, 1.0, 1.0 / 115.0, 1.0 / 115.0, 0.0, keep_v)
	if OS.get_environment("TAXI_PROBE") != "":
		for v in vs:
			var pp := _gb(0.0, v)
			if pp.x > 0.0 and _stretch_y(pp.y) > 0.40 and _stretch_y(pp.y) < 0.50:
				print("[probe] v %.5f y %.4f" % [v, _stretch_y(pp.y)])
		for z in zs:
			if z > -0.8 and z < -0.3:
				print("[probe] z %.5f" % z)
		print("[probe] keep_v ", keep_v)
	_g_patch(_gb_surf, _gb_label, zs, vs)
	# the nose and tail faces
	for end in [0, 1]:
		var ze := float(b.z[0]) if end == 0 else float(b.z[-1])
		var mid := (_interp(b.z, b.bottom, ze) + _interp(b.z, b.top, ze)) * 0.5
		var cap := func(r: float, v: float) -> Array:
			var rim := _gb(ze, v)
			var p := Vector3(rim.x * r, mid + (rim.y - mid) * r, ze)
			var p1 := Vector3(rim.x * (r + 0.01), mid + (rim.y - mid) * (r + 0.01), ze)
			var pv := _gb(ze, v + 0.002)
			var p2 := Vector3(pv.x * r, mid + (pv.y - mid) * r, ze)
			var n := (_g_final(p1) - _g_final(p)).cross(_g_final(p2) - _g_final(p)).normalized()
			if n.z * (1.0 if end == 1 else -1.0) < 0.0:
				n = -n
			if n.length() < 0.5:
				n = Vector3(0, 0, 1.0 if end == 1 else -1.0)
			return [_g_final(p), n]
		_g_patch(cap, func(_r: float, _v: float) -> String: return "paint",
			_g_steps(0.0, 1.0, 0.1, 0.1, 0.0, []), vs)
	# cabin grid: lines on the roof panel's ends and the B-pillar
	var bp := _bp()
	var cab_keep := [cab.roof_z[0], cab.roof_z[1], bp[0], bp[1], (float(bp[0]) + float(bp[1])) * 0.5]
	for fr in _frames():
		cab_keep.append_array([fr[0], fr[1]])
	var czs := _g_steps(float(cab.z[0]), float(cab.z[-1]), 0.025, 0.012, 0.2, cab_keep)
	_g_patch(_gc_surf, _gc_label, czs, _g_steps(0.0, 1.0, 1.0 / 120.0, 1.0 / 120.0, 0.0, []))
	for id in _gst:
		var st: SurfaceTool = _gst[id]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mat(id)
		mi.set_meta("shaped", true)
		car.add_child(mi)
	_gst = {}
	_game_interior(car)


## Height before the stretch for a final height.
func _unstretch(yf: float) -> float:
	var lo := -1.0
	var hi := 3.0
	for i in 40:
		var m := (lo + hi) * 0.5
		if _stretch_y(m) < yf:
			lo = m
		else:
			hi = m
	return (lo + hi) * 0.5


## The body grid's v where the straight middle section is at height y on the +x side (side 0) or the -x
## side (side 0.5).
func _v_at_y(y: float, side: float) -> float:
	var lo := side - 0.24
	var hi := side + 0.24
	var up := side < 0.25      # +x side: v grows upwards; -x side: downwards
	for i in 40:
		var m := (lo + hi) * 0.5
		var ym := _gb(0.0, fposmod(m, 1.0)).y
		if (ym < y) == up:
			lo = m
		else:
			hi = m
	return fposmod((lo + hi) * 0.5, 1.0)


# ---- inside

const G_OWN_CAB := false


func _game_interior(car: Node3D) -> void:
	var b: Dictionary = d.body
	var yf := _stretch_y(G_FLOOR)
	# the floor: follows the body's sides 2 cm in, from behind the rear bench to the dashboard
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var za := -2.15
	var zb := 1.35
	for i in 40:
		var z0 := lerpf(za, zb, i / 40.0)
		var z1 := lerpf(za, zb, (i + 1) / 40.0)
		var w0 := _side_x(z0, G_FLOOR) - 0.02
		var w1 := _side_x(z1, G_FLOOR) - 0.02
		for v in [Vector3(-w0, yf, z0), Vector3(w1, yf, z1), Vector3(w0, yf, z0),
				Vector3(-w0, yf, z0), Vector3(-w1, yf, z1), Vector3(w1, yf, z1)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var fl := MeshInstance3D.new()
	fl.mesh = st.commit()
	fl.material_override = _mat("floor")
	car.add_child(fl)
	# the rear bench: cushion and backrest, leaning back (only for studio photos: in the game the back cab,
	# bench and partition are TaxiInterior's, fitted to the passengers' poses)
	if G_OWN_CAB:
		_g_rbox(car, "seat", Vector3(0, yf + 0.2, -1.12), Vector3(1.5, 0.2, 0.52), 0.0)
		_g_rbox(car, "seat", Vector3(0, yf + 0.5, -1.42), Vector3(1.3, 0.52, 0.15), -0.3)
	# the front seats (the driver on the -x side, as the mirror shows him)
	for sx in [-1.0, 1.0]:   # (SEAT_DROP lower: with the back bench, car.gd DRIVER_SEAT)
		_g_rbox(car, "seat", Vector3(sx * 0.42, yf + 0.25 - SEAT_DROP, -0.2), Vector3(0.52, 0.16, 0.5), 0.0)
		_g_rbox(car, "seat", Vector3(sx * 0.42, yf + 0.62 - SEAT_DROP, -0.49), Vector3(0.5, 0.6, 0.13), -0.2)
		_g_rbox(car, "seat", Vector3(sx * 0.42, yf + 1.0 - SEAT_DROP, -0.57), Vector3(0.3, 0.18, 0.1), -0.2)
	# the dashboard under the windscreen
	_g_rbox(car, "trim", Vector3(0, 0.98, 0.7), Vector3(1.5, 0.18, 0.42), 0.0)
	for mi in car.get_children():
		mi.set_meta("shaped", true)
	if not G_OWN_CAB:
		return
	# the partition behind the front seats, cut to the cabin's section
	var zp := float(_bp()[0]) * 0.5 + float(_bp()[1]) * 0.5
	var outline := []
	var top := _interp(b.z, b.top, zp)
	var ny := 40
	for i in ny + 1:
		var y := lerpf(G_FLOOR, 1.5, float(i) / ny)
		var w := _cab_x(y, zp) if y > top - 0.04 else _side_x(zp, y)
		if w < 0.03:
			break
		outline.append(Vector2(w - 0.03, y))
	for k in [["trim", -1.0, top + 0.02], ["partition", top + 0.02, 9.0]]:
		var ps := SurfaceTool.new()
		ps.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in outline.size() - 1:
			var a: Vector2 = outline[i]
			var c: Vector2 = outline[i + 1]
			if a.y < float(k[1]) or c.y > float(k[2]) + 0.001:
				continue
			for side in [-0.015, 0.015]:
				var q := [Vector3(-a.x, a.y, zp + side), Vector3(a.x, a.y, zp + side), Vector3(c.x, c.y, zp + side),
					Vector3(-a.x, a.y, zp + side), Vector3(c.x, c.y, zp + side), Vector3(-c.x, c.y, zp + side)]
				if side < 0.0:
					q = [q[0], q[2], q[1], q[3], q[5], q[4]]
				for v: Vector3 in q:
					ps.set_normal(Vector3(0, 0, signf(side)))
					ps.add_vertex(Vector3(v.x, _stretch_y(v.y), v.z))
		var pm := MeshInstance3D.new()
		pm.mesh = ps.commit()
		pm.material_override = _mat(str(k[0]))
		car.add_child(pm)
	for mi in car.get_children():
		mi.set_meta("shaped", true)


## A box with round edges (a superquadric), size full, tipped about x by `tilt` (radians; - = top back).
func _g_rbox(car: Node3D, id: String, pos: Vector3, size: Vector3, tilt: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 28
	var nv := 14
	var e := 0.25      # 2 / exponent 8: flat faces, round edges
	var pt := func(u: float, v: float) -> Vector3:
		var cu := cos(u)
		var su := sin(u)
		var cv := cos(v)
		var sv := sin(v)
		return Vector3(size.x * 0.5 * signf(cv * cu) * pow(absf(cv), e) * pow(absf(cu), e),
			size.y * 0.5 * signf(sv) * pow(absf(sv), e),
			size.z * 0.5 * signf(cv * su) * pow(absf(cv), e) * pow(absf(su), e))
	for i in nu:
		for j in nv:
			var u0 := TAU * i / nu
			var u1 := TAU * (i + 1) / nu
			var v0 := -PI * 0.5 + PI * j / nv
			var v1 := -PI * 0.5 + PI * (j + 1) / nv
			for q in [[u0, v0], [u1, v1], [u1, v0], [u0, v0], [u0, v1], [u1, v1]]:
				st.add_vertex(pt.call(q[0], q[1]))
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(id)
	mi.position = pos
	mi.rotation.x = tilt
	car.add_child(mi)


## The hover pads, as the owner set them in tools/tune_pad.gd (2026-12-22; its Copy line):
## pad | ring #46f2ff 1.55 | dome #00bdc1 #00bdc1 #ffffff spread 0.45 soft 0.60 glow 1.65 #62dcdf | disc #14286a 0.00
const PAD := {"ring": "46f2ff", "ring_glow": 5.0, "dome": "00bdc1", "dome_mid": "00bdc1", "dome_hot": "ffffff",
	"spread": 0.45, "soft": 0.6, "dome_glow": 5.0, "dome_light": "62dcdf"}   # (glows 5.0: as bright as the other cars' pads, Models.hover_pad; owner)
const TUNE_PAD := preload("res://tools/tune_pad.gd")


## A glow (emission) colour as it must be written so the game reads back the colour meant: the .glb round trip
## brightens emission colours twice by the sRGB curve (#46f2ff came back #c5fcff, white in the game), so they go
## in darkened twice. (Only the pads use it: the other lights were set by eye in the game, with the shift.)
static func _glb_glow(c: Color) -> Color:
	return c.srgb_to_linear().srgb_to_linear()## The game's own materials (the .glb keeps them: the game uses the model as it is).
func _game_mat(id: String) -> Material:
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_BACK
	match id:
		"underside":   # the car's belly: dark gray, near black (owner)
			m.albedo_color = Color(0.06, 0.06, 0.065)
			m.metallic = 0.3
			m.roughness = 0.5
		"paint", "roof":
			m.albedo_color = Color(1.0, 0.76, 0.1)
			m.metallic = 0.2
			m.roughness = 0.3
			m.clearcoat_enabled = true
			m.clearcoat = 0.8
			m.clearcoat_roughness = 0.1
		"check":
			m.albedo_color = Color(0.04, 0.04, 0.05)
			m.metallic = 0.2
			m.roughness = 0.3
			m.clearcoat_enabled = true
			m.clearcoat = 0.8
			m.clearcoat_roughness = 0.1
		"seam":
			m.albedo_color = Color(0.12, 0.08, 0.01)
			m.roughness = 0.8
		"pillar":
			m.albedo_color = Color(0.015, 0.015, 0.02)
			m.metallic = 0.0
			m.roughness = 0.3
		"glass", "screen", "glass_dark":
			m.albedo_color = Color(0.0, 0.0, 0.0, 0.95)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.metallic = 0.5
			m.roughness = 0.05
		"partition":
			# the glass behind the front seats: dull, and drawn before the windows (a glossy one, sorted after
			# them, showed through the side glass as a bright strip)
			m.albedo_color = Color(0.0, 0.0, 0.0, 0.6)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 1.0
			m.render_priority = -1
		"lining":
			m.albedo_color = Color(0.045, 0.045, 0.05)
			m.roughness = 0.9
		"floor", "seat", "trim":
			m.albedo_color = {"floor": Color(0.035, 0.035, 0.04), "seat": Color(0.2, 0.2, 0.21), "trim": Color(0.05, 0.05, 0.055)}[id]
			m.roughness = {"floor": 0.9, "seat": 0.55, "trim": 0.6}[id]
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"lamp", "lamp_end":
			# the roof sign (owner: yellower and 20 % dimmer than the logo's)
			var lc := Color("#ffe414") if id == "lamp" else Color("#ffc81c")
			m.albedo_color = lc
			m.emission_enabled = true
			m.emission = lc
			m.emission_energy_multiplier = 1.6 if id == "lamp" else 0.96
		"pod_rim", "pod_glow":
			# the ring round each pad and the glowing dome under it (a gradient along the sphere's v: the colour at
			# its rim, white-hot at the foot): the owner's pick in tools/tune_pad.gd, PAD
			if id == "pod_rim":
				m.albedo_color = Color(PAD.ring)
				m.emission_enabled = true
				m.emission = _glb_glow(Color(PAD.ring))
				m.emission_energy_multiplier = PAD.ring_glow
			else:
				var tex := GradientTexture2D.new()
				tex.gradient = TUNE_PAD.gradient(PAD)
				tex.width = 4
				tex.height = 256
				tex.fill_to = Vector2(0, 1)
				m.albedo_texture = tex
				m.emission_enabled = true
				m.emission = _glb_glow(Color(PAD.dome_light))
				m.emission_texture = tex
				m.emission_energy_multiplier = PAD.dome_glow
		"head", "tail", "signal":
			var col: Color = {"head": Color(1.0, 0.95, 0.85), "tail": Color(0.75, 0.0, 0.0), "signal": Color(1.0, 0.32, 0.0)}[id]
			m.albedo_color = col
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = {"head": 2.0, "tail": 0.25, "signal": 1.0}[id]
		_:
			return _glb_mat(id)
	return m
