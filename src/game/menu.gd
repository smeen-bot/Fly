class_name Menu
extends Node
## The main menu: the game opens here. Chooses between the sandbox, the missions and the Fortun valley, what the jet carries, and the settings.
## It is the screen in an F-16AM's front panel, with the player's jet on it in green.

const SORTIE := "res://src/game/dogfight.tscn"
const VALLEY := "res://src/game/fortun_valley.tscn"
const SHOWPIECE := preload("res://src/aircraft/f16am.tscn")
## Where the jet is between the choices, and while its loadout is changed: from above with its nose up, so that left is on the left.
static var _beside := Transform3D(Basis.from_euler(Vector3(0.16, -2.15, -0.12)), Vector3(1.9, 0.9, -25.0))
static var _on_show := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(-0.75, 1.75, -29.5))
## Radians the jet swings to either side between the choices, and how fast.
const SWING := 0.2
const SWING_RATE := 0.35

var _jet: Aircraft
var _time := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Loadout.read()
	Settings.read()
	Settings.apply()
	%Picture.texture = %Jet.get_texture()
	_show_aircraft()
	%Sandbox.pressed.connect(_fly.bind(false, false))
	%Scramble.pressed.connect(_fly.bind(true, false))
	%HoldTheLine.pressed.connect(_fly.bind(false, true))
	%Valley.pressed.connect(_load.bind(VALLEY))
	_name_valley()
	%Loadout.pressed.connect(_open_loadout)
	%LoadoutScreen.changed.connect(_show_aircraft)
	%LoadoutScreen.closed.connect(_close_loadout)
	%Settings.pressed.connect(_open_settings)
	%SettingsScreen.closed.connect(_close_settings)
	%Quit.pressed.connect(get_tree().quit)
	for choice: Button in %Choices.get_children():
		choice.mouse_entered.connect(choice.grab_focus) # so that only one is lit
	%Sandbox.grab_focus()


func _process(delta: float) -> void:
	_time += delta
	if %Column.visible:
		_jet.transform = Transform3D(Basis(Vector3.UP, sin(_time * SWING_RATE) * SWING) * _beside.basis, _beside.origin)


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


func _name_valley() -> void:
	%Valley.note = "Ground attack, enemies %s" % ("on" if FortunValley.with_enemies else "off")


func _open_loadout() -> void:
	%Column.hide()
	%LoadoutScreen.open()
	_show_aircraft()


func _close_loadout() -> void:
	%Column.show()
	_show_aircraft()
	%Loadout.grab_focus()


func _open_settings() -> void:
	%Column.hide()
	%Picture.hide()
	%SettingsScreen.open()


func _close_settings() -> void:
	%Column.show()
	%Picture.show()
	_name_valley()
	%Settings.grab_focus()


## The player's jet with the chosen loadout, frozen between the choices, or from above while the loadout is changed.
func _show_aircraft() -> void:
	%Loadout.note = Loadout.current_name()
	if _jet != null:
		_jet.queue_free()
	_jet = SHOWPIECE.instantiate()
	_jet.fit(Loadout.build(Loadout.current))
	_jet.process_mode = Node.PROCESS_MODE_DISABLED
	_jet.launch(_on_show if %LoadoutScreen.visible else _beside, 0.0)
	%Jet.add_child(_jet)
	_jet.get_node("Model").pose(0.0, 0.0, 0.0, Vector3.ZERO)
	for slot in Loadout.SLOTS:
		# The picture is drawn at twice the size it is shown in.
		%LoadoutScreen.place_pin(slot, %Camera.unproject_position(_on_show * Loadout.SLOTS[slot]) * %LoadoutScreen.size.x / %Jet.size.x)
