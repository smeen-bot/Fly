extends Node
## What the player hears in the headset: the missile seeker's growl and the missile warning.

@onready var _pilot: PlayerPilot = get_parent()


func _process(_delta: float) -> void:
	var plane := _pilot.aircraft
	var seeker := plane.seeker() if plane != null and plane.alive else null
	_play($Search, seeker != null and seeker.state == Seeker.State.SEARCHING)
	_play($Lock, seeker != null and seeker.state == Seeker.State.LOCKED)
	_play($Warning, _pilot.incoming() != null)


func _play(player: AudioStreamPlayer, wanted: bool) -> void:
	if player.playing != wanted:
		player.playing = wanted
