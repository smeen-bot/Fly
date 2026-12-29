extends GdUnitTestSuite
## Where trees grow (src/world/trees/forest.gd), and that all are drawn as flat pictures.

static var _terrain: Terrain
static var _forest: Forest


func before() -> void:
	_terrain = Terrain.new()
	_terrain.generate()
	_forest = Forest.new()
	_forest.plant(_terrain)


func after() -> void:
	_forest.free()
	_terrain.free()


## The feet of the trees in one chunk.
func _feet(chunk: PackedFloat32Array) -> PackedVector3Array:
	var feet := PackedVector3Array()
	for i in range(0, chunk.size(), 12):
		feet.append(Vector3(chunk[i + 3], chunk[i + 7], chunk[i + 11]))
	return feet


func test_trees_stand_on_dry_ground_below_the_treeline_and_out_of_the_way() -> void:
	assert_int(_forest.count).is_greater(100000)
	var floating := 0
	var in_the_way := 0
	var out_of_chunk := 0
	for key: Vector3i in _forest._trees:
		var chunk := Rect2(Vector2(key.y, key.z) * Forest.CHUNK, Vector2.ONE * Forest.CHUNK).grow(0.01)
		for foot in _feet(_forest._trees[key]):
			floating += int(absf(foot.y - _terrain.height_at(foot.x, foot.z)) > 0.1 or foot.y < Forest.SHORE or foot.y > Forest.TREELINE)
			in_the_way += int(Forest.is_open(foot.x, foot.z))
			out_of_chunk += int(not chunk.has_point(Vector2(foot.x, foot.z)))
	assert_int(floating).is_equal(0)
	assert_int(in_the_way).is_equal(0)
	assert_int(out_of_chunk).is_equal(0)


func test_the_same_trees_grow_every_time() -> void:
	var again: Forest = auto_free(Forest.new())
	again.plant(_terrain)
	assert_int(again.count).is_equal(_forest.count)
	assert_bool(again._trees == _forest._trees).is_true()


func test_no_tree_stands_among_the_ground_targets_or_in_the_way_of_the_column() -> void:
	var places: Array[Vector2] = []
	var group: Node = auto_free(load("res://src/game/ground_targets.tscn").instantiate())
	for target: Node3D in group.get_children():
		places.append(Vector2(target.position.x, target.position.z))
	for aside: float in [-33.0, 33.0]: # the outermost lanes
		for stop in CoastRoad.lane(0.0, CoastRoad.length(), aside):
			assert_bool(CoastRoad.is_near(stop)).is_true()
			places.append(stop)
	var near := 0
	for chunk: PackedFloat32Array in _forest._trees.values():
		for foot in _feet(chunk):
			for place in places:
				near += int(absf(place.x - foot.x) < 12.0 and absf(place.y - foot.z) < 12.0)
	assert_int(near).is_equal(0)


func test_every_tree_is_a_flat_picture_wherever_the_camera_is() -> void:
	var drawn := 0
	for node: MultiMeshInstance3D in _forest.get_children():
		assert_object(node.multimesh.mesh).is_instanceof(QuadMesh)
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: # the others are only shadows
			drawn += node.multimesh.instance_count
	assert_int(drawn).is_equal(_forest.count)


## Pictures taken from a wrong side lean, and trees change shape as the camera passes them.
func test_a_tree_stands_upright_in_the_middle_of_all_its_pictures() -> void:
	var picture: TreePicture = load(Forest.MODELS + "spruce_slim_picture.res")
	var atlas := picture.albedo.get_image()
	atlas.clear_mipmaps()
	atlas.decompress()
	var cell := atlas.get_width() / TreePicture.GRID
	for view in TreePicture.GRID * TreePicture.GRID:
		var corner := Vector2i(view % TreePicture.GRID, view / TreePicture.GRID) * cell
		for half in 2: # of the tree: a leaning one is to one side at the top and to the other below
			var across := 0.0
			var covered := 0
			for y in range(half * cell / 2, (half + 1) * cell / 2, 3):
				for x in range(0, cell, 3):
					if atlas.get_pixel(corner.x + x, corner.y + y).a > 0.5:
						across += x + 0.5
						covered += 1
			assert_float(across / covered / cell).override_failure_message("view %d leans" % view).is_equal_approx(0.5, 0.03)
