extends GdUnitTestSuite
## Unit tests for FlightModel (src/flight/flight_model.gd) and the Instructor that flies it
## (src/flight/instructor.gd): the numbers a pilot would notice.

const STEP := 1.0 / 60.0


func _model(speed: float, height := 1000.0) -> FlightModel:
	var model := FlightModel.new(load("res://src/aircraft/f16am.tres"))
	model.position.y = height
	model.velocity = Vector3.FORWARD * speed
	return model


## Flies with the Instructor holding the nose on aim.
func _fly(model: FlightModel, aim: Vector3, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		model.step(STEP, Instructor.steer(model, aim.normalized()))


# The War Thunder tests hold our F-16AM to flights recorded there on 2026-12-22 (tools/flight_recorder).

func test_dry_top_speed_matches_war_thunder() -> void:
	var model := _model(300.0, 514.0)
	_fly(model, Vector3.FORWARD, 90.0)
	assert_float(model.velocity.length() * 3.6).is_equal_approx(1191.0, 25.0)
	assert_float(model.g_load).is_equal_approx(1.0, 0.05)


func test_afterburner_acceleration_matches_war_thunder() -> void:
	var model := _model(520.0 / 3.6, 640.0)
	model.throttle = FlightModel.MAX_THROTTLE
	_fly(model, Vector3.FORWARD, 5.2)
	assert_float(model.velocity.length() * 3.6).is_equal_approx(700.0, 20.0)


func test_hard_pull_sheds_speed_like_war_thunder() -> void:
	var model := _model(723.0 / 3.6, 640.0)
	model.throttle = FlightModel.MAX_THROTTLE
	for i in roundi(2.4 / STEP):
		model.step(STEP, Vector3(Instructor.pull(model, 5.0), 0.0, 0.0))
	assert_float(model.velocity.length() * 3.6).is_equal_approx(570.0, 30.0)


func test_idle_with_the_nose_up_mushes_down_like_war_thunder() -> void:
	var model := _model(293.0 / 3.6, 3002.0)
	model.throttle = 0.0
	_fly(model, Vector3(0.0, tan(deg_to_rad(4.8)), -1.0), 24.0)
	assert_float(model.velocity.length() * 3.6).is_equal_approx(296.0, 20.0)
	assert_float(model.velocity.y).is_equal_approx(-13.0, 3.0)


func test_a_loaded_pull_matches_war_thunder() -> void:
	var model := _model(1212.0 / 3.6, 2610.0)
	model.throttle = FlightModel.MAX_THROTTLE
	model.load_mass = 2422.0 # the whole ground attack loadout
	var hardest := 0.0
	for i in roundi(3.0 / STEP):
		model.step(STEP, Vector3(Instructor.pull(model, 5.0), 0.0, 0.0))
		hardest = maxf(hardest, model.g_load)
	assert_float(hardest).is_equal_approx(9.2, 0.5)
	assert_float(model.g_load).is_equal_approx(8.9, 0.5)


@warning_ignore("unused_parameter")
func test_fast_rolls_match_war_thunder(indicated: float, height: float, rate: float, test_parameters := [
	[850.0, 1600.0, 218.0], [950.0, 3450.0, 198.0], [1030.0, 3670.0, 178.0], [1130.0, 3560.0, 174.0],
]) -> void:
	var model := _model(1.0, height)
	model.velocity *= indicated / 3.6 / model.indicated_speed()
	for i in roundi(1.5 / STEP):
		model.step(STEP, Vector3(0.0, 0.0, 1.0))
	assert_float(rad_to_deg(model.rates.z)).is_equal_approx(rate, 20.0)


func test_afterburner_breaks_the_sound_barrier() -> void:
	var model := _model(240.0, 200.0)
	model.throttle = FlightModel.MAX_THROTTLE
	_fly(model, Vector3.FORWARD, 120.0)
	assert_float(model.velocity.length() / FlightModel.SPEED_OF_SOUND).is_between(1.05, 1.3)


func test_engine_takes_time_to_spool_up() -> void:
	var model := _model(200.0)
	model.throttle = 0.0
	model.step(STEP, Vector3.ZERO)
	model.throttle = 1.0
	model.step(STEP, Vector3.ZERO)
	assert_float(model.thrust).is_less(0.2 * model.settled_thrust())
	for i in roundi(6.0 / STEP):
		model.step(STEP, Vector3.ZERO)
	assert_float(model.thrust).is_greater(0.95 * model.settled_thrust())


func test_engine_idle_glide_loses_height() -> void:
	var model := _model(150.0, 3000.0)
	model.throttle = 0.0
	_fly(model, Vector3(0.0, -0.1, -1.0), 20.0)
	assert_float(model.position.y).is_less(2800.0)


func test_dive_gains_speed_and_dry_climb_loses_it() -> void:
	var dive := _model(200.0, 5000.0)
	_fly(dive, Vector3(0.0, -1.0, -1.0), 8.0)
	var climb := _model(200.0)
	_fly(climb, Vector3(0.0, 1.0, -1.0), 8.0)
	assert_float(dive.velocity.length()).is_greater(240.0)
	assert_float(climb.velocity.length()).is_less(190.0)


func test_hardest_turn_reaches_the_g_limit_and_bleeds_speed() -> void:
	var model := _model(240.0)
	model.throttle = FlightModel.MAX_THROTTLE
	var hardest := 0.0
	for i in roundi(8.0 / STEP):
		var forward := -model.basis.z
		_fly(model, Vector3(forward.x, 0.0, forward.z).rotated(Vector3.UP, -1.0), STEP)
		hardest = maxf(hardest, model.g_load)
	assert_float(hardest).is_between(10.0, 12.5)
	assert_float(model.velocity.length()).is_less(230.0)


func test_flight_computer_holds_a_full_pull_below_the_stall() -> void:
	var model := _model(110.0)
	for i in roundi(3.0 / STEP):
		model.step(STEP, Vector3(Instructor.pull(model, 5.0), 0.0, 0.0))
		assert_float(model.stall).is_less(0.1)


func test_raw_full_elevator_at_low_speed_stalls() -> void:
	var model := _model(110.0)
	var deepest := 0.0
	for i in roundi(4.0 / STEP):
		model.step(STEP, Vector3(1.0, 0.0, 0.0))
		deepest = maxf(deepest, model.stall)
	assert_float(deepest).is_greater(0.5)


func test_released_controls_recover_from_a_stall() -> void:
	var model := _model(110.0, 5000.0)
	for i in roundi(3.0 / STEP):
		model.step(STEP, Vector3(1.0, 0.0, 0.0))
	model.throttle = FlightModel.MAX_THROTTLE
	_fly(model, Vector3.FORWARD, 15.0)
	assert_float(model.stall).is_equal(0.0)
	assert_float(model.velocity.length()).is_greater(90.0)


@warning_ignore("unused_parameter")
func test_instructor_brings_the_nose_to_the_aim_without_stalling(aim: Vector3, seconds: float, test_parameters := [
	[Vector3(0.05, 0.0, -1.0), 3.0],
	[Vector3(1.0, 0.0, -1.0), 8.0],
	[Vector3(-1.0, 0.2, 0.0), 10.0],
	[Vector3(0.3, -0.5, -1.0), 8.0],
	[Vector3(0.0, 0.5, -1.0), 5.0],
	[Vector3(0.0, -0.5, -1.0), 6.0],
	[Vector3(0.2, 0.0, 1.0), 14.0],
]) -> void:
	var model := _model(240.0, 4000.0)
	var deepest := 0.0
	for i in roundi(seconds / STEP):
		_fly(model, aim, STEP)
		deepest = maxf(deepest, model.stall)
		assert_float(model.g_load).is_less(12.5)
	assert_float(rad_to_deg((-model.basis.z).angle_to(aim))).is_less(1.5)
	assert_float(deepest).is_less(0.1)


func test_instructor_levels_the_wings_once_on_aim() -> void:
	var model := _model(240.0)
	_fly(model, Vector3(1.0, 0.0, -1.0), 12.0)
	assert_float(absf(model.basis.x.y)).is_less(0.05)


## Steepest bank in degrees while turning to an aim this many degrees to the right.
func _bank_towards(degrees: float, speed: float) -> float:
	var model := _model(speed)
	_fly(model, Vector3.FORWARD, 2.0)
	var steepest := 0.0
	for i in roundi(6.0 / STEP):
		model.step(STEP, Instructor.steer(model, Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees)), true))
		steepest = maxf(steepest, rad_to_deg(model.basis.y.angle_to(Vector3.UP)))
	assert_float(rad_to_deg((-model.basis.z).signed_angle_to(Vector3.FORWARD, Vector3.UP))).is_equal_approx(degrees, 1.0)
	return steepest


@warning_ignore("unused_parameter")
func test_small_aim_errors_yaw_and_wide_ones_bank(speed: float, test_parameters := [[150.0], [240.0], [330.0]]) -> void:
	assert_float(_bank_towards(14.0, speed)).is_less(1.0)
	assert_float(_bank_towards(25.0, speed)).is_between(10.0, 65.0)
	assert_float(_bank_towards(50.0, speed)).is_greater(70.0)


@warning_ignore("unused_parameter")
func test_yaw_keys_do_not_roll(key: float, speed: float, test_parameters := [
	[-1.0, 150.0], [1.0, 150.0], [-1.0, 330.0], [1.0, 330.0],
]) -> void:
	var model := _model(speed)
	_fly(model, Vector3.FORWARD, 2.0)
	var aim := Basis.IDENTITY
	# Four seconds held, then four released.
	for i in roundi(8.0 / STEP):
		var held := key if i < roundi(4.0 / STEP) else 0.0
		if held != 0.0:
			aim = PlayerPilot.skidded(aim, model, STEP)
		model.step(STEP, PlayerPilot.blend(Instructor.steer(model, -aim.z, true), Vector3(0.0, held, 0.0)))
		assert_float(rad_to_deg(absf(model.basis.x.y))).is_less(5.0)
		if i == roundi(1.0 / STEP):
			assert_float(-model.basis.z.x * key).is_greater(0.2) # it does yaw
	assert_float(-model.basis.z.x * key).is_greater(0.1) # and keeps the new heading


func test_controls_stiffen_in_a_fast_dive() -> void:
	assert_float(_model(600.0).control_ratio()).is_less(_model(420.0).control_ratio())


# Flaps and landing gear. The speeds are War Thunder's.

func _with_flaps(model: FlightModel, setting: FlightModel.Flaps) -> FlightModel:
	model.flap_setting = setting
	model.flaps = model.chosen_flaps()
	return model


func test_flaps_key_goes_raised_take_off_landing_and_round() -> void:
	var model := _model(100.0)
	var seen := []
	for i in 4:
		seen.append(model.flap_setting)
		model.next_flaps()
	assert_array(seen).is_equal([FlightModel.Flaps.RAISED, FlightModel.Flaps.TAKE_OFF, FlightModel.Flaps.LANDING,
			FlightModel.Flaps.RAISED])


func test_flaps_add_lift_at_the_same_nose_angle() -> void:
	var clean := _model(90.0)
	var flapped := _with_flaps(_model(90.0), FlightModel.Flaps.LANDING)
	for model: FlightModel in [clean, flapped]:
		model.basis = Basis(Vector3.RIGHT, deg_to_rad(10.0))
		model.step(STEP, Vector3.ZERO)
	assert_float(flapped.g_load).is_greater(1.2 * clean.g_load)


func test_flaps_and_gear_each_cost_speed() -> void:
	var clean := _model(120.0)
	var flapped := _with_flaps(_model(120.0), FlightModel.Flaps.LANDING)
	var wheels := _model(120.0)
	wheels.gear_down = true
	wheels.gear = 1.0
	for model: FlightModel in [clean, flapped, wheels]:
		model.throttle = 0.0
		_fly(model, Vector3.FORWARD, 5.0)
	assert_float(flapped.velocity.length()).is_less(clean.velocity.length() - 2.0)
	assert_float(wheels.velocity.length()).is_less(clean.velocity.length() - 1.0)


func test_flaps_keep_the_instructor_inside_the_g_limit() -> void:
	var model := _with_flaps(_model(150.0), FlightModel.Flaps.LANDING)
	for i in roundi(3.0 / STEP):
		model.step(STEP, Vector3(Instructor.pull(model, 5.0), 0.0, 0.0))
		assert_float(model.g_load).is_less(12.5)
		assert_float(model.stall).is_less(0.1)


@warning_ignore("unused_parameter")
func test_air_pressure_pushes_the_flaps_up(kmh: float, share: float, test_parameters := [
	[440.0, 1.0], [565.0, 0.5], [700.0, 0.0],
]) -> void:
	var model := _model(kmh / 3.6, 0.0)
	model.flap_setting = FlightModel.Flaps.LANDING
	assert_float(minf(model.chosen_flaps(), model.most_flaps())).is_equal_approx(share, 0.01)
	model._move_flaps_and_gear(60.0)
	assert_float(model.flaps).is_equal_approx(share, 0.01)


func test_gear_takes_five_seconds_and_comes_back_up() -> void:
	var model := _model(110.0)
	model.toggle_gear()
	model._move_flaps_and_gear(4.5)
	assert_float(model.gear).is_less(1.0)
	model._move_flaps_and_gear(0.6)
	assert_float(model.gear).is_equal(1.0)
	model.toggle_gear()
	model._move_flaps_and_gear(5.1)
	assert_float(model.gear).is_equal(0.0)


func test_gear_tears_off_above_its_speed_limit_for_good() -> void:
	var safe := _model(470.0 / 3.6, 0.0)
	var fast := _model(500.0 / 3.6, 0.0)
	for model: FlightModel in [safe, fast]:
		model.toggle_gear()
		for i in roundi(6.0 / STEP):
			model._move_flaps_and_gear(STEP)
	assert_bool(safe.gear_lost).is_false()
	assert_bool(fast.gear_lost).is_true()
	fast.toggle_gear()
	assert_bool(fast.gear_down).is_false()
	assert_float(fast.gear).is_equal(0.0)


func test_air_brakes_slow_the_jet_and_close_again() -> void:
	var clean := _model(200.0)
	var braked := _model(200.0)
	braked.toggle_air_brakes()
	_fly(braked, Vector3.FORWARD, 1.0)
	assert_float(braked.air_brakes).is_equal_approx(0.5, 0.01)
	_fly(braked, Vector3.FORWARD, 4.0)
	_fly(clean, Vector3.FORWARD, 5.0)
	assert_float(braked.air_brakes).is_equal(1.0)
	assert_float(braked.velocity.length()).is_less(clean.velocity.length() - 10.0)
	braked.toggle_air_brakes()
	_fly(braked, Vector3.FORWARD, 2.1)
	assert_float(braked.air_brakes).is_equal(0.0)


func test_an_aircraft_without_air_brakes_cannot_open_them() -> void:
	var without := FlightModel.new(AircraftSpec.new())
	without.toggle_air_brakes()
	assert_bool(without.air_brakes_open).is_false()


func test_chute_opens_only_on_the_wheels_and_only_if_there_is_one() -> void:
	var spec: AircraftSpec = load("res://src/aircraft/f16am.tres")
	var model := FlightModel.new(spec)
	model.toggle_chute()
	assert_int(model.chute).is_equal(FlightModel.Chute.PACKED)
	model.wheel_load = 1.0
	model.toggle_chute()
	assert_int(model.chute).is_equal(FlightModel.Chute.OUT)
	var without := FlightModel.new(AircraftSpec.new())
	without.wheel_load = 1.0
	without.toggle_chute()
	assert_int(without.chute).is_equal(FlightModel.Chute.PACKED)


func test_chute_tears_off_when_too_fast(over: float, left: FlightModel.Chute, _test_parameters := [
		[-10.0, FlightModel.Chute.OUT], [10.0, FlightModel.Chute.GONE]]) -> void:
	var spec: AircraftSpec = load("res://src/aircraft/f16am.tres")
	var model := FlightModel.new(spec)
	model.velocity = Vector3.FORWARD * (spec.chute_speed + over)
	model.chute = FlightModel.Chute.OUT
	model.step(1.0 / 60.0, Vector3.ZERO)
	assert_int(model.chute).is_equal(left)
	assert_bool(model.chute_fill > 0.0).is_equal(left == FlightModel.Chute.OUT)
