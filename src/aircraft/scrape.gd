extends Node3D
## Sparks, dust and a grinding sound where the aircraft this is a child of scrapes hardest along the ground.
## All figures are estimates.

## Share of the weight carried times m/s slid at which it looks and sounds its strongest.
@export var strongest := 30.0
## Slower than this in m/s there is nothing to see or hear.
@export var slowest := 1.0
## How fast the sound follows, per second.
@export var fade_rate := 8.0
## Dust off the pavement, and dirt off the grass.
@export var dust := Color("#a9a59c")
@export var dirt := Color("#5d5140")

@onready var _aircraft: Aircraft = get_parent()


func _ready() -> void:
	$Sound.volume_linear = 0.0
	$Sound.play()


func _physics_process(delta: float) -> void:
	var most := 0.0
	var all := 0.0
	for contact in _aircraft.model.contacts:
		if not contact.touching or contact.part == FlightModel.WHEEL or contact.slide < slowest:
			continue
		var work := contact.load * contact.slide
		all += work
		if work > most:
			most = work
			position = contact.at
	var strength := sqrt(clampf(all / strongest, 0.0, 1.0)) if _aircraft.visible else 0.0
	var soft := _aircraft.model.soft
	$Sparks.emitting = strength > 0.0 and not soft
	$Sparks.amount_ratio = strength
	$Dust.emitting = strength > 0.0
	$Dust.amount_ratio = strength
	($Dust.material_override as StandardMaterial3D).albedo_color = dirt if soft else dust
	$Sound.pitch_scale = lerpf(0.75, 1.1, strength) * (0.6 if soft else 1.0)
	$Sound.volume_linear = move_toward($Sound.volume_linear, strength, fade_rate * delta)
