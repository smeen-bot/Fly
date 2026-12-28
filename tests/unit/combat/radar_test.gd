extends GdUnitTestSuite
## Unit tests for the radars and the active radar missiles (src/combat/radar*.gd). The figures are War Thunder's.

const F16 := preload("res://src/aircraft/f16am.tscn")
const MIG := preload("res://src/aircraft/mig29.tscn")
const STEP := 1.0 / 60.0
## Off the edge of the terrain, over open sea.
const SEA := Vector3(30000.0, 3000.0, 0.0)

var _terrain: Terrain
var _heat: HeatField


func before_test() -> void:
	_terrain = auto_free(Terrain.new())
	_heat = auto_free(HeatField.new())
	_heat.terrain = _terrain
	add_child(_heat)
	_heat.child_entered_tree.connect(func(child: Node) -> void: child.set_physics_process.call_deferred(false))


## ahead and up are metres from the middle of the sea. heading 0 flies away from there, PI towards it, PI / 2 across.
func _plane(scene: PackedScene, team: int, ahead := 0.0, heading := 0.0, up := 0.0) -> Aircraft:
	var plane: Aircraft = auto_free(scene.instantiate())
	plane.team = team
	plane.terrain = _terrain
	plane.heat = _heat
	plane.launch(Transform3D(Basis(Vector3.UP, heading), SEA + Vector3(0.0, up, -ahead)), 300.0)
	add_child(plane)
	plane.set_physics_process(false)
	_heat.aircraft.append(plane)
	return plane


## Runs only the radar, with everything standing where it is.
func _scan(plane: Aircraft, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		plane.radar.step(STEP, plane, _heat)


## Everything flies straight on until the missiles are gone.
func _play(seconds := 90.0) -> void:
	for i in roundi(seconds / STEP):
		var flying := _heat.get_children().filter(func(child: Node) -> bool: return child is RadarMissile and not child.is_queued_for_deletion())
		if flying.is_empty():
			return
		for plane in _heat.aircraft:
			plane.model.position += plane.model.velocity * STEP
			plane.radar.step(STEP, plane, _heat)
		for missile: RadarMissile in flying:
			missile._physics_process(STEP)


func _lock(shooter: Aircraft) -> void:
	_scan(shooter, 4.0)
	shooter.radar.toggle_lock(shooter.model.position)
	assert_int(shooter.radar.mode).is_equal(Radar.Mode.TRACK)


func _fire(shooter: Aircraft) -> RadarMissile:
	var missile := shooter.radar_missiles[0]
	shooter.chosen = missile.spec
	shooter.press_launch()
	return missile


func test_a_scan_finds_what_is_in_its_zone_and_forgets_what_leaves(ahead: float, up: float, found: bool, _test_parameters := [
		[40000.0, 0.0, true], [65000.0, 0.0, false], [20000.0, 3000.0, true], [20000.0, 8000.0, false]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, ahead, PI, up)
	_scan(me, 4.0)
	assert_bool(me.radar.contact_of(other) != null).is_equal(found)
	_heat.aircraft.erase(other)
	_scan(me, STEP)
	assert_array(me.radar.contacts).is_empty()


func test_turning_the_scan_up_finds_a_higher_target() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 20000.0, PI, 8000.0)
	me.radar.turn_up(22.0)
	_scan(me, 4.0)
	assert_int(me.radar.contacts.size()).is_equal(1)


func test_the_scan_goes_with_the_nose_but_stays_level_in_a_banked_dive(dive: float, level_found: bool, _test_parameters := [[5.0, true], [20.0, false], [65.0, false], [75.0, false]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1)
	me.model.position.y = 12000.0
	me.model.basis = Basis.from_euler(Vector3(deg_to_rad(-dive), 0.0, deg_to_rad(80.0)))
	other.model.position = me.model.position - me.model.basis.z * 8000.0
	other.model.velocity = me.model.basis.z * 300.0
	_scan(me, 4.0)
	assert_bool(me.radar.contact_of(other) != null).is_true()
	other.model.position = me.model.position + Vector3.FORWARD * 8000.0 # at the horizon, where the nose no longer points
	other.model.velocity = Vector3.BACK * 300.0
	me.radar.contacts.clear()
	_scan(me, 4.0)
	assert_bool(me.radar.contact_of(other) != null).is_equal(level_found) # the bank does not stand the zone's wide side up


## Turns an aircraft: degrees to the left, nose up and banked to the left.
func _turn(plane: Aircraft, yaw: float, pitch: float, bank: float) -> void:
	plane.model.basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(bank)))


## Finds a target in TWS and chooses it, which the scan then follows.
func _choose_in_tws(me: Aircraft) -> void:
	me.radar.toggle_tws()
	_scan(me, 2.0)
	me.radar.select_next(me.model.position)
	assert_object(me.radar.selected).is_not_null()


## The middle of the scan as a direction in the world.
func _scan_way(me: Aircraft) -> Vector3:
	return Radar.direction(me.radar.frame(me.model.basis), me.radar.centre())


func test_the_scan_finds_the_same_targets_however_the_aircraft_banks(bank: float, _test_parameters := [
		[0.0], [45.0], [-90.0], [90.0], [135.0], [180.0], [-179.0]]) -> void:
	var me := _plane(F16, 0)
	var aside := _plane(MIG, 1)
	var above := _plane(MIG, 1)
	for plane: Aircraft in [aside, above]:
		var way := Radar.direction(Basis.IDENTITY, Vector2(25.0, 0.0) if plane == aside else Vector2(0.0, 25.0))
		plane.model.position = me.model.position + way * 20000.0
		plane.model.velocity = way * -300.0
	_turn(me, 0.0, 0.0, bank)
	_scan(me, 8.0)
	assert_bool(me.radar.contact_of(aside) != null).is_true()
	assert_bool(me.radar.contact_of(above) != null).is_false()


func test_a_rolling_aircraft_does_not_turn_the_scan() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1)
	var way := Radar.direction(Basis.IDENTITY, Vector2(25.0, 0.0))
	other.model.position = me.model.position + way * 20000.0
	other.model.velocity = way * -300.0
	for i in roundi(8.0 / STEP):
		_turn(me, 0.0, 0.0, i * STEP * 250.0)
		_scan(me, STEP)
		assert_vector(me.radar.frame(me.model.basis).x).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)
		if i * STEP > 4.0:
			assert_object(me.radar.contact_of(other)).is_not_null()


func test_the_scan_does_not_snap_near_the_vertical() -> void:
	var radar := _plane(F16, 0).radar
	var last := Basis.IDENTITY
	for i in range(0, 3600): # a loop from level flight and back, in tenths of a degree
		var body := Basis(Vector3.RIGHT, deg_to_rad(i * 0.1))
		var now := radar.frame(body)
		assert_vector(now.z).is_equal_approx(body.z, Vector3.ONE * 0.001)
		assert_float(rad_to_deg(now.x.angle_to(last.x))).is_less(2.0)
		last = now


func test_close_combat_zones_bank_with_the_aircraft() -> void:
	var me := _plane(F16, 0)
	me.radar.toggle_acm()
	me.radar.next_zone() # vertical: 5 degrees to each side, up to 35 above the nose
	_turn(me, 0.0, 0.0, 90.0)
	var other := _plane(MIG, 1)
	other.model.position = me.model.position + Radar.direction(me.model.basis, Vector2(0.0, 25.0)) * 5000.0
	_scan(me, 2.0)
	assert_bool(me.radar.locked_on(other)).is_true()


func test_tws_keeps_scanning_around_the_chosen_target_while_the_aircraft_turns(yaw: float, pitch: float, bank: float, _test_parameters := [
		[30.0, 0.0, 0.0], [-30.0, 0.0, 0.0], [0.0, 40.0, 0.0], [0.0, -40.0, 0.0], [0.0, 0.0, 75.0], [0.0, 0.0, 180.0],
		[25.0, 20.0, 80.0], [-20.0, -25.0, 180.0]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 20000.0, PI, 500.0)
	_choose_in_tws(me)
	for i in 120: # two seconds to get there
		_turn(me, yaw * i / 119.0, pitch * i / 119.0, bank * i / 119.0)
		_scan(me, STEP)
	_scan(me, 12.0) # longer than a track lasts unseen
	var to_target := (other.model.position - me.model.position).normalized()
	assert_float(rad_to_deg(_scan_way(me).angle_to(to_target))).is_less(1.0)
	assert_float(me.radar.selected.age).is_less(me.radar.scan_zone().z + 0.1)
	assert_int(me.radar.mode).is_equal(Radar.Mode.TWS)
	assert_bool(me.radar.locked_on(other)).is_false()
	assert_vector(Vector2(me.radar.pan, me.radar.tilt)).is_equal(Vector2.ZERO)


func test_search_does_not_follow_the_chosen_target() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 20000.0, PI)
	_scan(me, 4.0)
	me.radar.select_next(me.model.position)
	_turn(me, 20.0, 0.0, 0.0)
	_scan(me, 2.0)
	assert_vector(me.radar.centre()).is_equal(Vector2.ZERO)
	assert_int(me.radar.mode).is_equal(Radar.Mode.SEARCH)


func test_the_scan_follows_only_as_far_as_the_antenna_turns_and_then_loses_the_target(yaw: float, pitch: float, bank: float, kept: bool, _test_parameters := [
		[50.0, 0.0, 0.0, true], [65.0, 0.0, 0.0, false], [-65.0, 0.0, 0.0, false], [0.0, -65.0, 0.0, false], [0.0, -65.0, 180.0, false],
		[65.0, 0.0, 90.0, false], [170.0, 0.0, 0.0, false]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 20000.0, PI)
	_choose_in_tws(me)
	_turn(me, yaw, pitch, bank)
	_scan(me, 3.0)
	assert_object(me.radar.contact_of(other)).is_not_null() # still remembered
	var off := Radar.bearing(me.model.basis, _scan_way(me))
	assert_float(absf(off.x)).is_less_equal(me.radar.spec.gimbal_side + 0.01)
	assert_float(off.y).is_between(-me.radar.spec.gimbal_down - 0.01, me.radar.spec.gimbal_up + 0.01)
	assert_float(me.radar.scan_area().position.x).is_greater_equal(-me.radar.spec.gimbal_side - 0.01)
	assert_float(me.radar.scan_area().end.x).is_less_equal(me.radar.spec.gimbal_side + 0.01)
	_scan(me, me.radar.spec.tws_memory + 1.0)
	assert_bool(me.radar.selected != null).is_equal(kept)
	assert_bool(me.radar.contact_of(other) != null).is_equal(kept)
	if not kept:
		assert_vector(me.radar.centre()).is_equal_approx(Vector2.ZERO, Vector2.ONE * 0.01)
		assert_int(me.radar.mode).is_equal(Radar.Mode.TWS)


func test_the_scan_returns_to_where_the_pilot_turned_it_when_the_target_is_gone() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 20000.0, PI)
	me.radar.turn_side(10.0)
	me.radar.turn_up(5.0)
	me.radar.toggle_tws()
	_scan(me, 2.0)
	me.radar.select_next(me.model.position)
	_scan(me, 1.0)
	assert_vector(me.radar.centre()).is_equal_approx(Vector2.ZERO, Vector2.ONE * 0.1)
	_heat.aircraft.erase(other)
	_scan(me, 1.0)
	assert_object(me.radar.selected).is_null()
	assert_vector(me.radar.centre()).is_equal_approx(Vector2(10.0, 5.0), Vector2.ONE * 0.01)


func test_the_scan_turns_to_the_next_target_at_the_antennas_rate_and_keeps_the_other_track() -> void:
	var me := _plane(F16, 0)
	for side: float in [-12.0, 12.0]:
		var other := _plane(MIG, 1)
		var way := Radar.direction(Basis.IDENTITY, Vector2(side, 0.0))
		other.model.position = me.model.position + way * (20000.0 + side * 100.0)
		other.model.velocity = way * -300.0
	_choose_in_tws(me)
	_scan(me, 1.0)
	assert_float(me.radar.centre().x).is_equal_approx(-12.0, 0.5)
	me.radar.select_next(me.model.position)
	_scan(me, 0.1)
	assert_float(me.radar.centre().x).is_equal_approx(-12.0 + me.radar.spec.slew * 0.1, 0.5)
	_scan(me, 12.0)
	assert_float(me.radar.centre().x).is_equal_approx(12.0, 0.5)
	assert_int(me.radar.contacts.size()).is_equal(2)


func test_centring_the_scan_in_tws_lets_go_of_the_chosen_target() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 20000.0, PI, 1000.0)
	_choose_in_tws(me)
	assert_bool(me.radar.follows()).is_true()
	me.radar.centre_scan()
	assert_bool(me.radar.follows()).is_false()
	_scan(me, 2.0)
	assert_vector(me.radar.centre()).is_equal(Vector2.ZERO)
	assert_int(me.radar.contacts.size()).is_equal(1)


## The HUD draws its box in the sky around target(), and the lines on the picture around selected.
func test_only_tws_and_a_lock_mark_the_chosen_target_in_the_sky() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 20000.0, PI)
	_plane(MIG, 1, 24000.0, PI)
	_scan(me, 4.0)
	for i in 2:
		me.radar.select_next(me.model.position)
		assert_object(me.radar.selected).is_not_null()
		assert_object(me.radar.target()).is_null()
	me.radar.toggle_tws()
	assert_object(me.radar.target()).is_same(me.radar.selected)
	var first := me.radar.selected
	me.radar.select_next(me.model.position)
	assert_object(me.radar.target()).is_same(me.radar.selected)
	assert_object(me.radar.target()).is_not_same(first)
	me.radar.toggle_tws()
	assert_object(me.radar.selected).is_not_null()
	assert_object(me.radar.target()).is_null()
	me.radar.toggle_lock(me.model.position)
	assert_object(me.radar.target()).is_same(me.radar.selected)


func test_a_notching_target_or_one_behind_a_mountain_is_lost_in_tws_too() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 20000.0, PI)
	_choose_in_tws(me)
	other.model.velocity = Vector3.RIGHT * 300.0
	_scan(me, 2.0)
	assert_object(me.radar.selected).is_not_null()
	_scan(me, me.radar.spec.tws_memory)
	assert_object(me.radar.selected).is_null()
	_terrain.generate()
	me.model.position = Vector3(0.0, 4000.0, 0.0)
	other.model.position = Vector3(0.0, 4000.0, -2000.0)
	other.model.velocity = Vector3.BACK * 300.0
	_scan(me, 4.0)
	me.radar.select_next(me.model.position)
	assert_object(me.radar.selected).is_not_null()
	me.model.position.y = _terrain.height_at(0.0, 0.0) - 50.0
	other.model.position.y = me.model.position.y
	_scan(me, me.radar.spec.tws_memory + 2.0)
	assert_array(me.radar.contacts).is_empty()


## The lines on the HUD are drawn from scan_area and direction, so those have to be where targets are found.
func test_the_scan_area_is_where_targets_are_found(pan: float, tilt: float, edge: Vector2, _test_parameters := [
		[0.0, 0.0, Vector2(1, 0)], [0.0, 0.0, Vector2(-1, 0)], [0.0, 0.0, Vector2(0, 1)], [0.0, 15.0, Vector2(0, 1)],
		[0.0, 15.0, Vector2(0, -1)], [20.0, 0.0, Vector2(1, 0)], [20.0, 0.0, Vector2(-1, 0)], [-20.0, 0.0, Vector2(-1, 0)]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 20000.0, PI)
	me.radar.turn_up(tilt)
	me.radar.turn_side(pan)
	var area := me.radar.scan_area()
	var frame := me.model.basis
	for inside: bool in [true, false]:
		var at := area.get_center() + edge * (area.size * 0.5 + Vector2.ONE * (-0.5 if inside else 0.5))
		var way := Radar.direction(frame, at)
		assert_vector(Radar.bearing(frame, way)).is_equal_approx(at, Vector2.ONE * 0.01)
		other.model.position = me.model.position + way * 20000.0
		other.model.velocity = way * -300.0
		me.radar.contacts.clear()
		_scan(me, 4.0)
		assert_bool(me.radar.contact_of(other) != null).is_equal(inside)


func test_the_scan_turns_sideways_only_as_far_as_the_antenna_reaches() -> void:
	var radar := _plane(F16, 0).radar
	radar.turn_side(-100.0)
	assert_float(radar.scan_area().position.x).is_equal_approx(-radar.spec.gimbal_side, 0.01)
	radar.next_zone() # narrow, so there is more room
	radar.turn_side(100.0)
	assert_float(radar.scan_area().end.x).is_equal_approx(radar.spec.gimbal_side, 0.01)
	radar.toggle_tws()
	assert_float(radar.scan_area().end.x).is_equal_approx(radar.spec.gimbal_side, 0.01)
	radar.toggle_tws()
	radar.next_zone()
	radar.next_zone() # as wide as the antenna turns
	assert_float(radar.pan).is_equal(0.0)


func test_a_big_aircraft_is_seen_from_further_away() -> void:
	var me := _plane(F16, 0)
	var other := _plane(F16, 1, 58000.0, PI)
	_scan(me, 4.0)
	assert_array(me.radar.contacts).is_empty()
	other.spec = other.spec.duplicate()
	other.spec.radar_area = 20.0
	_scan(me, 4.0)
	assert_int(me.radar.contacts.size()).is_equal(1)


func test_flying_across_hides_in_the_ground_echo_but_not_against_the_sky() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 20000.0, PI)
	_lock(me)
	other.model.velocity = Vector3.RIGHT * 300.0
	_scan(me, 1.0)
	assert_int(me.radar.mode).is_equal(Radar.Mode.TRACK) # remembers it for a moment
	_scan(me, 1.0)
	assert_int(me.radar.mode).is_equal(Radar.Mode.SEARCH)
	other.model.position.y += 2000.0
	_scan(me, 4.0)
	assert_int(me.radar.contacts.size()).is_equal(1)


func test_a_mountain_hides_a_target() -> void:
	_terrain.generate()
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1)
	me.model.position = Vector3(0.0, 4000.0, 0.0)
	other.model.position = Vector3(0.0, 4000.0, -2000.0)
	other.model.velocity = Vector3.BACK * 300.0
	_scan(me, 4.0)
	assert_int(me.radar.contacts.size()).is_equal(1)
	var low := _terrain.height_at(0.0, 0.0) - 50.0
	me.model.position.y = low
	other.model.position.y = low
	_scan(me, 10.0)
	assert_array(me.radar.contacts).is_empty()


func test_choosing_goes_round_the_enemies_nearest_first_and_skips_friends() -> void:
	var me := _plane(F16, 0)
	var far := _plane(MIG, 1, 20000.0, PI)
	var near := _plane(MIG, 1, 10000.0, PI)
	_plane(F16, 0, 5000.0, PI)
	_scan(me, 4.0)
	assert_int(me.radar.contacts.size()).is_equal(3)
	for expected: Aircraft in [near, far, near]:
		me.radar.select_next(me.model.position)
		assert_object(me.radar.selected.plane).is_same(expected)


func test_close_combat_mode_locks_the_nearest_by_itself_and_warns_it() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 5000.0, PI, 1500.0)
	me.radar.toggle_acm()
	_scan(me, 2.0)
	assert_int(me.radar.mode).is_equal(Radar.Mode.ACM) # 17 degrees up is outside the boresight
	me.radar.next_zone()
	_scan(me, 2.0)
	assert_bool(me.radar.locked_on(other)).is_true()


## Azimuth in degrees to the right of where the helmet points, and of where the enemy is.
@warning_ignore("unused_parameter")
func test_the_helmet_locks_what_it_points_at_within_the_antennas_reach(helmet: float, enemy: float, locks: bool, _test_parameters := [
		[45.0, 45.0, true], [45.0, 47.0, false], [0.0, 45.0, false], [66.0, 66.0, false]]) -> void:
	var me := _plane(F16, 0)
	var foe := _plane(MIG, 1)
	foe.model.position = me.model.position + Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(enemy)) * 5000.0 + Vector3.UP * 5.0
	me.helmet = Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(helmet))
	me.radar.toggle_acm(true)
	me.radar.toggle_acm(true)
	_scan(me, 1.0)
	assert_int(me.radar.mode).is_equal(Radar.Mode.ACM) # it waits to be asked
	me.radar.toggle_lock(me.model.position)
	_scan(me, 0.3)
	assert_bool(me.radar.locked_on(foe)).is_equal(locks)
	if not locks: # one look, and it waits again
		me.helmet = me.model.position.direction_to(foe.model.position)
		_scan(me, 1.0)
		assert_int(me.radar.mode).is_equal(Radar.Mode.ACM)


func test_the_helmet_mode_is_only_for_the_f16_in_the_cockpit() -> void:
	var me := _plane(F16, 0)
	me.radar.toggle_acm()
	me.radar.toggle_acm() # without a helmet, straight back out
	assert_int(me.radar.mode).is_equal(Radar.Mode.SEARCH)
	me.helmet = Vector3.FORWARD
	me.radar.toggle_acm(true)
	me.radar.toggle_acm(true)
	assert_bool(me.radar.helmet_aimed).is_true()
	me.helmet = Vector3.ZERO # out of the cockpit
	_scan(me, STEP)
	assert_int(me.radar.mode).is_equal(Radar.Mode.SEARCH)
	var mig := _plane(MIG, 1)
	mig.radar.toggle_acm(true)
	mig.radar.toggle_acm(true)
	assert_bool(mig.radar.helmet_aimed).is_false()


func test_a_shot_up_radar_goes_dead() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 10000.0, PI)
	me.damage_model.parts["Radar"].hit_points = 0.0
	_scan(me, 4.0)
	assert_int(me.radar.mode).is_equal(Radar.Mode.OFF)


func test_the_locked_target_draws_the_heat_seeker_off_the_nose() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 2500.0, 0.0, 900.0)
	me.radar.toggle_acm()
	me.radar.next_zone()
	_scan(me, 2.0)
	me.seeker().switch_on()
	for i in 80:
		me.seeker().search(STEP, _heat, me)
	assert_int(me.seeker().state).is_equal(Seeker.State.LOCKED)


func test_the_helmet_points_the_heat_seeker_within_its_gimbal_and_a_radar_lock_goes_first() -> void:
	var me := _plane(F16, 0)
	var seeker := me.seeker()
	seeker.switch_on()
	me.helmet = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(39.0))
	seeker.search(STEP, _heat, me)
	assert_vector(seeker.look).is_equal_approx(me.helmet, Vector3.ONE * 0.001)
	me.helmet = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(41.0))
	seeker.search(STEP, _heat, me)
	assert_vector(seeker.look).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)
	_plane(MIG, 1, 3000.0, 0.0, 300.0)
	_lock(me)
	me.helmet = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(30.0))
	seeker.search(STEP, _heat, me)
	assert_vector(seeker.look).is_equal_approx(me.model.position.direction_to(me.radar.selected.position), Vector3.ONE * 0.001)


func test_radar_missiles_need_a_target_from_a_lock_or_tws() -> void:
	var me := _plane(F16, 0)
	_plane(MIG, 1, 20000.0, PI)
	_scan(me, 4.0)
	me.radar.select_next(me.model.position)
	_fire(me)
	assert_int(me.radar_missiles.size()).is_equal(4)
	me.radar.toggle_tws()
	assert_object(_fire(me).target).is_not_null()
	assert_int(me.radar_missiles.size()).is_equal(3)
	assert_int(me.missiles.size()).is_equal(2)


func test_radar_missiles_hit_from_far_and_near_and_off_the_nose(scene: PackedScene, ahead: float, heading: float, up: float, _test_parameters := [
		[F16, 25000.0, PI, 0.0], [MIG, 25000.0, PI, 0.0], [F16, 4000.0, 0.0, 0.0], [MIG, 4000.0, 0.0, 0.0],
		[F16, 12000.0, PI, 1500.0], [MIG, 12000.0, PI, -800.0]]) -> void:
	var me := _plane(scene, 0)
	var other := _plane(MIG if scene == F16 else F16, 1, ahead, heading, up)
	_lock(me)
	var missile := _fire(me)
	_play()
	assert_float(other.health).is_less(other.spec.max_health)
	assert_bool(missile.homing).is_true()


func test_the_missile_finishes_alone_once_its_own_radar_sees_the_target() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 25000.0, PI)
	_lock(me)
	var missile := _fire(me)
	_play(2.0)
	assert_bool(missile.linked).is_true()
	assert_bool(missile.homing).is_false()
	assert_object(_heat.incoming(other, 5000.0, true)).is_null()
	_play(12.0)
	assert_bool(missile.homing).is_true()
	assert_object(_heat.incoming(other, 5000.0, true)).is_same(missile) # its warning system hears the missile's radar
	me.radar.switch_off()
	_play()
	assert_float(other.health).is_less(other.spec.max_health)


func test_tws_guides_missiles_to_two_targets_at_once() -> void:
	var me := _plane(F16, 0)
	var others: Array[Aircraft] = [_plane(MIG, 1, 20000.0, PI), _plane(MIG, 1, 24000.0, PI, 400.0)]
	me.radar.toggle_tws()
	_scan(me, 3.0)
	for i in 2:
		me.radar.select_next(me.model.position)
		_fire(me)
	_play()
	for other in others:
		assert_float(other.health).is_less(other.spec.max_health)


## Across its path and that of the jet behind it, which guides it too, or low over the ground. Flares do nothing.
func test_flying_across_or_low_beats_it_and_flares_do_not(how: String, hit: bool,
		_test_parameters := [["flares", true], ["across", false], ["low", false]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 12000.0, PI, -1000.0)
	_lock(me)
	var missile := _fire(me)
	_play(4.0)
	match how:
		"flares":
			for i in 8:
				_heat.drop_flare(other, 1.0)
		"across":
			other.model.velocity = missile.velocity.cross(Vector3.UP).normalized() * 300.0
		"low":
			other.model.position.y = 30.0
	if how == "across":
		for i in 60 * 40: # keeps turning to stay across the path, as a pilot would
			if missile.is_queued_for_deletion():
				break
			other.model.velocity = (missile.position - other.model.position).cross(Vector3.UP).normalized() * 300.0
			_play(STEP)
	else:
		_play()
	assert_bool(other.health < other.spec.max_health).is_equal(hit)


## towards is how fast the target comes at the missile, in m/s, while it flies across.
func test_the_notch_blinds_the_missile_and_the_launching_radar_no_longer_helps(towards: float, sees: bool,
		_test_parameters := [[0.0, false], [25.0, false], [35.0, true], [-35.0, true]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 12000.0, PI, -1000.0)
	_lock(me)
	var missile := _fire(me)
	_play(4.0)
	assert_bool(missile.homing).is_true()
	assert_bool(me.radar.locked_on(other)).is_true()
	assert_bool(missile.linked).is_false()
	var way := (missile.position - other.model.position).normalized()
	other.model.velocity = way.cross(Vector3.UP).normalized() * 300.0 + way * towards
	missile._locate(Radar.LOOK_INTERVAL)
	assert_bool(missile.homing).is_equal(sees)


## off is how many degrees beside the target the blind missile expects it.
func test_a_blind_missile_finds_the_target_again_only_near_where_it_expects_it(off: float, sees: bool,
		_test_parameters := [[10.0, true], [20.0, false]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 12000.0, PI, -1000.0)
	_lock(me)
	var missile := _fire(me)
	_play(4.0)
	missile.point = missile.position + (other.model.position - missile.position).rotated(Vector3.UP, deg_to_rad(off))
	missile._unseen = 20.0 # looks as widely as it can
	missile._locate(Radar.LOOK_INTERVAL)
	assert_bool(missile.homing).is_equal(sees)


func test_chaff_breaks_a_lock_only_while_flying_across_against_the_sky(heading: float, up: float, breaks: bool,
		_test_parameters := [[PI, 1500.0, false], [PI * 0.5, 1500.0, true], [PI * 0.5 + 0.12, 1500.0, false], [PI * 0.5 + 0.12, 0.0, false]]) -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 12000.0, PI, up)
	_lock(me)
	other.model.velocity = Vector3.FORWARD.rotated(Vector3.UP, heading) * 300.0 # 0.12 is 36 m/s towards it: outside the notch
	_scan(me, 2.0)
	assert_int(me.radar.mode).is_equal(Radar.Mode.TRACK)
	_heat.drop_chaff(other)
	_scan(me, 2.0)
	assert_bool(me.radar.mode != Radar.Mode.TRACK).is_equal(breaks)


func test_a_missile_goes_for_the_chaff_of_a_target_flying_across() -> void:
	var me := _plane(F16, 0)
	var other := _plane(MIG, 1, 8000.0, PI, 800.0)
	_lock(me)
	var missile := _fire(me)
	_play(1.0)
	other.model.velocity = Vector3.RIGHT * 300.0
	_play(0.2)
	assert_bool(missile.homing).is_true() # against the sky the notch alone does nothing
	_heat.drop_chaff(other)
	_play(0.2)
	assert_bool(missile.homing).is_true()
	assert_float(missile.course.length()).is_less(301.0)
	assert_float(missile.point.distance_to(_heat.chaff_over(other, missile.position, 20.0).position)).is_less(100.0)
	other.flares = 0
	other.flaring = true
	other._release_countermeasures(STEP) # chaff goes on when the flares are gone
	assert_int(other.chaff).is_equal(other.spec.chaff - 1)


func test_a_mig_finds_locks_and_shoots_with_its_radar() -> void:
	var mig := _plane(MIG, 1)
	var target := _plane(F16, 0, 11000.0, PI)
	mig.pilot = AiPilot.new(mig, target)
	for i in roundi(6.0 / STEP):
		mig._physics_process(STEP)
	assert_int(mig.radar_missiles.size()).is_equal(3)
	assert_int(mig.missiles.size()).is_equal(2)
	assert_object(mig.chosen).is_null()
	var wingman := _plane(MIG, 1, -500.0)
	wingman.pilot = AiPilot.new(wingman, target)
	for i in roundi(4.0 / STEP):
		wingman._physics_process(STEP)
	assert_bool(wingman.radar.locked_on(target)).is_true()
	assert_int(wingman.radar_missiles.size()).is_equal(4) # one at a time
	assert_bool(mig.radar.locked_on(target)).is_true()


func test_a_mig_turns_across_a_radar_missile_far_away_and_keeps_its_engine_up() -> void:
	var me := _plane(F16, 0)
	var mig := _plane(MIG, 1, 14000.0, PI)
	var pilot := AiPilot.new(mig, me)
	pilot.fly(STEP)
	assert_float(absf(pilot.choose_aim().z)).is_greater(0.9) # straight at the player
	_lock(me)
	var missile := _fire(me)
	_play(1.0)
	assert_bool(missile.homing).is_true()
	pilot.fly(STEP)
	assert_float(absf(pilot.choose_aim().z)).is_less(sin(deg_to_rad(AiPilot.DODGE_ERROR + 5.0)))
	assert_float(mig.model.throttle).is_greater(0.9)
	assert_bool(mig.flaring).is_false() # too far away for chaff


func test_launch_zone_reads_between_its_heights() -> void:
	var spec := RadarMissileSpec.new()
	spec.launch_zone = [Vector3(1000, 10, 30), Vector3(3000, 20, 50)]
	assert_float(spec.reach(0.0, -1.0)).is_equal(10.0)
	assert_float(spec.reach(2000.0, -1.0)).is_equal(15.0)
	assert_float(spec.reach(2000.0, 1.0)).is_equal(40.0)
	assert_float(spec.reach(9000.0, 0.0)).is_equal(35.0)
