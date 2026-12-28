class_name GroundWeapon
extends Missile
## A missile or gliding bomb for ground targets. It hangs and flies like any Missile, but steers to a
## point on the ground, and its blast hurts every ground target near by.

## Where it is going.
var point := Vector3.ZERO
## What it homes on and follows, or null if it flies to the point it was given.
var target: GroundTarget


## Leaves the aircraft for what its pod is aimed at.
func launch_at(from: Aircraft, field: HeatField) -> void:
	point = from.pod.aim_point()
	if (spec as GroundWeaponSpec).needs_lock:
		target = from.pod.target
	launch(from, field)
	if has_node("Wings"):
		$Wings.show()


func _thrust() -> float:
	var ground := spec as GroundWeaponSpec
	return ground.boost_thrust if age < ground.boost_time else super()


func _guided() -> bool:
	return true


func _pull() -> Vector3:
	if target != null:
		point = target.centre()
	var gap := point - position
	var turn := -gap.cross(velocity) / gap.length_squared()
	return turn.cross(gap.normalized()) * spec.navigation * maxf(velocity.dot(gap.normalized()), 100.0)


## Explodes on the first ground target in its way. True if it did.
func _check_fuse(delta: float) -> bool:
	for other in _field.ground_targets:
		var touched: Variant = other.touched_by(position - velocity * delta, position)
		if touched != null:
			position = touched
			_explode()
			return true
	return false


func _explode() -> void:
	position.y = maxf(position.y, _field.terrain.height_at(position.x, position.z))
	_field.blast(position, spec, shooter)
	_vanish()
