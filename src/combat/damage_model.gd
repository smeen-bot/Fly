class_name DamageModel
extends RefCounted
## The state of every part of one aircraft, and what that does to its FlightModel. Holds no nodes, so tests can shoot
## at it directly. Everything is in the aircraft's own axes: x right, y up, z aft.

## A part came off: a flap, a tail surface, or the wing from section "WingRoot", "WingMiddle" or "WingTip" outwards.
signal broke_off(title: String)

const SECTIONS: Array[String] = ["WingRoot", "WingMiddle", "WingTip"]
const SPARS: Array[String] = ["SparRoot", "SparMiddle", "SparTip"]
const SIDES: Array[String] = ["Left", "Right"]
## These come off when shot to pieces.
const LOOSE: Array[String] = ["FlaperonLeft", "FlaperonRight", "StabiliserLeft", "StabiliserRight", "Rudder", "Fin"]
## Without one of these it cannot fly, and what to tell the player.
const VITAL := {
	"Pilot": "the pilot was hit",
	"FuselageFront": "the fuselage broke up",
	"FuselageMiddle": "the fuselage broke up",
	"FuselageRear": "the tail broke off",
}
## Longer than any aircraft: a round that touches it goes on through this many metres.
const THROUGH := 40.0


class Part:
	var spec: PartSpec
	var title: String
	var outline: PackedVector2Array
	var box: AABB
	var hit_points: float
	## Came off.
	var gone := false

	func _init(p_spec: PartSpec, side: String) -> void:
		spec = p_spec
		title = spec.title + side
		hit_points = spec.hit_points
		var area := Rect2()
		for corner in spec.outline:
			corner.x *= -1.0 if side == "Left" else 1.0
			area = area.expand(corner) if not outline.is_empty() else Rect2(corner, Vector2.ZERO)
			outline.append(corner)
		box = AABB(Vector3(area.position.x, spec.low, area.position.y), Vector3(area.size.x, spec.high - spec.low, area.size.y))

	## Share of its hit points left.
	func condition() -> float:
		return hit_points / spec.hit_points

	## Metres from one point on the way to another at which something enters it, or INF if it does not.
	func entered(from: Vector3, to: Vector3) -> float:
		var first: Variant = box.intersects_segment(from, to)
		if first == null:
			return INF
		var last: Vector3 = box.intersects_segment(to, from)
		var a := Vector2(first.x, first.z)
		var b := Vector2(last.x, last.z)
		# The box is only a rectangle from above; the part may be swept.
		if Geometry2D.is_point_in_polygon(a.lerp(b, 0.5), outline) \
				or not Geometry2D.intersect_polyline_with_polygon([a, b], outline).is_empty():
			return from.distance_to(first)
		return INF


var spec: DamageSpec
var parts: Dictionary[String, Part] = {}
## Kilograms in each tank, kilograms a second leaking from each, and seconds each burning part has burnt.
var tanks: Dictionary[String, float] = {}
var leaks: Dictionary[String, float] = {}
var fires: Dictionary[String, float] = {}
var oil := 1.0
var oil_leaking := false
## Why it can no longer fly, or "".
var lost := ""
## Hit points of scraping the engine has gathered but not felt yet.
var _jolt := 0.0
var rng := RandomNumberGenerator.new()

var _model: FlightModel


func _init(p_spec: DamageSpec, model: FlightModel) -> void:
	spec = p_spec
	_model = model
	repair()


## Makes everything as good as new and fills the tanks.
func repair() -> void:
	parts.clear()
	leaks.clear()
	fires.clear()
	tanks.clear()
	oil = 1.0
	oil_leaking = false
	lost = ""
	_jolt = 0.0
	_model.gear_lost = false
	for part_spec in spec.parts:
		for side: String in SIDES if part_spec.mirrored else [""]:
			var part := Part.new(part_spec, side)
			parts[part.title] = part
			if part.title.begins_with("Tank"):
				tanks[part.title] = part.box.get_volume()
	_model.fuel = _model.spec.start_fuel
	_share_fuel(_model.fuel)
	_apply()


## Share of all its hit points left.
func condition() -> float:
	var left := 0.0
	var whole := 0.0
	for part: Part in parts.values():
		left += part.hit_points
		whole += part.spec.hit_points
	return left / whole


## True if this part still does its job.
func works(title: String) -> bool:
	return parts[title].hit_points > 0.0


## Metres from the middle beyond which the wing on this side ("Left" or "Right") is gone, or INF.
func cut_at(side: String) -> float:
	for section in SECTIONS:
		var part := parts[section + side]
		if part.gone:
			return minf(absf(part.box.position.x), absf(part.box.end.x))
	return INF


## A round of this much damage moves between two points. False if it touches nothing; otherwise it goes on right through.
func pierce(from: Vector3, to: Vector3, damage: float) -> bool:
	if _along(from, to).is_empty():
		return false
	_hit_along(from, to + from.direction_to(to) * THROUGH, damage * spec.harm)
	_settle()
	return true


## A warhead goes off here and throws fragments all round.
func burst(at: Vector3, damage: float) -> void:
	var each := damage * spec.harm * spec.fragment_harm / spec.fragments
	for i in spec.fragments:
		var up := rng.randf_range(-1.0, 1.0)
		var turn := rng.randf_range(0.0, TAU)
		var way := Vector3(sqrt(1.0 - up * up) * cos(turn), up, sqrt(1.0 - up * up) * sin(turn))
		_hit_along(at, at + way * spec.fragment_reach, each)
	_settle()


## A part hits the ground at this many m/s and then scrapes along it: work is the share of the weight it carries times metres slid.
## "Engine" is the nozzle.
func scrape(title: String, impact: float, work: float) -> void:
	var harm := spec.scrape_harm * work / 50.0
	if impact > spec.soft_strike:
		harm += spec.strike_harm * impact * impact
	var nozzle := title == "Engine"
	if nozzle:
		title = "FuselageRear"
	if title.begins_with("Fuselage"):
		_jolt += harm * (spec.nozzle_engine if nozzle else spec.belly_engine)
		if _jolt > spec.engine_jolt:
			_hit("Engine", _jolt / parts["Engine"].spec.toughness)
			_jolt = 0.0
	_wear(title, harm)
	if title.begins_with("Wing") and not works(title):
		var side := "Left" if title.ends_with("Left") else "Right"
		_break_wing(SECTIONS.find(title.trim_suffix(side)), side)
	_settle()


## The ground tore the gear off.
func lose_gear() -> void:
	for title: String in ["GearNose", "GearMainLeft", "GearMainRight"]:
		_wear(title, INF)
	_model.lose_gear()


## The intake under the belly swallowed the runway.
func choke_engine() -> void:
	_wear("Engine", INF)
	_settle()


## Leaks, burns and strains for delta seconds. Call after the FlightModel's step.
func step(delta: float) -> void:
	_share_fuel(_model.fuel)
	for tank: String in leaks.keys():
		tanks[tank] = maxf(tanks[tank] - leaks[tank] * delta, 0.0)
		if works(tank): # the lining swells and closes the hole
			leaks[tank] *= exp(-delta / spec.seal_time)
		if tanks[tank] == 0.0 or leaks[tank] < 0.1:
			leaks.erase(tank)
	_model.fuel = 0.0
	for tank in tanks:
		_model.fuel += tanks[tank]
	if oil_leaking:
		oil = maxf(oil - delta / spec.oil_time, 0.0)
	if oil == 0.0 and _model.running():
		_wear("Engine", parts["Engine"].spec.hit_points * delta / spec.dry_time)
	_burn(delta)
	_strain(delta)
	_settle()


## What the pilot should know, the worst first.
func warnings() -> Array[String]:
	var found: Array[String] = []
	if not fires.is_empty():
		found.append("ENGINE FIRE" if "Engine" in fires else "FIRE")
	if not works("Engine"):
		found.append("ENGINE DEAD")
	elif _model.total_fuel() == 0.0:
		found.append("OUT OF FUEL")
	if _model.controls.x == 0.0:
		found.append("NO PITCH CONTROL")
	if _model.controls.z == 0.0:
		found.append("NO ROLL CONTROL")
	if _model.controls.y == 0.0:
		found.append("NO RUDDER")
	if not leaks.is_empty():
		found.append("FUEL LEAK")
	if oil == 0.0 and works("Engine"):
		found.append("NO OIL")
	elif oil_leaking and works("Engine"):
		found.append("OIL LEAK")
	for spar in SPARS:
		if SIDES.any(func(side: String) -> bool: return not parts[spar + side].gone and not works(spar + side)):
			found.append("WING SPAR CUT: PULL GENTLY")
			break
	if parts["Pilot"].condition() < 1.0:
		found.append("PILOT WOUNDED")
	for system: String in ["Cannon", "Radar", "Avionics"]:
		if not works(system):
			found.append({"Cannon": "GUN DEAD", "Radar": "RADAR DEAD", "Avionics": "WARNING SYSTEM DEAD"}[system])
	return found


## Spreads this much fuel over the tanks as they were filled before.
func _share_fuel(fuel: float) -> void:
	var before := 0.0
	for tank in tanks:
		before += tanks[tank]
	for tank in tanks:
		tanks[tank] *= fuel / before if before > 0.0 else 0.0


## The parts between two points with the metres at which each is entered, the nearest first.
func _along(from: Vector3, to: Vector3) -> Array:
	var found := []
	for part: Part in parts.values():
		var gap := INF if part.gone else part.entered(from, to)
		if gap < INF:
			found.append([gap, part.title])
	found.sort()
	return found


func _hit_along(from: Vector3, to: Vector3, force: float) -> void:
	for entry in _along(from, to):
		_hit(entry[1], force)
		force *= 1.0 - spec.absorbed


## Something hits one part.
func _hit(title: String, force: float) -> void:
	var part := parts[title]
	if not works(title):
		return
	_wear(title, force * part.spec.toughness)
	var dead := not works(title)
	if title in tanks and tanks[title] > 0.0:
		if dead or _happens(_chance(spec.tank_leak, force)):
			leaks[title] = spec.leak_rate
		if _happens(spec.last_hit_fire if dead else _chance(spec.tank_fire, force)):
			_ignite(title)
	elif title == "Engine":
		oil_leaking = oil_leaking or _happens(spec.oil_leak)
		if _happens(spec.last_hit_fire if dead else _chance(spec.engine_fire, force)):
			_ignite(title)
	elif title == "Oil":
		oil_leaking = true
	elif dead and title.begins_with("Spar") and _happens(spec.spar_break):
		_break_wing(SPARS.find(title.trim_suffix("Left").trim_suffix("Right")), "Left" if title.ends_with("Left") else "Right")


## Takes hit points, which may be the last a part had.
func _wear(title: String, amount: float) -> void:
	var part := parts[title]
	part.hit_points = maxf(part.hit_points - amount, 0.0)
	if part.hit_points > 0.0 or part.gone:
		return
	if title in LOOSE:
		if title == "Fin" and not parts["Rudder"].gone:
			_wear("Rudder", INF)
		part.gone = true
		broke_off.emit(title)
	elif title in fires and tanks.get(title, 0.0) > spec.explosive_fuel:
		lost = "a fuel tank exploded"


func _ignite(title: String) -> void:
	if title not in fires:
		fires[title] = 0.0


func _burn(delta: float) -> void:
	var blown := clampf(inverse_lerp(spec.blow_out_speed.x, spec.blow_out_speed.y, _model.indicated_speed()), 0.0, 1.0)
	for title: String in fires.keys():
		fires[title] += delta
		var out := fires[title] > spec.fire_time and _happens(lerpf(spec.blow_out_chance.x, spec.blow_out_chance.y, blown) * delta)
		if out or parts[title].gone or (title in tanks and tanks[title] == 0.0):
			fires.erase(title)
			continue
		_wear(title, spec.fire_harm * delta)
		for other: Part in parts.values():
			if other.title != title and other.title != "Pilot" and other.box.intersects(parts[title].box):
				_wear(other.title, spec.fire_spread * delta)


## Breaks a wing that carries more lift than its spars hold, or flies too fast.
func _strain(delta: float) -> void:
	var sections := _model.spec.wing_sections
	var area := 0.0
	for section in sections:
		area += 2.0 * section.y
	var rush := _model.indicated_speed() / spec.top_speed
	for side in SIDES:
		var load := 0.0
		var share := 0.0
		for i: int in [2, 1, 0]: # a section carries what is outside it too
			var spar := parts[SPARS[i] + side]
			if spar.gone:
				continue
			load += _model.section_loads[i + 3 * SIDES.find(side)]
			share += sections[i].y / area
			if rush > 1.0:
				_wear(spar.title, spec.top_speed_harm * (1.0 + 20.0 * (rush - 1.0)) * delta)
			var holds := (spec.wing_strength if load > 0.0 else spec.wing_strength_down) * share \
					* lerpf(spec.cut_spar_strength, 1.0, spar.condition())
			if absf(load) > holds or (rush > 1.0 and spar.hit_points == 0.0):
				_break_wing(i, side)


func _break_wing(section: int, side: String) -> void:
	if parts[SECTIONS[section] + side].gone:
		return
	for i in range(section, SECTIONS.size()):
		for title: String in [SECTIONS[i] + side, SPARS[i] + side]:
			parts[title].hit_points = 0.0
			parts[title].gone = true
	if section < 2:
		lost = "a wing broke off"
		tanks["TankWing" + side] = 0.0
		_wear("Flaperon" + side, INF)
	broke_off.emit(SECTIONS[section] + side)


func _settle() -> void:
	for title: String in VITAL:
		if lost == "" and not works(title):
			lost = VITAL[title]
	_apply()


## Tells the FlightModel what is left to fly with.
func _apply() -> void:
	for i in 6:
		var section := parts[SECTIONS[i % 3] + SIDES[i / 3]]
		_model.wing[i] = 0.0 if section.gone else lerpf(spec.torn_lift, 1.0, section.condition())
	var pilot := lerpf(0.5, 1.0, parts["Pilot"].condition())
	var tail := parts["TailControls"].condition()
	var stabilisers := (parts["StabiliserLeft"].condition() + parts["StabiliserRight"].condition()) * 0.5
	var flaperons := (parts["FlaperonLeft"].condition() * float(works("WingControlsLeft"))
			+ parts["FlaperonRight"].condition() * float(works("WingControlsRight"))) * 0.5
	# The stabilisers do a quarter of the rolling, as in moving_parts.gd.
	_model.controls = pilot * Vector3(stabilisers * tail, parts["Rudder"].condition() * tail, 0.75 * flaperons + 0.25 * stabilisers * tail)
	_model.steadiness = Vector2(lerpf(0.2, 1.0, stabilisers), lerpf(0.15, 1.0, parts["Fin"].condition()))
	_model.engine = lerpf(spec.worn_engine, 1.0, parts["Engine"].condition()) if works("Engine") else 0.0
	if not (works("GearNose") and works("GearMainLeft") and works("GearMainRight")) and not _model.gear_lost:
		_model.lose_gear()


## The chance that goes with this much damage.
static func _chance(steps: PackedVector2Array, force: float) -> float:
	var found := 0.0
	for step_up in steps:
		if force >= step_up.x:
			found = step_up.y
	return found


func _happens(chance: float) -> bool:
	return rng.randf() < chance
