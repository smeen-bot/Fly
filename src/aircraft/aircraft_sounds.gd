class_name AircraftSounds
extends Node3D
## Engine, afterburner and gun of the aircraft this is a child of. Sounds are made by tools/sounds/design.py.

const FADE_RATE := 12.0

@export var gun_sound: AudioStream

@onready var _aircraft: Aircraft = get_parent()


func _ready() -> void:
	$Gun.stream = gun_sound
	for player: AudioStreamPlayer3D in get_children():
		player.volume_linear = 0.0
		player.play(randf() * player.stream.get_length()) # so that several engines do not beat in step


func _process(delta: float) -> void:
	var flying := _aircraft.visible
	var power := _aircraft.model.thrust / _aircraft.spec.dry_thrust
	$Engine.pitch_scale = lerpf(0.7, 1.1, clampf(power, 0.0, 1.0))
	_fade($Engine, lerpf(0.35, 1.0, clampf(power, 0.0, 1.0)) if flying and _aircraft.model.running() else 0.0, delta)
	_fade($Afterburner, 1.0 if flying and _aircraft.model.afterburner() else 0.0, delta)
	_fade($Gun, 1.0 if flying and _aircraft.firing else 0.0, 3.0 * delta)


func _fade(player: AudioStreamPlayer3D, volume: float, delta: float) -> void:
	player.volume_linear = move_toward(player.volume_linear, volume, FADE_RATE * delta)
