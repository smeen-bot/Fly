class_name Dogfight
extends Node3D
## One sortie in a Norwegian F-16AM from Sola by Stavanger: the sandbox, against a few MiG-29s, or a mission.
## The sandbox also has tanks, IFVs and a supply depot, placed in src/game/ground_targets.tscn.
## The pause menu starts another like the last. In the sandbox 0 starts one on the runway and 9 one in the air.
## Enemy strength is in src/aircraft/mig29.tres.

const PLAYER := preload("res://src/aircraft/f16am.tscn")
const ENEMY := preload("res://src/aircraft/mig29.tscn")
const EXPLOSION := preload("res://src/combat/explosion.tscn")
const AIR_BURST := preload("res://src/combat/air_burst.tscn")
const GROUND_TARGETS := preload("res://src/game/ground_targets.tscn")
const GROUND_ATTACK := preload("res://src/aircraft/f16am_ground_attack.tscn")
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
		"0 / 9": "Start on the runway / in the air (sandbox)",
		"Esc": "Pause",
	},
	{
		"Left button": "Guns",
		"Space": "Launch the lit munition (missiles lock first)",
		"Left Alt + 2": "Next munition",
		"Left Alt + Q": "AIM-9M seeker on / off",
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

## How the next sandbox sortie starts. Static, like the four below, so that it survives reloading the scene.
static var from_runway := true
## True to fly the Scramble mission, false for the sandbox.
static var scrambling := false
## True to fly the Hold the Line mission, which always carries the ground attack loadout.
static var holding := false
## True to carry the ground attack loadout, false for four radar and two heat-seeking missiles.
static var ground_attack := false
## The briefing was read, so flying again skips it.
static var briefed := false

@export var enemy_count := 3
@export var start_height := 2500.0
@export var start_speed := 240.0
## Enemies start this far ahead, flying the same way, so the player gets the first move.
@export var enemy_distance := 3000.0
## The same when starting on the runway. They come in from the sea in the west.
@export var runway_enemy_distance := 25000.0

var player: Aircraft
var enemies: Array[Aircraft] = []

## The player paused, rather than a briefing or the end of a mission.
var _on_break := false
## The mission being flown, a Scramble or a HoldTheLine, or null in the sandbox.
var _mission: Node

@onready var _terrain: Terrain = $Terrain
@onready var _bullets: Bullets = $Bullets
@onready var _heat: HeatField = $HeatField
@onready var _pilot: PlayerPilot = $PlayerPilot
@onready var _hud: Hud = $Screen/Hud
@onready var _panel: MessagePanel = $Screen/Panel
@onready var _scramble: Scramble = $Scramble
@onready var _hold: HoldTheLine = $HoldTheLine


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("thermal_view", false) # it outlives a sortie left in the pod's view
	_bullets.terrain = _terrain
	_bullets.ground_targets = _heat.ground_targets
	_bullets.struck.connect(_on_struck)
	_heat.terrain = _terrain
	_heat.sun = $Sun
	_heat.aircraft = _bullets.targets
	_heat.struck.connect(_on_struck)
	_heat.burst.connect(_explode.bind(AIR_BURST))
	_heat.blasted.connect(_on_blasted)
	var start := Transform3D(Basis.looking_at(Vector3.RIGHT), Airbase.middle() + Vector3.UP * start_height) # on the way east
	var enemy_start := start.translated_local(Vector3.FORWARD * enemy_distance)
	_mission = _scramble if scrambling else _hold if holding else null
	var on_runway := from_runway or _mission != null
	if on_runway:
		start = Airbase.runway_start()
		enemy_start = Transform3D(Basis.looking_at(Vector3.RIGHT),
				Vector3(start.origin.x - runway_enemy_distance, start_height, start.origin.z))
	player = spawn(PLAYER, 0, start, 0.0 if on_runway else start_speed, GROUND_ATTACK if ground_attack or holding else null)
	_pilot.take(player)
	_pilot.pod_view_changed.connect(_show_pod_view)
	_hud.player = _pilot
	$CockpitView.begin(_pilot, $Sun)
	$Screen/Hud/HelmetDisplay.player = _pilot
	_hud.enemies = enemies
	if _mission != null:
		_mission.ended.connect(_on_mission_ended)
		_mission.begin(self)
		_hud.scramble = _scramble if scrambling else null
		_hud.hold = _hold if holding else null
		if not briefed:
			_brief()
			return
	else:
		_add_fighters(enemy_start)
		_add_ground_targets()
	_capture_mouse()


func _add_fighters(enemy_start: Transform3D) -> void:
	for i in enemy_count:
		var place := Vector3((i - (enemy_count - 1) * 0.5) * 400.0, 100.0 * i, 0.0)
		var enemy := spawn(ENEMY, 1, enemy_start.translated_local(place), start_speed)
		enemy.pilot = AiPilot.new(enemy, player)
		enemies.append(enemy)


func _add_ground_targets() -> void:
	var group := GROUND_TARGETS.instantiate()
	add_child(group)
	for target: GroundTarget in group.get_children():
		add_ground_target(target)


## Stands a vehicle or building that is already in the tree on the ground, where weapons and the pod can find it.
func add_ground_target(target: GroundTarget) -> void:
	target.settle(_terrain)
	target.reset_physics_interpolation()
	target.destroyed.connect(_on_ground_target_destroyed)
	target.show_heat(_pilot.pod_view)
	_heat.ground_targets.append(target)
	var anti_air := target.anti_air()
	if anti_air != null:
		anti_air.bullets = _bullets
		anti_air.heat = _heat


## Switches everything that looks different through the targeting pod.
func _show_pod_view(on: bool) -> void:
	$PodScreen/Thermal.visible = on
	RenderingServer.global_shader_parameter_set("thermal_view", on)
	_terrain.detail_around(player.pod.spot if on else null)
	for target in _heat.ground_targets:
		target.show_heat(on)


func _capture_mouse() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not get_tree().paused:
		_set_paused(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _on_break or not get_tree().paused:
			_set_paused(not _on_break)
	elif _mission != null:
		return
	elif event.is_action_pressed("start_on_runway"):
		_restart(true)
	elif event.is_action_pressed("start_in_air"):
		_restart(false)


func _restart(on_runway: bool) -> void:
	from_runway = on_runway
	get_tree().paused = false
	get_tree().reload_current_scene()


func _set_paused(paused: bool) -> void:
	_on_break = paused
	if paused:
		_stop_for("Paused", "", {"Fly on": _set_paused.bind(false), "Restart mission": _restart.bind(from_runway),
				"Controls": _show_controls, "Main menu": _to_menu})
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


func _brief() -> void:
	_pilot._process(0.0) # moves the camera to the jet, which the pause would prevent
	_stop_for("Scramble" if scrambling else "Hold the Line", _mission.briefing(), {"Start": _start_mission, "Main menu": _to_menu})


func _start_mission() -> void:
	briefed = true
	_fly_on()


func _on_mission_ended(won: bool) -> void:
	_stop_for("Mission complete" if won else "Mission failed", _mission.report(),
			{"Fly again": _restart.bind(from_runway), "Main menu": _to_menu})


func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU)


## Adds an aircraft to the sortie, flying at speed in m/s, or parked at 0. stores replace what it normally carries.
func spawn(scene: PackedScene, team: int, at: Transform3D, speed: float, stores: PackedScene = null) -> Aircraft:
	var aircraft: Aircraft = scene.instantiate()
	if stores != null:
		aircraft.fit(stores)
	aircraft.team = team
	aircraft.process_mode = Node.PROCESS_MODE_PAUSABLE # the sortie itself runs on, to unpause
	aircraft.terrain = _terrain
	aircraft.bullets = _bullets
	aircraft.heat = _heat
	if speed == 0.0:
		aircraft.park(at)
	else:
		aircraft.launch(at, speed)
	aircraft.downed.connect(_on_downed)
	aircraft.crashed.connect(blow_up)
	add_child(aircraft)
	_bullets.targets.append(aircraft)
	return aircraft


func _on_struck(shooter: Node3D, _target: Node3D) -> void:
	if shooter == player:
		_hud.flash_hit()


func _on_blasted(shooter: Aircraft, at: Vector3, spec: GroundWeaponSpec, hurt: bool) -> void:
	_explode(at, spec.explosion)
	if hurt and shooter == player:
		_hud.flash_hit()


func _on_ground_target_destroyed(target: GroundTarget) -> void:
	blow_up(target.position)
	if _mission == null and player.alive and _heat.ground_targets.all(func(other: GroundTarget) -> bool: return not other.alive):
		_hud.message = "All ground targets destroyed"


func _on_downed(aircraft: Aircraft) -> void:
	_bullets.targets.erase(aircraft)
	_explode(aircraft.model.position, AIR_BURST)
	_hud.message = _result()


## The sandbox's result. A mission reports its own.
func _result() -> String:
	if _mission != null:
		return ""
	if not player.alive:
		var why := player.damage_model.lost
		return "You went down%s. Esc to restart" % (": " + why if why != "" else "")
	if enemies.all(func(enemy: Aircraft) -> bool: return not enemy.alive):
		return "All enemies down. Esc to restart"
	return ""


## An explosion on the ground.
func blow_up(at: Vector3) -> void:
	_explode(at, EXPLOSION)


## A small explosion where a vehicle's shot lands.
func shell(at: Vector3) -> void:
	_explode(at, AIR_BURST)


func _explode(at: Vector3, scene: PackedScene) -> void:
	Pyrolux.spawn(self, scene, at)
