extends GdUnitTestSuite
## Unit tests for the bomber's tail gunner (src/combat/tail_gunner.gd).

const STEP := 1.0 / 60.0
const HEIGHT := 4000.0

var _terrain: Terrain
var _bullets: Bullets
var _bomber: Aircraft
var _gunner: TailGunner


func before_test() -> void:
	_terrain = auto_free(Terrain.new())
	_terrain.generate()
	_bullets = auto_free(Bullets.new())
	_bullets.terrain = _terrain
	add_child(_bullets)
	_bullets.set_physics_process(false)
	_bomber = _aircraft("res://src/aircraft/tu95.tscn", 1, Vector3(0.0, HEIGHT, 0.0))
	_gunner = _bomber.get_node("TailGunner")
	_gunner.set_physics_process(false)
	_gunner._wander = Vector2.ZERO


func _aircraft(scene: String, team: int, at: Vector3) -> Aircraft:
	var aircraft: Aircraft = auto_free(load(scene).instantiate())
	aircraft.team = team
	aircraft.terrain = _terrain
	aircraft.bullets = _bullets
	aircraft._rng.seed = 1
	aircraft.launch(Transform3D(Basis.IDENTITY, at), 200.0)
	add_child(aircraft)
	aircraft.set_physics_process(false)
	_bullets.targets.append(aircraft)
	return aircraft


func _fighter(offset: Vector3, team := 0) -> Aircraft:
	return _aircraft("res://src/aircraft/f16am.tscn", team, Vector3(0.0, HEIGHT, 0.0) + offset)


## Both keep their course; only the gunner and the rounds are played out.
func _play(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		for aircraft in _bullets.targets:
			aircraft.model.position += aircraft.model.velocity * STEP
		_gunner._physics_process(STEP)
		_bullets._physics_process(STEP)


func test_shoots_down_a_fighter_that_sits_behind_it() -> void:
	var fighter := _fighter(Vector3(0.0, 0.0, 300.0))
	_play(1.0)
	assert_float(fighter.health).is_equal(fighter.spec.max_health) # time to notice
	for i in 60: # half of them last under 10 s, but which part is hit is luck
		if fighter.alive:
			_play(1.0)
	assert_bool(fighter.alive).is_false()


func test_leads_a_target_flying_across() -> void:
	_gunner.aim_error = 0.0
	var fighter := _fighter(Vector3(-150.0, 40.0, 500.0))
	fighter.model.velocity += Vector3(60.0, 0.0, 0.0)
	_play(4.0)
	assert_float(fighter.health).is_less(fighter.spec.max_health)


func test_ignores_what_it_cannot_shoot(offset: Vector3, team: int, _test_parameters := [
		[Vector3(0.0, 0.0, -500.0), 0], [Vector3(500.0, 0.0, 100.0), 0], [Vector3(0.0, 0.0, 3000.0), 0],
		[Vector3(0.0, 0.0, 500.0), 1]]) -> void:
	_fighter(offset, team)
	_play(3.0)
	assert_object(_gunner.target).is_null()
	assert_int(_bullets.count()).is_equal(0)


func test_follows_but_holds_fire_beyond_its_range() -> void:
	var fighter := _fighter(Vector3(300.0, 0.0, 1500.0))
	_play(3.0)
	assert_object(_gunner.target).is_same(fighter)
	assert_float(_gunner._aim.x).is_greater(0.1)
	assert_bool(_gunner.firing).is_false()


func test_fires_in_bursts() -> void:
	_fighter(Vector3(0.0, 0.0, 700.0))
	var changes := 0
	var before := false
	for i in roundi(8.0 / STEP):
		_play(STEP)
		changes += int(_gunner.firing != before)
		before = _gunner.firing
	assert_int(changes).is_between(5, 7)


func test_falls_silent_when_the_bomber_goes_down() -> void:
	_fighter(Vector3(0.0, 0.0, 500.0))
	_play(2.0)
	assert_bool(_gunner.firing).is_true()
	_bomber.hit(1000.0)
	_play(STEP)
	assert_bool(_gunner.firing).is_false()
