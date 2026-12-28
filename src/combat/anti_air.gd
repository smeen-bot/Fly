class_name AntiAir
extends Node3D
## What makes a ground target shoot at aircraft: guns, missiles or both, worked by the computer. Its parent is the vehicle.
## Swings the turret (Model/Turret) to the nearest enemy aircraft it can see, on the move too. Mountains hide aircraft.
## Every figure here is an estimate, made for a fair fight: the real weapons reach several times further.

## Its missile has just left for this aircraft.
signal launched(at: Aircraft)

## Fires once its guns are this close to where it wants them, in degrees.
const ON_TARGET := 1.5
## Metres from the turret's middle to the muzzles.
const BARREL := 3.0
## m/s at which a missile leaves its tube.
const EJECT_SPEED := 40.0
## Holds its missile while a friendly aircraft is this close to the line to the target, in degrees.
const CLEAR := 4.0
## Loudness at which the guns' sound fades in and out, per second.
const FADE := 36.0

## Degrees a second the turret swings.
@export var turn_rate := 60.0
## Seconds from noticing a target to the first shot.
@export var reaction := 1.0
@export_group("Guns")
## Metres within which they open fire, or 0 for a vehicle without guns.
@export var gun_range := 0.0
@export var rounds_per_second := 40.0
@export var muzzle_speed := 960.0
@export var round_damage := 2.0
## How long bursts and the pauses between them last, in seconds.
@export var burst := 1.0
@export var pause := 1.0
## The aim wanders this many milliradians off, and each round strays up to this many more.
@export var aim_error := 6.0
@export var stray := 4.0
@export_group("Missiles")
## A Missile, or nothing for a vehicle without missiles.
@export var missile: PackedScene
## Fires at targets between these distances in metres, below this height above the sea.
@export var missile_near := 800.0
@export var missile_range := 4500.0
@export var ceiling := 3000.0
## Seconds between its missiles.
@export var missile_pause := 14.0

## Given by the sortie. Without them it does nothing.
var bullets: Bullets
var heat: HeatField
var target: Aircraft
var firing := false

## Where the turret points, in the world.
var _aim := Vector3.ZERO
var _wait := 0.0
var _burst_left := 0.0
var _next_round := 0.0
var _missile_wait := 0.0
## Where its wandering aim is now, in radians along two slow waves.
var _wander := Vector2(randf(), randf()) * TAU

@onready var _vehicle: GroundTarget = get_parent()


func _physics_process(delta: float) -> void:
	firing = false
	if heat == null or not _vehicle.alive:
		return
	var nearest := find_target()
	if nearest != target:
		target = nearest
		_wait = reaction
		_burst_left = burst
		_missile_wait = maxf(_missile_wait, reaction)
	_wander += Vector2(1.7, 2.3) * delta
	_wait = maxf(_wait - delta, 0.0)
	_missile_wait = maxf(_missile_wait - delta, 0.0)
	var wanted := _choose_aim() if target != null else -_vehicle.basis.z
	if _aim == Vector3.ZERO:
		_aim = wanted
	_aim = _aim.slerp(wanted, minf(deg_to_rad(turn_rate) * delta / maxf(_aim.angle_to(wanted), 0.0001), 1.0)).normalized()
	var local := _vehicle.basis.inverse() * _aim
	_vehicle.get_node("Model/Turret").rotation.y = atan2(-local.x, -local.z)
	if target == null or _aim.angle_to(wanted) > deg_to_rad(ON_TARGET):
		return
	firing = _wait == 0.0 and _gap(target) < gun_range
	_fire(delta)
	if _missile_wait == 0.0 and _in_missile_range(target) and _clear_of_friends():
		_launch()


func _process(delta: float) -> void:
	$Sound.volume_linear = move_toward($Sound.volume_linear, 1.0 if firing else 0.0, FADE * delta)


## The nearest enemy aircraft that it can see and one of its weapons reaches, or null.
func find_target() -> Aircraft:
	var found: Aircraft = null
	var closest := INF
	for aircraft in heat.aircraft:
		if aircraft.team == _vehicle.team or _gap(aircraft) > closest \
				or not (_gap(aircraft) < gun_range or _in_missile_range(aircraft)):
			continue
		if heat.terrain.clear_between(global_position, aircraft.model.position):
			found = aircraft
			closest = _gap(aircraft)
	return found


func _gap(aircraft: Aircraft) -> float:
	return global_position.distance_to(aircraft.model.position)


func _in_missile_range(aircraft: Aircraft) -> bool:
	return missile != null and _gap(aircraft) > missile_near and _gap(aircraft) < missile_range \
			and aircraft.model.position.y < ceiling


## Where to point the guns, with the gunner's own error.
func _choose_aim() -> Vector3:
	var meet := Bullets.lead(target.model.position - global_position, target.model.velocity, muzzle_speed)
	var error := Vector3(sin(_wander.x), sin(_wander.y), 0.0) * aim_error * 0.001
	return Basis.looking_at(meet) * (Vector3.FORWARD + error).normalized()


func _fire(delta: float) -> void:
	_next_round = maxf(_next_round - delta, 0.0)
	if not firing:
		return
	while _next_round < delta:
		_next_round += 1.0 / rounds_per_second
		var off := Vector3(randf_range(-stray, stray), randf_range(-stray, stray), 0.0) * 0.001
		var way := Basis.looking_at(_aim) * (Vector3.FORWARD + off).normalized()
		bullets.fire(_vehicle, global_position + _aim * BARREL, way * muzzle_speed, round_damage)
	_burst_left -= delta
	if _burst_left <= 0.0:
		_burst_left = burst
		_wait = pause


func _launch() -> void:
	_missile_wait = missile_pause
	var shot: Missile = missile.instantiate()
	shot.launch_from_ground(_vehicle, heat, Transform3D(Basis.looking_at(_aim), global_position + _aim * BARREL), EJECT_SPEED, target)
	launched.emit(target)


## The seeker does not know friend from enemy, so nothing friendly may be near its line of sight.
func _clear_of_friends() -> bool:
	var way := target.model.position - global_position
	for aircraft in heat.aircraft:
		if aircraft.team == _vehicle.team and way.angle_to(aircraft.model.position - global_position) < deg_to_rad(CLEAR):
			return false
	return true
