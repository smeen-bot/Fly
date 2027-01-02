extends GdUnitTestSuite
## Unit tests for the chase camera's field of view and g lag (src/game/player_pilot.gd).

const STEP := 1.0 / 60.0

var _pilot: PlayerPilot
var _plane: Aircraft


func before_test() -> void:
	_plane = auto_free(load("res://src/aircraft/f16am.tscn").instantiate())
	_plane.fit(Loadout.build(Loadout.GROUND_ATTACK)) # it carries the targeting pod
	_plane.terrain = auto_free(Terrain.new())
	_plane.launch(Transform3D(Basis.IDENTITY, Vector3(30000.0, 1000.0, 0.0)), 110.0)
	_pilot = auto_free(PlayerPilot.new())
	_pilot.fov = 70.0
	add_child(_plane)
	add_child(_pilot)
	_pilot.take(_plane)
	_plane.set_physics_process(false)
	_pilot.set_process(false)


func _settle() -> void:
	for i in 300:
		_pilot._process(STEP)


func _fly_at(speed: float) -> void:
	_plane.model.velocity = Vector3.FORWARD * speed
	_settle()


func test_fov_widens_from_cruise_to_full_speed_and_no_further() -> void:
	_fly_at(_pilot.cruise_speed * 0.5)
	assert_float(_pilot.fov).is_equal_approx(70.0, 0.01)
	_fly_at(_pilot.cruise_speed)
	assert_float(_pilot.fov).is_equal_approx(70.0, 0.01)
	_fly_at((_pilot.cruise_speed + _pilot.fast_speed) * 0.5)
	assert_float(_pilot.fov).is_equal_approx((70.0 + _pilot.fast_fov) * 0.5, 0.01)
	_fly_at(_pilot.fast_speed * 2.0)
	assert_float(_pilot.fov).is_equal_approx(_pilot.fast_fov, 0.01)


func test_speed_leaves_the_zoom_and_the_pod_alone() -> void:
	_pilot._zoomed = true
	_fly_at(_pilot.fast_speed)
	assert_float(_pilot.fov).is_equal_approx(_pilot.zoom_fov, 0.01)
	_pilot.toggle_pod_view()
	_settle()
	assert_float(_pilot.fov).is_equal_approx(_plane.pod.wide_fov, 0.01)
	_pilot.toggle_pod_view()
	assert_float(_pilot.fov).is_equal_approx(_pilot.fast_fov, 0.01)


func test_g_moves_the_camera_against_the_pull_up_to_a_limit_without_turning_it() -> void:
	_plane.model.g_load = 1.0
	_settle()
	var eye := _pilot.global_position
	var view := _pilot.global_basis
	_plane.model.g_load = 5.0
	_pilot._process(STEP)
	var first := eye.y - _pilot.global_position.y
	_settle()
	assert_float(first).is_between(0.001, 4.0 * _pilot.lag_per_g * 0.5) # damped, not at once
	assert_float(eye.y - _pilot.global_position.y).is_equal_approx(4.0 * _pilot.lag_per_g, 0.01)
	_plane.model.g_load = 100.0
	_settle()
	assert_float(eye.y - _pilot.global_position.y).is_equal_approx(_pilot.most_lag, 0.01)
	_plane.model.g_load = -100.0
	_settle()
	assert_float(_pilot.global_position.y - eye.y).is_equal_approx(_pilot.most_lag, 0.01)
	assert_bool(_pilot.global_basis.is_equal_approx(view)).is_true()


func test_the_jet_is_out_of_focus_only_when_zoomed_past_it_in_the_chase_view() -> void:
	_pilot.attributes = CameraAttributesPractical.new()
	_settle()
	assert_bool(_pilot.attributes.dof_blur_near_enabled).is_false()
	_pilot._zoomed = true
	_settle()
	assert_bool(_pilot.attributes.dof_blur_near_enabled).is_true()
	_pilot.toggle_cockpit_view()
	_pilot._zoomed = true # the HUD has to stay sharp
	_settle()
	assert_bool(_pilot.attributes.dof_blur_near_enabled).is_false()
