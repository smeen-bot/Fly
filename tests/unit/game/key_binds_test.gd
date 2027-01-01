extends GdUnitTestSuite
## Unit tests for the player's keys (src/game/player_pilot.gd and the Input Map), pressed as real key events.

const STEP := 1.0 / 60.0

var _pilot: PlayerPilot
var _plane: Aircraft


func before_test() -> void:
	var terrain: Terrain = auto_free(Terrain.new())
	_plane = auto_free(load("res://src/aircraft/f16am.tscn").instantiate())
	_plane.terrain = terrain
	_plane.launch(Transform3D(Basis.IDENTITY, Vector3(30000.0, 1000.0, 0.0)), 110.0)
	_pilot = auto_free(PlayerPilot.new())
	add_child(_plane)
	add_child(_pilot)
	_pilot.take(_plane)
	_plane.set_physics_process(false)


func after_test() -> void:
	for key: Key in [KEY_S, KEY_Q, KEY_E, KEY_X, KEY_F, KEY_G, KEY_T, KEY_V, KEY_Z, KEY_R, KEY_1, KEY_3, KEY_4, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ALT, KEY_CTRL, KEY_2, KEY_0, KEY_9, KEY_KP_0, KEY_KP_9]:
		_key(key, false)
	_middle_button(false)


## location: 1 is the left of two like keys, 2 the right.
func _key(key: Key, pressed: bool, alt := false, location := KEY_LOCATION_UNSPECIFIED) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	event.alt_pressed = alt
	event.location = KEY_LOCATION_LEFT if key == KEY_ALT and location == KEY_LOCATION_UNSPECIFIED else location
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _middle_button(pressed: bool, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_MIDDLE
	event.pressed = pressed
	event.alt_pressed = alt
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_middle_button_places_the_point_of_interest_and_left_alt_removes_it() -> void:
	_pilot.aim = Basis(Vector3.RIGHT, 0.2)
	_pilot._process(0.0)
	_middle_button(true) # at the sky
	_middle_button(false)
	assert_bool(_plane.interest.is_finite()).is_false()
	_pilot.aim = Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, -0.2)
	_pilot._process(0.0)
	_middle_button(true)
	_middle_button(false)
	var spot := _plane.interest
	assert_bool(spot.is_finite()).is_true()
	var circle := _plane.global_position - _pilot.aim.z * Hud.GUN_MARK_DISTANCE
	assert_vector(_pilot.unproject_position(spot)).is_equal_approx(_pilot.unproject_position(circle), Vector2.ONE)
	_key(KEY_ALT, true, true) # all of it without a pod too
	_middle_button(true, true)
	_middle_button(false)
	_key(KEY_ALT, false)
	assert_bool(_plane.interest.is_finite()).is_false()
	_plane.pod = auto_free(TargetingPod.new())
	_plane.get_node("Pylons").add_child(_plane.pod)
	_middle_button(true)
	_middle_button(false)
	assert_vector(_plane.pod.point).is_equal(spot)
	# Turned away by hand it comes back when the view is left.
	_pilot.toggle_pod_view()
	_plane.pod.turn(Vector2(0.1, 0.0))
	assert_vector(_plane.pod.point).is_not_equal(spot)
	_pilot.toggle_pod_view()
	assert_vector(_plane.pod.point).is_equal(spot)
	_key(KEY_ALT, true, true)
	_middle_button(true, true)
	assert_bool(_plane.interest.is_finite()).is_false()
	_pilot.fly(STEP)
	assert_vector(_plane.pod.look).is_equal(-_plane.model.basis.z)


## Seconds S takes from 2 to 8 g, as recorded in War Thunder with the full ground attack load, or clean.
@warning_ignore("unused_parameter")
func test_s_builds_up_g_like_war_thunder(indicated: float, height: float, load_mass: float, seconds: float, test_parameters := [
	[693.0, 632.0, 0.0, 0.52], [872.0, 685.0, 2422.0, 0.68], [985.0, 2242.0, 2422.0, 0.73],
	[1066.0, 2608.0, 2422.0, 0.84], [1155.0, 2501.0, 2422.0, 1.09],
]) -> void:
	var model := _plane.model
	model.load_mass = load_mass
	model.throttle = FlightModel.MAX_THROTTLE
	for time_round: int in 2: # letting go starts it afresh
		model.position.y = height
		model.basis = Basis.IDENTITY
		model.rates = Vector3.ZERO
		model.velocity = Vector3.FORWARD
		for i in roundi(2.0 / STEP):
			model.velocity = model.velocity.normalized() * indicated / 3.6 * sqrt(FlightModel.SEA_LEVEL_DENSITY / model.density())
			model.step(STEP, Instructor.steer(model, Vector3.FORWARD))
		_key(KEY_S, true)
		var from := 0.0
		var time := 0.0
		while model.g_load < 8.0 and time < 3.0:
			_pilot.fly(STEP)
			model.step(STEP, _plane.stick)
			time += STEP
			if model.g_load < 2.0:
				from = time
		_key(KEY_S, false)
		_pilot.fly(STEP)
		assert_float(time - from).is_equal_approx(seconds, 0.15)


func test_v_opens_the_pod_and_left_alt_v_the_cockpit() -> void:
	_plane.pod = auto_free(TargetingPod.new())
	_plane.get_node("Pylons").add_child(_plane.pod)
	_key(KEY_ALT, true, true)
	_key(KEY_V, true, true)
	_key(KEY_V, false)
	assert_bool(_pilot.inside()).is_true()
	assert_bool(_pilot.pod_view).is_false()
	_key(KEY_V, true, true)
	_key(KEY_V, false)
	_key(KEY_ALT, false)
	assert_bool(_pilot.cockpit_view).is_false()
	_key(KEY_V, true)
	_key(KEY_V, false)
	assert_bool(_pilot.pod_view).is_true()
	assert_bool(_pilot.cockpit_view).is_false()


func test_left_alt_q_works_the_seeker_without_yawing() -> void:
	_pilot.fly(STEP)
	var steady := _plane.stick.y
	_key(KEY_ALT, true, true)
	_key(KEY_Q, true, true)
	_pilot.fly(STEP)
	assert_int(_plane.seeker().state).is_not_equal(Seeker.State.OFF)
	assert_float(_plane.stick.y).is_equal_approx(steady, 0.01)
	# Letting go of Alt first must not start a yaw either.
	_key(KEY_ALT, false)
	_pilot.fly(STEP)
	assert_float(_plane.stick.y).is_equal_approx(steady, 0.01)
	_key(KEY_Q, false)
	_pilot.fly(STEP)
	_key(KEY_ALT, true, true)
	_key(KEY_Q, true, true)
	assert_int(_plane.seeker().state).is_equal(Seeker.State.OFF)


func test_left_alt_e_does_not_yaw() -> void:
	_pilot.fly(STEP)
	var steady := _plane.stick.y
	_key(KEY_ALT, true, true)
	_key(KEY_E, true, true)
	_pilot.fly(STEP)
	assert_float(_plane.stick.y).is_equal_approx(steady, 0.01)


func test_v_and_left_alt_2_work_the_pod_and_the_weapon_choice() -> void:
	_key(KEY_V, true) # no pod under this loadout
	assert_bool(_pilot.pod_view).is_false()
	_key(KEY_V, false)
	_plane.pod = auto_free(TargetingPod.new())
	_plane.get_node("Pylons").add_child(_plane.pod)
	_key(KEY_V, true)
	assert_bool(_pilot.pod_view).is_true()
	_key(KEY_V, false)
	_key(KEY_V, true)
	assert_bool(_pilot.pod_view).is_false()
	var bomb: GroundWeapon = auto_free(load("res://src/combat/bomb.tscn").instantiate())
	_plane.ground_weapons.append(bomb)
	_key(KEY_2, true)
	assert_object(_plane.chosen).is_null()
	_key(KEY_2, false)
	_key(KEY_ALT, true, true)
	_key(KEY_2, true, true)
	assert_object(_plane.chosen).is_same(_plane.radar_missiles[0].spec)
	_key(KEY_2, false, true)
	_key(KEY_2, true, true)
	assert_object(_plane.chosen).is_same(bomb.spec)


func test_left_alt_e_turns_the_target_lock_on_and_off() -> void:
	_key(KEY_ALT, true, true)
	_key(KEY_E, true, true) # no pod under this loadout
	_key(KEY_E, false, true)
	_plane.pod = auto_free(TargetingPod.new())
	_plane.get_node("Pylons").add_child(_plane.pod)
	_plane.pod.target = auto_free(GroundTarget.new())
	_key(KEY_E, true, true)
	assert_bool(_plane.pod.locked).is_true()
	assert_object(_plane.chosen).is_null()
	_key(KEY_E, false, true)
	_key(KEY_E, true, true)
	assert_bool(_plane.pod.locked).is_false()


func test_plain_q_yaws_and_leaves_the_seeker_alone() -> void:
	_key(KEY_Q, true)
	_pilot.fly(STEP)
	assert_float(_plane.stick.y).is_equal(-1.0)
	assert_int(_plane.seeker().state).is_equal(Seeker.State.OFF)


func test_right_alt_is_not_the_combo_key() -> void:
	_key(KEY_ALT, true, true, KEY_LOCATION_RIGHT)
	_key(KEY_Q, true, true)
	assert_int(_plane.seeker().state).is_equal(Seeker.State.OFF)
	_key(KEY_ALT, false, false, KEY_LOCATION_RIGHT)


func test_f_g_and_x_work_flaps_gear_and_flares() -> void:
	_key(KEY_F, true)
	_key(KEY_G, true)
	_pilot.fly(STEP)
	assert_int(_plane.model.flap_setting).is_equal(FlightModel.Flaps.TAKE_OFF)
	assert_bool(_plane.model.gear_down).is_true()
	assert_bool(_plane.flaring).is_false()
	_key(KEY_X, true)
	_pilot.fly(STEP)
	assert_bool(_plane.flaring).is_true()


func test_left_alt_g_works_the_chute_and_leaves_the_gear_alone() -> void:
	_plane.model.wheel_load = 1.0
	_key(KEY_G, true)
	assert_int(_plane.model.chute).is_equal(FlightModel.Chute.PACKED)
	_key(KEY_G, false)
	var gear := _plane.model.gear_down
	_key(KEY_ALT, true, true)
	_key(KEY_G, true, true)
	assert_int(_plane.model.chute).is_equal(FlightModel.Chute.OUT)
	_key(KEY_G, false, true)
	_key(KEY_G, true, true)
	assert_int(_plane.model.chute).is_equal(FlightModel.Chute.GONE)
	assert_bool(_plane.model.gear_down).is_equal(gear)


func test_caps_lock_drops_the_tanks_and_with_left_alt_the_ground_munitions() -> void:
	var tank := Store.new()
	tank.fuel = 900.0
	var rack := Store.new()
	for store: Store in [tank, rack]:
		var shape := MeshInstance3D.new()
		shape.name = "Model"
		shape.mesh = BoxMesh.new()
		store.add_child(shape)
		_plane.get_node("Pylons").add_child(store)
	_key(KEY_ALT, true, true)
	_key(KEY_CAPSLOCK, true, true)
	_key(KEY_CAPSLOCK, false, true)
	_key(KEY_ALT, false)
	assert_bool(rack.visible).is_false()
	assert_bool(tank.visible).is_true()
	_key(KEY_CAPSLOCK, true)
	_key(KEY_CAPSLOCK, false)
	assert_bool(tank.visible).is_false()


func test_left_alt_f_works_the_air_brakes_and_leaves_the_flaps_alone() -> void:
	_key(KEY_F, true)
	assert_bool(_plane.model.air_brakes_open).is_false()
	_key(KEY_F, false)
	var flaps := _plane.model.flap_setting
	_key(KEY_ALT, true, true)
	_key(KEY_F, true, true)
	assert_bool(_plane.model.air_brakes_open).is_true()
	_key(KEY_F, false, true)
	_key(KEY_F, true, true)
	assert_bool(_plane.model.air_brakes_open).is_false()
	assert_int(_plane.model.flap_setting).is_equal(flaps)


func test_ctrl_brakes_only_once_the_throttle_is_at_zero() -> void:
	_plane.model.throttle = 0.5
	_key(KEY_CTRL, true)
	_pilot.fly(STEP)
	assert_bool(_plane.model.braking).is_false()
	_plane.model.throttle = 0.0
	_pilot.fly(STEP)
	assert_bool(_plane.model.braking).is_true()
	_key(KEY_CTRL, false)
	_pilot.fly(STEP)
	assert_bool(_plane.model.braking).is_false()


func test_0_and_9_above_the_letters_choose_the_start_and_the_number_pad_does_not() -> void:
	_key(KEY_KP_0, true)
	_key(KEY_KP_9, true)
	assert_bool(Input.is_action_pressed("start_on_runway") or Input.is_action_pressed("start_in_air")).is_false()
	_key(KEY_0, true)
	assert_bool(Input.is_action_pressed("start_on_runway")).is_true()
	assert_bool(Input.is_action_pressed("start_in_air")).is_false()
	_key(KEY_9, true)
	assert_bool(Input.is_action_pressed("start_in_air")).is_true()


func test_the_radar_keys_work_the_radar() -> void:
	var radar := _plane.radar
	var press := func(key: Key) -> void:
		_key(key, true)
		_key(key, false)
	press.call(KEY_1)
	assert_int(radar.mode).is_equal(Radar.Mode.TWS)
	press.call(KEY_4)
	assert_int(radar.zone).is_equal(1)
	assert_int(radar.scope).is_equal(0)
	_key(KEY_ALT, true, true)
	_key(KEY_4, true, true)
	_key(KEY_4, false, true)
	_key(KEY_ALT, false)
	assert_int(radar.scope).is_equal(1)
	assert_int(radar.zone).is_equal(1)
	press.call(KEY_3)
	assert_int(radar.mode).is_equal(Radar.Mode.ACM)
	press.call(KEY_3)
	var contact := Radar.Contact.new()
	contact.plane = _plane
	radar.contacts.append(contact)
	press.call(KEY_2)
	assert_object(radar.selected).is_same(contact)
	press.call(KEY_Z)
	assert_int(radar.mode).is_equal(Radar.Mode.TRACK)
	press.call(KEY_Z)
	assert_int(radar.mode).is_equal(Radar.Mode.TWS)
	press.call(KEY_R)
	assert_int(radar.mode).is_equal(Radar.Mode.TWS)
	_key(KEY_ALT, true, true)
	_key(KEY_R, true, true)
	_key(KEY_R, false, true)
	_key(KEY_ALT, false)
	assert_int(radar.mode).is_equal(Radar.Mode.OFF)
	_key(KEY_UP, true)
	_pilot.fly(1.0)
	assert_float(radar.tilt).is_greater(1.0)
	_key(KEY_UP, false)
	_key(KEY_DOWN, true)
	_pilot.fly(1.0)
	assert_float(radar.tilt).is_equal_approx(0.0, 0.01)
	_key(KEY_DOWN, false)
	_key(KEY_RIGHT, true)
	_pilot.fly(0.5)
	assert_float(radar.pan).is_greater(1.0)
	_key(KEY_RIGHT, false)
	_key(KEY_LEFT, true)
	_pilot.fly(0.8)
	assert_float(radar.pan).is_less(-1.0)
	_key(KEY_LEFT, false)


func test_up_and_down_arrow_together_centre_the_scan() -> void:
	var radar := _plane.radar
	radar.turn_up(20.0)
	radar.turn_side(20.0)
	_key(KEY_UP, true)
	_key(KEY_DOWN, true)
	_pilot.fly(0.1)
	assert_vector(Vector2(radar.pan, radar.tilt)).is_equal(Vector2.ZERO)
	_key(KEY_UP, false)
	_pilot.fly(0.1) # the other key is let go of a moment later
	assert_float(radar.tilt).is_equal(0.0)
	_key(KEY_DOWN, false)
	_pilot.fly(0.1)
	_key(KEY_UP, true)
	_pilot.fly(0.1)
	assert_float(radar.tilt).is_greater(1.0)
	_key(KEY_UP, false)


func test_the_arrow_keys_leave_a_scan_that_follows_a_target_until_both_let_go_of_it() -> void:
	var radar := _plane.radar
	var contact := Radar.Contact.new()
	contact.plane = _plane
	radar.contacts.append(contact)
	radar.toggle_tws()
	radar.selected = contact
	_key(KEY_UP, true)
	_pilot.fly(0.5)
	assert_float(radar.tilt).is_equal(0.0)
	_key(KEY_DOWN, true)
	_pilot.fly(0.1)
	assert_object(radar.selected).is_null()
	_key(KEY_UP, false)
	_key(KEY_DOWN, false)
	_pilot.fly(0.1)
	_key(KEY_UP, true)
	_pilot.fly(0.1)
	assert_float(radar.tilt).is_greater(1.0)
	_key(KEY_UP, false)


func test_t_no_longer_works_the_seeker() -> void:
	_key(KEY_T, true)
	assert_int(_plane.seeker().state).is_equal(Seeker.State.OFF)
