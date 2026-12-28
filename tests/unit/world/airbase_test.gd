extends GdUnitTestSuite
## Unit tests for the airbase (src/world/airbase.gd), rolling on wheels, and take-off, landing and rearming there.

const F16 := preload("res://src/aircraft/f16am.tscn")
const STEP := 1.0 / 60.0

static var _terrain: Terrain


## Takes off, holding the nose up 10 degrees once fast enough.
class TakeOffPilot:
	var me: Aircraft

	func fly(_delta: float) -> void:
		var model := me.model
		model.throttle = FlightModel.MAX_THROTTLE
		var ahead := -Airbase.frame().basis.z
		var aim := (ahead + Vector3.UP * (tan(deg_to_rad(10.0)) if model.velocity.length() > 75.0 else 0.0)).normalized()
		me.stick = Instructor.taxi(model, aim) if model.on_wheels() else Instructor.steer(model, aim, true)


## Follows a 3 degree slope to the runway, flares, and brakes once down.
class LandingPilot:
	var me: Aircraft

	func fly(_delta: float) -> void:
		var model := me.model
		var ahead := -Airbase.frame().basis.z
		if model.on_wheels():
			model.throttle = 0.0
			model.braking = true
			me.stick = Instructor.taxi(model, ahead)
			return
		var local := Airbase.frame().affine_inverse() * model.position
		var slope := tan(deg_to_rad(3.0))
		var error := (local.z - 1200.0) * slope - local.y
		var climb := -slope + clampf(error * 0.004, -0.05, 0.05) if local.y > 14.0 else -0.018
		model.throttle = clampf(0.35 + (78.0 - model.velocity.length()) * 0.08, 0.0, 1.0)
		me.stick = Instructor.steer(model, ahead.rotated(Airbase.frame().basis.x, climb + model.alpha), true)


func before() -> void:
	_terrain = Terrain.new()
	_terrain.generate()


func after() -> void:
	_terrain.free()


func _aircraft() -> Aircraft:
	var plane: Aircraft = auto_free(F16.instantiate())
	plane.terrain = _terrain
	return plane


func _parked() -> Aircraft:
	var plane := _aircraft()
	plane.park(Airbase.runway_start())
	add_child(plane)
	plane.set_physics_process(false)
	return plane


## Just above the middle of the runway with the gear down, sinking.
func _landing(sink: float, bank := 0.0, aside := 0.0) -> Aircraft:
	var plane := _aircraft()
	plane.launch(Airbase.frame().translated_local(Vector3(aside, 2.3, 0.0)).rotated_local(Vector3.BACK, bank), 75.0)
	plane.model.velocity.y = -sink
	plane.model.gear_down = true
	plane.model.gear = 1.0
	plane.model.throttle = 0.0
	add_child(plane)
	plane.set_physics_process(false)
	return plane


func _run(plane: Aircraft, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		if not plane.alive:
			return
		plane._physics_process(STEP)


func test_ground_under_the_base_is_level_and_just_below_the_pavement() -> void:
	for x in range(-342, 27, 23):
		for z in range(-1800, 1801, 100):
			var at := Airbase.frame() * Vector3(x, 0.0, z)
			assert_float(_terrain.height_at(at.x, at.z)).is_equal_approx(Airbase.SITE.y - Airbase.KERB, 0.01)


func test_both_approaches_are_clear_of_a_2_degree_slope() -> void:
	for end: float in [-1.0, 1.0]:
		for out in range(0, 10001, 100):
			for x: float in [-200.0, 0.0, 200.0]:
				var at := Airbase.frame() * Vector3(x, 0.0, end * (1500.0 + out))
				assert_float(_terrain.height_at(at.x, at.z)).is_less(Airbase.SITE.y + 1.0 + out * tan(deg_to_rad(2.0)))


func test_pavement_ends_at_the_runway_edge() -> void:
	assert_float(Airbase.pavement_at(Airbase.frame() * Vector3(22.0, 0.0, 0.0))).is_equal(Airbase.SITE.y)
	assert_float(Airbase.pavement_at(Airbase.frame() * Vector3(23.0, 0.0, 0.0))).is_equal(-INF)
	assert_float(Airbase.pavement_at(Airbase.runway_start().origin)).is_equal(Airbase.SITE.y)


func test_buildings_stand_beside_the_pavement_on_level_ground_and_clear_of_each_other() -> void:
	var taken: Array[Rect2] = []
	for building: Array in Airbase.BUILDINGS:
		var box := (load(Airbase.MODELS + building[0] + ".res") as Mesh).get_aabb()
		box = Transform3D(Basis(Vector3.UP, deg_to_rad(building[3])), Vector3(building[1], 0.0, building[2])) * box
		var ground := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		assert_float(box.position.y).is_less(-Airbase.KERB) # nothing floats
		assert_bool(Airbase.LEVELLED.encloses(ground)).is_true()
		for other: Rect2 in Airbase.PAVED + taken:
			assert_bool(ground.intersects(other)).override_failure_message("%s overlaps %s" % [building, other]).is_false()
		taken.append(ground)


func test_parked_and_idling_it_stays_put_without_stalling_or_sinking() -> void:
	var plane := _parked()
	var start := plane.model.position
	_run(plane, 20.0)
	assert_bool(plane.alive).is_true()
	assert_float(plane.model.position.distance_to(start)).is_less(0.4)
	assert_float(plane.model.velocity.length()).is_less(0.02)
	assert_float(rad_to_deg(asin(-plane.model.basis.z.y))).is_equal_approx(plane.spec.parked_pitch, 0.7)
	assert_float(plane.model.g_load).is_equal_approx(1.0, 0.05)
	assert_float(plane.model.stall).is_equal(0.0)


func test_gear_stays_down_while_standing_on_it() -> void:
	var plane := _parked()
	_run(plane, 1.0)
	plane.model.toggle_gear()
	assert_bool(plane.model.gear_down).is_true()


func test_takes_off_with_runway_to_spare() -> void:
	var plane := _parked()
	var pilot := TakeOffPilot.new()
	pilot.me = plane
	plane.pilot = pilot
	var lift_off := INF
	for i in roundi(25.0 / STEP):
		plane._physics_process(STEP)
		if lift_off == INF and not plane.model.on_wheels() and plane.model.velocity.y > 1.0:
			lift_off = plane.model.position.distance_to(Airbase.runway_start().origin)
	assert_bool(plane.alive).is_true()
	assert_float(lift_off).is_between(250.0, 1500.0)
	assert_float(plane.model.position.y).is_greater(150.0)


func test_lands_from_a_final_approach_and_stops_on_the_runway() -> void:
	var plane := _aircraft()
	plane.launch(Airbase.frame().translated_local(Vector3(0.0, 200.0, 5000.0)), 90.0)
	plane.model.gear_down = true
	plane.model.gear = 1.0
	plane.model.flap_setting = FlightModel.Flaps.LANDING
	add_child(plane)
	plane.set_physics_process(false)
	var pilot := LandingPilot.new()
	pilot.me = plane
	plane.pilot = pilot
	_run(plane, 100.0)
	assert_bool(plane.alive).is_true()
	assert_bool(plane.model.on_wheels()).is_true()
	assert_float(plane.model.velocity.length()).is_less(0.05)
	assert_float(Airbase.pavement_at(plane.model.position)).is_equal(Airbase.SITE.y)


func test_touching_down_too_hard_too_banked_or_off_the_pavement_is_a_crash(sink: float, bank: float, aside: float,
		survives: bool, _test_parameters := [[3.0, 0.0, 0.0, true], [9.0, 0.0, 0.0, false], [3.0, 0.4, 0.0, false],
		[3.0, 0.0, 60.0, false]]) -> void:
	var plane := _landing(sink, bank, aside)
	_run(plane, 2.0)
	assert_bool(plane.alive).is_equal(survives)


func test_landing_without_gear_is_a_crash() -> void:
	var plane := _landing(3.0)
	plane.model.gear_down = false
	plane.model.gear = 0.0
	_run(plane, 4.0)
	assert_bool(plane.alive).is_false()


func test_rolling_off_into_the_snow_is_a_crash() -> void:
	var plane := _parked()
	plane.model.velocity = -Airbase.frame().basis.z * 30.0
	plane.stick = Vector3(0.0, 1.0, 0.0)
	_run(plane, 10.0)
	assert_bool(plane.alive).is_false()


func test_brakes_stop_it_much_sooner_than_rolling() -> void:
	var distances: Array[float] = []
	for braking: bool in [true, false]:
		var plane := _landing(1.0)
		plane.model.braking = braking
		var start := plane.model.position
		_run(plane, 12.0)
		assert_bool(plane.alive).is_true()
		distances.append(plane.model.position.distance_to(start))
	assert_float(distances[0]).is_less(distances[1] * 0.75)


func test_chute_stops_it_much_sooner_and_is_packed_again_once_stopped() -> void:
	var distances: Array[float] = []
	for chute: bool in [true, false]:
		var plane := _landing(1.0)
		plane.model.braking = true
		var start := plane.model.position
		_run(plane, 0.5)
		if chute:
			plane.model.toggle_chute()
			assert_int(plane.model.chute).is_equal(FlightModel.Chute.OUT)
		_run(plane, 25.0)
		assert_bool(plane.alive).is_true()
		assert_float(plane.model.velocity.length()).is_less(0.05)
		assert_int(plane.model.chute).is_equal(FlightModel.Chute.PACKED)
		distances.append(plane.model.position.distance_to(start))
	prints("Stopping distance with and without the chute:", distances)
	assert_float(distances[0]).is_less(distances[1] * 0.75)


func test_stopping_at_the_base_rearms_and_repairs() -> void:
	var plane := _parked()
	plane.health = 40.0
	plane.flares = 3
	plane.chaff = 3
	plane.missiles.pop_front().free()
	plane.radar_missiles.pop_front().free()
	_run(plane, 4.5)
	assert_float(plane.rearming).is_between(0.1, 1.0)
	assert_int(plane._carried().size()).is_equal(4)
	_run(plane, 1.0)
	assert_float(plane.health).is_equal(plane.spec.max_health)
	assert_int(plane.flares).is_equal(plane.spec.flares)
	assert_int(plane.chaff).is_equal(plane.spec.chaff)
	assert_int(plane._carried().size()).is_equal(6)
	assert_float(plane.model.load_mass).is_equal_approx(2.0 * plane.missiles[0].spec.mass + 4.0 * plane.radar_missiles[0].spec.mass, 0.1)
	assert_float(plane.rearming).is_equal(0.0)
