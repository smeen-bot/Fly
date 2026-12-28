class_name RadarMissile
extends Missile
## An active radar missile, like the AIM-120. The launching aircraft's radar tells it where the target is until its own takes over.
## Told nothing, it flies to where the target would be, and looks for it there. Flares do nothing to it.
## An aircraft that flies across its view hides in the ground's echo, or against the sky can fool it with chaff.

## Metres from where it expects the target that it looks for it: this much, and more for every second it has not been seen.
const GATE := 300.0
const WIDEST_GATE := 5000.0
## Lower than this above the ground, in metres, the target's reflection in it draws the missile down.
const MULTIPATH := 60.0
## How fast it turns into the climb, per second. Estimate.
const LOFT_RATE := 0.5

## Who it is after. Its own radar can take another aircraft near by for it.
var target: Aircraft
## Its own radar is on, and sees the target.
var active := false
var homing := false
## The launching aircraft still tells it where the target is. The link is gone for good
## once that loses the target, or once the missile's own radar has taken over.
var linked := true
## Where it expects the target, and how fast that moves.
var point := Vector3.ZERO
var course := Vector3.ZERO

var _unseen := 0.0
var _wait := 0.0
var _lofting := true


## Leaves the rail for a target on the aircraft's radar.
func launch_at(from: Aircraft, field: HeatField, contact: Radar.Contact) -> void:
	target = contact.plane
	point = contact.position
	course = contact.velocity
	launch(from, field)


func _physics_process(delta: float) -> void:
	_locate(delta)
	super(delta)


## Works out where the target is from its own radar, or else the launching aircraft's, or else from where it was.
func _locate(delta: float) -> void:
	point += course * delta
	_unseen += delta
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = Radar.LOOK_INTERVAL
	var from := shooter as Aircraft
	var report := from.radar.report(target) if linked and not homing and from.alive else null
	linked = report != null
	if linked:
		point = report.position
		course = report.velocity
		_unseen = report.age
	active = active or position.distance_to(point) < (spec as RadarMissileSpec).seeker_reach
	var seen := _find() if active else null
	homing = seen != null
	if homing:
		target = seen
		_unseen = 0.0
		var decoy := _field.chaff_over(seen, position, (spec as RadarMissileSpec).seeker_notch)
		course = decoy.velocity if decoy != null else seen.model.velocity
		point = decoy.position if decoy != null else seen.model.position
		var height := maxf(point.y - _field.terrain.height_at(point.x, point.z), 0.0)
		if height < MULTIPATH:
			point.y -= 2.0 * height * (1.0 - height / MULTIPATH)


## The aircraft its radar sees nearest to where the target should be, or null.
func _find() -> Aircraft:
	var radar := spec as RadarMissileSpec
	var found: Aircraft = null
	var closest := minf(GATE * (1.0 + _unseen), WIDEST_GATE)
	for plane in _field.aircraft:
		var off := plane.model.position.distance_to(point)
		if plane != shooter and off < closest \
				and velocity.angle_to(plane.model.position - position) < deg_to_rad(spec.gimbal) \
				and (point - position).angle_to(plane.model.position - position) < deg_to_rad(radar.seeker_beam) \
				and Radar.echo(_field.terrain, position, plane, radar.seeker_reach, radar.seeker_area, radar.seeker_notch):
			found = plane
			closest = off
	return found


func _thrust() -> float:
	var radar := spec as RadarMissileSpec
	return radar.boost_thrust if age < radar.boost_time else super()


func _guided() -> bool:
	return true


## Climbs first, to fly far in thin air, then proportional navigation.
func _pull() -> Vector3:
	var radar := spec as RadarMissileSpec
	var gap := point - position
	var look := gap.normalized()
	var turn := gap.cross(course - velocity) / gap.length_squared()
	var rise := rad_to_deg(asin(look.y))
	if rise < -radar.loft_end or rise > radar.loft or turn.length() > deg_to_rad(radar.loft_turn):
		_lofting = false
	if _lofting:
		var up := deg_to_rad(radar.loft)
		var climb := Vector3(gap.x, 0.0, gap.z).normalized() * cos(up) + Vector3.UP * sin(up)
		return (climb - velocity.normalized()) * velocity.length() * LOFT_RATE
	return turn.cross(look) * spec.navigation * maxf((velocity - course).dot(look), 100.0)
