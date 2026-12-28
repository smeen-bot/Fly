extends GdUnitTestSuite
## Where trees grow (src/world/trees/forest.gd), and that only the ones by the camera are drawn as meshes.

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


## The feet of the trees in one patch.
func _feet(patch: PackedFloat32Array) -> PackedVector3Array:
	var feet := PackedVector3Array()
	for i in range(0, patch.size(), 12):
		feet.append(Vector3(patch[i + 3], patch[i + 7], patch[i + 11]))
	return feet


func test_trees_stand_on_dry_ground_below_the_treeline_and_out_of_the_way() -> void:
	assert_int(_forest.count).is_greater(100000)
	var floating := 0
	var in_the_way := 0
	var out_of_patch := 0
	for key: Vector3i in _forest._trees:
		var patch := Rect2(Vector2(key.y, key.z) * Forest.PATCH, Vector2.ONE * Forest.PATCH).grow(0.01)
		for foot in _feet(_forest._trees[key]):
			floating += int(absf(foot.y - _terrain.height_at(foot.x, foot.z)) > 0.1 or foot.y < Forest.SHORE or foot.y > Forest.TREELINE)
			in_the_way += int(Forest.is_open(foot.x, foot.z))
			out_of_patch += int(not patch.has_point(Vector2(foot.x, foot.z)))
	assert_int(floating).is_equal(0)
	assert_int(in_the_way).is_equal(0)
	assert_int(out_of_patch).is_equal(0)


func test_the_same_seed_grows_the_same_trees() -> void:
	var again: Forest = auto_free(Forest.new())
	again.plant(_terrain)
	assert_int(again.count).is_equal(_forest.count)
	assert_bool(again._trees == _forest._trees).is_true()


func test_every_ground_target_and_the_convoy_have_open_ground_around_them() -> void:
	var places: Array[Vector2] = []
	var group: Node = auto_free(load("res://src/game/ground_targets.tscn").instantiate())
	for target: Node3D in group.get_children():
		places.append(Vector2(target.position.x, target.position.z))
	for i in HoldTheLine.ROUTE.size() - 1:
		for step in 11:
			places.append(HoldTheLine.ROUTE[i].lerp(HoldTheLine.ROUTE[i + 1], step / 10.0))
	for place in places:
		for way in 8:
			var beside := place + Vector2.from_angle(way * TAU / 8.0) * 90.0
			var open := Forest.is_open(beside.x, beside.y) or _terrain.height_at(beside.x, beside.y) < Forest.SHORE
			assert_bool(open).override_failure_message("trees can grow at %s" % beside).is_true()


func test_only_trees_near_the_camera_are_meshes() -> void:
	var forest: Forest = auto_free(Forest.new())
	add_child(forest)
	forest.plant(_terrain)
	var key: Vector3i = forest._trees.keys()[forest._trees.size() / 2]
	var foot := _feet(forest._trees[key])[0]
	var camera: Camera3D = auto_free(Camera3D.new())
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.make_current()
	camera.position = foot + Vector3.UP * 10.0
	forest._process(0.0)
	assert_bool(forest._near.has(key)).is_true()
	var here := Vector2(floorf(foot.x / Forest.PATCH), floorf(foot.z / Forest.PATCH))
	for shown: Vector3i in forest._trees:
		var away := (Vector2(shown.y, shown.z) - here).abs()
		var gap := (away - Vector2.ONE).max(Vector2.ZERO).length() * Forest.PATCH
		assert_bool(forest._near.has(shown)).is_equal(gap <= Forest.FADE.y)
		if forest._near.has(shown):
			var casts: bool = forest._near[shown].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			assert_bool(casts).is_equal(maxf(away.x, away.y) <= 1.0)
	camera.position.y = Forest.TREELINE + Forest.FADE.y + 1.0
	forest._process(0.0)
	assert_dict(forest._near).is_empty()


## Pictures taken from a wrong side lean, and trees change shape as they turn into them.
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
