extends Node3D
## Turns the propellers under this node; the aircraft is its parent. Each engine has two, and the scene mirrors one of
## them, so the same angle turns the pair against each other. Once shot down they run to a stop.

## Turns per second as shown. The real 12.5 would seem to turn backwards at 60 frames per second.
const SPEED := 3.5
## Seconds to run to a stop.
const RUN_DOWN := 4.0
## Angle between one propeller and the next, so that the engines are not in step.
const OFFSET := 0.7

var _running := 1.0
var _angle := 0.0

@onready var _aircraft: Aircraft = get_parent()


func _process(delta: float) -> void:
	turn(delta, _aircraft.alive)


## Moves the propellers on by this many seconds. The blur behind the blades fades as they slow.
func turn(delta: float, powered: bool) -> void:
	_running = move_toward(_running, 1.0 if powered else 0.0, delta / RUN_DOWN)
	_angle = fposmod(_angle + TAU * SPEED * _running * delta, TAU)
	for propeller: Node3D in get_children():
		var blades: MeshInstance3D = propeller.get_node("Blades")
		blades.rotation.z = _angle + OFFSET * propeller.get_index()
		blades.get_node("Blur").transparency = 1.0 - _running
