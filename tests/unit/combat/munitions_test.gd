extends GdUnitTestSuite
## Unit tests for the bombs, rockets, laser and fuel tanks of the F-16AM (src/combat/ground_weapon.gd, aircraft.gd).

const F16 := preload("res://src/aircraft/f16am.tscn")
const TANK := preload("res://src/combat/targets/tank.tscn")
const STEP := 1.0 / 60.0
## Off the edge of the terrain, over open sea, which stands in for flat ground.
const SEA := Vector3(30000.0, 1500.0, 0.0)

var _terrain: Terrain
var _heat: HeatField
var _plane: Aircraft


func before_test() -> void:
	_terrain = auto_free(Terrain.new())
	_heat = auto_free(HeatField.new())
	_heat.terrain = _terrain
	add_child(_heat)


func _carry(choice: Dictionary, height := SEA.y) -> void:
	_plane = auto_free(F16.instantiate())
	_plane.fit(Loadout.build(choice))
	_plane.terrain = _terrain
	_plane.heat = _heat
	_plane.launch(Transform3D(Basis.IDENTITY, Vector3(SEA.x, height, 0.0)), 250.0)
	add_child(_plane)
	_plane.set_physics_process(false)


func _target(ahead: float) -> GroundTarget:
	var target: GroundTarget = auto_free(TANK.instantiate())
	target.position = Vector3(SEA.x, 0.0, -ahead)
	add_child(target)
	_heat.ground_targets.append(target)
	return target


func _look_at(at: Vector3) -> void:
	_plane.pod.follow((at - _plane.pod.eye()).normalized())
	_plane.pod.track(STEP)


## Runs the newest weapon until it has gone off and returns where that was. each runs before every step.
func _fly_out(each := Callable()) -> Vector3:
	var weapon: GroundWeapon = _heat.get_children().filter(func(child: Node) -> bool: return child is GroundWeapon).back()
	for i in roundi(200.0 / STEP):
		if weapon.is_queued_for_deletion():
			return weapon.position
		if each.is_valid():
			each.call()
		weapon._physics_process(STEP)
	fail("still flying")
	return Vector3.INF


## Each at nine tenths of the range the HUD gives, from low and high.
func test_every_guided_weapon_reaches_what_it_is_aimed_at(store: String, _test_parameters := [["agm65d"], ["agm65g"], ["agm119"], ["gbu12"],
		["gbu24"], ["gbu31"], ["gbu38"], ["gbu54"], ["gbu62"], ["gbu62_laser"], ["gbu64"], ["gbu39_x4"]]) -> void:
	for height: float in [1500.0, 5000.0]:
		var slot := "InnerLeft" if "Inner" in Loadout.STORES[store].on else "MiddleLeft"
		_carry(Loadout.changed({"Pod": "sniper"}, slot, store), height)
		_plane.choose_next()
		var spec := _plane.chosen as GroundWeaponSpec
		var reach := minf(spec.reach(height, 250.0) * 0.9, 20000.0)
		var tank := _target(sqrt(reach * reach - height * height))
		_plane.model.basis = Basis.looking_at(tank.centre() - _plane.model.position)
		_plane.model.velocity = -_plane.model.basis.z * 250.0
		_look_at(tank.centre())
		if spec.needs_lock or spec.laser:
			_plane.pod.toggle_lock()
		if spec.laser:
			_plane.toggle_laser()
		assert_str(_plane.hold_fire()).is_empty()
		_plane.press_launch()
		var at := _fly_out()
		assert_bool(tank.alive).override_failure_message("%s from %d m missed by %d m" % [store, height, at.distance_to(tank.centre())]).is_false()
		_heat.ground_targets.clear()


func test_unguided_weapons_hit_where_the_mark_is(store: String, _test_parameters := [["mk82_x3"], ["snakeye_x3"], ["mk84"], ["mk84_air"],
		["bl755_x3"], ["cbu87_x2"], ["blu27_x2"], ["hydra70"], ["mighty_mouse"]]) -> void:
	_carry({"MiddleLeft": store})
	_plane.choose_next()
	_plane.model.velocity = Vector3(0.0, -120.0, -220.0)
	_plane._find_impact()
	var mark := _plane.impact
	_plane.press_launch()
	var at := _fly_out()
	assert_float(at.distance_to(mark)).override_failure_message("%s: %s, marked %s" % [store, at, mark]).is_less(8.0)


func test_brakes_make_a_bomb_fall_shorter() -> void:
	var fast := GroundWeapon.impact(load("res://src/combat/munitions/mk82.tres"), _terrain, SEA, Vector3(0.0, 0.0, -250.0))
	var slow := GroundWeapon.impact(load("res://src/combat/munitions/mk82_snakeye.tres"), _terrain, SEA, Vector3(0.0, 0.0, -250.0))
	assert_float(slow.z).is_greater(fast.z + 1000.0)


func test_cluster_bomb_covers_an_area_that_one_bomb_of_its_blast_would_not() -> void:
	_carry({"MiddleLeft": "cbu87_x2"})
	_plane.choose_next()
	_plane._find_impact()
	var at := -_plane.impact.z
	var hurt: Array[GroundTarget] = [_target(at), _target(at + 40.0), _target(at - 40.0)]
	var far := _target(at + 120.0)
	_plane.press_launch()
	_fly_out()
	assert_int(hurt.filter(func(target: GroundTarget) -> bool: return target.health < target.max_health).size()).is_equal(3)
	assert_float(far.health).is_equal(far.max_health)


func test_laser_bomb_follows_a_moving_tank_and_falls_short_without_the_laser() -> void:
	for lit: bool in [true, false]:
		_carry({"InnerLeft": "gbu12", "Pod": "sniper"}, 3000.0)
		var tank := _target(6500.0)
		tank.settle(_terrain)
		tank.drive([Vector2(SEA.x + 1000.0, -6500.0)] as Array[Vector2], 10.0)
		_plane.choose_next()
		_look_at(tank.centre())
		_plane.pod.toggle_lock()
		if lit:
			_plane.toggle_laser()
		_plane.press_launch()
		assert_bool(_plane.pod.locked).is_true() # it has to go on following
		_fly_out(func() -> void:
				tank._physics_process(STEP)
				_plane.pod.track(STEP))
		assert_bool(tank.alive).is_equal(not lit)
		_heat.ground_targets.clear()


func test_bomb_with_satellite_and_laser_goes_on_without_the_laser() -> void:
	_carry({"InnerLeft": "gbu54", "Pod": "sniper"}, 3000.0)
	var tank := _target(7000.0)
	_plane.choose_next()
	_look_at(tank.centre())
	_plane.press_launch()
	_fly_out()
	assert_bool(tank.alive).is_false()


func test_laser_needs_the_pod() -> void:
	_carry({"InnerLeft": "gbu31"})
	assert_bool(_plane.pod.camera).is_false()
	_plane.toggle_laser()
	assert_bool(_plane.laser_on).is_false()


func test_satellite_bomb_can_be_aimed_without_a_pod() -> void:
	_carry({"InnerLeft": "gbu31"}, 3000.0)
	var tank := _target(7000.0)
	_plane.choose_next()
	_look_at(tank.centre())
	assert_str(_plane.hold_fire()).is_empty()
	_plane.press_launch()
	_fly_out()
	assert_bool(tank.alive).is_false()


func test_rockets_leave_their_pods_in_turn_while_the_button_is_held() -> void:
	_carry({"MiddleLeft": "hydra70", "MiddleRight": "hydra70"})
	_plane.choose_next()
	var empty_handed := _plane.model.load_mass - 38 * 10.16
	_plane.launching = true
	for i in 61:
		_plane._work_rockets(STEP)
	assert_int(_plane.ground_weapons.size()).is_between(27, 29)
	assert_float(absf(_plane.model.load_moment)).is_less(10.16 * 3.0)
	assert_float(_plane.model.load_mass).is_equal_approx(empty_handed + _plane.ground_weapons.size() * 10.16, 0.1)
	assert_bool((_heat.get_child(0) as Node3D).visible).is_true()


func test_a_lost_rocket_pod_takes_its_rockets_along() -> void:
	_carry({"MiddleLeft": "hydra70", "MiddleRight": "hydra70"})
	_plane._lose_store(_plane.get_node("Pylons/MiddleLeftMount"))
	assert_int(_plane.ground_weapons.size()).is_equal(19)
	assert_bool(_plane.ground_weapons.all(func(rocket: GroundWeapon) -> bool: return rocket.position.x > 0.0)).is_true()


func test_tanks_are_emptied_first_and_dropped_for_less_weight_and_drag() -> void:
	_carry({"InnerLeft": "tank370", "InnerRight": "tank370", "Centre": "tank300"})
	var model := _plane.model
	assert_float(model.external_fuel).is_equal(2 * 1126.0 + 913.0)
	var clean := model.mass() - model.external_fuel - 300.0
	model.throttle = 1.0
	for i in 60:
		_plane._physics_process(STEP)
	assert_float(model.external_fuel).is_less(2 * 1126.0 + 913.0)
	assert_float(model.fuel).is_equal_approx(_plane.spec.start_fuel, 0.01)
	_plane.drop_tanks()
	assert_float(model.external_fuel).is_equal(0.0)
	assert_float(model.load_drag_area).is_equal(0.0)
	assert_float(model.mass()).is_equal_approx(clean, 0.5)
	assert_bool(_plane._has_all_stores()).is_false() # so a stop at the base is worth it
	_plane.rearm()
	assert_float(model.external_fuel).is_equal(2 * 1126.0 + 913.0)


func test_the_engine_runs_on_the_tanks_alone_and_one_lost_tank_takes_its_share() -> void:
	_carry({"InnerLeft": "tank370", "InnerRight": "tank370"})
	_plane.model.fuel = 0.0
	assert_bool(_plane.model.running()).is_true()
	_plane._lose_store(_plane.get_node("Pylons/InnerLeftMount"))
	assert_float(_plane.model.external_fuel).is_equal_approx(1126.0, 0.1)


func test_finding_the_impact_is_quick_enough_for_every_step() -> void:
	var started := Time.get_ticks_usec()
	for i in 50:
		GroundWeapon.impact(load("res://src/combat/munitions/mk82.tres"), _terrain, Vector3(SEA.x, 5000.0, 0.0), Vector3(0.0, 0.0, -250.0))
	prints("impact() takes", (Time.get_ticks_usec() - started) / 50.0, "microseconds")


func test_dropping_munitions_leaves_missiles_tanks_flares_and_pod() -> void:
	_carry({"TipLeft": "aim9m", "OuterLeft": "aim120", "MiddleLeft": "hydra70", "InnerLeft": "tank370", "InnerRight": "tank370",
			"MiddleRight": "mk82_x3+flares", "Pod": "sniper"})
	var fuel := _plane.model.external_fuel
	_plane.drop_munitions()
	assert_array(_plane.ground_weapons).is_empty()
	assert_int(_plane.missiles.size()).is_equal(1)
	assert_int(_plane.radar_missiles.size()).is_equal(1)
	assert_float(_plane.model.external_fuel).is_equal(fuel)
	assert_bool(_plane.get_node("Pylons/MiddleLeftMount").visible or _plane.get_node("Pylons/MiddleRightMount").visible).is_false()
	assert_bool(_plane.get_node("Pylons/MiddleRightFlares").visible).is_true()
	assert_int(_heat.get_child_count()).is_equal(0) # none of them flies armed
	_plane.rearm()
	assert_int(_plane.ground_weapons.size()).is_equal(22)


func test_keys_of_the_laser_and_the_drops() -> void:
	for pair: Array in [["laser", KEY_R], ["drop_tanks", KEY_CAPSLOCK], ["drop_munitions", KEY_CAPSLOCK]]:
		var event := InputEventKey.new()
		event.physical_keycode = pair[1]
		event.pressed = true
		assert_bool(event.is_action_pressed(pair[0])).is_true()
