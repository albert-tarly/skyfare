extends SceneTree
## Renders SVG files the way Godot's importer does (ThorVG) to raw pixels, for tools/logo_taxi_trace.py:
##   godot --headless --path . --script res://tools/svg_raster.gd -- <scale> <in.svg> <out.rgba> [<in.svg> <out.rgba> ...]
## .rgba = width and height (uint32 LE), then RGBA8 rows.

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var sc := float(a[0])
	for i in range(1, a.size() - 1, 2):
		var img := Image.new()
		var err := img.load_svg_from_string(FileAccess.get_file_as_string(a[i]), sc)
		if err != OK:
			push_error("cannot render %s" % a[i])
			continue
		img.convert(Image.FORMAT_RGBA8)
		var f := FileAccess.open(a[i + 1], FileAccess.WRITE)
		f.store_32(img.get_width())
		f.store_32(img.get_height())
		f.store_buffer(img.get_data())
		f.close()
	quit()
