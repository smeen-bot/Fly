class_name Flare
extends Node3D
## One burning decoy. Burn time, slowing and ejection speed are estimates.

const EJECT_SPEED := 35.0
const BURN_TIME := 4.0
## Speed in m/s it settles at when falling.
const FALL_SPEED := 45.0

var velocity := Vector3.ZERO
var age := 0.0


## How hot it burns now, 0 to 1.
func heat() -> float:
	return smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(BURN_TIME - 1.0, BURN_TIME, age))


func _physics_process(delta: float) -> void:
	age += delta
	var slow := FlightModel.GRAVITY * velocity.length() / FALL_SPEED ** 2
	velocity += (Vector3.DOWN * FlightModel.GRAVITY - velocity * slow) * delta
	position += velocity * delta
	$Glow.scale = Vector3.ONE * (0.3 + heat())
	if age > BURN_TIME:
		$Trail.detach()
		queue_free()
