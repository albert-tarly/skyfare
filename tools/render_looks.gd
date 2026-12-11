extends SceneTree
## Renders a passport photo of every look (Models.PEOPLE model x skin tone x hair colour) into
## export/looks/<model>_s<skin>_h<hair>.png for the passenger look picker (tools/make_look_picker.py).
## Needs a window (not --headless):
##   & $g --path . --script res://tools/render_looks.gd

const OUT := "res://export/looks"

var _portrait: Portrait
var _todo: Array[Vector3i] = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_portrait = Portrait.new()
	root.add_child(_portrait)
	for m in Models.PEOPLE.size():
		for s in Models.SKINS.size():
			for h in Models.HAIRS.size():
				_todo.append(Vector3i(m, s, h))
	_next()


func _next() -> void:
	if _todo.is_empty():
		print("[looks] done")
		quit()
		return
	var v: Vector3i = _todo.pop_front()
	var look := Models.make_look(v.x, v.y, v.z)
	_portrait.snap(look, func(tex: Texture2D) -> void:
		var img := tex.get_image()
		img.save_png(ProjectSettings.globalize_path("%s/%d_s%d_h%d.png" % [OUT, v.x, v.y, v.z]))
		_next.call_deferred())
