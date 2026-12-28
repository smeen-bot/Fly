extends GdUnitTestSuite
## The shape of the land (src/world/terrain.gd), and that crashes happen where the ground is drawn.


func test_no_peak_is_a_needle() -> void:
	var terrain: Terrain = auto_free(Terrain.new())
	terrain.generate()
	var width := Terrain.CELLS + 1
	var highest := 0.0
	var sharpest := 0.0
	for row in range(1, Terrain.CELLS):
		for column in range(1, Terrain.CELLS):
			var around := 0.0
			for z in [-1, 0, 1]:
				for x in [-1, 0, 1]:
					around += terrain._heights[(row + z) * width + column + x] / 8.0
			var height := terrain._heights[row * width + column]
			highest = maxf(highest, height)
			sharpest = maxf(sharpest, height - (around - height / 8.0))
	assert_float(sharpest).is_less(Terrain.POINTED + 1.1)
	assert_float(highest).is_greater(1000.0) # still mountains


func test_crashes_happen_where_the_ground_is_drawn() -> void:
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	var terrain: Terrain = sortie.get_node("Terrain")
	var ground: Terrain3D = terrain.get_node("Ground")
	var worst := 0.0
	for x in range(-20400, 20400, 407):
		for z in range(-20400, 20400, 409):
			var drawn := ground.data.get_surface_height(Vector3(x, 0.0, z))
			worst = maxf(worst, absf(terrain.height_at(x, z) - maxf(drawn, 0.0)))
	assert_float(worst).is_less(1.0)


func test_there_is_only_sea_beyond_the_map() -> void:
	var terrain: Terrain = auto_free(Terrain.new())
	terrain.generate()
	for at: Vector2 in [Vector2(Terrain.HALF_SIZE, 0.0), Vector2(0.0, -Terrain.HALF_SIZE), Vector2(50000.0, 50000.0)]:
		assert_float(terrain.height_at(at.x, at.y)).is_equal(0.0)
