extends GdUnitTestSuite
## Unit tests for what flying looks like: the plume over the throttle, and vapour and lights on the jets.

var _jet: Aircraft
var _effects: FlightEffects


func before_test() -> void:
	_take(load("res://src/aircraft/f16am.tscn"))


func _take(scene: PackedScene) -> void:
	_jet = auto_free(scene.instantiate())
	_jet.launch(Transform3D(Basis.IDENTITY, Vector3(0.0, 2000.0, 0.0)), 200.0)
	add_child(_jet)
	_jet.set_physics_process(false)
	_effects = _jet.get_node("Effects")
	_effects.set_process(false)


func test_plume_grows_smoothly_from_85_percent_throttle() -> void:
	var model := _jet.model
	model.throttle = 0.85
	assert_float(model.plume()).is_equal(0.0)
	model.throttle = 1.0
	assert_float(model.plume()).is_between(0.1, 0.6)
	model.throttle = FlightModel.MAX_THROTTLE
	assert_float(model.plume()).is_equal(1.0)
	model.engine = FlightModel.WEAK_ENGINE
	assert_float(model.plume()).is_equal(0.0)


func test_plume_and_its_light_follow_the_throttle_on_every_jet() -> void:
	for path: String in ["f16am", "mig29"]:
		_take(load("res://src/aircraft/%s.tscn" % path))
		for throttle: float in [FlightModel.MAX_THROTTLE, 0.5]:
			_jet.model.throttle = throttle
			_effects._process(1.0)
			for jet: Node3D in _jet.get_node("Flame").get_children():
				assert_bool(jet.visible).is_equal(throttle > 1.0)
				assert_bool(jet.get_node("Light").light_energy > 0.0).is_equal(throttle > 1.0)


func test_vapour_starts_past_4_g_or_12_degrees() -> void:
	assert_float(_effects.vapour(4.0, deg_to_rad(12.0))).is_equal_approx(0.0, 0.0001)
	assert_float(_effects.vapour(4.5, 0.0)).is_greater(0.0)
	assert_float(_effects.vapour(1.0, deg_to_rad(13.0))).is_greater(0.0)
	assert_float(_effects.vapour(11.0, 0.0)).is_equal(1.0)


func test_vapour_fades_in_and_out() -> void:
	var trail: SmokeTrail = _effects.get_node("TipRight/Trail")
	_jet.model.g_load = 9.0
	_effects._process(0.1)
	assert_bool(trail.emitting).is_true()
	assert_float(trail.strength).is_between(0.1, 0.9)
	_jet.model.g_load = 1.0
	_effects._process(1.0)
	assert_bool(trail.emitting).is_true() # the last point, at nothing
	assert_float(trail.strength).is_equal(0.0)
	_effects._process(0.1)
	assert_bool(trail.emitting).is_false()
	assert_bool(_effects.get_node("RootRight").emitting).is_false()
	await get_tree().process_frame
	assert_bool(is_instance_valid(trail)).is_true() # it waits for the next turn


func test_a_lost_wingtip_takes_its_light_and_trail_along() -> void:
	_jet.damage_model.parts["WingTipLeft"].gone = true
	_jet.model.g_load = 9.0
	_effects._process(1.0)
	assert_bool(_effects.get_node("TipLeft").visible).is_false()
	assert_bool(_effects.get_node("TipLeft/Trail").emitting).is_false()
	assert_bool(_effects.get_node("TipRight").visible).is_true()
