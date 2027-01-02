extends GdUnitTestSuite
## Grass, heather and boulders around the camera (src/world/ground_cover.gd), and the marks on the ground that keep them out of the way.


func _layer(across: int, square: float) -> GroundCover.Layer:
	var layer := GroundCover.Layer.new()
	layer.across = across
	layer.square = square
	return layer


func test_squares_surround_the_camera_without_gap_or_overlap() -> void:
	var layer := _layer(6, 24.0)
	for eye: Vector3 in [Vector3.ZERO, Vector3(1234.5, 80.0, -9876.5), Vector3(-7.0, 2.0, 12.0)]:
		var places := {}
		for i in layer.across * layer.across:
			var place := layer.place(i % layer.across, i / layer.across, eye)
			places[Vector2i(roundi(place.x / layer.square), roundi(place.z / layer.square))] = true
			assert_float(absf(place.x + layer.square * 0.5 - eye.x)).is_less_equal(layer.across * layer.square * 0.5 + 0.01)
			assert_float(absf(place.z + layer.square * 0.5 - eye.z)).is_less_equal(layer.across * layer.square * 0.5 + 0.01)
		assert_int(places.size()).is_equal(layer.across * layer.across)


func test_patterns_fit_into_the_jumps_of_fortun_valley() -> void:
	for size: float in [GroundCover.GRASS_SPACING, GroundCover.HEATHER_SPACING, GroundCover.BOULDER_SPACING, 1536.0]:
		for jump: float in [FortunLand.PERIOD.x, FortunLand.PERIOD.y]:
			assert_float(fposmod(jump, size)).is_equal(0.0)


func test_buildings_are_cleared_but_lakes_stay_lakes() -> void:
	var terrain: Terrain = auto_free(Terrain.new())
	var ground := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	ground.fill(Color(0.4, 0.5, 0.3, 0.5))
	ground.set_pixel(2, 2, Color(0.1, 0.2, 0.3, 0.2))
	var buildings := PackedFloat32Array()
	buildings.resize(City.STRIDE * 2)
	buildings[0] = 10.0
	buildings[1] = 20.0
	buildings[City.STRIDE] = 20.0
	buildings[City.STRIDE + 1] = 20.0
	terrain._clear_buildings(ground, buildings, Vector2.ZERO, 10.0)
	assert_float(ground.get_pixel(1, 2).a).is_equal_approx(Terrain.CLEARED, 0.01)
	assert_float(ground.get_pixel(2, 2).a).is_equal_approx(0.2, 0.01)
	assert_float(ground.get_pixel(0, 0).a).is_equal_approx(0.5, 0.01)


func test_nothing_grows_on_a_road_nor_past_the_edge_of_the_picture() -> void:
	var terrain: Terrain = auto_free(Terrain.new())
	var grid := FortunLand.GRID # the finest there is
	var ground := Image.create_empty(9, 9, false, Image.FORMAT_RGBA8)
	ground.fill(Color(0.4, 0.5, 0.3, 0.5))
	terrain._clear_road(ground, Road.along(PackedVector2Array([Vector2(0.0, 48.0), Vector2(200.0, 48.0)])), Vector2.ZERO, grid)
	for column in 9:
		for aside: float in [-Road.ACROSS[-1], 0.0, Road.ACROSS[-1]]:
			assert_float(ground.get_pixel(column, roundi((48.0 + aside) / grid)).a).is_equal_approx(Terrain.ROAD, 0.01)
		assert_float(ground.get_pixel(column, 1).a).is_equal_approx(0.5, 0.01)
