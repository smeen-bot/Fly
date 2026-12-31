extends SceneTree
## Packs what tools/maps/fortun.py prepared into assets/maps/fortun.res.
## Run: Godot --headless --path . -s res://tools/maps/build_fortun.gd -- FOLDER


func _init() -> void:
	var folder := OS.get_cmdline_user_args()[0] + "/"
	var all := FortunRows.new()
	for row in range(1, FortunLand.ROWS + 1):
		var land := RealLand.new()
		land.heights = _picture(folder + "heights_%d.raw" % row, Image.FORMAT_RF)
		land.ground = _picture(folder + "ground_%d.raw" % row, Image.FORMAT_RGBA8)
		land.woods = _picture(folder + "woods_%d.raw" % row, Image.FORMAT_L8)
		land.buildings = FileAccess.get_file_as_bytes(folder + "buildings_%d.raw" % row).to_float32_array()
		all.rows.append(land)
		all.rivers.append(FileAccess.get_file_as_bytes(folder + "rivers_%d.raw" % row).to_vector4_array())
		all.roads.append(FileAccess.get_file_as_bytes(folder + "road_%d.raw" % row).to_vector2_array())
	var strip := FileAccess.get_file_as_bytes(folder + "strip.raw").to_float32_array()
	all.strip = Vector4(strip[0], strip[1], strip[2], strip[3])
	print(error_string(ResourceSaver.save(all, FortunLand.ROWS_FILE, ResourceSaver.FLAG_COMPRESS)))
	quit()


func _picture(path: String, format: Image.Format) -> Image:
	return Image.create_from_data(FortunLand.POINTS.x, FortunLand.POINTS.y, false, format, FileAccess.get_file_as_bytes(path))
