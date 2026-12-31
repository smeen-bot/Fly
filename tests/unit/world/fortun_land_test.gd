extends GdUnitTestSuite
## Unit tests for the looping valley's land (src/world/fortun_land.gd): copies, jumps, the road and the highway strip.

const ROW_WAY := Vector3(0.0, 0.0, FortunLand.PERIOD.y)
const END_WAY := Vector3(FortunLand.PERIOD.x, 0.0, 0.0)

static var _land: FortunLand


func before() -> void:
	_land = FortunLand.new()
	_land.generate()


func after() -> void:
	_land.free()


## A point on the jump at the far end of a row, or at its start, this far aside of the fjord's middle.
func _at_jump(row: int, far_end: bool, aside := 0.0, height := 0.0) -> Vector3:
	var z := FortunLand.START.y + row * FortunLand.PERIOD.y + (FortunLand.LEG[0].y + FortunLand.LEG[1].y) * 0.5 + aside
	return Vector3(FortunLand.jump_line(z) + (FortunLand.PERIOD.x if far_end else 0.0), height, z)


func test_shared_stretch_is_identical_at_both_ends_of_every_row() -> void:
	var worst := 0.0
	var highest := 0.0
	# Steps that also fall between the grid's points.
	for x in range(0, int(FortunLand.SHARED) + 1, 31):
		for z in range(0, int(FortunLand.PERIOD.y), 37):
			var at := Vector3(FortunLand.START.x + x, 0.0, FortunLand.START.y + z)
			var height := _land.height_at(at.x, at.z)
			highest = maxf(highest, height)
			for row in FortunLand.ROWS:
				for end: Vector3 in [Vector3.ZERO, END_WAY]:
					var other := at + ROW_WAY * row + end
					worst = maxf(worst, absf(_land.height_at(other.x, other.z) - height))
	assert_float(worst).is_equal(0.0)
	assert_float(highest).is_between(1000.0, _land.peak)


func test_the_middles_of_all_rows_differ() -> void:
	for first in FortunLand.ROWS:
		for second in range(first + 1, FortunLand.ROWS):
			var differing := 0
			for x in range(5000, 17000, 300):
				for z in range(1500, 6200, 235):
					var at := Vector3(FortunLand.START.x + x, 0.0, FortunLand.START.y + z)
					differing += int(absf(_land.height_at(at.x, at.z + first * ROW_WAY.z) - _land.height_at(at.x, at.z + second * ROW_WAY.z)) > 40.0)
			assert_int(differing).is_greater(40 * 20 / 2)


func test_the_land_has_no_steps_where_copies_meet() -> void:
	var steepest := {true: 0.0, false: 0.0}
	for row in FortunLand.ROWS:
		for i in FortunLand.POINTS.x:
			for at_seam: bool in [true, false]:
				var z := FortunLand.START.y + row * FortunLand.PERIOD.y + (0.0 if at_seam else 240.0)
				var x := FortunLand.START.x + i * FortunLand.GRID
				steepest[at_seam] = maxf(steepest[at_seam], absf(_land.height_at(x, z) - _land.height_at(x, z - FortunLand.GRID)))
		for j in FortunLand.POINTS.y:
			var z := FortunLand.START.y + row * FortunLand.PERIOD.y + j * FortunLand.GRID
			for x: float in [FortunLand.START.x + FortunLand.PERIOD.x, FortunLand.START.x + FortunLand.SHARED]:
				steepest[true] = maxf(steepest[true], absf(_land.height_at(x, z) - _land.height_at(x - FortunLand.GRID, z)))
	prints("Steepest step at a seam and beside it:", steepest)
	assert_float(steepest[true]).is_less(45.0)


func test_every_jump_goes_to_the_next_row_and_back() -> void:
	for row in FortunLand.ROWS:
		var before := _at_jump(row, true, 30.0, 200.0) + Vector3.RIGHT
		assert_int(FortunLand.row_at(before)).is_equal((row + 1) % FortunLand.ROWS)
		var after := before + FortunLand.jump_from(before)
		assert_vector(after).is_equal_approx(_at_jump((row + 1) % FortunLand.ROWS, false, 30.0, 200.0) + Vector3.RIGHT, Vector3.ONE * 0.01)
		assert_vector(FortunLand.jump_from(after)).is_equal(Vector3.ZERO)
		var back := after - Vector3.RIGHT * 2.0
		assert_vector(back + FortunLand.jump_from(back)).is_equal_approx(before - Vector3.RIGHT * 2.0, Vector3.ONE * 0.01)


func test_all_drawn_land_looks_the_same_from_both_sides_of_every_jump() -> void:
	var places: Array[Vector3] = []
	for row in FortunLand.ROWS:
		places.append(_at_jump(row, true) + Vector3.RIGHT)
		places.append(_at_jump(row, false) - Vector3.RIGHT)
	places.append(Vector3(0.0, 0.0, FortunLand.START.y - 1.0)) # over the mountains past the outer rows
	places.append(Vector3(0.0, 0.0, FortunLand.START.y + FortunLand.ROWS * FortunLand.PERIOD.y + 1.0))
	for before in places:
		var by := FortunLand.jump_from(before)
		assert_vector(by).is_not_equal(Vector3.ZERO)
		var worst := 0.0
		for x in range(-25000, 25001, 971):
			for z in range(-25000, 25001, 971):
				worst = maxf(worst, absf(_land.height_at(before.x + x, before.z + z) - _land.height_at(before.x + by.x + x, before.z + by.z + z)))
		assert_float(worst).is_equal(0.0)


func test_the_drawn_land_reaches_well_past_every_place_the_player_can_be() -> void:
	var drawn := Rect2(FortunLand.CORNER, Vector2(FortunLand.REGIONS * Terrain.REGION) * FortunLand.GRID)
	assert_bool(drawn.encloses(Rect2(FortunLand.START, Vector2(FortunLand.PERIOD.x + FortunLand.SHARED, FortunLand.ROWS * FortunLand.PERIOD.y)).grow(25000.0))).is_true()


func test_from_low_level_at_the_jump_nothing_but_the_shared_stretch_is_in_sight() -> void:
	var nearest_end := INF
	var seen := 0
	for height: float in [20.0, 50.0]: # from higher up the next bend shows, which is the same land on both sides of a jump
		for aside in range(-240, 241, 10):
			var eye := _at_jump(0, false, aside)
			if _land.height_at(eye.x, eye.z) > height - 10.0:
				continue
			seen += 1
			for degrees in range(0, 360, 2):
				var way := Vector3(cos(deg_to_rad(degrees)), 0.0, sin(deg_to_rad(degrees)))
				var at := eye
				while _land.height_at(at.x, at.z) < height and at.distance_to(eye) < 6000.0:
					at += way * 20.0
				nearest_end = minf(nearest_end, minf(at.x - FortunLand.START.x, FortunLand.START.x + FortunLand.SHARED - at.x))
	assert_int(seen).is_greater(20)
	prints("Metres of shared stretch left beyond what is in sight:", nearest_end)
	assert_float(nearest_end).is_greater(0.0)


func test_road_matches_across_the_shared_stretch_and_stays_dry() -> void:
	var first := _land.road(0)
	var shared := 0
	while first[shared].x < FortunLand.START.x + FortunLand.SHARED:
		shared += 1
	assert_int(shared).is_greater(200)
	for row in FortunLand.ROWS:
		var road := _land.road(row)
		var down := Vector2(0.0, row * FortunLand.PERIOD.y)
		var end := road.size() - 1
		while road[end].x > FortunLand.START.x + FortunLand.PERIOD.x + 5.0:
			end -= 1
		var worst := 0.0
		for i in shared:
			worst = maxf(worst, road[i].distance_to(first[i] + down))
			# The end of this row is the start of the next.
			var there := first[i] + down + Vector2(FortunLand.PERIOD.x, 0.0)
			var nearest := INF
			for j in range(maxi(end - 5 + i, 0), mini(end + 6 + i, road.size())):
				nearest = minf(nearest, road[j].distance_to(there))
			worst = maxf(worst, nearest)
		assert_float(worst).is_less(0.01)
		var lowest := INF
		var steepest := 0.0
		var longest := 0.0
		for i in road.size() - 1:
			var height := _land.height_at(road[i].x, road[i].y)
			lowest = minf(lowest, height)
			longest = maxf(longest, road[i].distance_to(road[i + 1]))
			steepest = maxf(steepest, absf(_land.height_at(road[i + 1].x, road[i + 1].y) - height) / road[i].distance_to(road[i + 1]))
		prints("Road of row", row + 1, "lowest", lowest, "steepest", steepest)
		assert_float(lowest).is_greater(1.0)
		assert_float(longest).is_less(25.0)
		assert_float(steepest).is_less(0.25)


func test_nearest_copy_is_the_same_land_and_never_far() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 4
	for i in 200:
		var place := Vector3(random.randf_range(-11000.0, 11000.0), 0.0, random.randf_range(-9000.0, 21000.0))
		var player := Vector3(random.randf_range(-11000.0, 11000.0), 500.0, random.randf_range(-9000.0, 21000.0))
		var by := FortunLand.to_nearest(place, player)
		assert_float(_land.height_at(place.x + by.x, place.z + by.z)).is_equal_approx(_land.height_at(place.x, place.z), 0.02)
		assert_float(Vector2(place.x + by.x - player.x, place.z + by.z - player.z).length()).is_less(17000.0)
		# Any other copy is at least 10 km off, so a vehicle never changes copy close by.
		for along in range(-1, 2):
			for across in range(-1, 2):
				var other := Vector3(along * FortunLand.PERIOD.x, 0.0, (across * FortunLand.ROWS - along) * FortunLand.PERIOD.y)
				if not other.is_equal_approx(by):
					assert_float(Vector2(place.x + other.x - player.x, place.z + other.z - player.z).length()).is_greater(10000.0)


func test_strip_is_level_and_the_only_pavement() -> void:
	var strip := _land.strip()
	for z in range(-749, 750, 25):
		for x: float in [-9.0, 0.0, 9.0, 40.0]:
			var at := strip.frame() * Vector3(x, 0.0, z)
			assert_float(_land.height_at(at.x, at.z)).is_between(strip.middle.y - 0.3, strip.middle.y - 0.05)
			assert_bool(is_equal_approx(_land.pavement_at(at), strip.middle.y)).is_equal(x < 10.0)
	assert_float(_land.pavement_at(Airbase.middle())).is_equal(-INF)
