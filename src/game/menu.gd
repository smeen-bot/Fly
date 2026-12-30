class_name Menu
extends Node3D
## The main menu: the game opens here. Chooses between the sandbox, the missions and the Fortun valley, what the jet carries, and whether the valley has enemies.

const SORTIE := "res://src/game/dogfight.tscn"
const VALLEY := "res://src/game/fortun_valley.tscn"
const SHOWPIECE := preload("res://src/aircraft/f16am.tscn")


var _jet: Aircraft


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_aircraft()
	%Sandbox.pressed.connect(_fly.bind(false, false))
	%Scramble.pressed.connect(_fly.bind(true, false))
	%HoldTheLine.pressed.connect(_fly.bind(false, true))
	%Valley.pressed.connect(_load.bind(VALLEY))
	%ValleyEnemies.pressed.connect(_switch_valley_enemies)
	_name_valley_enemies()
	%Loadout.pressed.connect(_change_loadout)
	%Quit.pressed.connect(get_tree().quit)
	%Sandbox.grab_focus()


func _fly(scrambling: bool, holding: bool) -> void:
	Dogfight.scrambling = scrambling
	Dogfight.holding = holding
	Dogfight.briefed = false
	_load(SORTIE)


func _load(scene: String) -> void:
	%Choices.hide()
	%Loading.show()
	# Building the terrain blocks for a moment, so let the word be drawn first.
	await RenderingServer.frame_post_draw
	get_tree().change_scene_to_file(scene)


func _switch_valley_enemies() -> void:
	FortunValley.with_enemies = not FortunValley.with_enemies
	_name_valley_enemies()


func _name_valley_enemies() -> void:
	%ValleyEnemies.text = "Fortun valley enemies: %s" % ("on" if FortunValley.with_enemies else "off")


func _change_loadout() -> void:
	Dogfight.ground_attack = not Dogfight.ground_attack
	_show_aircraft()


## The player's jet with the chosen loadout, frozen in a gentle bank beside the choices.
func _show_aircraft() -> void:
	%Loadout.text = "Loadout: ground attack" if Dogfight.ground_attack else "Loadout: air to air"
	if _jet != null:
		_jet.queue_free()
	var jet: Aircraft = SHOWPIECE.instantiate()
	if Dogfight.ground_attack:
		jet.fit(Dogfight.GROUND_ATTACK)
	_jet = jet
	jet.process_mode = Node.PROCESS_MODE_DISABLED
	jet.launch(Transform3D(Basis.from_euler(Vector3(0.12, 2.5, 0.35)), Vector3(4.5, -0.3, -21.0)), 0.0)
	add_child(jet)
	jet.get_node("Model").pose(0.0, 0.0, 0.0, Vector3.ZERO)
