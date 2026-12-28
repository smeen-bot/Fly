class_name Radar
extends RefCounted
## The radar in an aircraft's nose, worked like War Thunder's: the beam sweeps a zone bar by bar and shows what it passes over,
## until one target is locked and the beam stays on it. The zone stays level when the aircraft banks, and in TWS it follows the chosen target. Behind a mountain, too small, too far or crossing slowly or behind chaff, nothing is seen.

## SEARCH sees most. TWS scans on while it can guide missiles to several targets, which are not warned. ACM locks the nearest
## enemy in a small zone by itself. TRACK is the lock on a single target.
enum Mode { OFF, SEARCH, TWS, ACM, TRACK }

const ACM_NAMES: Array[String] = ["BORESIGHT", "VERTICAL", "HUD"]
## The beam meets the ground, whose echo hides slow crossers, unless it looks this many degrees up.
const CLUTTER_ELEVATION := 3.5
## Seconds a locked target stays locked unseen, and between looks at it. In between it is taken to fly straight on.
const HOLD := 1.5
const LOOK_INTERVAL := 0.1
## How many scans a target stays on the picture after it was last seen, and the least seconds.
const MEMORY_SCANS := 2.0
const MEMORY := 2.0
const NEAREST := 200.0


## An aircraft the beam has passed over, moved on from there at the speed it had.
class Contact:
	var plane: Aircraft
	var friendly := false
	var position: Vector3
	var velocity: Vector3
	## Seconds since it was seen.
	var age := 0.0


var spec: RadarSpec
var mode := Mode.SEARCH
var contacts: Array[Contact] = []
## The target chosen on the picture, or the locked one in TRACK. Can be null.
var selected: Contact
## Degrees the pilot has turned the scan up from the nose, and to the right. In TWS centre() leaves it to follow the chosen target.
var tilt := 0.0
var pan := 0.0
## Which of the spec's zones and scopes are in use.
var zone := 0
var acm_zone := 0
## In ACM, or in the lock that came of it: the pilot's helmet sight aims the zone, which is only scanned when asked to.
var helmet_aimed := false
var scope := 0
## Where the beam is now: degrees to the right and up in frame().
var beam := Vector2.ZERO

## The mode an unlocked target leads back to: SEARCH or TWS.
var _scan := Mode.SEARCH
var _bar := 0
var _along := 0.0
var _wait := 0.0
## The zone the helmet aims is being scanned.
var _helmet_scan := false
## Degrees to the right and up from where the pilot turned the scan to where it is.
var _lead := Vector2.ZERO


func _init(p_spec: RadarSpec) -> void:
	spec = p_spec


## True if a radar of this reach (against area square metres) gets an echo from an aircraft that stands out from the ground's.
static func echo(terrain: Terrain, eye: Vector3, plane: Aircraft, reach: float, area: float, notch: float) -> bool:
	var gap := plane.model.position - eye
	if gap.length() > reach * pow(plane.spec.radar_area / area, 0.25):
		return false
	if looks_down(eye, plane) and crosses(eye, plane, notch):
		return false
	return terrain.clear_between(eye, plane.model.position)


## True if the beam at an aircraft from eye meets the ground too.
static func looks_down(eye: Vector3, plane: Aircraft) -> bool:
	return (plane.model.position - eye).normalized().y < sin(deg_to_rad(CLUTTER_ELEVATION))


## True if an aircraft flies across the view from eye: it comes or goes slower than notch, in m/s.
static func crosses(eye: Vector3, plane: Aircraft, notch: float) -> bool:
	return absf(plane.model.velocity.dot((plane.model.position - eye).normalized())) < notch


## Degrees to the right and up at which something is seen in a frame.
static func bearing(frame: Basis, way: Vector3) -> Vector2:
	var local := way.normalized() * frame
	return Vector2(rad_to_deg(atan2(local.x, -local.z)), rad_to_deg(asin(clampf(local.y, -1.0, 1.0))))


## The way to something seen at these degrees to the right and up in a frame: bearing turned around.
static func direction(frame: Basis, at: Vector2) -> Vector3:
	return frame * Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(at.y)).rotated(Vector3.UP, deg_to_rad(-at.x))


## The axes the scan is measured in, for an aircraft with these: ahead along the nose, but level with the horizon however it banks.
## The close combat zones bank with the aircraft, as in War Thunder.
func frame(body: Basis) -> Basis:
	var flat := Vector3.UP.cross(body.z)
	if mode == Mode.ACM or flat.is_zero_approx():
		return body
	var steep := rad_to_deg(asin(clampf(absf(body.z.y), 0.0, 1.0)))
	# shortcut: upside down and steeper than level_until the zone swings round where the bank goes from 180 to -180, matters only if that is flown for long
	return body.rotated(-body.z, -flat.signed_angle_to(body.x, -body.z) * clampf((90.0 - steep) / (90.0 - spec.level_until), 0.0, 1.0))


## True if the antenna can turn that way in an aircraft with these axes.
func reaches(body: Basis, way: Vector3) -> bool:
	var off := bearing(body, way)
	return absf(off.x) < spec.gimbal_side and off.y > -spec.gimbal_down and off.y < spec.gimbal_up


func toggle_power() -> void:
	if mode == Mode.OFF:
		mode = _scan
	else:
		switch_off()


func switch_off() -> void:
	mode = Mode.OFF
	contacts.clear()
	selected = null
	_lead = Vector2.ZERO


## Between SEARCH and TWS. Lets go of a lock.
func toggle_tws() -> void:
	if mode == Mode.OFF:
		return
	_scan = Mode.TWS if _scan == Mode.SEARCH else Mode.SEARCH
	_resume()
	zone = 0
	turn_side(0.0)


## Into close combat mode, then with a helmet sight on to the zone that aims, and back out of it. Lets go of a lock.
func toggle_acm(with_helmet := false) -> void:
	if mode == Mode.OFF:
		return
	if mode == Mode.ACM and with_helmet and not helmet_aimed and spec.helmet_zone != Vector4.ZERO:
		helmet_aimed = true
		_helmet_scan = false
	elif mode == Mode.ACM:
		_resume()
	else:
		mode = Mode.ACM
		helmet_aimed = false
		selected = null
		_wait = 0.0


func next_zone() -> void:
	if mode == Mode.ACM and helmet_aimed:
		helmet_aimed = false
	elif mode == Mode.ACM:
		acm_zone = (acm_zone + 1) % spec.acm_zones.size()
	else:
		zone = (zone + 1) % _zones().size()
		turn_side(0.0) # a wider zone has less room to the sides
		_bar = 0
		_along = 0.0


func next_scope() -> void:
	scope = (scope + 1) % spec.scopes.size()


## Turns the scan up or down by these degrees.
func turn_up(by: float) -> void:
	tilt = clampf(tilt + by, -spec.gimbal_down, spec.gimbal_up)


## Turns the scan to the right by these degrees, as far as the whole zone stays within the antenna's reach.
func turn_side(by: float) -> void:
	pan = clampf(pan + by, -_side_room(), _side_room())


## Turns the scan back to straight ahead. In TWS it lets go of the chosen target, which the scan would follow.
func centre_scan() -> void:
	tilt = 0.0
	pan = 0.0
	if mode == Mode.TWS:
		selected = null


## True while the scan follows the chosen target. It goes on scanning, and the target is not locked.
func follows() -> bool:
	return mode == Mode.TWS and selected != null


## The middle of the scan: degrees to the right and up in frame().
func centre() -> Vector2:
	return Vector2(pan, tilt) + _lead


## Moves the choice on to the next enemy on the picture, the nearest to eye first.
func select_next(eye: Vector3) -> void:
	if mode == Mode.TRACK:
		return
	var enemies := contacts.filter(func(contact: Contact) -> bool: return not contact.friendly)
	enemies.sort_custom(func(a: Contact, b: Contact) -> bool:
		return a.position.distance_squared_to(eye) < b.position.distance_squared_to(eye))
	selected = enemies[(enemies.find(selected) + 1) % enemies.size()] if not enemies.is_empty() else null


## Locks the chosen target, or the nearest without a choice, or what the helmet sight points at. Lets go if one is locked.
func toggle_lock(eye: Vector3) -> void:
	if mode == Mode.TRACK:
		_resume()
		return
	if mode == Mode.ACM and helmet_aimed:
		_helmet_scan = true
		_wait = 0.0
		return
	if selected == null:
		select_next(eye)
	if selected != null:
		_lock(selected)


## The name of the close combat zone in use.
func acm_name() -> String:
	return ("HELMET  SCAN" if _helmet_scan else "HELMET") if helmet_aimed else ACM_NAMES[acm_zone]


## What a radar missile can be launched at now, or null.
func target() -> Contact:
	return selected if mode == Mode.TRACK or mode == Mode.TWS else null


## What it knows of an aircraft to guide a missile there, or null.
func report(plane: Aircraft) -> Contact:
	if mode == Mode.TRACK:
		return selected if selected.plane == plane else null
	return contact_of(plane) if mode == Mode.TWS else null


func contact_of(plane: Aircraft) -> Contact:
	for contact in contacts:
		if contact.plane == plane:
			return contact
	return null


## True if its beam stays on this aircraft, which its warning system then hears.
func locked_on(plane: Aircraft) -> bool:
	return mode == Mode.TRACK and selected.plane == plane


## The zone being scanned: degrees to each side, bars, seconds.
func scan_zone() -> Vector3:
	return _zones()[zone]


## Everything the beam passes over in one scan: degrees to the right and up in frame(). Of this it sees only what the antenna reaches.
func scan_area() -> Rect2:
	var area := scan_zone()
	var half := Vector2(area.x, (area.y - 1.0) * 0.5 * spec.bar_height + spec.beam)
	return Rect2(centre() - half, half * 2.0)


## One physics step, after the aircraft has moved.
func step(delta: float, me: Aircraft, field: HeatField) -> void:
	if mode == Mode.OFF:
		return
	if me.damage_model != null and not me.damage_model.works("Radar"):
		switch_off()
		return
	var keep := HOLD if mode == Mode.TRACK else spec.tws_memory if mode == Mode.TWS else maxf(scan_zone().z * MEMORY_SCANS, MEMORY)
	for contact in contacts:
		contact.age += delta
		contact.position += contact.velocity * delta
	contacts = contacts.filter(func(contact: Contact) -> bool: return contact.age < keep and contact.plane in field.aircraft)
	if selected != null and selected not in contacts:
		if mode == Mode.TRACK:
			_resume()
		selected = null
	match mode:
		Mode.TRACK:
			_follow(delta, me, field)
		Mode.ACM when helmet_aimed and me.helmet == Vector3.ZERO: # no longer in the cockpit
			_resume()
		Mode.ACM when not helmet_aimed or _helmet_scan:
			_look_close(delta, me, field)
		Mode.ACM:
			pass
		_:
			_sweep(delta, me, field)


func _zones() -> PackedVector3Array:
	return spec.tws_zones if _scan == Mode.TWS else spec.search_zones


func _resume() -> void:
	mode = _scan
	helmet_aimed = false
	_bar = 0
	_along = 0.0


func _lock(contact: Contact) -> void:
	selected = contact
	contact.age = 0.0 # it may have been a whole scan since it was seen
	mode = Mode.TRACK
	_wait = 0.0


## How far the middle of the scan can turn to each side with the whole zone within the antenna's reach.
func _side_room() -> float:
	return maxf(spec.gimbal_side - scan_zone().x, 0.0)


## Turns the scan towards where the chosen target should be in TWS, as far as the antenna reaches, or else back to where the pilot turned it.
func _steer(delta: float, me: Aircraft) -> void:
	var wanted := Vector2(pan, tilt)
	if follows():
		var body := me.model.basis
		var off := bearing(body, selected.position - me.model.position)
		off = off.clamp(Vector2(-spec.gimbal_side, -spec.gimbal_down), Vector2(spec.gimbal_side, spec.gimbal_up))
		wanted = bearing(frame(body), direction(body, off))
		wanted.x = clampf(wanted.x, -_side_room(), _side_room())
	_lead = _lead.move_toward(wanted - Vector2(pan, tilt), spec.slew * delta)


## Moves the beam along its bar and shows the aircraft it passes over.
func _sweep(delta: float, me: Aircraft, field: HeatField) -> void:
	var area := scan_zone()
	var bars := int(area.y)
	var from := _along
	_along = minf(_along + delta * bars / area.z, 1.0)
	var side := 1.0 if _bar % 2 == 0 else -1.0
	var start := centre().x + lerpf(-area.x, area.x, from) * side
	_steer(delta, me)
	beam = centre() + Vector2(lerpf(-area.x, area.x, _along) * side, ((bars - 1) * 0.5 - _bar) * spec.bar_height)
	var axes := frame(me.model.basis)
	for plane in field.aircraft:
		if plane == me:
			continue
		var at := bearing(axes, plane.model.position - me.model.position)
		if at.x >= minf(start, beam.x) and at.x <= maxf(start, beam.x) and absf(at.y - beam.y) < spec.beam \
				and _sees(me, field, plane, spec.search_notch):
			_show(plane, me)
	if _along == 1.0:
		_along = 0.0
		_bar = (_bar + 1) % bars


func _follow(delta: float, me: Aircraft, field: HeatField) -> void:
	beam = bearing(frame(me.model.basis), selected.position - me.model.position)
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_INTERVAL
		if _sees(me, field, selected.plane, spec.track_notch):
			_show(selected.plane, me)


## Locks the nearest enemy in the close combat zone.
func _look_close(delta: float, me: Aircraft, field: HeatField) -> void:
	var area := spec.helmet_zone if helmet_aimed else spec.acm_zones[acm_zone]
	var axes := Basis.looking_at(me.helmet, me.model.basis.y) if helmet_aimed else me.model.basis
	_wait += delta
	if _wait < area.w:
		return
	_wait = 0.0
	_helmet_scan = false
	var nearest: Aircraft = null
	var closest := spec.acm_reach
	for plane in field.aircraft:
		var gap := plane.model.position - me.model.position
		if plane.team == me.team or gap.length() > closest:
			continue
		var at := bearing(axes, gap)
		if absf(at.x) < area.x and absf(at.y - area.z) < area.y and _sees(me, field, plane, spec.track_notch):
			nearest = plane
			closest = gap.length()
	if nearest != null:
		_lock(_show(nearest, me))


func _sees(me: Aircraft, field: HeatField, plane: Aircraft, notch: float) -> bool:
	var gap := plane.model.position - me.model.position
	return reaches(me.model.basis, gap) and gap.length() > NEAREST and gap.length() < spec.farthest \
			and echo(field.terrain, me.model.position, plane, spec.reach, spec.reference_area, notch) \
			and field.chaff_over(plane, me.model.position, notch) == null


## Puts an aircraft on the picture where it is now.
func _show(plane: Aircraft, me: Aircraft) -> Contact:
	var contact := contact_of(plane)
	if contact == null:
		contact = Contact.new()
		contact.plane = plane
		contact.friendly = plane.team == me.team
		contacts.append(contact)
	contact.position = plane.model.position
	contact.velocity = plane.model.velocity
	contact.age = 0.0
	return contact
