extends GdUnitTestSuite
## Flies the Scramble mission (src/game/scramble.gd) in its real scene, stepped by hand.

const STEP := 1.0 / 60.0

var _sortie: Dogfight
var _mission: Scramble


func after_test() -> void:
	Dogfight.scrambling = false
	Dogfight.briefed = false


## briefed, because the briefing pauses the game, tests and all.
func _start(distance: float) -> void:
	Dogfight.scrambling = true
	Dogfight.briefed = true
	_sortie = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	_mission = _sortie.get_node("Scramble")
	_mission.distance = distance
	add_child(_sortie)


func _fly(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		for aircraft: Aircraft in _sortie.enemies:
			if aircraft.is_physics_processing():
				aircraft._physics_process(STEP)
		if _mission.is_physics_processing():
			_mission._physics_process(STEP)


func test_starts_on_the_runway_with_the_bombers_far_to_the_west() -> void:
	_start(50000.0)
	assert_float(_sortie.player.model.velocity.length()).is_equal(0.0)
	assert_int(_mission.bombers.size()).is_equal(3)
	assert_int(_mission.fighters.size()).is_equal(2)
	assert_int(_sortie.enemies.size()).is_equal(5) # and none of the sandbox's
	assert_float(_mission.closest()).is_equal_approx(50000.0, 1.0)


func test_bombers_hold_height_and_speed_with_their_escort_beside_them() -> void:
	_start(50000.0)
	_fly(60.0)
	for bomber in _mission.bombers:
		assert_float(bomber.model.position.y).is_equal_approx(2500.0, 60.0)
		assert_float(bomber.model.velocity.length()).is_equal_approx(200.0, 8.0)
	assert_float(_mission.closest()).is_equal_approx(38000.0, 500.0)
	assert_float(_mission.fighters[0].model.position.distance_to(_mission.bombers[-1].model.position)).is_less(500.0)
	assert_float(_mission.fighters[1].model.position.distance_to(_mission.bombers[0].model.position)).is_less(500.0)


func test_escort_leaves_the_bombers_for_a_player_who_comes_near() -> void:
	_start(50000.0)
	_sortie.player.model.position = _mission.bombers[1].model.position + Vector3(8000.0, 0.0, 3000.0)
	_fly(10.0)
	assert_float(_mission.fighters[0].model.position.distance_to(_mission.bombers[-1].model.position)).is_greater(600.0)


func test_lost_when_a_bomber_reaches_the_base() -> void:
	_start(3000.0)
	var results := []
	_mission.ended.connect(func(won: bool) -> void: results.append(won))
	_sortie._scramble.ended.disconnect(_sortie._on_mission_ended) # it would pause the tests
	_fly(10.0)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.NONE)
	_fly(3.0)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.LOST)
	assert_array(results).is_empty() # time to see the bombs fall
	_fly(6.0)
	assert_array(results).is_equal([false])
	assert_str(_mission.report()).contains("got through").contains("Bombers down  0 of 3")


func test_won_only_when_every_bomber_is_down() -> void:
	_start(50000.0)
	_mission.bombers[0].hit(1000.0)
	_mission.bombers[1].hit(1000.0)
	_fly(STEP)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.NONE)
	_mission.bombers[2].hit(1000.0)
	_fly(STEP)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.WON)
	_sortie.player.hit(1000.0) # too late to lose
	_fly(1.0)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.WON)
	assert_str(_mission.report()).contains("Bombers down  3 of 3").contains("MiGs down  0 of 2")


func test_lost_when_the_player_goes_down() -> void:
	_start(50000.0)
	_sortie.player.hit(1000.0)
	_fly(STEP)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.LOST)


func test_a_bomber_is_a_bigger_target_than_a_fighter() -> void:
	_start(50000.0)
	var bullets: Bullets = _sortie.get_node("Bullets")
	for target: Aircraft in [_mission.bombers[0], _mission.fighters[0]]:
		var before := target.health
		bullets.fire(_sortie.player, target.model.position + Vector3(-10.0, 7.0, 0.0), Vector3(1200.0, 0.0, 0.0), _sortie.player.spec.round_damage)
		bullets._physics_process(STEP)
		assert_bool(target.health < before).is_equal(target in _mission.bombers)


func test_a_belly_landing_loses_the_mission_but_not_the_pilot() -> void:
	_start(50000.0)
	_sortie.player.is_stranded = true
	_fly(STEP)
	assert_int(_mission.outcome).is_equal(Scramble.Outcome.LOST)
	assert_str(_mission.report()).contains("You survived")
