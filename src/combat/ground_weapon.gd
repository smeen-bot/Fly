class_name GroundWeapon
extends Missile
## A missile, rocket or bomb for ground targets. It hangs and flies like any Missile, but steers to a point on the ground,
## to the spot of the jet's laser or not at all, and its blast hurts every ground target near by.

## Seconds after release that its brakes open.
const BRAKE_DELAY := 0.3
## Seconds in one step of impact() at first, while the motor and the brakes change much, for how long, and after that. And the longest fall it follows.
const FIRST_STEP := 0.05
const FIRST_TIME := 2.0
const LATER_STEP := 0.2
const IMPACT_TIME := 60.0
## The angle from one bomblet to the next, in radians, which spreads them evenly over a disc.
const GOLDEN := 2.39996

## Where it is going.
var point := Vector3.ZERO
## What it homes on and follows, or null if it flies to the point it was given.
var target: GroundTarget


func _ready() -> void:
	super()
	var ground := spec as GroundWeaponSpec
	$Model.mesh = ground.model
	if has_node("Wings"):
		$Wings.mesh = ground.wings
	if has_node("Flame"):
		var size := ground.caliber / 0.3048 # drawn for the Maverick
		$Flame.scale = Vector3.ONE * size
		$Trail.start_width *= size
		$Trail.end_width *= size
		$Flame.position.z = ground.model.get_aabb().end.z + $Flame.mesh.height * 0.5 * size


## Leaves the aircraft for what its pod is aimed at, or for wherever it falls.
func launch_at(from: Aircraft, field: HeatField) -> void:
	var ground := spec as GroundWeaponSpec
	if not ground.unguided:
		point = from.pod.aim_point()
		if ground.needs_lock:
			target = from.pod.target
	launch(from, field)
	if has_node("Wings"):
		$Wings.show()


## Where an unguided weapon released now would hit the ground, or INF if it flies too long. The same flight as Missile._fly()
## without steering, written out because the jet asks in every step.
static func impact(ground: GroundWeaponSpec, terrain: Terrain, at: Vector3, speed: Vector3) -> Vector3:
	var falling := Vector3.DOWN * FlightModel.GRAVITY
	var slick := 0.5 * FlightModel.SEA_LEVEL_DENSITY * ground.drag_area()
	var braked := 0.5 * FlightModel.SEA_LEVEL_DENSITY * ground.brake_drag * PI * 0.25 * ground.caliber * ground.caliber
	var fastest := ground.max_mach * FlightModel.SPEED_OF_SOUND
	var time := 0.0
	while time < IMPACT_TIME:
		var step := FIRST_STEP if time < FIRST_TIME else LATER_STEP
		var now := speed.length()
		var push := -(braked if ground.brake_drag > 0.0 and time > BRAKE_DELAY else slick) * exp(-maxf(at.y, 0.0) / FlightModel.DENSITY_SCALE_HEIGHT) * now * now
		var mass := ground.mass
		if ground.burn_time > 0.0:
			mass = lerpf(mass, ground.burnt_mass, minf(time / ground.burn_time, 1.0))
			if time < ground.burn_time:
				push += ground.thrust
		var next := (speed + (speed * (push / mass / now) + falling) * step).limit_length(fastest)
		var there := at + (speed + next) * 0.5 * step
		var under := there.y - terrain.height_at(there.x, there.z)
		if under < 0.0:
			var over := at.y - terrain.height_at(at.x, at.z)
			return at.lerp(there, over / (over - under)) if over > 0.0 else at
		at = there
		speed = next
		time += step
	return Vector3.INF


func _drag_area() -> float:
	var ground := spec as GroundWeaponSpec
	if ground.brake_drag > 0.0 and age > BRAKE_DELAY:
		return ground.brake_drag * PI * 0.25 * ground.caliber * ground.caliber
	return super()


func _thrust() -> float:
	var ground := spec as GroundWeaponSpec
	return ground.boost_thrust if age < ground.boost_time else super()


func _guided() -> bool:
	var ground := spec as GroundWeaponSpec
	if ground.laser:
		var spot := (shooter as Aircraft).laser_spot() if is_instance_valid(shooter) else Vector3.INF
		if spot.is_finite():
			point = spot
		elif ground.needs_laser:
			return false
	return not ground.unguided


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


## shortcut: bomblets scatter when it reaches the ground, not from a dispenser opening above; change it if that is ever seen up close.
func _explode() -> void:
	var ground := spec as GroundWeaponSpec
	for i in ground.bomblets:
		var at := position
		if ground.bomblets > 1:
			at += Vector3(ground.spread * sqrt((i + 0.5) / ground.bomblets), 0.0, 0.0).rotated(Vector3.UP, GOLDEN * i)
		at.y = _field.terrain.height_at(at.x, at.z) if ground.bomblets > 1 else maxf(at.y, _field.terrain.height_at(at.x, at.z))
		_field.blast(at, ground, shooter)
	_vanish()
