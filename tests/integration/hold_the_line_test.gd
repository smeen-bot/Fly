extends GdUnitTestSuite
## Runs the Hold the Line mission (src/game/hold_the_line.gd) in its real scene, stepped by hand.

## Coarse, because only slow vehicles move here.
const STEP := 0.1

var _sortie: Dogfight
var _mission: HoldTheLine


## briefed, because the briefing pauses the game, tests and all.
func before_test() -> void:
	Dogfight.holding = true
	Dogfight.briefed = true
	Loadout.current = Loadout.GROUND_ATTACK.duplicate()
	_sortie = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	_mission = _sortie.get_node("HoldTheLine")
	add_child(_sortie)
	_mission.ended.disconnect(_sortie._on_mission_ended) # it would pause the tests


func after_test() -> void:
	Dogfight.holding = false
	Dogfight.briefed = false
	Loadout.current = Loadout.AIR_TO_AIR.duplicate()


func _run(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		for vehicle: GroundTarget in _mission.hostiles + _mission.friendlies:
			if vehicle.is_physics_processing():
				vehicle._physics_process(STEP)
		if _mission.is_physics_processing():
			_mission._physics_process(STEP)


func _destroy(vehicles: Array[GroundTarget]) -> void:
	for vehicle in vehicles:
		vehicle.hit(1000.0)


func test_starts_on_the_runway_with_the_chosen_loadout_and_only_the_first_wave() -> void:
	assert_float(_sortie.player.model.velocity.length()).is_equal(0.0)
	assert_object(_sortie.player.pod).is_not_null()
	assert_int(_mission.hostiles.size()).is_equal(12)
	assert_int(_mission.friendlies.size()).is_equal(8)
	assert_array(_sortie.enemies).is_empty()
	assert_int(_sortie.get_node("HeatField").ground_targets.size()).is_equal(21) # with the NASAMS, and none of the sandbox's


func test_column_drives_up_the_coast_road_on_the_ground_and_stops_short_of_the_line() -> void:
	_run(60.0)
	assert_float(_mission.closest()).is_between(2050.0, 2250.0)
	for hostile in _mission.hostiles:
		assert_float(hostile.position.y).is_equal_approx(
				(_sortie.get_node("Terrain") as Terrain).height_at(hostile.position.x, hostile.position.z), 0.01)
	_run(345.0)
	assert_float(_mission.closest()).is_equal_approx(_mission.stop_short, 20.0)


func test_the_way_is_dry_and_gentle_and_never_turns_a_vehicle_back() -> void:
	var terrain: Terrain = _sortie.get_node("Terrain")
	for aside: float in [-33.0, 0.0, 33.0]: # the outermost lanes and the road itself
		var way := CoastRoad.lane(0.0, CoastRoad.length(), aside)
		for i in way.size() - 1:
			var ahead := way[i].direction_to(way[i + 1])
			assert_float(ahead.dot(CoastRoad.ROUTE[i].direction_to(CoastRoad.ROUTE[i + 1]))).is_equal_approx(1.0, 0.001)
			for gone in range(0, int(way[i].distance_to(way[i + 1])), 10):
				var at := way[i] + ahead * gone
				var height := terrain.height_at(at.x, at.y)
				assert_float(height).is_greater(2.0)
				var ground := terrain._land.ground.get_pixelv(Vector2i((at + Vector2.ONE * Terrain.HALF_SIZE) / Terrain.SPACING + Vector2.ONE * (Terrain.FINER / 2 + 0.5)))
				assert_float(ground.b - ground.r).is_less(0.04) # blue is a pond
				assert_float(absf(terrain.height_at(at.x + ahead.x * 10.0, at.y + ahead.y * 10.0) - height)).is_less(2.0)


func test_later_waves_bring_a_fighter_each() -> void:
	_run(_mission.wave_gap - 1.0)
	assert_int(_mission.wave).is_equal(1)
	_run(2.0)
	assert_int(_mission.wave).is_equal(2)
	assert_int(_mission.hostiles.size()).is_equal(27)
	assert_int(_sortie.enemies.size()).is_equal(1)
	_run(_mission.wave_gap)
	assert_int(_mission.hostiles.size()).is_equal(_mission.hostiles_expected())
	assert_int(_mission.fighters.size()).is_equal(2)
	assert_float(_mission.next_wave_in()).is_equal(0.0)


func test_line_falls_without_help_but_not_before_the_player_can_act() -> void:
	_run(600.0)
	assert_int(_mission.outcome).is_equal(HoldTheLine.Outcome.NONE)
	_run(600.0)
	assert_int(_mission.outcome).is_equal(HoldTheLine.Outcome.LOST)
	assert_str(_mission.report()).contains("road to Sola is open").contains("Our vehicles left  0 of 8")


func test_won_only_when_every_wave_is_destroyed() -> void:
	var results := []
	_mission.ended.connect(func(won: bool) -> void: results.append(won))
	_destroy(_mission.hostiles)
	_run(1.0)
	assert_int(_mission.outcome).is_equal(HoldTheLine.Outcome.NONE)
	_run(2.0 * _mission.wave_gap)
	_destroy(_mission.hostiles)
	_run(1.0)
	assert_int(_mission.outcome).is_equal(HoldTheLine.Outcome.WON)
	assert_array(results).is_empty() # time to see the last explosion
	_run(6.0)
	assert_array(results).is_equal([true])
	assert_str(_mission.report()).contains("destroyed  45 of 45")


func test_lost_when_the_player_goes_down() -> void:
	_sortie.player.hit(1000.0)
	_run(STEP)
	assert_int(_mission.outcome).is_equal(HoldTheLine.Outcome.LOST)


func test_a_belly_landing_loses_the_mission() -> void:
	_sortie.player.is_stranded = true
	_mission._judge()
	assert_int(_mission.outcome).is_equal(HoldTheLine.Outcome.LOST)
	assert_str(_mission.report()).contains("You survived")


func test_every_wave_has_four_tanks_and_too_many_vehicles_for_one_loadout() -> void:
	_run(2.0 * _mission.wave_gap + 1.0)
	for column in _mission._columns:
		assert_int(column.filter(func(vehicle: GroundTarget) -> bool: return vehicle.title == "T-80").size()).is_equal(4)
		assert_int(column.size()).is_greater(_sortie.player.ground_weapons.size())
	for title: String in ["BMP-2", "BTR-82A", "2K22 Tunguska", "Tor-M1", "Pantsir-S1"]:
		assert_bool(_mission.hostiles.any(func(vehicle: GroundTarget) -> bool: return vehicle.title == title)).is_true()


func test_most_of_the_friendly_line_is_norwegian() -> void:
	var norwegian := _mission.friendlies.filter(func(friend: GroundTarget) -> bool: return friend.title in ["Leopard 2A4NO", "CV9030N"])
	assert_int(norwegian.size() * 2).is_greater(_mission.friendlies.size())


func test_every_vehicle_of_a_stopped_wave_can_reach_the_line() -> void:
	_run(460.0)
	for hostile in _mission._columns[0]:
		assert_array(hostile._stops).is_empty()
		assert_bool(_mission.friendlies.any(func(friend: GroundTarget) -> bool:
			return friend.position.distance_to(hostile.position) < _mission.gun_range)).is_true()


func test_radio_tells_of_waves_and_losses() -> void:
	assert_str(_mission.radio.text).contains("wave 1").contains("4 T-80s, 6 IFVs, 2 anti-air")
	_run(6.0)
	_mission.friendlies[0].hit(1000.0)
	_run(STEP)
	assert_str(_mission.radio.text).contains("lost a CV9030N. 7 of us left")
	_destroy(_mission.friendlies.slice(1, 7))
	assert_str(_mission.radio.text).contains("last ones left")
	_run(6.0)
	_destroy(_mission.hostiles)
	_run(30.0)
	assert_bool("destroyed 0" in _mission._called).is_true()
