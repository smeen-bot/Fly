extends GdUnitTestSuite
## Unit tests for the F-16AM's parts (src/combat/damage_model.gd), what they do to its flight, and how it looks.

const STEP := 1.0 / 60.0
const F16 := preload("res://src/aircraft/f16am.tscn")
const SPEC := preload("res://src/aircraft/f16am.tres")

var _model: FlightModel
var _damage: DamageModel


func before_test() -> void:
	_model = FlightModel.new(SPEC)
	_model.position.y = 3000.0
	_model.velocity = Vector3.FORWARD * 220.0
	_damage = DamageModel.new(SPEC.damage, _model)
	_damage.rng.seed = 1


## Flies with the Instructor holding the nose on aim.
func _fly(seconds: float, aim := Vector3.FORWARD) -> void:
	for i in roundi(seconds / STEP):
		_model.step(STEP, Instructor.steer(_model, aim))
		_damage.step(STEP)


func _jet() -> Aircraft:
	var jet: Aircraft = auto_free(F16.instantiate())
	var bullets: Bullets = auto_free(Bullets.new())
	jet.bullets = bullets
	jet.terrain = auto_free(Terrain.new())
	jet.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, 3000.0, 0.0)), 240.0)
	add_child(jet)
	jet.set_physics_process(false)
	return jet


## How far a mesh reaches to the right, or with side -1 to the left.
func _widest(instance: MeshInstance3D, side := 1.0) -> float:
	var most := -INF
	for point in instance.mesh.get_faces():
		most = maxf(most, point.x * side)
	return most


func test_a_round_hurts_only_what_is_on_its_way() -> void:
	assert_bool(_damage.pierce(Vector3(4.0, 5.0, 2.0), Vector3(4.0, -5.0, 2.0), 1.0)).is_true()
	var hurt := _damage.parts.values().filter(func(part: DamageModel.Part) -> bool: return part.condition() < 1.0)
	assert_array(hurt.map(func(part: DamageModel.Part) -> String: return part.title)) \
			.contains_exactly_in_any_order(["WingTipRight", "SparTipRight"])


func test_rounds_miss_the_gaps_in_the_shape(at: Vector3, _test_parameters := [
		[Vector3(4.0, 0.0, -2.0)], [Vector3(-2.5, 0.0, 4.0)], [Vector3(0.0, 0.0, -8.0)]]) -> void:
	assert_bool(_damage.pierce(at + Vector3.UP * 5.0, at + Vector3.DOWN * 5.0, 1.0)).is_false()


func test_a_round_goes_on_through_the_jet_within_one_step() -> void:
	_damage.pierce(Vector3(0.0, 0.1, -9.0), Vector3(0.0, 0.1, -7.0), 2.0)
	assert_float(_damage.parts["Radar"].condition()).is_less(1.0)
	assert_float(_damage.parts["Pilot"].condition()).is_less(1.0)


func test_losing_a_wingtip_rolls_that_way_but_it_can_still_be_flown() -> void:
	_damage._break_wing(2, "Right")
	_damage._settle()
	_model.step(STEP, Vector3.ZERO)
	_model.step(STEP, Vector3.ZERO)
	assert_float(_model.rates.z).is_greater(0.0)
	assert_str(_damage.lost).is_empty()
	_fly(8.0)
	assert_float(rad_to_deg((-_model.basis.z).angle_to(Vector3.FORWARD))).is_less(6.0)
	assert_float(_model.basis.y.y).is_greater(0.9)


func test_a_sound_wing_holds_the_hardest_turn_and_a_cut_spar_does_not() -> void:
	_model.velocity = Vector3.FORWARD * 320.0
	_model.load_mass = 2280.0 # the whole ground attack loadout
	for i in roundi(2.0 / STEP):
		_model.step(STEP, Vector3(Instructor.pull(_model, 5.0), 0.0, 0.0))
		_damage.step(STEP)
	assert_float(_damage.condition()).is_equal(1.0)
	before_test()
	_damage.parts["SparRootLeft"].hit_points = 0.0
	_fly(2.0)
	assert_str(_damage.lost).is_empty() # level flight is safe
	_model.velocity = _model.velocity.normalized() * 260.0
	for i in roundi(2.0 / STEP):
		if _damage.lost != "":
			break
		_model.step(STEP, Vector3(Instructor.pull(_model, 5.0), 0.0, 0.0))
		_damage.step(STEP)
	assert_str(_damage.lost).is_equal("a wing broke off")
	assert_float(_damage.cut_at("Left")).is_less(1.2)
	assert_float(_damage.cut_at("Right")).is_equal(INF)


func test_a_sound_wing_holds_hard_turns_with_rolls(kmh: float, load_mass: float, _test_parameters := [
		[900.0, 2280.0], [1000.0, 2280.0], [1200.0, 0.0], [1400.0, 0.0]]) -> void:
	_model.position.y = 1500.0
	_model.velocity = Vector3.FORWARD * kmh / 3.6
	_model.throttle = FlightModel.MAX_THROTTLE
	_model.load_mass = load_mass
	for i in roundi(4.0 / STEP):
		var roll := 1.0 if (i / 30) % 2 == 0 else -1.0
		_model.step(STEP, Vector3(Instructor.pull(_model, 5.0), 0.0, roll))
		_damage.step(STEP)
	assert_float(_damage.condition()).is_equal(1.0)


## As the player flies it in the Fortun valley: S held and A and D swapped, with the aim circle off to the side.
func test_a_loaded_wing_holds_rolling_pulls_at_any_speed(kmh: float, _test_parameters := [
		[900.0], [1000.0], [1100.0], [1200.0], [1300.0], [1400.0], [1500.0]]) -> void:
	for degrees: float in [30.0, 60.0, 90.0]:
		for swap: int in [30, 60]:
			before_test()
			_model.position.y = 300.0
			_model.velocity = Vector3.FORWARD * kmh / 3.6
			_model.throttle = FlightModel.MAX_THROTTLE
			_model.load_mass = 2422.0
			var aim := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees))
			for i in roundi(6.0 / STEP):
				var keys := Vector3(Instructor.pull(_model, 5.0), 0.0, 1.0 if (i / swap) % 2 == 0 else -1.0)
				_model.step(STEP, PlayerPilot.blend(Instructor.steer(_model, aim, true, true), keys))
				_damage.step(STEP)
			assert_float(_damage.condition()).is_equal(1.0)


func test_the_g_limit_holds_while_rolling_with_sideslip() -> void:
	_model.position.y = 1500.0
	_model.velocity = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-4.0)) * 1200.0 / 3.6
	_model.rates.z = -4.5
	var most := 0.0
	for i in roundi(1.0 / STEP):
		_model.step(STEP, Vector3(Instructor.pull(_model, 5.0), -0.8, -1.0))
		most = maxf(most, _model.g_load)
	assert_float(most).is_between(SPEC.max_g * 0.8, SPEC.max_g * 1.15)


func test_flying_far_too_fast_tears_the_wings_off() -> void:
	_model.position.y = 0.0
	_model.velocity = Vector3.FORWARD * SPEC.damage.top_speed * 0.98
	_damage.step(1.0)
	assert_float(_damage.condition()).is_equal(1.0)
	_model.velocity = Vector3.FORWARD * SPEC.damage.top_speed * 1.05
	for i in 120:
		_damage.step(STEP)
	assert_str(_damage.lost).is_equal("a wing broke off")


func test_fuel_burns_off_and_an_empty_jet_glides() -> void:
	_model.throttle = FlightModel.MAX_THROTTLE
	var heavy := _model.mass()
	_fly(10.0)
	assert_float(heavy - _model.mass()).is_between(15.0, 30.0)
	_damage._share_fuel(0.0)
	_model.fuel = 0.0
	_fly(8.0)
	assert_bool(_model.afterburner()).is_false()
	assert_float(_model.thrust).is_less(500.0)


func test_a_holed_tank_leaks_and_seals_itself() -> void:
	_damage.leaks["TankMiddle"] = SPEC.damage.leak_rate
	_model.throttle = 0.0
	_fly(5.0)
	assert_float(_model.fuel).is_between(SPEC.start_fuel - 32.0, SPEC.start_fuel - 20.0)
	_fly(60.0)
	assert_bool(_damage.leaks.is_empty()).is_true()


func test_a_tank_shot_to_pieces_runs_dry() -> void:
	_damage.parts["TankMiddle"].hit_points = 0.0
	_damage.leaks["TankMiddle"] = 60.0
	_fly(30.0)
	assert_float(_damage.tanks["TankMiddle"]).is_equal(0.0)
	assert_float(_model.fuel).is_greater(300.0)


func test_a_fire_at_low_speed_ends_in_an_explosion() -> void:
	_damage.fires["TankMiddle"] = -1000.0 # never old enough to go out
	_model.velocity = Vector3.FORWARD * 130.0
	_fly(30.0)
	assert_str(_damage.lost).is_equal("a fuel tank exploded")


func test_flying_fast_blows_a_fire_out_more_often() -> void:
	var out: Array[int] = []
	for speed: float in [120.0, 260.0]:
		out.append(0)
		for i in 40:
			before_test()
			_damage.rng.seed = i
			_model.position.y = 0.0
			_model.velocity = Vector3.FORWARD * speed
			_damage.fires["TankFront"] = 0.0
			for step in 150: # 15 s
				_damage.step(0.1)
			out[-1] += int(_damage.fires.is_empty())
	assert_int(out[1]).is_greater(out[0] + 10)


func test_an_engine_without_oil_seizes() -> void:
	_damage.oil_leaking = true
	for i in 130:
		_damage.step(1.0)
	assert_bool(_damage.works("Engine")).is_false()
	assert_float(_model.settled_thrust()).is_equal(0.0)
	assert_str(_damage.lost).is_empty()
	assert_array(_damage.warnings()).contains(["ENGINE DEAD"])


func test_lost_controls_leave_the_stick_dead() -> void:
	for part: String in ["WingControlsLeft", "WingControlsRight", "TailControls"]:
		_damage._wear(part, INF)
	_damage._settle()
	assert_vector(_model.controls).is_equal(Vector3.ZERO)
	_model.step(STEP, Vector3.ONE)
	assert_float(_model.rates.length()).is_less(0.05)
	assert_array(_damage.warnings()).contains(["NO PITCH CONTROL", "NO ROLL CONTROL", "NO RUDDER"])


func test_a_missile_hurts_the_side_it_goes_off_on() -> void:
	var left := 0.0
	var right := 0.0
	for i in 40: # the fragments of one alone may all miss
		before_test()
		_damage.rng.seed = i
		_damage.burst(Vector3(7.0, 0.5, 2.0), 90.0)
		for part: DamageModel.Part in _damage.parts.values():
			if part.title.ends_with("Left"):
				left += part.condition()
			elif part.title.ends_with("Right"):
				right += part.condition()
	assert_float(right).is_less(left)


func test_one_sam_hurts_but_seldom_kills() -> void:
	var sam: MissileSpec = load("res://src/combat/sam.tres")
	var kills := 0
	for i in 40:
		before_test()
		_damage.rng.seed = i
		_damage.burst(Vector3.RIGHT.rotated(Vector3.BACK, i).rotated(Vector3.UP, i * 0.7) * SPEC.hit_radius, sam.max_damage)
		assert_float(_damage.condition()).is_less(1.0)
		kills += int(_damage.lost != "")
	assert_int(kills).is_between(1, 8)


func test_a_piece_that_falls_off_leaves_the_rest_behind() -> void:
	var airframe: MeshInstance3D = _jet().get_node("Model").find_child("Airframe")
	var halves: Array[ArrayMesh] = preload("res://src/aircraft/damage_looks.gd").split(airframe.mesh, Transform3D.IDENTITY,
			AABB(Vector3(3.4, -100.0, -100.0), Vector3.ONE * 200.0))
	assert_float(halves[1].get_aabb().position.x).is_greater(2.5)
	assert_int(halves[0].get_faces().size() + halves[1].get_faces().size()).is_equal(airframe.mesh.get_faces().size())


func test_missiles_under_one_wing_only_roll_it_that_way() -> void:
	var jet := _jet()
	assert_float(jet.model.load_moment).is_equal_approx(0.0, 0.01)
	jet.missiles.erase(jet.get_node("Pylons/TipLeft"))
	jet._weigh_missiles()
	jet.model.step(STEP, Vector3.ZERO)
	jet.model.step(STEP, Vector3.ZERO)
	assert_float(jet.model.rates.z).is_greater(0.0)


func test_a_broken_wing_falls_off_with_its_missiles_and_repair_brings_it_back() -> void:
	var jet := _jet()
	var airframe: MeshInstance3D = jet.get_node("Model").find_child("Airframe")
	assert_float(_widest(airframe)).is_greater(4.5)
	jet.damage_model._break_wing(2, "Right")
	jet._feel_damage()
	assert_float(_widest(airframe)).is_less(4.2)
	assert_float(-_widest(airframe, -1.0)).is_less(-4.5)
	assert_int(jet._carried().size()).is_equal(4) # the wingtip's and the outer pylon's are gone
	assert_float(jet.model.load_moment).is_less(-100.0)
	jet.rearm()
	jet.get_node("Damage")._process(STEP)
	assert_float(_widest(airframe)).is_greater(4.5)
	assert_int(jet._carried().size()).is_equal(6)
	assert_float(jet.health).is_equal(jet.spec.max_health)


func test_a_dead_gun_does_not_fire() -> void:
	var jet := _jet()
	jet.damage_model._wear("Cannon", INF)
	jet.firing = true
	jet._fire(STEP)
	assert_bool(jet.firing).is_false()
	assert_int(jet.bullets.count()).is_equal(0)


func test_a_dead_pilot_brings_it_down() -> void:
	var jet := _jet()
	jet.damage_model._wear("Pilot", INF)
	jet.damage_model._settle()
	jet._feel_damage()
	assert_bool(jet.alive).is_false()
	assert_float(jet.health).is_equal(0.0)


func test_the_spec_and_the_picture_know_every_part() -> void:
	# Titles the code asks for by name. A typing error in the .tres would otherwise only show once that part is hit.
	for title: String in DamageModel.VITAL.keys() + DamageModel.LOOSE + ["Radar", "Avionics", "Cannon", "Engine", "Oil",
			"TailControls", "GearNose", "TankWingLeft", "TankWingRight"]:
		assert_bool(title in _damage.parts).override_failure_message(title).is_true()
	for part: DamageModel.Part in _damage.parts.values():
		assert_int(Geometry2D.triangulate_polygon(part.outline).size()).override_failure_message(part.title).is_greater(0)
