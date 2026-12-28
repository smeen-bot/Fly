extends GdUnitTestSuite
## Unit tests for the built models (tools/models/build.gd): real sizes, and lined up with what the scenes hang on them.


func _box(path: String) -> AABB:
	return (load(path) as Mesh).get_aabb()


func test_mig29_has_its_real_size() -> void:
	var box := _box("res://assets/models/mig29.res")
	assert_float(box.size.x).is_equal_approx(11.36, 0.1)
	assert_float(box.size.z).is_equal_approx(17.32, 0.3)


func test_tu95_has_its_real_size() -> void:
	var box := _box("res://assets/models/tu95.res")
	assert_float(box.size.x).is_equal_approx(50.0, 0.2)
	assert_float(box.size.z).is_equal_approx(49.0, 0.3)


func test_missiles_have_their_real_length_and_end_where_the_flame_starts(file: String, length: float,
		_test_parameters := [["aim9m", 2.87], ["r73", 2.93], ["aim120", 3.66], ["r77", 3.6]]) -> void:
	var box := _box("res://assets/models/%s.res" % file)
	assert_float(box.size.z).is_equal_approx(length, 0.03)
	var missile: Missile = auto_free(load("res://src/combat/%s.tscn" % file).instantiate())
	var flame: MeshInstance3D = missile.get_node("Flame")
	assert_float(box.end.z).is_equal_approx(flame.position.z - flame.mesh.height * 0.5, 0.03)


## Lengths and widths in metres, as published for the real vehicles. Guns that reach past the hull count.
func test_vehicles_have_their_real_size(file: String, length: float, width: float, _test_parameters := [
		["btr82a", 7.65, 2.9], ["tunguska", 7.93, 3.24], ["tor", 7.5, 3.3], ["leopard2a4no", 9.67, 3.7],
		["strv122", 9.97, 3.75], ["ifv", 6.72, 3.15], ["bmp2md", 6.72, 3.15]]) -> void:
	var box := _box("res://assets/models/%s.res" % file)
	assert_float(box.size.z).is_equal_approx(length, 0.25)
	assert_float(box.size.x).is_equal_approx(width, 0.15)
