extends GdUnitTestSuite
## The real land around Stavanger (src/world/terrain.gd): its shape, Sola's two runways, and what stands on it.

const F16 := preload("res://src/aircraft/f16am.tscn")
const STEP := 1.0 / 60.0
## The middle of the fjord on the map.
const LYSEFJORD := Vector2(16800.0, -4600.0)

static var _terrain: Terrain


func before() -> void:
	_terrain = Terrain.new()
	_terrain.generate()


func after() -> void:
	_terrain.free()


func test_lysefjord_is_water_between_high_walls_and_the_edge_of_the_map_is_sea() -> void:
	assert_float(_terrain.height_at(LYSEFJORD.x, LYSEFJORD.y)).is_equal(0.0)
	var highest := 0.0
	for x in range(-2000, 2001, 50):
		highest = maxf(highest, _terrain.height_at(LYSEFJORD.x + x, LYSEFJORD.y - 1500.0))
	assert_float(highest).is_greater(300.0)
	for along in range(-20000, 20001, 500):
		assert_float(_terrain.height_at(-Terrain.HALF_SIZE + 1.0, along)).is_equal(0.0)
		assert_float(_terrain.height_at(Terrain.HALF_SIZE - 20.0, along)).is_equal(0.0)


func test_both_runways_lie_level_just_above_the_ground_with_clear_approaches() -> void:
	assert_int(Airbase.strips().size()).is_equal(2)
	for strip in Airbase.strips():
		var runway := strip.paved[0]
		for z in range(int(runway.position.y) + 1, int(runway.end.y), 50):
			for x: float in [runway.position.x + 0.5, 0.0, runway.end.x - 0.5]:
				var at := strip.frame() * Vector3(x, 0.0, z)
				assert_float(Airbase.pavement_at(at)).is_equal(strip.middle.y)
				assert_float(_terrain.height_at(at.x, at.z)).is_equal_approx(strip.middle.y - Airbase.KERB, 0.01)
		for end: float in [-1.0, 1.0]:
			for out in range(0, 3001, 100):
				var at := strip.frame() * Vector3(0.0, 0.0, end * (runway.end.y + out))
				assert_float(_terrain.height_at(at.x, at.z)).is_less(strip.middle.y + 1.0 + out * tan(deg_to_rad(2.0)))


func test_takes_off_from_runway_10_towards_the_east() -> void:
	var plane: Aircraft = auto_free(F16.instantiate())
	plane.terrain = _terrain
	plane.park(Airbase.runway_start())
	add_child(plane)
	plane.set_physics_process(false)
	var start := plane.model.position
	var ahead := -Airbase.frame().basis.z
	for i in roundi(30.0 / STEP):
		var model := plane.model
		model.throttle = FlightModel.MAX_THROTTLE
		var aim := (ahead + Vector3.UP * (tan(deg_to_rad(10.0)) if model.velocity.length() > 75.0 else 0.0)).normalized()
		plane.stick = Instructor.taxi(model, aim) if model.on_wheels() else Instructor.steer(model, aim, true)
		plane._physics_process(STEP)
	assert_bool(plane.alive).is_true()
	assert_float(plane.model.position.y).is_greater(150.0)
	assert_float(plane.model.position.x - start.x).is_greater(2000.0)


func test_the_city_stands_on_dry_ground_clear_of_the_airport_the_targets_and_the_column() -> void:
	var city: City = auto_free(City.new())
	city.raise(_terrain, _terrain._land.buildings)
	assert_int(city.count).is_greater(100000)
	var targets: Array[Vector2] = []
	var group: Node = auto_free(load("res://src/game/ground_targets.tscn").instantiate())
	for target: Node3D in group.get_children():
		targets.append(Vector2(target.position.x, target.position.z))
		assert_float(_terrain.height_at(target.position.x, target.position.z)).is_greater(10.0)
	assert_int(targets.size()).is_equal(16)
	var in_the_open := 0
	var in_the_way := 0
	for node: MultiMeshInstance3D in city.get_children():
		var numbers := node.multimesh.buffer
		for i in range(0, numbers.size(), 16):
			var at := Vector2(numbers[i + 3], numbers[i + 11])
			in_the_open += int(Forest.is_open(at.x, at.y))
			in_the_way += int(targets.any(func(target: Vector2) -> bool: return at.distance_to(target) < 60.0))
	assert_int(in_the_open).is_equal(0)
	assert_int(in_the_way).is_equal(0)


func test_crashes_happen_where_the_ground_is_drawn() -> void:
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	var ground: Terrain3D = sortie.get_node("Terrain/Ground")
	var worst := 0.0
	# Compared at the map's points, as Terrain3D's own figure between them is not what it draws.
	for column in range(10, Terrain.FINE_WIDTH - 10, 57):
		for row in range(10, Terrain.FINE_WIDTH - 10, 57):
			var at := Vector3(column - Terrain.FINER / 2, 0.0, row - Terrain.FINER / 2) * Terrain.SPACING - Vector3(1.0, 0.0, 1.0) * Terrain.HALF_SIZE
			var drawn := ground.data.get_height(at + Vector3(0.1, 0.0, 0.1)) # just inside the square that starts there
			worst = maxf(worst, absf(_terrain._fine[row * Terrain.FINE_WIDTH + column] - drawn))
	assert_float(worst).is_less(0.01)


func test_there_is_only_sea_beyond_the_map() -> void:
	for at: Vector2 in [Vector2(Terrain.HALF_SIZE, 0.0), Vector2(0.0, -Terrain.HALF_SIZE), Vector2(50000.0, 50000.0)]:
		assert_float(_terrain.height_at(at.x, at.y)).is_equal(0.0)
