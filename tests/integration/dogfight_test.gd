extends GdUnitTestSuite
## Runs the whole sortie (src/game/dogfight.tscn) with a simple pilot in the player's seat.


## Circles gently and never evades.
class CruisePilot:
	var me: Aircraft

	func fly(_delta: float) -> void:
		var forward := -me.model.basis.z
		me.stick = Instructor.steer(me.model, Vector3(forward.x, 0.0, forward.z).normalized().rotated(Vector3.UP, 0.05))


func after_test() -> void:
	Dogfight.from_runway = true
	Loadout.current = Loadout.AIR_TO_AIR.duplicate()


func test_starts_parked_on_the_runway_with_the_enemies_25_km_away() -> void:
	Dogfight.from_runway = true
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	assert_float(Airbase.pavement_at(sortie.player.model.position)).is_equal(Airbase.middle().y)
	assert_float(sortie.player.model.velocity.length()).is_equal(0.0)
	assert_int(sortie.get_node("Airbase").get_child_count()).is_greater(5) # the base can be seen, not only rolled on
	for enemy in sortie.enemies:
		assert_float(enemy.model.position.distance_to(sortie.player.model.position)).is_between(24500.0, 25700.0)
		assert_float((-enemy.model.basis.z).dot(Vector3.RIGHT)).is_greater(0.99) # towards the base


func test_starts_in_the_air_with_the_enemies_3_km_ahead() -> void:
	Dogfight.from_runway = false
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	assert_vector(sortie.player.model.position).is_equal(Airbase.middle() + Vector3.UP * 2500.0)
	assert_float((-sortie.player.model.basis.z).dot(Vector3.RIGHT)).is_greater(0.99) # inland
	assert_vector(sortie.enemies[0].model.position).is_equal(sortie.player.model.position + Vector3(3000.0, 0.0, -400.0))


func test_enemies_shoot_down_a_player_who_never_evades_without_crashing() -> void:
	# Arrange
	Dogfight.from_runway = false
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	for i in sortie.enemies.size():
		sortie.enemies[i]._rng.seed = i + 1
	var player := sortie.player
	var cruise := CruisePilot.new()
	cruise.me = player
	player.pilot = cruise
	# Act: up to three minutes
	for i in 60 * 180:
		if not player.alive:
			break
		player._physics_process(1.0 / 60.0)
		for enemy in sortie.enemies:
			enemy._physics_process(1.0 / 60.0)
		sortie.get_node("Bullets")._physics_process(1.0 / 60.0)
	# Assert
	assert_bool(player.alive).is_false()
	assert_bool(player.visible).is_true() # shot down, not flown into the ground
	assert_int(sortie.enemies.filter(func(enemy: Aircraft) -> bool: return enemy.alive).size()).is_equal(3)


func test_a_belly_landing_on_either_runway_is_repaired_and_starts_again_at_the_runway_end(strip: int, _test_parameters := [[0], [1]]) -> void:
	Dogfight.from_runway = true
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	var player := sortie.player
	player.pilot = null
	player.launch(Airbase.strips()[strip].frame() * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(6.0)), Vector3(0.0, 1.9, 600.0)), 60.0)
	player.model.velocity = player.model.velocity.slide(Vector3.UP) + Vector3.DOWN * 1.5
	player.model.throttle = 0.0
	player._find_contacts()
	for i in 60 * 50:
		player._physics_process(1.0 / 60.0)
	assert_bool(player.alive).is_true()
	assert_bool(player.is_stranded).is_false()
	assert_float(player.health).is_equal(player.spec.max_health)
	assert_bool(player.model.on_wheels()).is_true()
	assert_float(player.model.position.distance_to(Airbase.runway_start().origin)).is_less(3.0)
	assert_vector(sortie.get_node("PlayerPilot").aim.z).is_equal_approx(Airbase.frame().basis.z, Vector3.ONE * 0.01)


## The sea reshuffles its tiles for the view every frame, so either setting going missing opens holes in it.
func test_sea_follows_the_camera_without_interpolation() -> void:
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	var sea := sortie.get_node("Terrain/Sea")
	assert_int(sea.physics_interpolation_mode).is_equal(Node.PHYSICS_INTERPOLATION_MODE_OFF)
	assert_int(sea.process_priority).is_greater(sortie.get_node("PlayerPilot").process_priority)


func test_pause_menu_lists_the_controls_and_goes_back() -> void:
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	var panel: MessagePanel = sortie.get_node("Screen/Panel")
	var shown := func() -> Array:
		return panel._box.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	sortie._set_paused(true)
	sortie._show_controls()
	assert_array(shown.call()).contains(["Controls", "Left Alt + 2", "Left Alt + E"])
	sortie._set_paused(true)
	assert_array(shown.call()).contains(["Paused"])
	var choices := panel._box.find_children("*", "Button", true, false).map(func(button: Button) -> String: return button.text)
	assert_array(choices).is_equal(["Fly on", "Restart mission", "Controls", "Main menu"])
	sortie._set_paused(false)
	assert_bool(get_tree().paused).is_false()


func test_r_does_not_restart_and_with_left_alt_is_the_radar() -> void:
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.pressed = true
	get_tree().paused = true # a restart would end the pause
	sortie._unhandled_input(event)
	event.alt_pressed = true
	Input.action_press("combo")
	sortie._unhandled_input(event)
	var still_paused := get_tree().paused
	get_tree().paused = false
	sortie.get_node("PlayerPilot")._unhandled_input(event)
	Input.action_release("combo")
	assert_bool(still_paused).is_true()
	assert_int(sortie.player.radar.mode).is_equal(Radar.Mode.OFF)


func test_ground_attack_sortie_has_targets_standing_on_the_ground_and_a_pod_view() -> void:
	Dogfight.from_runway = false
	Loadout.current = Loadout.GROUND_ATTACK.duplicate()
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	var heat: HeatField = sortie.get_node("HeatField")
	assert_int(heat.ground_targets.size()).is_equal(16)
	for target in heat.ground_targets:
		assert_float(target.position.y).is_greater(10.0) # not in a fjord
	sortie.get_node("PlayerPilot").toggle_pod_view()
	assert_bool(sortie.get_node("PodScreen/Thermal").visible).is_true()
	sortie.player.hit(1000.0)
	sortie.get_node("PlayerPilot")._process(0.02)
	assert_bool(sortie.get_node("PodScreen/Thermal").visible).is_false()


func test_the_rim_light_shines_on_the_aircraft_and_new_weapons_only() -> void:
	var sortie: Dogfight = auto_free(load("res://src/game/dogfight.tscn").instantiate())
	add_child(sortie)
	sortie.player.rearm()
	var lit: int = sortie.get_node("PlayerPilot/Rim").light_cull_mask
	for aircraft: Aircraft in [sortie.player, sortie.enemies[0]]:
		for mesh: MeshInstance3D in aircraft.find_children("*", "MeshInstance3D", true, false):
			if not mesh.is_queued_for_deletion():
				assert_int(mesh.layers & lit).is_not_equal(0)
	for mesh: VisualInstance3D in sortie.get_node("Airbase").find_children("*", "VisualInstance3D", true, false):
		assert_int(mesh.layers & lit).is_equal(0)
