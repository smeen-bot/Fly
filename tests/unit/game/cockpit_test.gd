extends GdUnitTestSuite
## Unit tests for the cockpit view (src/game/player_pilot.gd), its HUD, helmet display and gauges.

const STEP := 1.0 / 60.0

var _pilot: PlayerPilot
var _plane: Aircraft


func before_test() -> void:
	_plane = auto_free(load("res://src/aircraft/f16am.tscn").instantiate())
	_plane.terrain = auto_free(Terrain.new())
	_plane.launch(Transform3D(Basis.IDENTITY, Vector3(30000.0, 1000.0, 0.0)), 200.0)
	_pilot = auto_free(PlayerPilot.new())
	add_child(_plane)
	add_child(_pilot)
	_pilot.take(_plane)
	_plane.set_physics_process(false)
	_pilot.set_process(false)
	_pilot.toggle_cockpit_view()


func after_test() -> void:
	Input.action_release("free_look")


func _settle() -> void:
	for i in 200:
		_pilot._process(STEP)


## Turns the aircraft, with the camera seeing it there at once.
func _turn(to: Basis) -> void:
	_plane.model.basis = to
	_plane.transform = Transform3D(to, _plane.model.position)
	_plane.reset_physics_interpolation()


func test_the_eye_stays_in_its_place_in_the_jet_through_a_roll_under_g() -> void:
	for bank: float in [0.0, 1.2, 3.0]:
		_turn(Basis(Vector3.BACK, bank))
		_pilot.aim = _plane.model.basis
		_plane.model.g_load = 9.0
		_settle()
		var place := _plane.global_transform.affine_inverse() * _pilot.global_transform
		assert_float(place.origin.distance_to(_pilot.eye)).is_less_equal(_pilot.most_sink + 0.005)
		assert_vector(place.basis.y).is_equal_approx(Vector3.UP, Vector3.ONE * 0.01) # no levelling of the horizon


func test_changing_views_keeps_the_aim_and_brings_everything_back() -> void:
	var aim := _pilot.aim
	var inside: Node3D = _plane.get_node("Model").find_child("Interior")
	assert_bool(inside.visible).is_false()
	assert_float(_pilot.fov).is_equal_approx(_pilot.cockpit_fov, 0.001)
	_pilot.toggle_cockpit_view()
	assert_bool(inside.visible).is_true()
	assert_bool(_pilot.aim.is_equal_approx(aim)).is_true()
	assert_float(_pilot.fov).is_equal_approx(_pilot.chase_fov(), 0.001)
	_pilot.fly(STEP)
	assert_vector(_plane.helmet).is_equal(Vector3.ZERO)


func test_going_down_leaves_the_cockpit() -> void:
	_plane.alive = false
	_pilot._process(STEP)
	assert_bool(_pilot.cockpit_view).is_false()


## What the aim is turned by, and what the head ends up turned by, in degrees to the left and up.
func test_the_head_turns_to_the_aim_as_far_as_it_goes(aim: Vector2, head: Vector2, _test_parameters := [
		[Vector2(30, 20), Vector2(30, 20)], [Vector2(-120, 0), Vector2(-120, 0)], [Vector2(170, 0), Vector2(160, 0)],
		[Vector2(0, -80), Vector2(0, -55)], [Vector2(0, 88), Vector2(0, 85)]]) -> void:
	var way := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(aim.y)).rotated(Vector3.UP, deg_to_rad(aim.x))
	var turned := _pilot.head_turn(way)
	assert_vector(Vector2(rad_to_deg(turned.x), rad_to_deg(turned.y))).is_equal_approx(head, Vector2.ONE * 0.1)


func test_free_look_leaves_the_aim_alone_and_the_head_returns() -> void:
	_settle()
	var aim := -_pilot.aim.z
	Input.action_press("free_look")
	_pilot._look += Vector2(1.0, 0.3)
	_settle()
	assert_vector(-_pilot.aim.z).is_equal_approx(aim, Vector3.ONE * 0.001)
	assert_vector(_pilot._turned).is_equal_approx(Vector2(1.0, 0.3), Vector2.ONE * 0.01)
	_pilot.fly(STEP)
	assert_vector(_plane.helmet).is_equal_approx(-_pilot.global_basis.z, Vector3.ONE * 0.001) # the helmet goes along
	Input.action_release("free_look")
	_pilot._process(STEP)
	assert_float(_pilot._turned.x).is_between(0.8, 1.0) # not at once
	_settle()
	assert_vector(_pilot._turned).is_equal_approx(Vector2.ZERO, Vector2.ONE * 0.01)


func test_hud_symbols_are_over_their_place_in_the_sky() -> void:
	# The same sums as in hud_glass.gdshader, the other way round.
	var way := Vector3(0.06, -0.08, -1.0)
	var at := CockpitHud.place(way, 1000.0, 17.0, -4.0)
	var half := tan(deg_to_rad(8.5))
	assert_float((at.x / 1000.0 - 0.5) * 2.0 * half).is_equal_approx(0.06, 0.0001)
	assert_float(tan(deg_to_rad(-4.0)) - (at.y / 1000.0 - 0.5) * 2.0 * half).is_equal_approx(-0.08, 0.0001)
	assert_bool(CockpitHud.place(Vector3.BACK, 1000.0, 17.0, -4.0).is_finite()).is_false()


func test_helmet_marks_are_where_the_camera_sees_them_and_stop_at_the_edge() -> void:
	var screen := _pilot.get_viewport().get_visible_rect().size
	var way := Vector3(0.2, 0.1, -1.0)
	_settle()
	assert_vector(HelmetDisplay.place(way, screen, _pilot.fov)).is_equal_approx(
			_pilot.unproject_position(_pilot.global_transform * (way * 1000.0)), Vector2.ONE * 0.5)
	var behind := HelmetDisplay.held(HelmetDisplay.place(Vector3(1.0, 0.2, 1.0), screen, _pilot.fov), screen)
	assert_vector(behind).is_equal_approx(Vector2(0.63, 0.35) * screen, Vector2.ONE)


func test_helmet_display_is_off_towards_the_hud_and_the_instruments(up: float, side: float, on: bool, _test_parameters := [
		[0.0, 0.0, false], [5.0, 0.0, false], [10.0, 0.0, true], [-20.0, 0.0, false], [-20.0, 60.0, true], [0.0, 90.0, true]]) -> void:
	var display: HelmetDisplay = auto_free(HelmetDisplay.new())
	assert_bool(display.shows(Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(up)).rotated(Vector3.UP, deg_to_rad(side)))).is_equal(on)


func test_the_screens_face_the_pilot() -> void:
	# Seen from behind they would be blank.
	var cockpit: Node3D = auto_free(load("res://assets/models/f16am_665/f16am_665_cockpit.gltf").instantiate())
	for screen: String in ["MfdLeft", "MfdRight"]:
		var corners: PackedVector3Array = cockpit.find_child(screen).mesh.get_faces()
		assert_float(Plane(corners[0], corners[1], corners[2]).normal.z).is_greater(0.9)


func test_gauges_read_what_the_aircraft_does() -> void:
	assert_float(Cockpit.dial(Cockpit.SPEED_DIAL, 300.0)).is_equal_approx(168.0, 0.01)
	assert_float(Cockpit.dial(Cockpit.SPEED_DIAL, 2000.0)).is_equal(340.0)
	assert_float(Cockpit.drum(12000.0, Cockpit.DRUMS["Thousands"])).is_equal(12.0)
	assert_float(Cockpit.drum(12987.5, Cockpit.DRUMS["Thousands"])).is_equal_approx(12.5, 0.01) # half way to the next digit


func test_distances_are_in_feet_and_then_miles() -> void:
	assert_str(CockpitHud.distance_text(300.0)).is_equal("F009.8")
	assert_str(CockpitHud.distance_text(18520.0)).is_equal("F010.0")
