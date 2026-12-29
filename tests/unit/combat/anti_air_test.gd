extends GdUnitTestSuite
## Unit tests for anti-air vehicles (src/combat/anti_air.gd) and for bullets against ground targets.

const F16 := preload("res://src/aircraft/f16am.tscn")
const TARGETS := "res://src/combat/targets/%s.tscn"
const STEP := 1.0 / 60.0
## Off the edge of the terrain, over open sea, which stands in for flat ground.
const SEA := Vector3(30000.0, 0.0, 0.0)

var _terrain: Terrain
var _heat: HeatField
var _bullets: Bullets


func before_test() -> void:
	_terrain = auto_free(Terrain.new())
	_heat = auto_free(HeatField.new())
	_heat.terrain = _terrain
	add_child(_heat)
	_bullets = auto_free(Bullets.new())
	_bullets.terrain = _terrain
	_bullets.targets = _heat.aircraft
	_bullets.ground_targets = _heat.ground_targets
	add_child(_bullets)
	_bullets.set_physics_process(false)
	_heat.child_entered_tree.connect(func(child: Node) -> void: child.set_physics_process.call_deferred(false))


func _vehicle(file: String, at := Vector3.ZERO, team := 1) -> GroundTarget:
	var vehicle: GroundTarget = auto_free(load(TARGETS % file).instantiate())
	vehicle.team = team
	vehicle.position = SEA + at
	add_child(vehicle)
	_heat.ground_targets.append(vehicle)
	if vehicle.anti_air() != null:
		vehicle.anti_air().bullets = _bullets
		vehicle.anti_air().heat = _heat
		vehicle.anti_air().set_physics_process(false)
		vehicle.anti_air()._wander = Vector2.ZERO
	return vehicle


func _jet(at: Vector3, team := 0, speed := 250.0, way := Vector3.BACK) -> Aircraft:
	var jet: Aircraft = auto_free(F16.instantiate())
	jet.team = team
	jet.terrain = _terrain
	jet.heat = _heat
	jet.launch(Transform3D(Basis.looking_at(way), SEA + at), speed)
	jet.model.thrust = jet.spec.dry_thrust
	add_child(jet)
	jet.set_physics_process(false)
	_heat.aircraft.append(jet)
	return jet


## The aircraft fly straight on. Everything else is played out.
func _play(vehicle: GroundTarget, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		for jet in _heat.aircraft:
			jet.model.position += jet.model.velocity * STEP
			if jet.flaring:
				jet._release_countermeasures(STEP)
		vehicle.anti_air()._physics_process(STEP)
		_bullets._physics_process(STEP)
		for child in _heat.get_children():
			if not child.is_queued_for_deletion() and (child is Missile or child is Flare):
				child._physics_process(STEP)


func _missiles() -> int:
	return _heat.get_children().filter(func(child: Node) -> bool: return child is Missile and not child.is_queued_for_deletion()).size()


func test_guns_hurt_a_jet_that_flies_straight_at_them() -> void:
	var jet := _jet(Vector3(0.0, 400.0, -1800.0))
	_play(_vehicle("tunguska"), 6.0)
	assert_float(jet.health).is_less(jet.spec.max_health * 0.95)


func test_guns_leave_alone_what_is_out_of_range_or_friendly(at: Vector3, team: int, _test_parameters := [
		[Vector3(0.0, 500.0, -2500.0), 0], [Vector3(0.0, 500.0, -800.0), 1]]) -> void:
	_jet(at, team, 1.0)
	_play(_vehicle("tunguska"), 4.0)
	assert_int(_bullets.count()).is_equal(0)


func test_missile_hits_a_careless_jet() -> void:
	var jet := _jet(Vector3(-1500.0, 1200.0, -3500.0))
	var tor := _vehicle("tor")
	_play(tor, 12.0)
	assert_float(jet.health).is_less(jet.spec.max_health)


func test_flares_lead_the_missile_astray() -> void:
	var jet := _jet(Vector3(-1500.0, 1200.0, -3500.0))
	jet.flaring = true
	_play(_vehicle("tor"), 12.0)
	assert_float(jet.health).is_equal(jet.spec.max_health)


func test_missile_is_not_fired_above_the_ceiling_or_too_far_away(at: Vector3, _test_parameters := [
		[Vector3(0.0, 3200.0, -1000.0)], [Vector3(0.0, 1000.0, -5000.0)]]) -> void:
	_jet(at, 0, 1.0)
	_play(_vehicle("tor"), 5.0)
	assert_int(_missiles()).is_equal(0)


func test_missile_is_held_while_a_friend_is_in_the_way() -> void:
	_jet(Vector3(0.0, 1000.0, -3000.0), 0, 1.0)
	var friend := _jet(Vector3(0.0, 700.0, -2000.0), 1, 1.0)
	var tor := _vehicle("tor")
	_play(tor, 4.0)
	assert_int(_missiles()).is_equal(0)
	friend.model.position.x += 1000.0
	_play(tor, 0.5)
	assert_int(_missiles()).is_equal(1)


func test_nasams_shoots_down_a_mig_that_uses_flares() -> void:
	var mig := _jet(Vector3(-1000.0, 1500.0, -5000.0), 1)
	mig.flaring = true
	_play(_vehicle("nasams", Vector3.ZERO, 0), 14.0)
	assert_bool(mig.alive).is_false()


func test_destroyed_vehicle_stops_shooting() -> void:
	_jet(Vector3(0.0, 400.0, -800.0), 0, 1.0)
	var pantsir := _vehicle("pantsir")
	pantsir.hit(1000.0)
	_play(pantsir, 4.0)
	assert_int(_bullets.count() + _missiles()).is_equal(0)


func test_mountains_hide_aircraft() -> void:
	_terrain.generate()
	var tor := _vehicle("tor")
	tor.position = Vector3(2000.0, _terrain.height_at(2000.0, -2250.0), -2250.0) # among the hills east of Sandnes
	var jet := _jet(Vector3.ZERO, 0, 1.0)
	var seen := {60.0: 0, 2000.0: 0} # by height in metres above it, or above the ground when low
	for height: float in seen:
		for i in 36: # all round it
			var at := tor.position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 36.0) * 3500.0
			at.y = _terrain.height_at(at.x, at.z) + height if height < 100.0 else tor.position.y + height
			jet.model.position = at
			seen[height] += int(tor.anti_air().find_target() != null)
	assert_int(seen[60.0]).is_less(18)
	assert_int(seen[2000.0]).is_greater(seen[60.0] + 10)


func test_gun_hurts_light_vehicles_but_not_tanks_or_friends(file: String, team: int, hurt: bool, _test_parameters := [
		["ifv", 1, true], ["btr82a", 1, true], ["tunguska", 1, true], ["tank", 1, false], ["warehouse", 1, false], ["cv9030n", 0, false]]) -> void:
	var vehicle := _vehicle(file, Vector3.ZERO, team)
	var jet := _jet(Vector3(0.0, 300.0, 600.0))
	var struck := [0]
	_bullets.struck.connect(func(_shooter: Node3D, _target: Node3D) -> void: struck[0] += 1)
	var way := (vehicle.centre() - jet.model.position).normalized()
	for i in 10:
		_bullets.fire(jet, jet.model.position, way * 1030.0, 3.0)
	for i in 60:
		_bullets._physics_process(STEP)
	assert_bool(vehicle.health < vehicle.max_health).is_equal(hurt)
	assert_bool(struck[0] > 0).is_equal(hurt)


func test_one_second_burst_destroys_an_ifv() -> void:
	var ifv := _vehicle("ifv")
	var jet := _jet(Vector3(0.0, 250.0, 800.0), 0, 200.0, Vector3(0.0, -250.0, -800.0).normalized())
	jet.bullets = _bullets
	jet._rng.seed = 1
	for i in 120:
		if i < 72:
			var way := Bullets.lead(ifv.centre() - jet.model.position, -jet.model.velocity, jet.spec.muzzle_speed).normalized()
			for k in (2 if i % 3 else 1):
				jet.shoot(jet.model.position, way)
			jet.model.position += jet.model.velocity * STEP
		_bullets._physics_process(STEP)
	assert_bool(ifv.alive).is_false()
