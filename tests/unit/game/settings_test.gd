extends GdUnitTestSuite
## Unit tests for the player's settings (src/game/settings.gd, src/game/settings_screen.gd).

var _file := Settings.file


func before_test() -> void:
	Settings.file = "user://settings_test.cfg"
	Settings.values = Settings.DEFAULTS.duplicate()


func after_test() -> void:
	DirAccess.remove_absolute(Settings.file)
	Settings.file = _file
	Settings.values = Settings.DEFAULTS.duplicate()
	Settings.apply()


func test_settings_come_back_as_they_were_written() -> void:
	Settings.values.merge({"engine": 40.0, "clouds": 0, "invert": true}, true)
	var wanted := Settings.values.duplicate()
	assert_bool(Settings.write()).is_true()
	Settings.values = {}
	Settings.read()
	assert_dict(Settings.values).is_equal(wanted)


func test_nonsense_in_the_file_is_not_used() -> void:
	var out := ConfigFile.new()
	out.set_value("settings", "fov", 500.0)
	out.set_value("settings", "clouds", "many")
	out.save(Settings.file)
	Settings.read()
	assert_float(Settings.values.fov).is_equal(90.0)
	assert_int(Settings.values.clouds).is_equal(2)


func test_the_defaults_leave_the_view_and_the_mouse_as_tuned() -> void:
	var pilot: PlayerPilot = auto_free(PlayerPilot.new())
	var sky: Node = auto_free(Node.new())
	var before := [pilot.fov, pilot.fast_fov, pilot.mouse_sensitivity]
	Settings.fit(pilot, sky)
	assert_array([pilot.fov, pilot.fast_fov, pilot.mouse_sensitivity]).is_equal(before)
	Settings.values.merge({"fov": 80.0, "mouse": 100.0}, true)
	Settings.fit(pilot, sky)
	assert_array([pilot.fov, pilot.fast_fov, pilot.mouse_sensitivity]).is_equal([before[0] + 10.0, before[1] + 10.0, before[2] * 2.0])


func test_the_screen_changes_what_is_heard_and_writes_it() -> void:
	var menu: Menu = auto_free(load("res://src/game/menu.tscn").instantiate())
	add_child(menu)
	menu.get_node("%Settings").pressed.emit()
	var screen: SettingsScreen = menu.get_node("%SettingsScreen")
	assert_bool(screen.visible).is_true()
	screen._set_to(50.0, "weapons")
	assert_float(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Weapons"))).is_equal_approx(0.5, 0.001)
	screen.close()
	assert_bool(menu.get_node("%Column").visible).is_true()
	Settings.read()
	assert_float(Settings.values.weapons).is_equal(50.0)
