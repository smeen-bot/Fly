class_name Missile
extends Node3D
## One heat-seeking missile, and the flight of every other kind. It hangs under an Aircraft's Pylons node until launch, then flies in the HeatField.

@export var spec: MissileSpec

var seeker: Seeker
## The Aircraft or GroundTarget that fired it.
var shooter: Node3D
var velocity := Vector3.ZERO
var age := 0.0

var _field: HeatField


func _ready() -> void:
	if seeker == null: # launching moves it in the tree, which must not reset it
		seeker = Seeker.new(spec)
		set_physics_process(false)


## Leaves the rail with the seeker's lock.
func launch(from: Aircraft, field: HeatField) -> void:
	var at := Transform3D(from.model.basis, from.model.position) * transform
	velocity = from.model.velocity
	reparent(field)
	_leave(from, field, at)


## Leaves a launcher on the ground at this speed in m/s, along the way it points and locked on the target.
func launch_from_ground(from: GroundTarget, field: HeatField, at: Transform3D, speed: float, target: Aircraft) -> void:
	velocity = -at.basis.z * speed
	field.add_child(self)
	_leave(from, field, at)
	seeker.lock(target, (target.model.position - at.origin).normalized())


func _leave(from: Node3D, field: HeatField, at: Transform3D) -> void:
	shooter = from
	_field = field
	transform = at
	show() # rockets are hidden inside their pod until then
	reset_physics_interpolation()
	set_physics_process(true)
	if spec.burn_time > 0.0:
		$Flame.show()
		$Trail.emitting = true
		$Sound.play()


func _physics_process(delta: float) -> void:
	age += delta
	var burning := age < spec.burn_time
	if not burning and spec.burn_time > 0.0:
		$Flame.hide()
		$Trail.emitting = false
	var forward := velocity.normalized()
	if seeker.state == Seeker.State.LOCKED:
		seeker.follow(delta, _field, position, velocity, forward, spec.gimbal)
	_fly(delta, forward)
	basis = Basis.looking_at(velocity, basis.y)
	if _check_fuse(delta):
		return
	if position.y < _field.terrain.height_at(position.x, position.z) or age > spec.life:
		_explode()


## Point-mass flight: thrust and drag along the path, steering across it.
func _fly(delta: float, forward: Vector3) -> void:
	var speed := velocity.length()
	var thickness := exp(-maxf(position.y, 0.0) / FlightModel.DENSITY_SCALE_HEIGHT)
	var pressure := 0.5 * FlightModel.SEA_LEVEL_DENSITY * thickness * speed * speed
	var mass := lerpf(spec.mass, spec.burnt_mass, minf(age / spec.burn_time, 1.0))
	var limit := spec.max_g * FlightModel.GRAVITY * minf(speed * speed * thickness / spec.full_g_speed ** 2, 1.0)
	var pull := Vector3.ZERO
	if age > spec.guidance_delay and _guided():
		pull = _pull() + Vector3.UP * FlightModel.GRAVITY
		pull = pull.slide(forward).limit_length(limit)
	var push := _thrust() - pressure * _drag_area()
	push -= mass * pull.length() * sin(deg_to_rad(spec.max_alpha)) * pull.length() / maxf(limit, 0.1)
	velocity += (forward * push / mass + pull + Vector3.DOWN * FlightModel.GRAVITY) * delta
	velocity = velocity.limit_length(spec.max_mach * FlightModel.SPEED_OF_SOUND)
	position += velocity * delta


## Drag area in square metres now.
func _drag_area() -> float:
	return spec.drag_area()


## Newtons its motor gives now.
func _thrust() -> float:
	return spec.thrust if age < spec.burn_time else 0.0


## True while it knows where to go.
func _guided() -> bool:
	return seeker.state == Seeker.State.LOCKED


## The sideways acceleration it wants, in m/s^2: proportional navigation, without holding itself up.
func _pull() -> Vector3:
	return seeker.turn.cross(seeker.look) * spec.navigation * maxf(seeker.closing, 100.0)


## Explodes at the closest point to an aircraft it passes. True if it did.
func _check_fuse(delta: float) -> bool:
	for plane in _field.aircraft:
		if plane == shooter and age < spec.fuse_delay:
			continue
		var gap := position - plane.model.position
		var before := gap - (velocity - plane.model.velocity) * delta
		var nearest := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, before, gap)
		var miss := maxf(nearest.length() - plane.spec.hit_radius, 0.0)
		# Touching always sets it off. The proximity fuse waits until it starts to move away again.
		if miss == 0.0 or (age > spec.fuse_delay and miss < spec.fuse_radius and not nearest.is_equal_approx(gap)):
			position = plane.model.position + nearest
			plane.hit(lerpf(spec.max_damage, spec.min_damage, miss / spec.fuse_radius), position)
			_field.struck.emit(shooter, plane)
			_explode()
			return true
	return false


func _explode() -> void:
	_field.burst.emit(position)
	_vanish()


func _vanish() -> void:
	set_physics_process(false)
	if has_node("Trail"):
		$Trail.detach()
	queue_free()
