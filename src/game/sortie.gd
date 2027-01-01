class_name Sortie
extends Node3D
## What every mode shares: the pause menu, and panels that freeze the sortie. The scene has Screen/Hud and Screen/Panel.
## Also PlayerPilot and Sky, which get the player's settings.
## The root node processes always, to unpause, so whatever has to freeze is pausable.

const MENU := "res://src/game/menu.tscn"
## What every key does, for the pause menu, one Dictionary per column. The keys themselves are in the Input Map.
const CONTROLS: Array[Dictionary] = [
	{
		"Mouse": "Aim",
		"Right button": "Zoom",
		"Left Alt + V": "Cockpit view on / off",
		"C": "Look around",
		"Shift / Ctrl": "Throttle up / down",
		"Ctrl at zero throttle": "Brakes",
		"W / S": "Nose down / up",
		"A / D": "Roll left / right",
		"Q / E": "Yaw left / right",
		"F": "Flaps",
		"Left Alt + F": "Air brakes open / close",
		"G": "Landing gear",
		"Left Alt + G": "Drag chute open / cut (on the ground)",
		"X": "Flares and chaff",
		"Caps Lock": "Drop the fuel tanks",
		"Left Alt + Caps Lock": "Drop all ground munitions unarmed",
		"0 / 9": "Runway / air start (not in missions)",
		"Esc": "Pause",
	},
	{
		"Left button": "Guns",
		"Space": "Lock / launch munition, hold for rockets",
		"Left Alt + 2": "Next munition",
		"Left Alt + Q": "Sidewinder seeker on / off",
		"R": "Laser on / off, for laser-guided bombs",
		"Left Alt + E": "Ground target lock on / off",
		"V": "Targeting pod view on / off",
		"Middle button": "Place point of interest",
		"Left Alt + Middle button": "Remove point of interest",
		"Z": "Radar: lock / unlock target",
		"2": "Radar: next target",
		"Left Alt + R": "Radar on / off",
		"1": "Radar: search / track while scan (TWS)",
		"3": "Radar: close combat (ACM), helmet lock",
		"4": "Radar: next scan zone",
		"Left Alt + 4": "Radar: next range scale",
		"Arrow keys": "Radar: turn the scan",
		"Up + Down arrow": "Radar: centre the scan",
	},
]

## Seconds within which two explosions in one place count as one.
const SAME_BLAST := 0.25

## The player paused, rather than a briefing or the end of a mission.
var _on_break := false

@onready var _hud: Hud = $Screen/Hud
@onready var _panel: MessagePanel = $Screen/Panel


func _enter_tree() -> void:
	Settings.fit($PlayerPilot, $Sky)


func _capture_mouse() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not get_tree().paused:
		_set_paused(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (_on_break or not get_tree().paused):
		_set_paused(not _on_break)


## Shows an explosion, unless one just like it has only just gone off in the same place: a bomb and the vehicle it
## destroys would otherwise draw two on top of each other.
func _explode(at: Vector3, scene: PackedScene) -> void:
	for child in get_children():
		var other := child as PyroluxExplosion3D
		if other != null and other.is_playing() and other.scene_file_path == scene.resource_path and other.get_age() < SAME_BLAST \
				and other.position.distance_to(at) < other.radius:
			return
	Pyrolux.spawn(self, scene, at)


## Makes an explosion once, unseen and unheard, so that the first real one does not stop the picture.
func _prepare(scene: PackedScene) -> void:
	var unseen: PyroluxExplosion3D = scene.instantiate()
	unseen.amount = 0.0
	(unseen.get_node("Sound") as AudioStreamPlayer3D).autoplay = false
	add_child(unseen)
	unseen.free()


## Starts another sortie like the last.
func _restart_last() -> void:
	pass


## The pause menu's buttons.
func _pause_choices() -> Dictionary[String, Callable]:
	return {"Fly on": _set_paused.bind(false), "Restart mission": _restart_last, "Controls": _show_controls, "Main menu": _to_menu}


func _set_paused(paused: bool) -> void:
	_on_break = paused
	if paused:
		_stop_for("Paused", "", _pause_choices())
	else:
		_fly_on()


func _show_controls() -> void:
	_panel.open("Controls", "", {"Back": _set_paused.bind(true)}, CONTROLS)


## Freezes the sortie behind a panel.
func _stop_for(title: String, text: String, choices: Dictionary[String, Callable]) -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.hide()
	_panel.open(title, text, choices)


func _fly_on() -> void:
	_panel.hide()
	_hud.show()
	get_tree().paused = false
	_capture_mouse()


func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU)
