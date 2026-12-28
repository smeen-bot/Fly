extends GdUnitTestSuite
## Unit tests for heat-seeking missiles, their seekers and flares (src/combat/). Ranges are War Thunder's.

const F16 := preload("res://src/aircraft/f16am.tscn")
const MIG := preload("res://src/aircraft/mig29.tscn")
const STEP := 1.0 / 60.0
## Off the edge of the terrain, over open sea.
const SEA := Vector3(30000.0, 1000.0, 0.0)

var _terrain: Terrain
var _heat: HeatField


## Flies on by itself in a straight line, or in a level turn, at a steady speed.
class Drone:
	var me: Aircraft
	var turn_rate := 0.0

	func fly(delta: float) -> void:
		me.model.velocity = me.model.velocity.rotated(Vector3.UP, turn_rate * delta)
		me.model.basis = Basis.looking_at(me.model.velocity)
		me.model.position += me.model.velocity * delta
		me.transform = Transform3D(me.model.basis, me.model.position)
		me._release_countermeasures(delta)


func before_test() -> void:
	_terrain = auto_free(Terrain.new())
	_heat = auto_free(HeatField.new())
	_heat.terrain = _terrain
	add_child(_heat)


func _aircraft(scene: PackedScene, team: int, at: Vector3, heading := 0.0, speed := 306.0) -> Aircraft:
	var aircraft: Aircraft = auto_free(scene.instantiate())
	aircraft.team = team
	aircraft.terrain = _terrain
	aircraft.heat = _heat
	aircraft.launch(Transform3D(Basis(Vector3.UP, heading), at), speed)
	aircraft.model.thrust = aircraft.spec.dry_thrust
	add_child(aircraft)
	_heat.aircraft.append(aircraft)
	return aircraft


## Runs the seeker of the next missile for a while, with the aircraft standing still.
func _search(aircraft: Aircraft, seconds: float) -> Seeker.State:
	for i in roundi(seconds / STEP):
		aircraft.seeker().search(STEP, _heat, aircraft)
	return aircraft.seeker().state


## Locks, launches and flies until the missile is gone. True if it hit the target.
func _shoot(shooter: Aircraft, target: Aircraft, turn_rate := 0.0, flares := false, seconds := 25.0) -> bool:
	assert_int(_search_after_switch_on(shooter)).is_equal(Seeker.State.LOCKED)
	var missile := shooter.missiles[0]
	shooter.press_launch()
	assert_object(missile.get_parent()).is_same(_heat)
	var drone := Drone.new()
	drone.me = target
	for i in roundi(seconds / STEP):
		if target.health < target.spec.max_health or missile.is_queued_for_deletion():
			break
		drone.turn_rate = turn_rate
		target.flaring = flares
		drone.fly(STEP)
		missile._physics_process(STEP)
		for flare: Flare in _heat.flares():
			flare._physics_process(STEP)
	return target.health < target.spec.max_health


func _search_after_switch_on(aircraft: Aircraft) -> Seeker.State:
	aircraft.seeker().switch_on()
	return _search(aircraft, 1.2)


func test_launch_button_starts_the_seeker_then_waits_for_a_lock_then_fires() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	shooter.press_launch()
	assert_int(shooter.seeker().state).is_equal(Seeker.State.COOLING)
	assert_int(_search(shooter, 0.9)).is_equal(Seeker.State.COOLING)
	assert_int(_search(shooter, 0.2)).is_equal(Seeker.State.SEARCHING)
	shooter.press_launch() # nothing in view: must not fire
	assert_int(shooter.missiles.size()).is_equal(2)
	_aircraft(MIG, 1, SEA + Vector3.FORWARD * 2000.0)
	assert_int(_search(shooter, 0.1)).is_equal(Seeker.State.LOCKED)
	shooter.press_launch()
	assert_int(shooter.missiles.size()).is_equal(1)
	assert_int(shooter.seeker().state).is_equal(Seeker.State.OFF)


func test_seeker_button_turns_it_on_and_off() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	shooter.toggle_seeker()
	assert_int(shooter.seeker().state).is_equal(Seeker.State.COOLING)
	shooter.toggle_seeker()
	assert_int(shooter.seeker().state).is_equal(Seeker.State.OFF)


func test_seeker_shuts_down_when_its_working_time_is_over() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	shooter.toggle_seeker()
	assert_int(_search(shooter, 20.5)).is_equal(Seeker.State.SEARCHING)
	assert_int(_search(shooter, 1.0)).is_equal(Seeker.State.OFF)


func test_lock_range_is_long_from_behind_and_short_from_the_front(ahead: float, heading: float, locks: bool,
		_test_parameters := [[10500.0, 0.0, true], [12000.0, 0.0, false], [2900.0, PI, true], [3300.0, PI, false]]) -> void:
	var shooter := _aircraft(F16, 0, SEA)
	_aircraft(F16, 1, SEA + Vector3.FORWARD * ahead, heading)
	assert_bool(_search_after_switch_on(shooter) == Seeker.State.LOCKED).is_equal(locks)


func test_only_sees_inside_its_field_of_view_until_locked_then_follows_to_40_degrees() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	var target := _aircraft(MIG, 1, SEA + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(3.0)) * 2000.0)
	target.model.velocity = Vector3.ZERO
	shooter.model.velocity = Vector3.ZERO
	assert_int(_search_after_switch_on(shooter)).is_equal(Seeker.State.SEARCHING)
	shooter.model.basis = Basis(Vector3.UP, deg_to_rad(3.0))
	assert_int(_search(shooter, 0.1)).is_equal(Seeker.State.LOCKED)
	shooter.model.basis = Basis(Vector3.UP, deg_to_rad(40.0))
	assert_int(_search(shooter, 0.1)).is_equal(Seeker.State.LOCKED)
	shooter.model.basis = Basis(Vector3.UP, deg_to_rad(45.0))
	assert_int(_search(shooter, 0.1)).is_equal(Seeker.State.SEARCHING)


func test_ground_and_sun_hide_a_target() -> void:
	_terrain.generate()
	var shooter := _aircraft(F16, 0, Vector3(0.0, 4000.0, 0.0))
	var target := _aircraft(MIG, 1, Vector3(0.0, 4000.0, -2000.0))
	assert_int(_search_after_switch_on(shooter)).is_equal(Seeker.State.LOCKED)
	_heat.sun = auto_free(Node3D.new())
	add_child(_heat.sun)
	_heat.sun.basis = Basis.looking_at(Vector3.BACK) # shines from straight ahead
	assert_int(_search_after_switch_on(shooter)).is_equal(Seeker.State.SEARCHING)
	_heat.sun = null
	var low := _terrain.height_at(0.0, 0.0) - 50.0
	shooter.model.position.y = low
	target.model.position.y = low
	assert_int(_search_after_switch_on(shooter)).is_equal(Seeker.State.SEARCHING)


## War Thunder's launch table for the AIM-9M: 3033 m, tail chase at 1000 m, both at Mach 0.9.
func test_tail_chase_reach_matches_war_thunder(ahead: float, hits: bool,
		_test_parameters := [[2850.0, true], [3400.0, false]]) -> void:
	var shooter := _aircraft(F16, 0, SEA)
	var target := _aircraft(F16, 1, SEA + Vector3.FORWARD * ahead)
	assert_bool(_shoot(shooter, target)).is_equal(hits)


func test_hits_a_turning_target() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	var target := _aircraft(MIG, 1, SEA + Vector3.FORWARD * 1500.0, 0.0, 250.0)
	assert_bool(_shoot(shooter, target, 0.2)).is_true() # 5 g


func test_a_few_flares_do_not_fool_the_aim9m_but_flares_and_a_hard_turn_do() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	var straight := _aircraft(MIG, 1, SEA + Vector3.FORWARD * 1500.0, 0.0, 250.0)
	straight.flares = 4
	assert_bool(_shoot(shooter, straight, 0.0, true)).is_true()
	_heat.aircraft.erase(straight)
	for flare in _heat.flares():
		flare.free()
	var turning := _aircraft(MIG, 1, SEA + Vector3.FORWARD * 2000.0, 0.0, 250.0)
	turning.model.thrust = turning.spec.idle_thrust
	assert_bool(_shoot(shooter, turning, 0.3, true)).is_false()


func test_flares_fool_the_r73_when_the_engine_is_idle() -> void:
	var shooter := _aircraft(MIG, 1, SEA)
	var target := _aircraft(F16, 0, SEA + Vector3.FORWARD * 1500.0, 0.0, 250.0)
	assert_bool(_shoot(shooter, target)).is_true()
	_heat.aircraft.erase(target)
	var cool := _aircraft(F16, 0, SEA + Vector3.FORWARD * 1500.0, 0.0, 250.0)
	cool.model.thrust = cool.spec.idle_thrust
	assert_bool(_shoot(shooter, cool, 0.2, true)).is_false()


func test_firing_every_missile_leaves_the_jet_as_clean_as_it_was_tuned() -> void:
	var shooter := _aircraft(F16, 0, SEA)
	assert_float(shooter.model.load_mass).is_equal_approx(2 * 84.46 + 4 * 156.49, 0.1)
	_aircraft(MIG, 1, SEA + Vector3.FORWARD * 2000.0)
	for i in 2:
		_search_after_switch_on(shooter)
		shooter.press_launch()
	assert_array(shooter.missiles).is_empty()
	shooter.choose_next()
	for i in 240:
		shooter.radar.step(STEP, shooter, _heat)
	shooter.radar.toggle_lock(shooter.model.position)
	for i in 4:
		shooter.press_launch()
	assert_array(shooter.radar_missiles).is_empty()
	assert_str(shooter.hold_fire()).is_equal("NONE LEFT")
	shooter.press_launch()
	shooter.choose_next()
	assert_float(shooter.model.mass()).is_equal(shooter.spec.mass)
	assert_float(shooter.model.load_drag_area).is_equal(0.0)
	shooter.press_launch() # empty: nothing happens
	shooter.toggle_seeker()


func test_warns_of_a_missile_coming_closer_only() -> void:
	var shooter := _aircraft(MIG, 1, SEA)
	var target := _aircraft(F16, 0, SEA + Vector3.FORWARD * 1500.0)
	_search_after_switch_on(shooter)
	shooter.press_launch()
	var missile: Missile = _heat.get_child(0)
	assert_object(_heat.incoming(target, 5000.0)).is_null() # not faster than the target yet
	missile.velocity = Vector3.FORWARD * 700.0
	assert_object(_heat.incoming(target, 5000.0)).is_same(missile)
	assert_object(_heat.incoming(shooter, 5000.0)).is_null()
