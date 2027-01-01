extends GdUnitTestSuite
## Unit tests for the whole F-16AM touching the ground: where it rubs, what that turns and breaks, and that nothing of the drawn jet
## ever sinks in (_touch_ground() in src/flight/flight_model.gd, _meets_its_end() in src/combat/aircraft.gd).

const F16 := preload("res://src/aircraft/f16am.tscn")
const MIG := preload("res://src/aircraft/mig29.tscn")
const GROUND_ATTACK := preload("res://src/aircraft/f16am_ground_attack.tscn")
const SPEC := preload("res://src/aircraft/f16am.tres")
const STEP := 1.0 / 60.0
## Metres the drawn jet may be below the ground: the contact points follow its outline this closely.
const SUNK := 0.02

static var _terrain: Terrain
## Corners of the convex hull of each mesh, which are the first to touch anything flat.
static var _hulls: Dictionary[Mesh, PackedVector3Array] = {}


func before() -> void:
	_terrain = Terrain.new()
	_terrain.generate()


func after() -> void:
	_terrain.free()
	_hulls.clear()


## Above the runway, or aside metres to its right, with the lowest wheel or belly this high, in degrees nose up and right bank.
func _jet(pitch: float, bank: float, sink: float, gear: float, speed := 75.0, aside := 0.0, stores: PackedScene = null) -> Aircraft:
	var jet: Aircraft = auto_free(F16.instantiate())
	if stores != null:
		jet.fit(stores)
	jet.terrain = _terrain
	var level := Airbase.frame().translated_local(Vector3(aside, 2.45 if gear > 0.0 else 2.0, 900.0))
	jet.launch(level.rotated_local(Vector3.RIGHT, deg_to_rad(pitch)).rotated_local(Vector3.BACK, -deg_to_rad(bank)), speed)
	jet.model.velocity = -level.basis.z * speed + Vector3.DOWN * sink
	jet.model.gear_down = gear == 1.0
	jet.model.gear = gear
	jet.model.throttle = 0.0
	jet.model.thrust = 0.0
	jet.damage_model.rng.seed = 1
	add_child(jet)
	jet.set_physics_process(false)
	return jet


## Flies on and returns how many metres the drawn jet was below the ground at worst. each runs after every step.
func _run(jet: Aircraft, seconds: float, each := Callable()) -> float:
	var deepest := 0.0
	for i in roundi(seconds / STEP):
		if not jet.alive:
			break
		jet._physics_process(STEP)
		jet.force_update_transform()
		(jet.get_node("Model") as Node)._process(STEP)
		if jet.alive:
			if i % 5 == 0 or jet.model.on_ground() and i % 2 == 0:
				deepest = maxf(deepest, _sunk(jet))
			if each.is_valid():
				each.call()
	return deepest


func _sunk(jet: Aircraft) -> float:
	var deepest := 0.0
	for instance: MeshInstance3D in jet.get_node("Model").find_children("*", "MeshInstance3D", true, false) \
			+ jet.get_node("Pylons").find_children("Model", "MeshInstance3D", true, false):
		if not instance.is_visible_in_tree() or instance.mesh == null:
			continue
		if instance.mesh not in _hulls:
			_hulls[instance.mesh] = (instance.mesh.create_convex_shape() as ConvexPolygonShape3D).points
		var place := instance.global_transform
		for point in _hulls[instance.mesh]:
			var at := place * point
			if at.y < jet.model.position.y and at.y < jet.model.pavement + 0.5:
				deepest = maxf(deepest, _terrain.surface_at(at) - at.y)
	return deepest


func _pitch(jet: Aircraft) -> float:
	return rad_to_deg(asin(-jet.model.basis.z.y))


func test_pulling_up_too_much_drags_the_nozzle_and_pushes_the_nose_down() -> void:
	var jet := _jet(15.0, 0.0, 1.5, 1.0)
	var seen := {"nozzle": false, "most": 0.0}
	var deepest := _run(jet, 3.0, func() -> void:
			for contact in jet.model.contacts:
				if contact.touching and contact.part == "Engine":
					seen.nozzle = true
			if jet.model.on_wheels():
				seen.most = maxf(seen.most, _pitch(jet)))
	prints("Nozzle strike: most pitch on the wheels", seen.most, "after 3 s", _pitch(jet), "sunk", deepest, "rear", jet.damage_model.parts["FuselageRear"].condition())
	assert_bool(seen.nozzle).is_true()
	assert_bool(jet.alive).is_true()
	assert_float(seen.most).is_less(15.5)
	assert_float(_pitch(jet)).is_less(5.0)
	assert_float(jet.damage_model.parts["FuselageRear"].condition()).is_between(0.8, 0.999)
	assert_bool(jet.model.gear_lost).is_false()
	assert_float(deepest).is_less(SUNK)


func test_holding_the_stick_back_in_the_take_off_run_scrapes_the_nozzle() -> void:
	var jet := _jet(0.0, 0.0, 0.5, 1.0, 50.0, 0.0, GROUND_ATTACK)
	jet.model.throttle = 1.0
	jet.model.thrust = -1.0
	var seen := {"scraped": 0.0, "most": 0.0}
	var deepest := _run(jet, 7.0, func() -> void:
			jet.stick = Vector3(Instructor.pull(jet.model, 1.0), 0.0, 0.0) # as the S key does
			for contact in jet.model.contacts:
				if contact.touching and contact.part == "Engine":
					seen.scraped += STEP
					break
			if jet.model.on_wheels():
				seen.most = maxf(seen.most, _pitch(jet)))
	prints("Stick held back: scraped for", seen.scraped, "s, most pitch", seen.most, "rear", jet.damage_model.parts["FuselageRear"].condition(),
			"engine", jet.damage_model.parts["Engine"].condition(), "sunk", deepest)
	assert_bool(jet.alive).is_true()
	assert_float(seen.scraped).is_greater(0.3)
	assert_float(seen.most).is_less(14.0)
	assert_float(deepest).is_less(SUNK)


func test_the_nozzle_is_the_first_to_touch_at_thirteen_degrees() -> void:
	var model := FlightModel.new(SPEC)
	var first := INF
	var part := ""
	for contact in model.contacts:
		if contact.at.z > SPEC.main_wheels.z + 1.0:
			var angle := rad_to_deg(atan2(contact.at.y - SPEC.main_wheels.y, contact.at.z - SPEC.main_wheels.z))
			if angle < first:
				first = angle
				part = contact.part
	assert_str(part).is_equal("Engine")
	assert_float(first).is_between(12.5, 13.5)


func test_a_wingtip_strike_swings_the_jet_round_to_that_side(side: float, _test_parameters := [[1.0], [-1.0]]) -> void:
	var jet := _jet(2.0, 30.0 * side, 2.0, 0.0)
	jet.damage_model.rng.seed = 3
	var seen := {"tip": false, "turned": 0.0, "first": 0.0}
	var deepest := _run(jet, 1.5, func() -> void:
			for contact in jet.model.contacts:
				if contact.touching and contact.at.x * side > 4.0 and not seen.tip:
					seen.tip = true
					seen.first = jet.model.rates.y * side
			seen.turned += jet.model.rates.y * side * STEP)
	prints("Wingtip strike: yaw rate", seen.first, "turned", rad_to_deg(seen.turned), "sunk", deepest, "alive", jet.alive, jet.damage_model.lost)
	assert_bool(seen.tip).is_true()
	assert_float(seen.first).is_greater(0.0)
	assert_float(seen.turned).is_greater(deg_to_rad(3.0))
	assert_float(deepest).is_less(SUNK)


func test_a_hard_wingtip_strike_breaks_the_tip_and_a_soft_one_does_not() -> void:
	for blow: float in [1.0, 7.0]:
		var damage := DamageModel.new(SPEC.damage, FlightModel.new(SPEC))
		damage.scrape("WingTipRight", blow, 0.0)
		assert_bool(damage.parts["WingTipRight"].gone).is_equal(blow > 5.0)
		assert_str(damage.lost).is_empty()


func test_a_gentle_belly_landing_on_grass_ends_in_a_damaged_jet_and_a_living_pilot(gear: float, stores: PackedScene,
		_test_parameters := [[0.0, null], [0.4, null], [0.0, GROUND_ATTACK]]) -> void:
	var jet := _jet(6.0, 0.0, 1.5, gear, 75.0, 60.0, stores)
	var ends := [0]
	jet.stranded.connect(func(_jet: Aircraft) -> void: ends[0] += 1)
	var start := jet.model.position
	var deepest := _run(jet, 30.0)
	prints("Belly landing: slid", jet.model.position.distance_to(start), "health", jet.health, "sunk", deepest, jet.damage_model.lost, jet.damage_model.warnings())
	assert_bool(jet.alive).is_true()
	assert_int(ends[0]).is_equal(1)
	assert_bool(jet.is_stranded).is_true()
	assert_float(jet.model.velocity.length()).is_less(0.1)
	assert_float(jet.health).is_between(50.0, 98.0)
	assert_bool(jet.model.running()).is_false()
	assert_float(jet.rearming).is_equal(0.0)
	assert_float(deepest).is_less(SUNK)
	jet.model.toggle_gear()
	assert_bool(jet.model.gear_down).is_false()


func test_a_belly_landing_on_the_runway_is_repaired_and_rearmed(gear: float, stores: PackedScene,
		_test_parameters := [[0.0, null], [0.4, null], [0.0, GROUND_ATTACK]]) -> void:
	for dice in 5:
		var jet := _jet(6.0, 0.0, 1.5, gear, 75.0, 0.0, stores)
		jet.damage_model.rng.seed = dice
		jet.flares = 3
		var ends := [0, 0]
		jet.stranded.connect(func(_jet: Aircraft) -> void: ends[0] += 1)
		jet.rearmed.connect(func() -> void: ends[1] += 1)
		var waited := 0.0
		for i in roundi(60.0 / STEP):
			jet._physics_process(STEP)
			waited += STEP if jet.rearming > 0.0 else 0.0
			if ends[1] > 0 or not jet.alive:
				break
		assert_bool(jet.alive).override_failure_message("Seed %d: %s" % [dice, jet.damage_model.lost]).is_true()
		assert_array(ends).is_equal([0, 1])
		assert_float(waited).is_equal_approx(20.0, 0.1)
		assert_float(jet.health).is_equal(jet.spec.max_health)
		assert_int(jet.flares).is_equal(jet.spec.flares)
		assert_bool(jet.model.gear_lost).is_false()
		jet.stand(Airbase.runway_start())
		_run(jet, 3.0)
		assert_bool(jet.model.on_wheels()).is_true()
		assert_bool(jet.model.running()).is_true()
		assert_float(jet.rearming).is_equal(0.0)


func test_a_jet_without_a_wingtip_lies_on_what_is_left_of_the_wing() -> void:
	var jet := _jet(4.0, 15.0, 1.0, 0.0, 60.0)
	jet.damage_model._break_wing(2, "Right")
	jet._feel_damage()
	var deepest := _run(jet, 20.0)
	prints("Without a wingtip: sunk", deepest, "bank", rad_to_deg(asin(-jet.model.basis.x.y)), "alive", jet.alive)
	assert_bool(jet.alive).is_true()
	assert_float(deepest).is_less(SUNK)


func test_a_hard_belly_landing_destroys_the_jet() -> void:
	var jet := _jet(6.0, 0.0, 9.0, 0.0)
	_run(jet, 2.0)
	assert_bool(jet.alive).is_false()


## The figures were recorded on 2026-12-31, before the airframe could touch the ground.
func test_a_normal_landing_and_take_off_are_as_they_were(braking: bool, chute: bool, seconds: float, metres: float,
		_test_parameters := [[false, false, 60.0167, 3661.429], [true, false, 20.8833, 849.4256], [false, true, 60.0167, 1461.619],
		[true, true, 14.0833, 480.1248]]) -> void:
	var model := FlightModel.new(SPEC)
	model.load_mass = 700.0
	model.position = Vector3(0.0, 2.1, 0.0)
	model.basis = Basis(Vector3.RIGHT, deg_to_rad(8.0))
	model.velocity = Vector3(0.0, -1.5, -78.0)
	model.gear_down = true
	model.gear = 1.0
	model.flap_setting = FlightModel.Flaps.LANDING
	model.flaps = 1.0
	model.throttle = 0.0
	model.braking = braking
	model.pavement = 0.0
	var time := 0.0
	while time < 60.0 and model.velocity.length() > 0.5:
		if chute and model.on_wheels() and model.chute == FlightModel.Chute.PACKED:
			model.toggle_chute()
		model.step(STEP, Instructor.taxi(model, Vector3.FORWARD) if model.on_wheels() else Vector3.ZERO)
		time += STEP
	assert_float(time).is_equal_approx(seconds, 0.02)
	assert_float(-model.position.z).is_equal_approx(metres, 0.05)


func test_a_normal_take_off_is_as_it_was() -> void:
	var model := FlightModel.new(SPEC)
	model.load_mass = 700.0
	model.position = Vector3(0.0, 1.66, 0.0)
	model.gear_down = true
	model.gear = 1.0
	model.flap_setting = FlightModel.Flaps.TAKE_OFF
	model.flaps = model.chosen_flaps()
	model.throttle = FlightModel.MAX_THROTTLE
	model.pavement = 0.0
	var time := 0.0
	while model.position.y < 20.0 and time < 40.0:
		var aim := Vector3(0.0, tan(deg_to_rad(10.0)) if model.velocity.length() > 75.0 else 0.0, -1.0).normalized()
		model.step(STEP, Instructor.taxi(model, aim) if model.on_wheels() else Instructor.steer(model, aim, true))
		time += STEP
	assert_float(time).is_equal_approx(13.0667, 0.02)
	assert_float(-model.position.z).is_equal_approx(728.0641, 0.05)


func test_slow_on_the_grass_it_rolls_heavily_and_does_not_rearm_there() -> void:
	var jet := _jet(0.0, 0.0, 0.5, 1.0, 7.0, 60.0)
	jet.flares = 3
	var start := jet.model.position
	var deepest := _run(jet, 12.0)
	assert_bool(jet.model.gear_lost).is_false()
	assert_float(jet.model.velocity.length()).is_less(0.05)
	assert_float(jet.model.position.distance_to(start)).is_less(20.0)
	assert_int(jet.flares).is_equal(3)
	assert_float(deepest).is_less(SUNK)


func test_water_a_mountainside_and_a_building_destroy_it() -> void:
	var sea := Vector3(-Terrain.HALF_SIZE + 500.0, 1.6, 0.0)
	assert_float(_terrain.surface_at(sea)).is_equal(0.0)
	var steep := Vector3.ZERO
	for x in range(0, 15000, 100): # the steepest ground on a line through the mountains in the east
		var at := Vector3(x, 0.0, -4000.0)
		if steep == Vector3.ZERO or _terrain.ground_below(at).normal.y < _terrain.ground_below(steep).normal.y:
			steep = at
	var wall := _terrain.ground_below(steep)
	assert_float(wall.normal.y).is_less(0.95)
	var uphill := -Vector3(wall.normal.x, 0.0, wall.normal.z).normalized()
	var hangar := Airbase.frame() * Vector3(-342.0, 4.0, 40.0)
	assert_bool(_terrain.building_at(hangar)).is_true()
	assert_bool(_terrain.building_at(Airbase.middle() + Vector3.UP)).is_false()
	for run: Array in [[sea, Vector3.RIGHT], [Vector3(steep.x, _terrain.surface_at(steep) + 8.0, steep.z), uphill],
			[hangar + Airbase.frame().basis.x * 80.0, -Airbase.frame().basis.x]]:
		var jet := _jet(0.0, 0.0, 0.0, 0.0)
		jet.model.position = run[0]
		jet.model.basis = Basis.looking_at(run[1])
		jet.model.velocity = run[1] * 80.0 + Vector3.DOWN
		_run(jet, 2.0)
		assert_bool(jet.alive).override_failure_message("survived at %s" % run[0]).is_false()


func test_a_jet_that_was_shot_down_still_explodes_on_the_ground() -> void:
	var jet := _jet(0.0, 0.0, 1.0, 0.0)
	var places := []
	jet.crashed.connect(func(at: Vector3) -> void: places.append(at))
	jet._go_down()
	for i in 120:
		if places.is_empty():
			jet._physics_process(STEP)
	assert_int(places.size()).is_equal(1)


func test_an_aircraft_without_contact_points_crashes_as_it_always_did() -> void:
	var mig: Aircraft = auto_free(MIG.instantiate())
	mig.terrain = _terrain
	mig.launch(Airbase.frame().translated_local(Vector3(0.0, 3.0, 0.0)), 100.0)
	mig.model.velocity.y = -1.0
	add_child(mig)
	mig.set_physics_process(false)
	assert_array(mig.model.contacts).is_empty()
	for i in 600:
		if mig.alive:
			mig._physics_process(STEP)
	assert_bool(mig.alive).is_false()
	assert_float(mig.model.position.y - _terrain.height_at(mig.model.position.x, mig.model.position.z)).is_between(0.5, 1.0)
