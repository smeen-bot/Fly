class_name HeatField
extends Node3D
## Everything a missile can see, and the missiles and flares in the air (this node's children).

signal struck(shooter: Node3D, target: Aircraft)
signal burst(at: Vector3)
## A ground weapon went off. hurt is true if it damaged a ground target.
signal blasted(shooter: Aircraft, at: Vector3, spec: GroundWeaponSpec, hurt: bool)

const FLARE := preload("res://src/combat/flare.tscn")
const CHAFF := preload("res://src/combat/chaff.tscn")

## Aircraft still flying. Shared with Bullets.targets.
var aircraft: Array[Aircraft] = []
## Vehicles and buildings, the destroyed ones too. Heat seekers ignore them.
var ground_targets: Array[GroundTarget] = []
var terrain: Terrain
## The light the sun shines from, or null for no sun.
var sun: Node3D


## One thing a seeker sees.
class Heat:
	var source: Node3D
	var position: Vector3
	var velocity: Vector3
	var strength: float


## What a seeker at eye sees inside a cone (half_angle in radians) around look: aircraft and flares, strongest first.
func seen(spec: MissileSpec, eye: Vector3, look: Vector3, half_angle: float, ignore: Aircraft = null) -> Array[Heat]:
	var found: Array[Heat] = []
	for plane in aircraft:
		if plane != ignore:
			_look_at(found, spec, eye, look, half_angle, plane, plane.model.position, plane.model.velocity)
	for flare in flares():
		_look_at(found, spec, eye, look, half_angle, flare, flare.position, flare.velocity)
	found.sort_custom(func(a: Heat, b: Heat) -> bool: return a.strength > b.strength)
	return found


## Flares burning now.
func flares() -> Array[Node]:
	return get_children().filter(func(child: Node) -> bool: return child is Flare and not child.is_queued_for_deletion())


## Releases a flare from an aircraft.
func drop_flare(from: Aircraft, side: float) -> void:
	var flare: Flare = FLARE.instantiate()
	var basis_now := from.model.basis
	flare.position = from.model.position - basis_now.y * 1.5 + basis_now.z * 5.0
	flare.velocity = from.model.velocity + (basis_now.x * side - basis_now.y) * Flare.EJECT_SPEED
	add_child(flare)


## Releases a cloud of chaff from an aircraft.
func drop_chaff(from: Aircraft) -> void:
	var chaff: Chaff = CHAFF.instantiate()
	chaff.from = from
	chaff.position = from.model.position + from.model.basis.z * 5.0
	chaff.velocity = from.model.velocity
	add_child(chaff)


## The newest chaff that a radar at eye takes for this aircraft, or null. notch is the slowest it can tell from standing still, in m/s.
func chaff_over(plane: Aircraft, eye: Vector3, notch: float) -> Chaff:
	var newest: Chaff = null
	for child in get_children():
		var chaff := child as Chaff
		if chaff != null and not chaff.is_queued_for_deletion() and chaff.hides(plane, eye, notch):
			newest = chaff
	return newest


## A ground weapon's explosion: hurts every ground target it reaches, less the further away.
func blast(at: Vector3, spec: GroundWeaponSpec, shooter: Aircraft) -> void:
	var hurt := false
	for target in ground_targets:
		var gap := target.gap_to(at)
		if target.alive and gap < spec.fuse_radius:
			target.hit(lerpf(spec.max_damage, spec.min_damage, gap / spec.fuse_radius))
			hurt = true
	blasted.emit(shooter, at, spec, hurt)


## The nearest missile the other side fired that is within reach metres and closing on this aircraft, or null.
## With hears_radar one whose own radar is on this aircraft counts from any distance.
func incoming(plane: Aircraft, reach: float, hears_radar := false) -> Missile:
	var nearest: Missile = null
	for child in get_children():
		var missile := child as Missile
		if missile == null or missile is GroundWeapon or missile.shooter.team == plane.team:
			continue
		var gap := plane.model.position - missile.position
		var closing := missile.velocity - plane.model.velocity
		var heard := hears_radar and missile is RadarMissile and (missile as RadarMissile).homing and (missile as RadarMissile).target == plane
		if (gap.length() < reach or heard and nearest == null) and closing.dot(gap) > 0.0 and closing.angle_to(gap) < deg_to_rad(20.0):
			reach = gap.length()
			nearest = missile
	return nearest


func _look_at(found: Array[Heat], spec: MissileSpec, eye: Vector3, look: Vector3, half_angle: float,
		source: Node3D, at: Vector3, velocity: Vector3) -> void:
	var gap := at - eye
	if look.angle_to(gap) > half_angle:
		return
	var reach := spec.flare_range * sqrt((source as Flare).heat()) if source is Flare else _jet_range(spec, source, gap)
	var strength := spec.strength(reach, gap.length())
	if strength < 1.0 or (sun != null and gap.angle_to(sun.global_basis.z) < deg_to_rad(spec.sun_angle)) \
			or not terrain.clear_between(eye, at):
		return
	var heat := Heat.new()
	heat.source = source
	heat.position = at
	heat.velocity = velocity
	heat.strength = strength
	found.append(heat)


## Metres from which a jet can be locked, seen along gap: hot exhaust from behind, warm skin all round.
## Scaling both with thrust is an estimate: it makes the afterburner stand out and idling hide.
func _jet_range(spec: MissileSpec, plane: Aircraft, gap: Vector3) -> float:
	var heat := plane.model.thrust / plane.spec.dry_thrust
	var behind := maxf(gap.normalized().dot(-plane.model.basis.z), 0.0)
	return sqrt(spec.rear_range ** 2 * heat * behind + spec.front_range ** 2 * maxf(heat, 1.0))
