extends GdUnitTestSuite
## Unit tests for the roads and what stands beside them and on the airbase (src/world/road.gd, roadside.gd, clutter.gd).

static var _land: FortunLand


func before() -> void:
	_land = FortunLand.new()
	_land.generate()


func after() -> void:
	_land.free()


func _points(row: int) -> PackedVector3Array:
	return Road.along(_land.road(row), 12)


func test_points_follow_the_line_in_even_steps() -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(50.0, 0.0), Vector2(50.0, 30.0)])
	var points := Road.along(line)
	assert_float(points[-1].z).is_equal_approx(80.0, 0.01)
	for i in points.size() - 1:
		assert_float(points[i + 1].z - points[i].z).is_between(3.0, Road.STEP * 1.02)


func test_road_lies_on_the_ground_and_leaves_out_what_is_taken() -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(1000.0, 0.0)])
	var nodes := Road.meshes(Road.along(line), func(x: float, _z: float) -> float: return x * 0.1, func(x: float, _z: float) -> bool: return x > 300.0 and x < 400.0)
	var reached := 0.0
	for node in nodes:
		auto_free(node)
		for corner: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var at := corner + node.position
			assert_float(at.y - at.x * 0.1).is_between(-0.16, Road.LIFT + 0.01)
			assert_bool(at.x > 300.1 and at.x < 399.9).is_false()
			reached = maxf(reached, at.x)
		for normal: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
			assert_float(normal.y).is_greater(0.5)
	assert_float(reached).is_equal_approx(1000.0, 0.01)


func test_roadside_is_the_same_on_both_sides_of_a_jump() -> void:
	var all: Array[Dictionary] = []
	for row in 2:
		all.append(Roadside.along(_land, _points(row)))
	var across := Vector3(0.0, 0.0, FortunLand.PERIOD.y)
	for kind: String in Roadside.SEEN:
		var near := func(place: Transform3D) -> bool: return place.origin.x < FortunLand.START.x + FortunLand.SHARED - 200.0
		var first := (all[0][kind] as Array).filter(near)
		var second := (all[1][kind] as Array).filter(near)
		assert_int(second.size()).is_equal(first.size())
		for i in first.size():
			assert_vector(second[i].origin).is_equal_approx(first[i].origin + across, Vector3.ONE * 0.05)


func test_roadside_keeps_off_the_road_and_the_strip() -> void:
	var points := _points(0)
	var beside := Roadside.along(_land, points)
	for kind: String in ["snow_pole", "guard_rail", "power_pole", "bale", "mailboxes", "road_sign"]:
		assert_array(beside[kind]).is_not_empty()
		for place: Transform3D in beside[kind]:
			var closest := INF
			for point in points:
				closest = minf(closest, Vector2(point.x, point.y).distance_squared_to(Vector2(place.origin.x, place.origin.z)))
			assert_float(sqrt(closest)).is_greater(3.5)
			assert_bool(_land.strip().is_paved(place.origin.x, place.origin.z)).is_false()


func test_airbase_clutter_keeps_clear_of_buildings_and_taxi_lines() -> void:
	for kind: String in Airbase.CLUTTER:
		for thing: Array in Airbase.CLUTTER[kind]:
			var at := Airbase.frame() * Vector3(thing[0], 1.0, thing[1])
			assert_bool(Airbase.building_at(at)).override_failure_message("%s at %s is in a building" % [kind, thing]).is_false()
			for strip_piece: Rect2 in Airbase.strips()[0].paved.slice(0, 2):
				assert_bool(strip_piece.has_point(Vector2(thing[0], thing[1]))).is_false()
			if kind == "chocks": # flat enough to roll over
				continue
			for building: Array in Airbase.BUILDINGS:
				if building[0] in ["shelter", "shelter_open", "maintenance_hangar"] and thing[0] > -340.0:
					assert_float(absf(thing[1] - building[2])).override_failure_message("%s at %s is on a taxi line" % [kind, thing]).is_greater(6.5)
