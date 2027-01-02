class_name FortunForest
extends Forest
## The woods of FortunLand: each row's are planted once and shown at every copy of the row that comes into sight.

## Drawn in squares this wide, which go into a row a whole number of times. A multiple of the cell.
const SQUARE := 1536.0
const SQUARES := Vector2i(13, 5)
## Trees are drawn this far away, and their shadows, in metres. Further off the ground's colour stands in for them.
const SEEN := 9000.0
const SHADOWS_SEEN := 2500.0
## Woods reach higher here than in Forest: what grows at a height is what grows there at this share of it.
const LOWER := 0.62
const HIGHEST := 1200.0


func plant(terrain: Terrain) -> void:
	var land := terrain as FortunLand
	var rows := int(FortunLand.PERIOD.y / Terrain.CELL_SIZE)
	var planted: Array[Dictionary] = []
	planted.resize(rows * FortunLand.ROWS)
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: planted[i] = _plant_cells(land, i / rows, i % rows), planted.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for part in planted:
		for key: Vector3i in part:
			if not _trees.has(key):
				_trees[key] = PackedFloat32Array()
			_trees[key].append_array(part[key])
			count += part[key].size() / 12
	_show_pictures(SHADOWS_SEEN)


## The trees of one line of cells in a row, by Vector3i(kind, square along, square across all rows), measured from their square's corner.
func _plant_cells(land: FortunLand, row: int, line: int) -> Dictionary:
	var planted := {}
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector3i(Terrain.SEED, row, line))
	var size := Terrain.CELL_SIZE
	var corner := Vector2(FortunLand.START.x, FortunLand.START.y + row * FortunLand.PERIOD.y)
	for column in int(FortunLand.PERIOD.x / size):
		for i in TRIED:
			var x := (column + random.randf()) * size
			var z := (line + random.randf()) * size
			var wood := land.wood_at(corner.x + x, corner.y + z)
			if random.randf() > wood:
				continue
			var y := land.height_at(corner.x + x, corner.y + z)
			if y < 2.0:
				continue
			var square := Vector2i(int(x / SQUARE), int(z / SQUARE))
			var key := Vector3i(_kind(random.randf(), y * LOWER, wood), square.x, square.y + row * SQUARES.y)
			var grown := random.randf_range(0.6, 1.15) * lerpf(1.0, 0.6, smoothstep(200.0, HIGHEST, y))
			var turned := Vector2.from_angle(random.randf() * TAU) * grown
			if not planted.has(key):
				planted[key] = PackedFloat32Array()
			planted[key].append_array(PackedFloat32Array([turned.x, 0.0, turned.y, x - square.x * SQUARE, 0.0, grown, 0.0, y,
					-turned.y, 0.0, turned.x, z - square.y * SQUARE]))
	return planted


func _show(trees: MultiMesh, around: AABB, look: ShaderMaterial, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	var square := Vector2i(Vector2(around.get_center().x, around.get_center().z) / CHUNK) # Forest takes our keys for places on its own map
	var row := square.y / SQUARES.y
	var seen := SHADOWS_SEEN if shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY else SEEN
	var box := AABB(Vector3.ZERO, Vector3(SQUARE, HIGHEST + TALLEST, SQUARE)).grow(TALLEST)
	for corner in FortunLand.copies(row, seen):
		var place := Vector3(FortunLand.START.x, 0.0, FortunLand.START.y) + corner + Vector3(square.x, 0.0, square.y % SQUARES.y) * SQUARE
		if not FortunLand.is_in_reach(place + Vector3(1.0, 0.0, 1.0) * SQUARE * 0.5, SQUARE, seen):
			continue
		var node := MultiMeshInstance3D.new()
		node.multimesh = trees
		node.custom_aabb = box
		node.material_override = look
		node.cast_shadow = shadow
		node.position = place
		node.visibility_range_end = seen + SQUARE
		add_child(node)
