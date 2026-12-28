extends GdUnitTestSuite
## Unit tests for the ground attack loadout, its targeting pod and the ground targets (src/combat/).

const F16 := preload("res://src/aircraft/f16am.tscn")
const LOADOUT := preload("res://src/aircraft/f16am_ground_attack.tscn")
const TANK := preload("res://src/combat/targets/tank.tscn")
const WAREHOUSE := preload("res://src/combat/targets/warehouse.tscn")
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
	_plane = auto_free(F16.instantiate())
	_plane.fit(LOADOUT)
	_plane.terrain = _terrain
	_plane.heat = _heat
	_plane.launch(Transform3D(Basis.IDENTITY, SEA), 250.0)
	add_child(_plane)
	_plane.set_physics_process(false)


func _target(scene: PackedScene, ahead: float) -> GroundTarget:
	var target: GroundTarget = auto_free(scene.instantiate())
	target.position = Vector3(SEA.x, 0.0, -ahead)
	add_child(target)
	_heat.ground_targets.append(target)
	return target


func _choose(title: String) -> void:
	for i in 3:
		if _plane.chosen == null or _plane.chosen.title != title:
			_plane.choose_next()
	assert_str(_plane.chosen.title).is_equal(title)


func _look_at(at: Vector3) -> void:
	_plane.pod.follow((at - _plane.pod.eye()).normalized())
	_plane.pod.track(STEP)


## Runs what was launched until it has gone off.
func _fly_out() -> void:
	var weapon := _heat.get_child(0) as GroundWeapon
	for i in roundi(120.0 / STEP):
		if weapon.is_queued_for_deletion():
			return
		weapon._physics_process(STEP)
	fail("still flying")


func test_carries_two_sidewinders_two_amraams_six_mavericks_two_bombs_and_a_pod() -> void:
	assert_int(_plane.missiles.size()).is_equal(2)
	assert_int(_plane.radar_missiles.size()).is_equal(2)
	var titles := _plane.ground_weapons.map(func(weapon: GroundWeapon) -> String: return weapon.spec.title)
	assert_int(titles.count("AGM-65D")).is_equal(6)
	assert_int(titles.count("GBU-62 JDAM-ER")).is_equal(2)
	assert_object(_plane.pod).is_not_null()
	assert_float(_plane.model.load_mass).is_equal_approx(2 * 84.46 + 2 * 156.49 + 6 * 226.8 + 2 * 289.72, 0.1)


func test_next_weapon_goes_round_and_skips_what_is_used_up() -> void:
	var seen := []
	for i in 4:
		_plane.choose_next()
		seen.append(_plane.chosen.title if _plane.chosen != null else "")
	assert_array(seen).is_equal(["AIM-120A", "AGM-65D", "GBU-62 JDAM-ER", ""])
	_plane.ground_weapons = _plane.ground_weapons.filter(func(weapon: GroundWeapon) -> bool: return not weapon.spec.needs_lock)
	_plane.choose_next()
	_plane.choose_next()
	assert_str(_plane.chosen.title).is_equal("GBU-62 JDAM-ER")


func test_munitions_counts_every_kind_and_keeps_the_used_up_ones() -> void:
	_plane.ground_weapons = _plane.ground_weapons.filter(func(weapon: GroundWeapon) -> bool: return weapon.spec.needs_lock)
	assert_array(_plane.munitions().values()).is_equal([2, 2, 6, 0])


func test_maverick_locks_first_then_launches_and_destroys_a_tank() -> void:
	var tank := _target(TANK, 6000.0)
	_choose("AGM-65D")
	_look_at(tank.centre())
	_plane.press_launch()
	assert_bool(_plane.pod.locked).is_true()
	assert_int(_plane.ground_weapons.size()).is_equal(8)
	_plane.press_launch()
	assert_bool(_plane.pod.locked).is_false()
	assert_int(_plane.ground_weapons.size()).is_equal(7)
	_fly_out()
	assert_bool(tank.alive).is_false()


func test_maverick_follows_a_moving_tank() -> void:
	var tank := _target(TANK, 6000.0)
	tank.settle(_terrain)
	tank.drive([Vector2(SEA.x + 1000.0, -6000.0)] as Array[Vector2], 6.0)
	_choose("AGM-65D")
	_look_at(tank.centre())
	_plane.press_launch()
	_plane.press_launch()
	var weapon := _heat.get_child(0) as GroundWeapon
	for i in roundi(60.0 / STEP):
		if weapon.is_queued_for_deletion():
			break
		tank._physics_process(STEP)
		weapon._physics_process(STEP)
	assert_float(tank.position.x).is_greater(SEA.x + 50.0)
	assert_bool(tank.alive).is_false()


func test_pod_does_not_pick_up_friendly_vehicles_but_blasts_hurt_them() -> void:
	var friend := _target(TANK, 6000.0)
	friend.team = 0
	_look_at(friend.centre())
	assert_object(_plane.pod.target).is_null()
	_heat.blast(friend.centre(), load("res://src/combat/gbu62.tres"), _plane)
	assert_bool(friend.alive).is_false()


func test_vehicles_shoot_the_nearest_foe_in_reach_until_it_is_destroyed() -> void:
	var shooter := _target(TANK, 6000.0)
	var near := _target(TANK, 6500.0)
	var far := _target(TANK, 6700.0)
	var beyond := _target(TANK, 7000.0)
	shooter.fight([beyond, far, near] as Array[GroundTarget], 800.0, 60.0, 10.0, 0.5)
	for i in 40: # shots at 5, 15, 25 and 35 s
		shooter._physics_process(1.0)
	assert_bool(near.alive).is_false()
	assert_bool(far.alive).is_false()
	assert_float(beyond.health).is_equal(beyond.max_health)


func test_wrecked_vehicle_stops_smoking_after_twenty_seconds_and_a_building_does_not() -> void:
	var tank := _target(TANK, 6000.0)
	var warehouse := _target(WAREHOUSE, 6500.0)
	Engine.time_scale = 20.0
	tank.hit(tank.max_health)
	warehouse.hit(warehouse.max_health)
	await get_tree().create_timer(15.0).timeout
	var smoked: bool = tank.get_node("Smoke").emitting
	await get_tree().create_timer(10.0).timeout
	Engine.time_scale = 1.0
	assert_bool(smoked).is_true()
	assert_bool(tank.get_node("Smoke").emitting).is_false()
	assert_bool(warehouse.get_node("Smoke").emitting).is_true()


func test_unlocked_pod_follows_the_nose_again_unless_it_is_looked_through() -> void:
	var tank := _target(TANK, 6000.0)
	for watched: bool in [false, true]:
		_plane.pod.watched = watched
		_look_at(tank.centre())
		_plane.pod.toggle_lock()
		assert_bool(_plane.pod.held).is_true()
		_plane.pod.toggle_lock()
		assert_bool(_plane.pod.held).is_equal(watched)


func test_maverick_does_nothing_without_a_target() -> void:
	_choose("AGM-65D")
	_look_at(Vector3(SEA.x, 0.0, -6000.0))
	_plane.pod.toggle_lock()
	_plane.press_launch()
	_plane.press_launch()
	assert_int(_plane.ground_weapons.size()).is_equal(8)


func test_bomb_glides_to_the_point_and_destroys_a_warehouse() -> void:
	var warehouse := _target(WAREHOUSE, 8000.0)
	_choose("GBU-62 JDAM-ER")
	_look_at(warehouse.centre())
	assert_str(_plane.hold_fire()).is_equal("")
	_plane.press_launch()
	_fly_out()
	assert_bool(warehouse.alive).is_false()


func test_bomb_drops_on_bare_ground_at_the_first_press() -> void:
	_choose("GBU-62 JDAM-ER")
	_look_at(Vector3(SEA.x, 0.0, -8000.0))
	_plane.press_launch()
	assert_int(_plane.ground_weapons.size()).is_equal(7)


func test_blast_hurts_less_further_away_and_not_beyond_its_reach() -> void:
	var near := _target(TANK, 5000.0)
	var far := _target(TANK, 5100.0)
	var spec: GroundWeaponSpec = load("res://src/combat/gbu62.tres")
	_heat.blast(Vector3(SEA.x + 25.0, 0.0, -5000.0), spec, _plane)
	assert_float(near.health).is_between(1.0, near.max_health - 1.0)
	assert_float(far.health).is_equal(far.max_health)


func test_launch_is_refused_out_of_range_and_off_the_nose() -> void:
	_choose("AGM-65D")
	var tank := _target(TANK, 19000.0)
	_look_at(tank.centre())
	_plane.pod.toggle_lock()
	assert_str(_plane.hold_fire()).is_equal("OUT OF RANGE")
	tank.position.z = -5000.0
	_plane.model.basis = Basis(Vector3.UP, 0.8)
	assert_str(_plane.hold_fire()).is_equal("TURN TOWARDS IT")


func test_pod_turned_by_hand_stays_on_its_spot_while_the_jet_moves() -> void:
	_look_at(Vector3(SEA.x, 0.0, -8000.0))
	_plane.pod.turn(Vector2(0.02, 0.0))
	var spot := _plane.pod.point
	_plane.model.position.z -= 2000.0
	_plane.pod.follow(Vector3.UP)
	_plane.pod.track(STEP)
	assert_vector(_plane.pod.point).is_equal(spot)
	assert_float(_plane.pod.look.angle_to(spot - _plane.pod.eye())).is_less(0.001)


func test_pod_returns_to_the_point_of_interest_after_a_lock_and_after_it_was_out_of_reach() -> void:
	var tank := _target(TANK, 6000.0)
	var interest := Vector3(SEA.x, 0.0, -9000.0)
	_look_at(tank.centre())
	_plane.pod.watched = true
	_plane.pod.toggle_lock()
	_plane.interest = interest
	_plane.pod.track(STEP)
	assert_vector(_plane.pod.point).is_equal(tank.centre())
	_plane.pod.unlock()
	_plane.pod.track(STEP)
	assert_vector(_plane.pod.point).is_equal(interest)
	_plane.model.basis = Basis(Vector3.UP, PI)
	_plane.pod.track(STEP)
	assert_bool(_plane.pod.held).is_false()
	_plane.pod.follow(Vector3.BACK)
	_plane.pod.track(STEP)
	assert_vector(_plane.pod.look).is_equal(Vector3.BACK)
	_plane.model.basis = Basis.IDENTITY
	_plane.pod.track(STEP)
	assert_vector(_plane.pod.point).is_equal(interest)


func test_rearming_brings_every_weapon_back() -> void:
	_plane.ground_weapons.pop_front().free()
	_plane.missiles.pop_front().free()
	_plane.radar_missiles.pop_front().free()
	_plane.rearm()
	assert_int(_plane.missiles.size()).is_equal(2)
	assert_int(_plane.radar_missiles.size()).is_equal(2)
	assert_int(_plane.ground_weapons.size()).is_equal(8)


func test_line_of_sight_meets_the_ground_it_can_see() -> void:
	_terrain.generate()
	var from := Vector3(9100.0, 3000.0, 4000.0)
	var at := _terrain.meet(from, (Vector3(9100.0, 230.0, -3400.0) - from).normalized(), 25000.0)
	assert_float(at.y).is_equal_approx(_terrain.height_at(at.x, at.z), 0.5)
	assert_bool(_terrain.meet(from, Vector3.UP, 25000.0).is_finite()).is_false()
