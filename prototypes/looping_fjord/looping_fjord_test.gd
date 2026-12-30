extends GdUnitTestSuite
## The looping fjord's land and its jump. Run it with -a res://prototypes/looping_fjord

const FjordLand := preload("res://prototypes/looping_fjord/fjord_land.gd")
const LoopingFjord := preload("res://prototypes/looping_fjord/looping_fjord.gd")
const ROW_WAY := Vector3(0.0, 0.0, FjordLand.PERIOD.y)
const END_WAY := Vector3(FjordLand.PERIOD.x, 0.0, 0.0)

static var _land: FjordLand


func before() -> void:
	_land = FjordLand.new()
	_land.generate()


func after() -> void:
	_land.free()


func test_shared_stretch_is_identical_at_both_ends_of_both_rows() -> void:
	var worst := 0.0
	var highest := 0.0
	# Steps that also fall between the grid's points.
	for x in range(0, int(FjordLand.SHARED) + 1, 21):
		for z in range(0, int(FjordLand.PERIOD.y), 21):
			var at := Vector3(FjordLand.START.x + x, 0.0, FjordLand.START.y + z)
			var height := _land.height_at(at.x, at.z)
			highest = maxf(highest, height)
			for other: Vector3 in [at + ROW_WAY, at + END_WAY, at + ROW_WAY + END_WAY]:
				worst = maxf(worst, absf(_land.height_at(other.x, other.z) - height))
	assert_float(worst).is_equal(0.0)
	assert_float(highest).is_between(500.0, Terrain.PEAK)


func test_the_middles_of_the_rows_differ() -> void:
	var differing := 0
	for x in range(3000, 7000, 100):
		for z in range(500, 4600, 100):
			var at := Vector3(FjordLand.START.x + x, 0.0, FjordLand.START.y + z)
			differing += int(absf(_land.height_at(at.x, at.z) - _land.height_at(at.x, at.z + ROW_WAY.z)) > 20.0)
	assert_int(differing).is_greater(40 * 41 / 4)


func test_all_drawn_land_looks_the_same_from_both_sides_of_a_jump() -> void:
	var worst := 0.0
	for z: float in [-2560.0, 2560.0]:
		var before := Vector3(FjordLand.START.x + FjordLand.PERIOD.x + FjordLand.JUMP_AT, 0.0, z)
		var after := before + FjordLand.jump_from(before)
		assert_vector(after).is_not_equal(before)
		for x in range(-20000, 20001, 307):
			for across in range(-20000, 20001, 307):
				worst = maxf(worst, absf(_land.height_at(before.x + x, before.z + across) - _land.height_at(after.x + x, after.z + across)))
	assert_float(worst).is_equal(0.0)


func test_from_low_level_at_the_jump_nothing_but_the_shared_stretch_is_in_sight() -> void:
	var nearest_end := INF
	var seen := 0
	for height: float in [20.0, 150.0, 300.0]:
		for aside in range(-170, 171, 5):
			var z := FjordLand.PERIOD.y * 0.5 + aside
			var eye := Vector2(FjordLand.jump_line(z), z)
			if _land.height_at(eye.x, eye.y) > height - 10.0:
				continue
			seen += 1
			for degrees in range(0, 360, 2):
				var way := Vector2.from_angle(deg_to_rad(degrees))
				var at := eye
				while _land.height_at(at.x, at.y) < height and at.distance_to(eye) < 6000.0:
					at += way * 16.0
				nearest_end = minf(nearest_end, FjordLand.JUMP_AT - absf(at.x - FjordLand.START.x - FjordLand.JUMP_AT))
	assert_int(seen).is_greater(20)
	assert_float(nearest_end).is_greater(0.0)


func test_there_and_back_returns_the_jet_to_the_same_position() -> void:
	var test: LoopingFjord = auto_free(load("res://prototypes/looping_fjord/looping_fjord.tscn").instantiate())
	add_child(test)
	var model := test.player.model
	for z: float in [-2560.0, 2560.0]:
		var there := Vector3(FjordLand.START.x + FjordLand.PERIOD.x + FjordLand.JUMP_AT + 1.5, 321.0, z)
		model.position = there
		model.throttle = 0.7
		var basis_before := model.basis
		var velocity := model.velocity
		var jumps := test.jumps
		test._physics_process(0.0)
		assert_int(test.jumps).is_equal(jumps + 1)
		assert_vector(model.position).is_equal(there + Vector3(-FjordLand.PERIOD.x, 0.0, FjordLand.PERIOD.y * -signf(z)))
		assert_vector(test.player.position).is_equal(model.position)
		test._physics_process(0.0) # does not jump again by itself
		assert_int(test.jumps).is_equal(jumps + 1)
		model.position.x -= 3.0 # back over the line
		test._physics_process(0.0)
		assert_int(test.jumps).is_equal(jumps + 2)
		assert_vector(model.position).is_equal(there - Vector3(3.0, 0.0, 0.0))
		assert_vector(model.velocity).is_equal(velocity)
		assert_bool(model.basis == basis_before).is_true()
		assert_float(model.throttle).is_equal(0.7)
	assert_vector(test.shift).is_equal(Vector3.ZERO)


func test_flying_into_a_wall_is_a_crash() -> void:
	var test: LoopingFjord = auto_free(load("res://prototypes/looping_fjord/looping_fjord.tscn").instantiate())
	add_child(test)
	test.player.model.position = Vector3(0.0, 200.0, 0.0) # between the rows, inside the mountain
	test.player._physics_process(1.0 / 60.0)
	assert_bool(test.player.alive).is_false()
