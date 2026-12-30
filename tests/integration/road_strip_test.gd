extends GdUnitTestSuite
## Runs the highway strip (src/world/road_strip.gd) in the looping valley's real scene: landing, hot refuel and take-off.

const STEP := 1.0 / 60.0

var _game: FortunValley


## Comes down the valley along the road at the height of a 3.5 degree slope to the strip, flares, brakes and streams the chute.
class RoadPilot:
	var me: Aircraft
	var land: FortunLand
	var road: PackedVector2Array
	## Metres along the road where it should touch down, and where the jet is now.
	var touch_down := 0.0
	var _near := 0

	func fly(_delta: float) -> void:
		var model := me.model
		var here := Vector2(model.position.x, model.position.z)
		while _near < road.size() - 60 and here.distance_to(road[_near + 1]) < here.distance_to(road[_near]):
			_near += 1
		if model.on_wheels():
			model.throttle = 0.0
			model.braking = true
			if model.chute == FlightModel.Chute.PACKED and model.velocity.length() > 40.0:
				model.toggle_chute()
			var way := here.direction_to(road[mini(_near + 25, road.size() - 1)])
			me.stick = Instructor.taxi(model, Vector3(way.x, 0.0, way.y))
			return
		var way := here.direction_to(road[mini(_near + 30, road.size() - 1)])
		if _near * 12.0 > touch_down - 1800.0: # line up with the strip
			var strip := land.strip()
			var drift := (strip.frame().basis.inverse() * model.velocity).normalized().x
			var aside := strip.to_local(here.x, here.y).x + drift * 200.0 # where it will be in under 3 s
			var wanted := -signf(aside) * minf(minf(sqrt(2.0 * absf(aside) / 1200.0), absf(aside) / 120.0), 0.5) # a 1,200 m turn
			var along := strip.frame().basis * Vector3(wanted + (wanted - drift), 0.0, 1.0)
			way = Vector2(along.x, along.z).normalized()
		var above := model.position.y - land.strip().middle.y
		var slope := tan(deg_to_rad(3.5))
		var climb := -slope + clampf(((touch_down - _near * 12.0) * slope - above) * 0.002, -0.04, 0.04) if above > 14.0 else -0.018
		climb += (climb - model.velocity.normalized().y) * 0.6
		model.throttle = clampf(0.35 + (76.0 - model.velocity.length()) * 0.08, 0.0, 1.0)
		var flat := Vector3(way.x, 0.0, way.y)
		me.stick = Instructor.steer(model, flat.rotated(flat.cross(Vector3.UP), climb + model.alpha), true)


## Rolls straight ahead at full power and climbs along the road.
class TakeOffPilot:
	var me: Aircraft
	var ahead: Vector3

	func fly(_delta: float) -> void:
		var model := me.model
		model.braking = false
		model.throttle = FlightModel.MAX_THROTTLE
		var aim := (ahead + Vector3.UP * (tan(deg_to_rad(12.0)) if model.velocity.length() > 72.0 else 0.0)).normalized()
		me.stick = Instructor.taxi(model, aim) if model.on_wheels() else Instructor.steer(model, aim, true)


func before_test() -> void:
	FortunValley.from_strip = false
	_game = auto_free(load("res://src/game/fortun_valley.tscn").instantiate())
	add_child(_game)
	_game.set_physics_process(false)
	_game.player.set_physics_process(false)


func after_test() -> void:
	FortunValley.from_strip = false


func _land_on_strip() -> void:
	var player := _game.player
	var strip := _game.land.strip()
	var pilot := RoadPilot.new()
	pilot.me = player
	pilot.land = _game.land
	pilot.road = _game.land.road(0) # from up the valley: a hill stands in the straight line from the other end
	pilot.road.reverse()
	var from := strip.frame() * Vector3(0.0, 0.0, -strip.paved[0].end.y)
	var threshold := 0
	for i in pilot.road.size():
		if pilot.road[i].distance_to(Vector2(from.x, from.z)) < pilot.road[threshold].distance_to(Vector2(from.x, from.z)):
			threshold = i
	pilot.touch_down = threshold * 12.0 + 60.0
	var start := threshold - 300
	pilot._near = start
	var way := pilot.road[start].direction_to(pilot.road[start + 30])
	player.launch(Transform3D(Basis.looking_at(Vector3(way.x, 0.0, way.y)),
			Vector3(pilot.road[start].x, strip.middle.y + 3660.0 * tan(deg_to_rad(3.5)), pilot.road[start].y)), 95.0)
	player.model.gear_down = true
	player.model.gear = 1.0
	player.model.flap_setting = FlightModel.Flaps.LANDING
	player._weigh_missiles()
	player.radar = null
	player.pilot = pilot
	var touched := INF
	for i in 6000:
		player._physics_process(STEP)
		if touched == INF and player.model.on_wheels():
			touched = strip.to_local(player.model.position.x, player.model.position.z).y
		if OS.has_environment("TRACE") and i % 120 == 0:
			prints(i, strip.to_local(player.model.position.x, player.model.position.z), player.model.position.y, player.model.velocity.length())
		if not player.alive or player.model.on_wheels() and player.model.velocity.length() < 0.05:
			break
	prints("Touched down and stopped at", touched, strip.to_local(player.model.position.x, player.model.position.z), "alive", player.alive)


func test_lands_on_the_road_refuels_rearms_and_takes_off_again() -> void:
	var player := _game.player
	var strip := _game.land.strip()
	player.model.fuel = 600.0
	player.flares = 0
	for i in 5:
		player.ground_weapons.pop_front().free()
	_land_on_strip()
	assert_bool(player.alive).is_true()
	assert_bool(player.model.on_wheels()).is_true()
	# Taxi on to the crew, then wait.
	player.pilot = null
	player.model.position = strip.frame() * Vector3(0.0, -player.spec.main_wheels.y, 0.0)
	player.model.velocity = Vector3.ZERO
	player.model.braking = true
	player.model.fuel = 600.0
	for i in 60 * 10:
		player._physics_process(STEP)
		_game._serve(STEP)
	# Part of it is there already, so the player may leave.
	assert_float(player.model.fuel).is_between(1000.0, 1300.0)
	assert_int(player.flares).is_equal(player.spec.flares)
	assert_int(player.model.chute).is_equal(FlightModel.Chute.PACKED)
	assert_int(player.ground_weapons.size()).is_between(3, 7)
	for i in 60 * 40:
		player._physics_process(STEP)
		_game._serve(STEP)
	assert_int(player.ground_weapons.size()).is_equal(8)
	assert_float(player.model.fuel).is_greater(player.spec.start_fuel - 5.0)
	assert_str(_game._hud.message).contains("Ready")
	_take_off(0.0)


func test_may_leave_early_with_what_is_loaded_so_far() -> void:
	var player := _game.player
	while player.ground_weapons.size() > 2:
		player.ground_weapons.pop_front().free()
	player.park(_game.land.strip().frame())
	player.model.fuel = 600.0
	for i in 60 * 10:
		player._physics_process(STEP)
		_game._serve(STEP)
	var loaded := player.ground_weapons.size()
	assert_int(loaded).is_between(3, 7)
	_take_off(0.0)
	assert_int(player.ground_weapons.size()).is_equal(loaded)
	assert_float(player.model.fuel).is_between(1000.0, 1250.0)


func _take_off(from: float) -> void:
	var player := _game.player
	var strip := _game.land.strip()
	player.model.position = strip.frame() * Vector3(0.0, -player.spec.main_wheels.y, from)
	player.model.velocity = Vector3.ZERO
	player.model.basis = strip.frame().basis
	player.model.flap_setting = FlightModel.Flaps.TAKE_OFF
	var pilot := TakeOffPilot.new()
	pilot.me = player
	pilot.ahead = -strip.frame().basis.z
	player.pilot = pilot
	var lifted := INF
	for i in 60 * 22:
		player._physics_process(STEP)
		if lifted == INF and not player.model.on_wheels() and player.model.velocity.y > 1.0:
			lifted = strip.to_local(player.model.position.x, player.model.position.z).y
		if lifted != INF and player.model.position.y > strip.middle.y + 60.0 or not player.alive:
			break
	prints("Fully loaded take-off from", from, "lifts off at", lifted, "alive", player.alive)
	assert_bool(player.alive).is_true()
	assert_float(player.model.position.y).is_greater(strip.middle.y + 50.0)
	_game._serve(STEP)
	assert_str(_game._hud.message).is_empty()


func test_nothing_is_refilled_away_from_the_crew() -> void:
	FortunValley.from_strip = true
	var other: FortunValley = auto_free(load("res://src/game/fortun_valley.tscn").instantiate())
	add_child(other)
	other.player.set_physics_process(false)
	other.player.flares = 0
	for i in 60 * 8:
		other.player._physics_process(STEP)
		other._serve(STEP)
	assert_bool(other.player.alive).is_true()
	assert_bool(other.player.model.on_wheels()).is_true()
	assert_int(other.player.flares).is_equal(0)
