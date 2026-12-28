class_name AiPilot
extends RefCounted
## Flies an aircraft against one target: chases and shoots, breaks away when tailed, dodges missiles, avoids the ground.

const FIRE_RANGE := 900.0
const FIRE_ANGLE := 0.035
## Breaks when the target is this close behind and pointing at it.
const THREAT_RANGE := 1200.0
## Seconds the Instructor's nose trails a steadily moving aim.
const AIM_LAG := 0.6
## Within this range it idles the engine rather than overshoot a target slower by OVERTAKE m/s.
const SADDLE_RANGE := 1500.0
const OVERTAKE := 40.0
## Lights the afterburner below this speed in m/s, or beyond CHASE_RANGE.
const CHASE_RANGE := 3000.0
const AFTERBURNER_SPEED := 230.0
## Height in metres it keeps above ground it is about to fly over.
const SAFE_HEIGHT := 300.0
## Fires a missile between these distances once it has held the lock for LOCK_HOLD seconds, then waits MISSILE_WAIT.
const MISSILE_NEAR := 1000.0
const MISSILE_FAR := 3000.0
const LOCK_HOLD := 1.0
const MISSILE_WAIT := 15.0
## Locks its radar within RADAR_LOCK metres and fires a radar missile between these distances, if no other is on its way to the target. Beyond the heat
## seekers' reach, and nearer than the real ones could. Estimates.
const RADAR_LOCK := 16000.0
const RADAR_NEAR := 3000.0
const RADAR_FAR := 12000.0
const RADAR_WAIT := 20.0
## Notices a missile coming at it this close, and one whose own radar is on it from any distance.
const NOTICE_RANGE := 2000.0
## Goes on dodging a radar missile for this many seconds after it was last heard, and drops chaff once it is this near. Estimates.
const DODGE_MEMORY := 8.0
const CHAFF_RANGE := 8000.0
## Crosses its view up to this many degrees off square, at random for each missile. Within about 5 the missile
## loses it. More lets more of them hit.
const DODGE_ERROR := 12.0
## Metres above the ground below which it climbs instead of diving away from a blind missile.
const LOW := 1500.0
## An escort leaves its bomber for a target this close.
const ENGAGE_RANGE := 9000.0
## How far to the side of the bomber it flies, and m/s of extra speed for each metre it is behind its place.
const ESCORT_GAP := 250.0
const CATCH_UP := 0.05

var _me: Aircraft
var _target: Aircraft
var _last_aim := Vector3.ZERO
var _incoming: Missile
var _dodge_time := 0.0
var _dodge_error := 0.0
var _lock_time := 0.0
var _missile_wait := 0.0
var _radar_wait := 0.0
## The bomber it stays with until the target comes near, or null when hunting, and its side: 1 right, -1 left.
var _escorted: Aircraft
var _side := 1.0


func _init(me: Aircraft, target: Aircraft) -> void:
	_me = me
	_target = target


## Keeps the pilot beside a bomber until its target comes within ENGAGE_RANGE or the bomber goes down.
func escort(bomber: Aircraft, side: float) -> void:
	_escorted = bomber
	_side = side


## Sets the aircraft's controls for this physics step.
func fly(delta: float) -> void:
	if _escorted != null and (not _escorted.alive or _me.model.position.distance_to(_target.model.position) < ENGAGE_RANGE):
		_escorted = null
	_listen(delta)
	_me.flaring = _incoming != null and (_incoming is not RadarMissile or _crosses_near(_incoming))
	_me.model.throttle = _choose_throttle()
	var aim := choose_aim()
	# The nose trails a moving aim, so aim ahead of it.
	var drift := (aim - _last_aim) / delta if _last_aim != Vector3.ZERO else Vector3.ZERO
	_last_aim = aim
	_me.stick = Instructor.steer(_me.model, (aim + drift.limit_length(1.0) * AIM_LAG).normalized())
	var forward := -_me.model.basis.z
	_me.firing = _target.alive \
			and _me.model.position.distance_to(_target.model.position) < FIRE_RANGE \
			and forward.angle_to(_me.lead_point(_target) - _me.model.position) < FIRE_ANGLE
	_work_missiles(delta)
	_work_radar(delta)


## Notes the missile to dodge. One that lost sight of it goes quiet, but still comes.
func _listen(delta: float) -> void:
	var heard := _me.heat.incoming(_me, NOTICE_RANGE, true) if _me.heat != null else null
	_dodge_time = DODGE_MEMORY if heard is RadarMissile else maxf(_dodge_time - delta, 0.0)
	if heard is RadarMissile and heard != _incoming:
		_dodge_error = deg_to_rad(randf_range(-DODGE_ERROR, DODGE_ERROR))
	if heard != null or _dodge_time == 0.0 or not is_instance_valid(_incoming):
		_incoming = heard


## True if chaff could hide it from this missile now, or soon.
func _crosses_near(missile: Missile) -> bool:
	return missile.position.distance_to(_me.model.position) < CHAFF_RANGE and not Radar.looks_down(missile.position, _me) \
			and Radar.crosses(missile.position, _me, (missile.spec as RadarMissileSpec).seeker_notch * 3.0)


## Unit vector the aircraft should point along now.
func choose_aim() -> Vector3:
	var me := _me.model
	var forward := -me.basis.z
	var ahead := Vector3(me.velocity.x, 0.0, me.velocity.z).normalized()
	for seconds: float in [0.0, 1.5, 3.0, 5.0]:
		var there := me.position + me.velocity * seconds
		if there.y < _me.terrain.height_at(there.x, there.z) + SAFE_HEIGHT:
			return (ahead + Vector3.UP * 0.7).normalized()
	if _incoming is RadarMissile:
		# The notch: straight across its view, on the side that is nearer to the nose, and down so that it looks down.
		var way := (_incoming.position - me.position).normalized()
		var side := way.cross(Vector3.UP).normalized()
		side *= 1.0 if side.dot(forward) >= 0.0 else -1.0
		# Once that is blind, dive or climb away from where it expects the aircraft.
		var blind := not (_incoming as RadarMissile).homing
		var rise := -0.1 if not blind else -1.0 if me.position.y > _me.terrain.height_at(me.position.x, me.position.z) + LOW else 1.0
		return (side + Vector3.UP * rise).slide(way).normalized().rotated(Vector3.UP, _dodge_error)
	if _incoming != null:
		# Turn across the missile's path, on the side it is already nearer to.
		var across := _incoming.velocity.cross(Vector3.UP).normalized()
		return (across * (1.0 if across.dot(forward) >= 0.0 else -1.0) + Vector3.UP * 0.1).normalized()
	if _escorted != null:
		var lead := _escorted.model
		return (_station() + lead.velocity * 5.0 - me.position).normalized()
	if not _target.alive:
		return (ahead + Vector3.UP * 0.05).normalized()
	var to_target := _target.model.position - me.position
	var tailed := to_target.length() < THREAT_RANGE and forward.dot(to_target.normalized()) < -0.3 \
			and (-_target.model.basis.z).dot(-to_target.normalized()) > 0.9
	if tailed:
		# Break hard to the side the attacker is on, so it has to turn tighter to follow.
		var side := signf(me.basis.x.dot(to_target))
		var flat_right := ahead.cross(Vector3.UP)
		return (flat_right * (side if side != 0.0 else 1.0) + ahead * 0.2 + Vector3.UP * 0.1).normalized()
	var aim := to_target.normalized() if _wants_missile() else (_me.lead_point(_target) - me.position).normalized()
	# Climb only as steeply as the speed allows, instead of hanging on the engine until it stalls.
	aim.y = minf(aim.y, remap(me.velocity.length(), 90.0, 190.0, -0.3, 0.9))
	return aim.normalized()


## Its place beside the bomber.
func _station() -> Vector3:
	return _escorted.model.position + _escorted.model.basis.x * _side * ESCORT_GAP


func _wants_missile() -> bool:
	var gap := _me.model.position.distance_to(_target.model.position)
	return _me.heat != null and not _me.missiles.is_empty() and _missile_wait == 0.0 and _target.alive \
			and gap > MISSILE_NEAR and gap < MISSILE_FAR


func _work_missiles(delta: float) -> void:
	_missile_wait = maxf(_missile_wait - delta, 0.0)
	var seeker := _me.seeker()
	if seeker == null:
		return
	if not _wants_missile():
		seeker.switch_off()
	elif seeker.state == Seeker.State.OFF:
		seeker.switch_on()
	elif seeker.state == Seeker.State.LOCKED and seeker.target != _target:
		seeker.switch_off() # caught a flare or a friend
	_lock_time = _lock_time + delta if seeker.state == Seeker.State.LOCKED else 0.0
	if _lock_time > LOCK_HOLD:
		_me.press_launch()
		_lock_time = 0.0
		_missile_wait = MISSILE_WAIT


## Finds the target with the radar, locks it and sends a radar missile. The lock makes the target's warning system sound.
func _work_radar(delta: float) -> void:
	_radar_wait = maxf(_radar_wait - delta, 0.0)
	var radar := _me.radar
	if radar == null or _me.heat == null:
		return
	var way := _target.model.position - _me.model.position
	var wanted := _target.alive and _escorted == null and way.length() < RADAR_LOCK and not _me.radar_missiles.is_empty()
	if radar.mode == Radar.Mode.TRACK:
		if not wanted:
			radar.toggle_lock(_me.model.position)
		elif _radar_wait == 0.0 and way.length() > RADAR_NEAR and way.length() < RADAR_FAR and not _under_fire() \
				and way.angle_to(-_me.model.basis.z) < deg_to_rad(_me.radar_missiles[0].spec.gimbal * 0.5):
			_me.chosen = _me.radar_missiles[0].spec
			_me.press_launch()
			_me.chosen = null
			_radar_wait = RADAR_WAIT
	elif wanted:
		var at := Radar.bearing(radar.frame(_me.model.basis), way)
		radar.turn_up(at.y - radar.tilt)
		radar.turn_side(at.x - radar.pan)
		radar.selected = radar.contact_of(_target)
		if radar.selected != null:
			radar.toggle_lock(_me.model.position)


## True while a radar missile from its side flies to the target. More at once could not be escaped without chaff.
func _under_fire() -> bool:
	return _me.heat.get_children().any(func(child: Node) -> bool:
		return child is RadarMissile and child.target == _target and child.shooter.team == _me.team and not child.is_queued_for_deletion())


func _choose_throttle() -> float:
	if _incoming != null and _incoming is not RadarMissile:
		return 0.0 # a cool engine makes the flares stand out
	var speed := _me.model.velocity.length()
	if _escorted != null:
		var behind := (_station() - _me.model.position).dot(_escorted.model.velocity.normalized())
		return 1.0 if speed < _escorted.model.velocity.length() + clampf(behind * CATCH_UP, -20.0, 60.0) else 0.0
	var gap := _me.model.position.distance_to(_target.model.position)
	if speed < AFTERBURNER_SPEED * 0.6:
		return FlightModel.MAX_THROTTLE
	if gap < SADDLE_RANGE and speed > _target.model.velocity.length() + OVERTAKE:
		return 0.0
	return FlightModel.MAX_THROTTLE if speed < AFTERBURNER_SPEED or gap > CHASE_RANGE else 1.0
