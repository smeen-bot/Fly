class_name BomberPilot
extends RefCounted
## Flies a bomber straight and level over a point. It never evades, and leaves the shooting to
## its TailGunner.

## Metres ahead it looks when closing on its height: further is gentler.
const LOOK_AHEAD := 4000.0
## Share of full throttle added for each m/s it is too slow, around CRUISE_THROTTLE.
const THROTTLE_GAIN := 0.05
const CRUISE_THROTTLE := 0.6

var _me: Aircraft
var _target: Vector3
var _speed: float


## target is the point to fly over, at the height to fly. speed is in m/s.
func _init(me: Aircraft, target: Vector3, speed: float) -> void:
	_me = me
	_target = target
	_speed = speed


## Sets the aircraft's controls for this physics step.
func fly(_delta: float) -> void:
	var model := _me.model
	var way := _target - model.position
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	model.throttle = clampf(CRUISE_THROTTLE + (_speed - model.velocity.length()) * THROTTLE_GAIN, 0.0, 1.0)
	# The flight path, not the nose, has to point there: add the angle the wing needs to carry the weight.
	var climb := way.y / LOOK_AHEAD - model.velocity.y / _speed
	_me.stick = Instructor.steer(model, (flat + Vector3.UP * (tan(model.alpha) + climb)).normalized())


## Metres left to its target, seen from above.
func distance_left() -> float:
	var way := _target - _me.model.position
	return Vector2(way.x, way.z).length()
