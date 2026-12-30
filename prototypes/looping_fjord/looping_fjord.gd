extends Node3D
## Throwaway test: can the player notice being moved from the end of one fjord to the start of the other?
## F3 shows the row and the number of jumps, 9 starts again and Esc quits.

const FjordLand := preload("res://prototypes/looping_fjord/fjord_land.gd")
const PLAYER := preload("res://src/aircraft/f16am.tscn")
const EXPLOSION := preload("res://src/combat/explosion.tscn")
const START_SPEED := 220.0
## Seconds from a crash to the next try.
const RETRY := 4.0

var player: Aircraft
var jumps := 0
## How far the player has been moved in all. The sea and the clouds are drawn as if this had not happened.
## shortcut: grows by 16 km a lap, so the smallest waves turn coarse after hours one way; wrap it if this map is kept.
var shift := Vector3.ZERO

@onready var _pilot: PlayerPilot = $PlayerPilot


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("thermal_view", false)
	$Bullets.terrain = $Terrain
	$HeatField.terrain = $Terrain
	player = PLAYER.instantiate()
	for store in player.get_node("Pylons").get_children():
		store.free()
	player.terrain = $Terrain
	player.bullets = $Bullets
	player.heat = $HeatField
	# Early in row 0, where the fjord runs straight on.
	player.launch(Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(FjordLand.START.x + 2100.0, 350.0, FjordLand.START.y + 3770.0)), START_SPEED)
	player.radar = null
	player.flares = 0
	player.chaff = 0
	player.downed.connect(_on_downed)
	player.crashed.connect(func(at: Vector3) -> void: Pyrolux.spawn(self, EXPLOSION, at))
	add_child(player)
	_pilot.take(player)
	$Screen/Hud.player = _pilot
	$Screen/Hud/HelmetDisplay.player = _pilot
	$CockpitView.begin(_pilot, $Sun)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Runs before the aircraft's own step, so that the step then carries on from the new place.
func _physics_process(_delta: float) -> void:
	var by := FjordLand.jump_from(player.model.position)
	if player.alive and by != Vector3.ZERO:
		_jump(by)


func _process(_delta: float) -> void:
	$SkyEye.global_position = _pilot.global_position - shift
	$Screen/Debug.text = "Row %d    Jumps %d" % [1 if player.model.position.z < 0.0 else 2, jumps]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		$Screen/Debug.visible = not $Screen/Debug.visible
	elif event.is_action_pressed("start_in_air"):
		_start_again()
	elif event.is_action_pressed("pause"):
		get_tree().quit()


## Moves the player and everything that remembers where the player was.
func _jump(by: Vector3) -> void:
	jumps += 1
	shift += by
	player.model.position += by
	player.position = player.model.position
	player.interest += by
	player.reset_physics_interpolation()
	_pilot.global_position += by # the ground, the sea and the sky look for it before it follows by itself
	for trail: SmokeTrail in player.find_children("*", "SmokeTrail", true, false):
		for i in trail._points.size():
			trail._points[i] += by
	for shot: Bullets.Round in $Bullets._rounds:
		shot.position += by
	var sea := ($Terrain/Sea as TidewaterOcean).get_water_material()
	if sea != null: # there is none without a screen
		sea.set_shader_parameter("world_shift", Vector2(shift.x, shift.z))


func _on_downed(_aircraft: Aircraft) -> void:
	$Screen/Hud.message = "You went down"
	get_tree().create_timer(RETRY).timeout.connect(_start_again) # not the tree itself, which would outlive this try


func _start_again() -> void:
	get_tree().reload_current_scene()
