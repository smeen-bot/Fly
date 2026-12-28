class_name TailGunner
extends Node3D
## The computer's gunner in a bomber's tail; the bomber is its parent. Swings its guns to the nearest enemy behind,
## aims ahead of it and fires in bursts. The guns' rate, speed, damage and spread are in the bomber's spec.
## Every figure here is an estimate, tuned so that sitting still behind a bomber is deadly and a quick pass is not.

## Fires once its guns are this close to where it wants them, in degrees.
const ON_TARGET := 1.5
## Metres from the hinge to the muzzles.
const BARREL := 0.95

## Degrees the guns swing from straight back, to any side, and how many a second.
@export var arc := 60.0
@export var turn_rate := 45.0
## Metres within which it follows a target, and opens fire.
@export var notice_range := 2000.0
@export var fire_range := 1000.0
## Seconds from noticing a target to the first round, and how long its bursts and the pauses between them last.
@export var reaction := 1.5
@export var burst := 1.0
@export var pause := 1.2
## Its aim wanders this many milliradians off, up and down and to the sides.
@export var aim_error := 12.0

var firing := false
var target: Aircraft

## Where the guns point, as a unit vector in the bomber's own axes.
var _aim := Vector3.BACK
var _wait := 0.0
var _burst_left := 0.0
var _next_round := 0.0
## Where its wandering aim is now, in radians along two slow waves.
var _wander := Vector2(randf(), randf()) * TAU

@onready var _bomber: Aircraft = get_parent()


func _physics_process(delta: float) -> void:
	var nearest := find_target() if _bomber.alive else null
	if nearest != target:
		target = nearest
		_wait = reaction
		_burst_left = burst
	_wander += Vector2(1.7, 2.3) * delta
	firing = false
	if _bomber.alive:
		var wanted := _choose_aim() if target != null else Vector3.BACK
		_aim = _aim.slerp(wanted, minf(deg_to_rad(turn_rate) * delta / maxf(_aim.angle_to(wanted), 0.0001), 1.0))
		$Guns.basis = Basis.looking_at(_aim)
		_wait = maxf(_wait - delta, 0.0)
		firing = target != null and _wait == 0.0 and _aim.angle_to(wanted) < deg_to_rad(ON_TARGET) \
				and _gun().distance_to(target.model.position) < fire_range
	_fire(delta)


func _process(delta: float) -> void:
	$Sound.volume_linear = move_toward($Sound.volume_linear, 1.0 if firing and _bomber.visible else 0.0, 36.0 * delta)


## The nearest enemy it can both see and point at, or null.
func find_target() -> Aircraft:
	var found: Aircraft = null
	var closest := notice_range
	for aircraft in _bomber.bullets.targets:
		var way := aircraft.model.position - _gun()
		if aircraft.team != _bomber.team and way.length() < closest \
				and way.angle_to(_bomber.model.basis.z) < deg_to_rad(arc):
			found = aircraft
			closest = way.length()
	return found


## The guns' hinge in the world.
func _gun() -> Vector3:
	return _bomber.model.position + _bomber.model.basis * position


## Where to point to hit the target if it keeps its course, with the gunner's own error, in the bomber's axes.
func _choose_aim() -> Vector3:
	var way := target.model.position - _gun()
	var drift := target.model.velocity - _bomber.model.velocity
	var meet := Bullets.lead(way, drift, _bomber.spec.muzzle_speed)
	var stray := Vector3(sin(_wander.x), sin(_wander.y), 0.0) * aim_error * 0.001
	return (_bomber.model.basis.inverse() * meet.normalized() + stray).normalized()


func _fire(delta: float) -> void:
	_next_round = maxf(_next_round - delta, 0.0)
	if not firing:
		return
	while _next_round < delta:
		_next_round += 1.0 / _bomber.spec.rounds_per_second
		var way := _bomber.model.basis * _aim
		_bomber.shoot(_gun() + way * BARREL, way)
	_burst_left -= delta
	if _burst_left <= 0.0:
		_burst_left = burst
		_wait = pause
