extends GdUnitTestSuite
## Unit tests for the Tu-95MS's propellers (src/aircraft/propellers.gd).

const STEP := 0.01

var _bomber: Aircraft
var _propellers: Node3D


func before_test() -> void:
	_bomber = auto_free(load("res://src/aircraft/tu95.tscn").instantiate())
	_bomber.launch(Transform3D.IDENTITY, 200.0)
	_bomber.set_physics_process(false)
	add_child(_bomber)
	_propellers = _bomber.get_node("Propellers")
	_propellers.set_process(false)
	_propellers.turn(0.0, true)


## Radians a propeller turns in one step, anticlockwise as seen from behind the aircraft.
func _turned(propeller: String, powered: bool) -> float:
	var blades: Node3D = _propellers.get_node(propeller + "/Blades")
	var before := blades.global_basis.x
	_propellers.turn(STEP, powered)
	return before.signed_angle_to(blades.global_basis.x, Vector3.BACK)


func test_each_engine_turns_its_two_propellers_against_each_other(engine: String,
		_test_parameters := [["InnerRight"], ["InnerLeft"], ["OuterRight"], ["OuterLeft"]]) -> void:
	var front := _turned(engine + "Front", true)
	var rear := _turned(engine + "Rear", true)
	assert_float(absf(front)).is_equal_approx(TAU * _propellers.SPEED * STEP, 0.001)
	assert_float(rear).is_equal_approx(-front, 0.001)


func test_propellers_run_to_a_stop_once_shot_down() -> void:
	_propellers.turn(_propellers.RUN_DOWN, false)
	assert_float(_turned("InnerRightFront", false)).is_equal_approx(0.0, 0.0001)
	var blur: MeshInstance3D = _propellers.get_node("InnerRightFront/Blades/Blur")
	assert_float(blur.transparency).is_equal(1.0)


func test_propellers_are_the_same_on_both_sides() -> void:
	for propeller: Node3D in _propellers.get_children():
		if "Right" in propeller.name:
			var other: Node3D = _propellers.get_node(String(propeller.name).replace("Right", "Left"))
			assert_vector(other.position).is_equal_approx(propeller.position * Vector3(-1, 1, 1), Vector3.ONE * 0.001)
