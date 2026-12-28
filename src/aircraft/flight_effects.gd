class_name FlightEffects
extends Node3D
## What the flying of the aircraft this is a child of looks like: its afterburner plumes (under its Flame node), vapour
## off the wingtips and leading-edge root extensions in hard turns, navigation lights and a strobe. All figures are estimates.

## The right wingtip rail's end, the right leading-edge root extension, and the strobe on the back. The left is mirrored.
@export var wingtip := Vector3(4.72, 0.1, 3.05)
@export var root_extension := Vector3(1.05, 0.3, -1.9)
@export var strobe := Vector3(0.0, 0.74, 0.0)
## Load factor, and angle of attack in degrees, at which vapour starts (x) and is thickest (y).
@export var vapour_g := Vector2(4.0, 7.0)
@export var vapour_alpha := Vector2(12.0, 20.0)
## How fast vapour and plume follow, per second.
@export var vapour_rate := 3.0
@export var plume_rate := 4.0
@export var plume_light := 5.0

var _vapour := 0.0
var _plume := 0.0

@onready var _aircraft: Aircraft = get_parent()
@onready var _jets := _aircraft.get_node("Flame").get_children()


func _ready() -> void:
	var mirror := Vector3(-1.0, 1.0, 1.0)
	$TipRight.position = wingtip
	$TipLeft.position = wingtip * mirror
	$RootRight.position = root_extension
	$RootLeft.position = root_extension * mirror
	$Strobe.position = strobe
	$TipRight/Trail.strength = 0.0
	$TipLeft/Trail.strength = 0.0


func _process(delta: float) -> void:
	var model := _aircraft.model
	_plume = move_toward(_plume, model.plume(), plume_rate * delta)
	_burn()
	var flying := _aircraft.alive and not model.on_wheels()
	_vapour = move_toward(_vapour, vapour(model.g_load, model.alpha) if flying else 0.0, vapour_rate * delta)
	for root: GPUParticles3D in [$RootRight, $RootLeft]:
		root.emitting = _vapour > 0.0
		root.transparency = 1.0 - _vapour
	for side: String in ["Right", "Left"]:
		var tip: Node3D = get_node("Tip" + side)
		tip.visible = _aircraft.damage_model == null or wingtip.x < _aircraft.damage_model.cut_at(side)
		var trail: SmokeTrail = tip.get_node("Trail")
		var strength := _vapour if tip.visible else 0.0
		# One last point at 0, so that the next trail does not show a line across the gap.
		trail.emitting = strength > 0.0 or trail.strength > 0.0
		trail.strength = strength


## How thick the vapour is, 0 to 1, at a load factor and an angle of attack in radians.
func vapour(g: float, alpha: float) -> float:
	return clampf(maxf(inverse_lerp(vapour_g.x, vapour_g.y, g),
			inverse_lerp(vapour_alpha.x, vapour_alpha.y, rad_to_deg(alpha))), 0.0, 1.0)


func _burn() -> void:
	var time := Time.get_ticks_msec() * 0.001
	var flicker := 1.0 + 0.12 * sin(time * 47.0) + 0.08 * sin(time * 83.0)
	for jet: MeshInstance3D in _jets:
		jet.visible = _plume > 0.0
		jet.set_instance_shader_parameter("power", _plume)
		jet.get_node("Core").set_instance_shader_parameter("power", _plume)
		jet.get_node("Light").light_energy = plume_light * _plume * flicker
