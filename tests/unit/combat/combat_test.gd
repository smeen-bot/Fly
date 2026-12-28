extends GdUnitTestSuite
## Unit tests for guns, damage and the computer pilot (src/combat/).

const AIRCRAFT := preload("res://src/aircraft/f16am.tscn")

var _terrain: Terrain
var _bullets: Bullets


func before_test() -> void:
	_terrain = auto_free(Terrain.new())
	_terrain.generate()
	_bullets = auto_free(Bullets.new())
	_bullets.terrain = _terrain
	add_child(_bullets)


func _aircraft(team: int, at: Vector3) -> Aircraft:
	var aircraft: Aircraft = auto_free(AIRCRAFT.instantiate())
	aircraft.team = team
	aircraft.terrain = _terrain
	aircraft.bullets = _bullets
	aircraft._rng.seed = 1
	aircraft.launch(Transform3D(Basis.IDENTITY, at), 240.0)
	add_child(aircraft)
	_bullets.targets.append(aircraft)
	return aircraft


func test_guns_down_an_aircraft_flying_ahead() -> void:
	var shooter := _aircraft(0, Vector3(0.0, 4000.0, 0.0))
	var target := _aircraft(1, Vector3(0.0, 4000.0, -300.0))
	for i in 180:
		shooter.firing = true
		shooter._physics_process(1.0 / 60.0)
		target._physics_process(1.0 / 60.0)
		_bullets._physics_process(1.0 / 60.0)
	assert_bool(target.alive).is_false()
	assert_float(shooter.health).is_equal(shooter.spec.max_health)


func test_rate_of_fire_matches_the_spec() -> void:
	var shooter := _aircraft(0, Vector3(0.0, 4000.0, 0.0))
	shooter.firing = true
	for i in 60:
		shooter._fire(1.0 / 60.0)
	assert_int(_bullets.count()).is_between(99, 102)


func test_80_percent_of_rounds_land_within_the_dispersion() -> void:
	var shooter := _aircraft(0, Vector3(0.0, 4000.0, 0.0))
	shooter.firing = true
	for i in 600:
		shooter._fire(1.0 / 60.0)
	var from := shooter.model.basis * shooter.muzzle
	var centre := (Vector3.FORWARD * Aircraft.CONVERGENCE - from).normalized()
	var inside := _bullets._rounds.filter(func(shot: Bullets.Round) -> bool:
		return (shot.velocity - shooter.model.velocity).angle_to(centre) < shooter.spec.dispersion * 0.001)
	assert_float(float(inside.size()) / _bullets.count()).is_between(0.76, 0.84)


func test_rounds_pass_through_the_same_team() -> void:
	var shooter := _aircraft(0, Vector3(0.0, 4000.0, 0.0))
	var friend := _aircraft(0, Vector3(0.0, 4000.0, -100.0))
	_bullets.fire(shooter, Vector3(0.0, 4000.0, 0.0), Vector3.FORWARD * 1030.0, shooter.spec.round_damage)
	for i in 20:
		_bullets._physics_process(1.0 / 60.0)
	assert_float(friend.health).is_equal(friend.spec.max_health)


func test_flying_into_the_ground_downs_the_aircraft() -> void:
	var aircraft := _aircraft(0, Vector3(0.0, 4000.0, 0.0))
	aircraft.model.position = Vector3(0.0, _terrain.height_at(0.0, 0.0) - 20.0, 0.0)
	aircraft._physics_process(1.0 / 60.0)
	assert_bool(aircraft.alive).is_false()
	assert_bool(aircraft.visible).is_false()


func test_computer_pilot_climbs_away_from_the_ground() -> void:
	var target := _aircraft(0, Vector3(0.0, 10.0, -9500.0))
	var enemy := _aircraft(1, Vector3(0.0, 120.0, 20000.0)) # over the sea, target low ahead
	assert_float(AiPilot.new(enemy, target).choose_aim().y).is_greater(0.3)


func test_gun_sound_loops_and_is_heard_only_while_firing() -> void:
	var shooter := _aircraft(0, Vector3(0.0, 4000.0, 0.0))
	var sounds: AircraftSounds = shooter.get_node("Sounds")
	var gun: AudioStreamPlayer3D = sounds.get_node("Gun")
	shooter._physics_process(1.0 / 60.0)
	shooter.firing = true
	sounds._process(1.0)
	assert_float(gun.volume_linear).is_equal(1.0)
	assert_int((gun.stream as AudioStreamWAV).loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	shooter.firing = false
	sounds._process(1.0)
	assert_float(gun.volume_linear).is_equal(0.0)
