extends SceneTree
## Turns what build.py and paint.py made into the meshes the scenes load, with their materials and their versions for a distance.
## Run by make.py: Godot --headless --path . -s res://tools/models/units/to_game.gd -- NAME...

const FROM := "res://tools/models/units/out/"
const SHEETS := "res://assets/models/units/"
const INTO := "res://assets/models/"


func _init() -> void:
	for file in OS.get_cmdline_user_args():
		_unit(file)
	quit()


func _unit(file: String) -> void:
	var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FROM + file + ".json"))
	var data := FileAccess.get_file_as_bytes(FROM + file + ".bin")
	for group: String in about.groups:
		var importer := ImporterMesh.new()
		var report := []
		for surface: String in about.groups[group]:
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			var uvs := PackedVector2Array()
			var lods: Dictionary = {}
			var every := PackedInt32Array()
			var nearest := PackedInt32Array()
			for level: Dictionary in about.groups[group][surface].levels:
				var at := int(level.at)
				var count := int(level.vertices)
				var numbers := data.slice(at, at + count * 32).to_float32_array()
				var indices := data.slice(at + count * 32, at + count * 32 + int(level.triangles) * 12).to_int32_array()
				var base := points.size()
				for i in count:
					var n := i * 8
					points.append(Vector3(numbers[n], numbers[n + 1], numbers[n + 2]))
					normals.append(Vector3(numbers[n + 3], numbers[n + 4], numbers[n + 5]))
					uvs.append(Vector2(numbers[n + 6], numbers[n + 7]))
				for i in indices.size():
					indices[i] += base
				every.append_array(indices)
				if nearest.is_empty():
					nearest = indices
				else:
					lods[float(about.lods[int(level.level)])] = indices
				report.append(indices.size() / 3)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_INDEX] = every
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			tool.generate_tangents()
			arrays = tool.commit_to_arrays()
			assert(arrays[Mesh.ARRAY_VERTEX].size() == points.size())
			arrays[Mesh.ARRAY_INDEX] = nearest
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, _glass() if surface == "glass" else _paint(file), surface)
		var mesh := importer.get_mesh()
		var title := file if group == "body" else file + "_" + group
		print("SAVED ", title, " ", report, " triangles ", mesh.get_aabb(), " ", error_string(ResourceSaver.save(mesh, INTO + title + ".res", ResourceSaver.FLAG_COMPRESS)))


func _paint(file: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(SHEETS + file + "_color.webp")
	material.normal_enabled = true
	material.normal_texture = load(SHEETS + file + "_normal.webp")
	material.ao_enabled = true
	material.ao_texture = load(SHEETS + file + "_orm.webp")
	material.ao_light_affect = 0.3 # the sun does not get into the corners either
	material.roughness_texture = material.ao_texture
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic = 1.0
	material.metallic_texture = material.ao_texture
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func _glass() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.10, 0.12, 0.12, 0.42)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.metallic = 0.3
	material.roughness = 0.05
	return material
