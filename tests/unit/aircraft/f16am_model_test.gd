extends GdUnitTestSuite
## Unit tests for the F-16AM model (tools/models/f16am_665) and its moving parts: each one swings the right way.

var _jet: Aircraft
var _model: Node3D


func before_test() -> void:
	_jet = auto_free(load("res://src/aircraft/f16am.tscn").instantiate())
	_jet.launch(Transform3D.IDENTITY, 200.0)
	_jet.set_physics_process(false)
	add_child(_jet)
	_model = _jet.get_node("Model")
	_model.set_process(false)


## The part's box in aircraft coordinates, corner by corner, so a turned part is measured where it really is.
func _box(part: String) -> AABB:
	var mesh: MeshInstance3D = _model.find_child(part)
	var place := _jet.global_transform.affine_inverse() * mesh.global_transform
	var points: PackedVector3Array = place * mesh.mesh.get_faces()
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


## Mean height of the rear edge of a part.
func _trailing_edge(part: String) -> float:
	var mesh: MeshInstance3D = _model.find_child(part)
	var place := _jet.global_transform.affine_inverse() * mesh.global_transform
	var last := -INF
	var height := 0.0
	for point in mesh.mesh.get_faces():
		if point.dot(place.basis.inverse() * Vector3.BACK) > last:
			last = point.dot(place.basis.inverse() * Vector3.BACK)
			height = (place * point).y
	return height


func test_the_cockpit_covers_what_it_replaces() -> void:
	# From inside, the pilot and the seat's rough shell are hidden, and the cockpit's own model stands in the same place.
	var cockpit: Node3D = auto_free(load("res://assets/models/f16am_665/f16am_665_cockpit.gltf").instantiate())
	var glass: MeshInstance3D = cockpit.find_child("HudGlass")
	add_child(cockpit)
	assert_bool(_box("Interior").has_point(glass.global_transform * glass.get_aabb().get_center())).is_true()
	assert_float(_box("Airframe").size.z).is_greater(14.0)


func test_canopy_glass_leaves_the_pilot_in_the_sun() -> void:
	var glass: MeshInstance3D = _model.find_child("CanopyGlass")
	assert_int(glass.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_str(glass.mesh.surface_get_material(0).resource_name).is_equal("glass")


func test_model_has_the_real_wingspan() -> void:
	assert_float(_box("Airframe").size.x).is_equal_approx(9.6, 0.2)


func test_exhaust_flame_starts_inside_the_nozzle() -> void:
	var flame: MeshInstance3D = _jet.get_node("Flame/Jet1")
	var start: float = flame.position.z - flame.mesh.height * 0.5
	assert_float(start).is_between(6.3, 7.0)


func test_flaps_turn_down_on_both_sides() -> void:
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO)
	var right := _trailing_edge("FlapRight")
	var left := _trailing_edge("FlapLeft")
	_model.pose(0.0, 1.0, 0.0, Vector3.ZERO)
	assert_float(_trailing_edge("FlapRight")).is_less(right - 0.1)
	assert_float(_trailing_edge("FlapLeft")).is_less(left - 0.1)


func test_leading_edges_droop_with_angle_of_attack() -> void:
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO)
	var right := _box("LeadingEdgeRight").position.y
	var left := _box("LeadingEdgeLeft").position.y
	_model.pose(0.0, 0.0, 0.4, Vector3.ZERO)
	assert_float(_box("LeadingEdgeRight").position.y).is_less(right - 0.05)
	assert_float(_box("LeadingEdgeLeft").position.y).is_less(left - 0.05)


func test_rolling_right_raises_the_right_side_and_lowers_the_left() -> void:
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO)
	var still := [_trailing_edge("FlapRight"), _trailing_edge("FlapLeft"),
			_trailing_edge("StabiliserRight"), _trailing_edge("StabiliserLeft")]
	_model.pose(0.0, 0.0, 0.0, Vector3(0.0, 0.0, 1.0))
	assert_float(_trailing_edge("FlapRight")).is_greater(still[0])
	assert_float(_trailing_edge("FlapLeft")).is_less(still[1])
	assert_float(_trailing_edge("StabiliserRight")).is_greater(still[2])
	assert_float(_trailing_edge("StabiliserLeft")).is_less(still[3])


func test_pulling_up_raises_both_stabilisers() -> void:
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO)
	var right := _trailing_edge("StabiliserRight")
	var left := _trailing_edge("StabiliserLeft")
	_model.pose(0.0, 0.0, 0.0, Vector3(1.0, 0.0, 0.0))
	assert_float(_trailing_edge("StabiliserRight")).is_greater(right + 0.1)
	assert_float(_trailing_edge("StabiliserLeft")).is_greater(left + 0.1)


func test_air_brakes_swing_apart_on_both_sides() -> void:
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO)
	var still := {}
	for side: String in ["Right", "Left"]:
		still[side] = [_box("AirBrakeUpper" + side).end.y, _box("AirBrakeLower" + side).position.y]
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO, 1.0)
	for side: String in ["Right", "Left"]:
		assert_float(_box("AirBrakeUpper" + side).end.y).is_greater(still[side][0] + 0.2)
		assert_float(_box("AirBrakeLower" + side).position.y).is_less(still[side][1] - 0.2)


func test_right_pedal_turns_the_rudder_right() -> void:
	_model.pose(0.0, 0.0, 0.0, Vector3(0.0, 1.0, 0.0))
	assert_float(_box("Rudder").end.x).is_greater(0.2)


func test_gear_reaches_below_the_belly_and_folds_inside_it() -> void:
	_model.pose(1.0, 0.0, 0.0, Vector3.ZERO)
	for wheel: String in ["NoseWheel", "MainWheelRight", "MainWheelLeft"]:
		assert_float(_box(wheel).position.y).is_less(-1.7)
	_model.pose(0.01, 0.0, 0.0, Vector3.ZERO)
	for wheel: String in ["NoseWheel", "MainWheelRight", "MainWheelLeft"]:
		var box := _box(wheel)
		assert_float(box.position.y).is_greater(-1.0) # the belly is at -1.03 there
		assert_float(maxf(-box.position.x, box.end.x)).is_less(0.9)
	_model.pose(0.0, 0.0, 0.0, Vector3.ZERO)
	assert_bool(_model.find_child("MainWheelRight").is_visible_in_tree()).is_false()
	assert_float(_box("NoseDoor").position.y).is_greater(-1.1) # shut


func test_right_pedal_steers_the_nose_wheel_right_and_the_wheels_roll_forward() -> void:
	_jet.model.gear = 1.0
	_jet.model.wheel_load = 1000.0
	_jet.model.velocity = _jet.model.basis * Vector3(0.0, 0.0, -1.0)
	_jet.stick = Vector3(0.0, 1.0, 0.0)
	_model.pose(1.0, 0.0, 0.0, Vector3.ZERO)
	for i in 100:
		_model._roll_wheels(0.05)
	var fork: MeshInstance3D = _model.find_child("NoseFork")
	assert_float((fork.global_basis * Vector3.FORWARD).x).is_equal_approx(sin(deg_to_rad(_jet.spec.steering_angle)), 0.02) # the leg leans
	var wheel: MeshInstance3D = _model.find_child("MainWheelRight")
	var before := wheel.basis
	_model._roll_wheels(0.05)
	assert_float((wheel.basis * before.inverse() * Vector3.UP).z).is_less(0.0) # the top goes forward
	assert_vector(wheel.basis.x).is_equal_approx(before.x, Vector3.ONE * 0.001)
	_model.pose(0.5, 0.0, 0.0, Vector3.ZERO)
	_model.pose(1.0, 0.0, 0.0, Vector3.ZERO)
	assert_vector(fork.global_basis * Vector3.FORWARD).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.01) # folding straightens it


func test_the_wheels_stand_on_the_ground_when_the_legs_give() -> void:
	_jet.model.gear = 1.0
	_jet.model.wheel_load = 1000.0
	_model.pose(1.0, 0.0, 0.0, Vector3.ZERO)
	for give: float in [0.0, 0.15]:
		_jet.model.pavement = _jet.global_position.y - 1.8 + give
		_model._roll_wheels(0.0)
		for wheel: String in ["MainWheelRight", "MainWheelLeft"]:
			assert_float(_box(wheel).position.y).is_equal_approx(-1.8 + give, 0.01)


func test_fuel_tanks_are_hidden_until_asked_for() -> void:
	for side: String in ["Right", "Left"]:
		assert_bool(_model.find_child("FuelTank" + side).visible).is_false()


## The import settings link the paint to its pictures, so a moved file would lose it silently.
func test_import_keeps_the_paint_and_so_do_broken_off_pieces() -> void:
	var mesh: Mesh = _model.find_child("Airframe").mesh
	for whole: Mesh in [mesh, load("res://src/aircraft/damage_looks.gd").split(mesh, Transform3D.IDENTITY, AABB())[0]]:
		var used := range(whole.get_surface_count()).map(func(i: int) -> String: return whole.surface_get_material(i).resource_name)
		assert_array(used).contains(["f16am_665_body", "f16am_665_tail"])
	var paint: StandardMaterial3D = _model.find_child("FlapLeft").mesh.surface_get_material(0)
	for picture: Texture2D in [paint.albedo_texture, paint.normal_texture, paint.roughness_texture]:
		assert_int(picture.get_width()).is_equal(4096)
