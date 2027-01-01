class_name Settings
extends RefCounted
## The player's settings and the file they are kept in. Changed on the SettingsScreen; the sorties read them when they start.

## The camera's field of view and the mouse speed the game was tuned with.
const TUNED_FOV := 70.0
const TUNED_MOUSE := 50.0
## Each sound setting's audio bus.
const BUSES: Dictionary[String, StringName] = {"master": &"Master", "engine": &"Engine", "weapons": &"Weapons"}
const DEFAULTS: Dictionary[String, Variant] = {"master": 100.0, "engine": 100.0, "weapons": 100.0, "radio": true,
		"full_screen": false, "clouds": 2, "fov": TUNED_FOV, "mouse": TUNED_MOUSE, "invert": false}
## What the numbers may be.
const RANGES: Dictionary[String, Vector2] = {"master": Vector2(0.0, 100.0), "engine": Vector2(0.0, 100.0), "weapons": Vector2(0.0, 100.0),
		"clouds": Vector2(0.0, 2.0), "fov": Vector2(50.0, 90.0), "mouse": Vector2(10.0, 100.0)}

static var values: Dictionary[String, Variant] = DEFAULTS.duplicate()
static var file := "user://settings.cfg"


## Reads the settings. What is missing or makes no sense stays as it comes with the game.
static func read() -> void:
	values = DEFAULTS.duplicate()
	var found := ConfigFile.new()
	if found.load(file) != OK: # none yet
		return
	for key in DEFAULTS:
		var value: Variant = found.get_value("settings", key, DEFAULTS[key])
		if typeof(value) == typeof(DEFAULTS[key]):
			values[key] = clamp(value, type_convert(RANGES[key].x, typeof(value)), type_convert(RANGES[key].y, typeof(value))) if key in RANGES else value


## Writes them. False if that failed.
static func write() -> bool:
	var out := ConfigFile.new()
	for key in values:
		out.set_value("settings", key, values[key])
	return out.save(file) == OK


## Sets the volumes, and the window if the game has one.
static func apply() -> void:
	for key in BUSES:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(BUSES[key]), values[key] / 100.0)
	if DisplayServer.get_name() == "headless":
		return
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if full != values.full_screen: # a maximised window stays so
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.full_screen else DisplayServer.WINDOW_MODE_WINDOWED)


## Gives a sortie's camera and sky the player's choices, before they are ready.
static func fit(pilot: PlayerPilot, sky: Node) -> void:
	pilot.fast_fov += values.fov - TUNED_FOV
	pilot.fov += values.fov - TUNED_FOV
	pilot.mouse_sensitivity *= values.mouse / TUNED_MOUSE
	pilot.invert_mouse = values.invert
	sky.set("clouds_quality", values.clouds)
