extends SceneTree
## Packs what tools/maps/stavanger.py prepared into assets/maps/stavanger.res.
## Run: Godot --headless --path . -s res://tools/maps/build.gd -- FOLDER


func _init() -> void:
	var folder := OS.get_cmdline_user_args()[0] + "/"
	var land := RealLand.new()
	land.heights = _picture(folder + "heights.raw", Image.FORMAT_RF)
	land.ground = _picture(folder + "ground.raw", Image.FORMAT_RGBA8)
	land.woods = _picture(folder + "woods.raw", Image.FORMAT_L8)
	land.buildings = FileAccess.get_file_as_bytes(folder + "buildings.raw").to_float32_array()
	DirAccess.make_dir_recursive_absolute("res://assets/maps")
	print(error_string(ResourceSaver.save(land, Terrain.LAND, ResourceSaver.FLAG_COMPRESS)))
	quit()


func _picture(path: String, format: Image.Format) -> Image:
	return Image.create_from_data(Terrain.FINE_WIDTH, Terrain.FINE_WIDTH, false, format, FileAccess.get_file_as_bytes(path))
