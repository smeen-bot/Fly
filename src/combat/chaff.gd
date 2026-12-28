class_name Chaff
extends Node3D
## A cloud of metal strips that an aircraft leaves behind. Radars take it for the aircraft while that flies across their view
## against the sky, since both then come towards them as slowly. Against the ground its echo hides them both. The figures are estimates.

const LIFE := 4.0
## Hides an aircraft this close, in metres.
const COVER := 300.0
## How fast the air stops it, per second.
const SLOWING := 3.0

var from: Aircraft
var velocity := Vector3.ZERO
var age := 0.0


## True if a radar at eye, which tells speeds this many m/s apart, takes this cloud for the aircraft that left it.
func hides(plane: Aircraft, eye: Vector3, notch: float) -> bool:
	return plane == from and position.distance_to(plane.model.position) < COVER \
			and Radar.crosses(eye, plane, notch) and not Radar.looks_down(eye, plane)


func _physics_process(delta: float) -> void:
	age += delta
	velocity *= exp(-SLOWING * delta)
	position += velocity * delta
	$Glitter.scale = Vector3.ONE * (1.0 + 2.0 * age / LIFE)
	$Glitter.transparency = age / LIFE
	if age > LIFE:
		queue_free()
