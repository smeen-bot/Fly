extends GdUnitTestSuite
## Runs the looping valley (src/game/fortun_valley.gd) in its real scene, stepped by hand: jumps, enemies and the highway strip.

const STEP := 1.0 / 60.0
## Vehicles in each row.
const PER_ROW := 12
## The Tunguska left out near the start.
const LEFT_OUT := 1

var _game: FortunValley


func before_test() -> void:
	Loadout.current = Loadout.GROUND_ATTACK.duplicate()
	FortunValley.from_strip = false
	_game = auto_free(load("res://src/game/fortun_valley.tscn").instantiate())
	add_child(_game)
	_game.set_physics_process(false)
	_game.player.set_physics_process(false)


func after_test() -> void:
	Loadout.current = Loadout.AIR_TO_AIR.duplicate()
	get_tree().paused = false
	FortunValley.from_strip = false
	FortunValley.with_enemies = true


func _first_post(row: int) -> FortunValley.Post:
	for post in _game.posts:
		if post.row == row:
			return post
	return null


func _put_player(at: Vector3) -> void:
	_game.player.model.position = at
	_game.player.position = at
	_game._pilot.global_position = at
	_game._row = FortunLand.row_at(at)
	for post in _game.posts:
		_game._bring_near(post.vehicle)


## Just past the jump at the far end of a row, or just before the one at its start.
func _past_end(row: int, far_end: bool) -> Vector3:
	var z := FortunLand.START.y + row * FortunLand.PERIOD.y + 3840.0
	return Vector3(FortunLand.jump_line(z) + (FortunLand.PERIOD.x + 1.5 if far_end else -1.5), 321.0, z)


func test_every_jump_there_and_back_carries_everything_along() -> void:
	var player := _game.player
	for row in FortunLand.ROWS:
		var there := _past_end(row, true)
		_put_player(there)
		var target: GroundTarget = _first_post(row).vehicle
		player.pod.point = there + Vector3(300.0, -300.0, 40.0)
		player.interest = player.pod.point
		player.pod.target = target
		player.pod.locked = true
		player.pod.track(STEP)
		var weapon: GroundWeapon = player.ground_weapons.filter(func(one: GroundWeapon) -> bool: return one.spec.needs_lock)[0]
		player.ground_weapons.erase(weapon)
		weapon.launch_at(player, _game._heat)
		_game._heat.drop_flare(player, 1.0)
		_game._heat.drop_chaff(player)
		_game.get_node("Bullets").fire(player, there, Vector3.RIGHT * 900.0, 1.0)
		var trail: SmokeTrail = weapon.get_node("Trail")
		trail._points.append(there)
		_game._explode(there + Vector3(50.0, 0.0, 0.0), FortunValley.EXPLOSION)
		var places := _places()
		var velocity := player.model.velocity
		var shift := _game.shift
		_game._physics_process(0.0)
		var by := _game.shift - shift
		assert_vector(player.model.position).is_equal(there + by)
		assert_vector(by).is_equal(Vector3(-FortunLand.PERIOD.x, 0.0, FortunLand.PERIOD.y * (1.0 if row < 3 else -3.0)))
		_assert_moved(places, by)
		assert_object(player.pod.target).is_same(target)
		assert_bool(player.pod.locked).is_true()
		assert_object(weapon.target).is_same(target)
		assert_vector(player.pod.spot.global_position - player.pod.point).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.01)
		_game._physics_process(0.0) # does not jump again by itself
		assert_vector(_game.shift).is_equal(shift + by)
		player.model.position.x -= 3.0 # back over the line
		_game._physics_process(0.0)
		assert_vector(_game.shift).is_equal(shift)
		_assert_moved(places, Vector3.ZERO)
		assert_vector(player.model.velocity).is_equal(velocity)
		player.pod.locked = false
		weapon.free()


## Where everything that has to jump is now.
func _places() -> Array[Vector3]:
	var found: Array[Vector3] = [_game.player.pod.point, _game.player.pod.spot.global_position, _game.player.interest]
	for post in _game.posts:
		found.append(post.vehicle.position)
		for stop in post.vehicle._stops:
			found.append(Vector3(stop.x, 0.0, stop.y))
	for child in _game._heat.get_children():
		if not child is SmokeTrail:
			found.append(child.position)
		if child is GroundWeapon:
			found.append(child.point)
			found.append(child.get_node("Trail")._points[0])
	for shot: Bullets.Round in _game.get_node("Bullets")._rounds:
		found.append(shot.position)
	for child in _game.get_children():
		if child is PyroluxEffect3D:
			found.append(child.position)
	return found


func _assert_moved(before: Array[Vector3], by: Vector3) -> void:
	var now := _places()
	assert_int(now.size()).is_equal(before.size())
	var worst := 0.0
	for i in now.size():
		worst = maxf(worst, now[i].distance_to(before[i] + by))
	assert_float(worst).is_less(0.02) # what single precision leaves at 20 km


func _explosions() -> Array:
	return _game.get_children().filter(func(child: Node) -> bool: return child is PyroluxExplosion3D)


func test_an_explosion_stands_still_from_the_start_and_through_a_jump() -> void:
	var there := _past_end(0, true)
	_put_player(there)
	_game._explode(there, FortunValley.EXPLOSION)
	var explosion: PyroluxExplosion3D = _explosions()[0]
	assert_vector(explosion.global_position).is_equal(there)
	explosion._process(STEP)
	assert_vector(explosion._velocity).is_equal(Vector3.ZERO)
	_game._physics_process(0.0)
	assert_vector(explosion.global_position).is_not_equal(there)
	explosion._process(STEP)
	assert_vector(explosion._velocity).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.5) # single precision at 20 km


func test_a_bomb_and_the_vehicle_it_destroys_make_one_explosion() -> void:
	var at := _first_post(1).vehicle.position
	_game._explode(at, FortunValley.EXPLOSION)
	_game._explode(at + Vector3(5.0, 0.0, 0.0), FortunValley.EXPLOSION)
	assert_int(_explosions().size()).is_equal(1)
	_game._explode(at + Vector3(40.0, 0.0, 0.0), FortunValley.EXPLOSION) # the next vehicle
	_game._explode(at, FortunValley.AIR_BURST)
	assert_int(_explosions().size()).is_equal(3)
	(_explosions()[0] as PyroluxExplosion3D)._process(1.0)
	_game._explode(at, FortunValley.EXPLOSION) # a later one
	assert_int(_explosions().size()).is_equal(4)


func test_missile_hits_its_target_after_a_jump() -> void:
	var player := _game.player
	var post: FortunValley.Post = _first_post(1) # the first of row 2
	_put_player(_past_end(0, true) - Vector3(3.0, 0.0, 0.0))
	# As if it stood by the water just ahead.
	var way := Vector3(FortunLand.LEG[1].x - FortunLand.LEG[0].x, 0.0, FortunLand.LEG[1].y - FortunLand.LEG[0].y).normalized()
	post.vehicle._stops.clear()
	post.vehicle.position = player.model.position + way * 1500.0
	post.vehicle.position.y = maxf(_game.land.height_at(post.vehicle.position.x, post.vehicle.position.z), 0.0)
	player.model.basis = Basis.looking_at(way)
	player.model.velocity = way * 220.0
	player.pod.target = post.vehicle
	player.pod.locked = true
	player.choose_next()
	while not (player.chosen is GroundWeaponSpec and player.chosen.needs_lock):
		player.choose_next()
	var weapon: GroundWeapon = player.next_ground_weapon()
	player.ground_weapons.erase(weapon)
	weapon.launch_at(player, _game._heat)
	for i in 600:
		if i == 60: # one second on, the jet passes the jump
			player.model.position.x += 6.0
		_game._physics_process(STEP)
		if not is_instance_valid(weapon) or weapon.is_queued_for_deletion():
			break
		weapon._physics_process(STEP)
	assert_int(_game.jumps).is_equal(1)
	assert_bool(post.vehicle.alive).is_false()


func test_only_light_vehicles_and_tunguskas_and_none_near_a_jump_or_the_strip() -> void:
	assert_int(_game.posts.size()).is_equal(PER_ROW * FortunLand.ROWS - LEFT_OUT)
	var strip := _game.land.strip().middle
	for post in _game.posts:
		assert_array([FortunValley.BMP, FortunValley.BTR, FortunValley.TUNGUSKA]).contains([post.scene])
		var stops := post.stops.duplicate()
		stops.append(post.place)
		for at: Vector2 in stops:
			var x := at.x - FortunLand.START.x
			assert_float(x).is_between(FortunLand.SHARED + 800.0, FortunLand.PERIOD.x - 800.0)
			assert_int(floori((at.y - FortunLand.START.y) / FortunLand.PERIOD.y)).is_equal(post.row)
			assert_float(_game.land.height_at(at.x, at.y)).is_greater(1.0)
			if post.row == 0:
				assert_float(at.distance_to(Vector2(strip.x, strip.z))).is_greater(2900.0)


func test_no_enemy_is_in_sight_from_low_level_at_a_jump() -> void:
	for row in FortunLand.ROWS:
		for height: float in [50.0, 300.0]:
			for aside: float in [-200.0, 0.0, 200.0]:
				var eye := _past_end(row, true) + Vector3(aside, 0.0, 0.0)
				eye.y = height
				for post in _game.posts:
					var at := post.place
					var place := Vector3(at.x, _game.land.height_at(at.x, at.y) + 3.0, at.y)
					place += FortunLand.to_nearest(place, eye)
					assert_bool(_game.land.clear_between(eye, place)).is_false()


func test_columns_drive_on_the_road_and_stop() -> void:
	for i in 1200:
		for post in _game.posts:
			if not post.vehicle._stops.is_empty():
				post.vehicle._physics_process(1.0)
	for post in _game.posts:
		assert_bool(post.vehicle._stops.is_empty()).is_true()
		var by := FortunLand.to_nearest(Vector3(post.place.x, 0.0, post.place.y), _game.player.model.position)
		if not post.stops.is_empty():
			assert_float(Vector2(post.vehicle.position.x - by.x, post.vehicle.position.z - by.z).distance_to(post.stops[-1])).is_less(1.0)
			assert_float(post.stops[-1].distance_to(post.place)).is_greater(1000.0)


func test_destroyed_vehicles_come_back_unseen_when_the_row_is_entered_again() -> void:
	var post: FortunValley.Post = _first_post(1) # in row 2
	var start := post.vehicle.position
	_put_player(start + Vector3(0.0, 400.0, 300.0))
	post.vehicle.hit(1000.0)
	for i in 5:
		_game._physics_process(1.0)
	assert_bool(post.vehicle.alive).is_false() # the row was not left
	_put_player(_past_end(1, true))
	_game._physics_process(1.0) # on to row 3
	assert_bool(post.vehicle.alive).is_false()
	# Back in row 2 with the wreck in sight it stays.
	_game.player.model.position = start + FortunLand.to_nearest(start, _game.player.model.position) + Vector3(0.0, 400.0, 300.0)
	_game._pilot.global_position = _game.player.model.position
	_game._physics_process(1.0)
	assert_int(_game._row).is_equal(1)
	assert_bool(post.due).is_true()
	assert_bool(post.vehicle.alive).is_false()
	# Down in the fjord behind the mountains it is replaced.
	var hidden := Vector3(FortunLand.jump_line(_past_end(1, false).z) + 60.0, 50.0, _past_end(1, false).z)
	_game.player.model.position = hidden
	_game._pilot.global_position = hidden
	_game._physics_process(1.0)
	assert_bool(post.vehicle.alive).is_true()
	assert_bool(post.due).is_false()
	var back := post.vehicle.position
	assert_vector(back + FortunLand.to_nearest(back, start)).is_equal_approx(start, Vector3.ONE * 1.0)
	assert_int(_game._heat.ground_targets.size()).is_equal(_game.posts.size())


func test_no_tunguska_near_the_start_in_the_air() -> void:
	for post in _game.posts:
		if post.scene == FortunValley.TUNGUSKA:
			assert_float(post.vehicle.position.distance_to(_game.player.model.position)).is_greater(6000.0)


func test_every_weapon_can_be_chosen_and_asked_whether_it_may_fire() -> void:
	assert_object(_game.player.radar).is_not_null() # the AIM-120s ask it
	for i in 8:
		_game.player.choose_next()
		assert_str(_game.player.hold_fire()).is_not_null()


func test_only_enemies_in_the_same_row_are_marked() -> void:
	var hud: FortunHud = _game._hud
	for row in FortunLand.ROWS:
		for post in _game.posts:
			if post.row != row:
				continue
			_put_player(post.vehicle.position + Vector3(0.0, 400.0, 300.0))
			for other in _game.posts:
				var there := other.vehicle.position
				if other.row != row:
					assert_bool(hud._is_marked(there)).is_false()
				elif there.distance_to(_game.player.model.position) < 9000.0:
					assert_bool(hud._is_marked(there)).is_true()
			# The same row again, over the mountains.
			assert_bool(hud._is_marked(post.vehicle.position + Vector3(FortunLand.PERIOD.x, 0.0, -FortunLand.PERIOD.y))).is_false()


func test_the_strip_is_marked_all_along_its_own_row_and_nowhere_else() -> void:
	var hud: FortunHud = _game._hud
	var middle := _game.land.strip().middle
	for row in FortunLand.ROWS:
		for along: float in [1600.0, 10000.0, FortunLand.PERIOD.x - 10.0]:
			_put_player(Vector3(FortunLand.START.x + along, 400.0, FortunLand.START.y + row * FortunLand.PERIOD.y + 3840.0))
			_game._process(0.0)
			assert_bool(hud._is_marked(hud._base())).is_equal(row == 0)
			if row == 0:
				assert_vector(hud._base()).is_equal_approx(middle, Vector3.ONE * 0.01)


func test_gun_kills_what_is_there() -> void:
	for post in _game.posts:
		assert_bool(post.vehicle.gun_proof).is_false()

func test_esc_opens_the_pause_menu_and_flies_on() -> void:
	var event := InputEventAction.new()
	event.action = "pause"
	event.pressed = true
	_game._unhandled_input(event)
	assert_bool(get_tree().paused).is_true()
	var choices := _game._panel._box.find_children("*", "Button", true, false).map(func(button: Button) -> String: return button.text)
	assert_array(choices).is_equal(["Fly on", "Restart mission", "Controls", "Main menu", "Turn enemies off"])
	_game._unhandled_input(event)
	assert_bool(get_tree().paused).is_false()
	assert_bool(_game._panel.visible).is_false()


func test_nothing_moves_while_paused() -> void:
	get_tree().paused = true
	assert_bool(_game.can_process()).is_true() # or Esc could not unpause
	assert_bool(_game.player.can_process()).is_false()
	for post in _game.posts:
		assert_bool(post.vehicle.can_process()).is_false()
	var there := _past_end(0, true)
	_game.player.model.position = there
	_game._physics_process(STEP)
	assert_vector(_game.player.model.position).is_equal(there)
	assert_int(_game.jumps).is_equal(0)


func test_without_enemies_the_valley_is_empty_and_still_loops() -> void:
	FortunValley.with_enemies = false
	var empty: FortunValley = auto_free(load("res://src/game/fortun_valley.tscn").instantiate())
	add_child(empty)
	empty.set_physics_process(false)
	empty.player.set_physics_process(false)
	assert_array(empty.posts).is_empty()
	assert_array(empty._heat.ground_targets).is_empty()
	empty.player.model.position = _past_end(0, true)
	empty._physics_process(1.0)
	assert_int(empty.jumps).is_equal(1)
	assert_bool(empty._pause_choices().has("Turn enemies on")).is_true()


## Slides along the middle of the strip from this far down it, and waits there.
func _belly_land(from: float, seconds: float) -> void:
	var player := _game.player
	var strip := _game.land.strip()
	player.launch(strip.frame() * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(6.0)), Vector3(0.0, 1.9, from)), 72.0)
	player.model.velocity = -strip.frame().basis.z * 72.0 + Vector3.DOWN * 1.5
	player.model.throttle = 0.0
	player.pilot = null
	player._find_contacts()
	player.flares = 0
	for i in roundi(seconds / STEP):
		player._physics_process(STEP)


func test_a_belly_landing_outside_the_zone_ends_the_try_and_gets_no_service() -> void:
	var player := _game.player
	_belly_land(200.0, 25.0)
	prints("Stopped at", _game.land.strip().to_local(player.model.position.x, player.model.position.z))
	assert_bool(_game.get_node("Strip").is_with_crew(player.model.position)).is_false()
	assert_bool(player.alive).is_true()
	assert_bool(player.is_stranded).is_true()
	assert_int(player.flares).is_equal(0)
	assert_str(_game._hud.message).contains("walked away")


func test_a_belly_landing_in_the_zone_is_repaired_and_starts_again_at_the_end_of_the_strip() -> void:
	var player := _game.player
	_belly_land(600.0, 50.0)
	assert_bool(player.alive).is_true()
	assert_bool(player.is_stranded).is_false()
	assert_int(player.flares).is_equal(player.spec.flares)
	assert_float(player.health).is_equal(player.spec.max_health)
	assert_bool(player.model.on_wheels()).is_true()
	assert_float(player.model.position.distance_to(_game._strip_start().origin)).is_less(3.0)
	assert_str(_game._hud.message).is_empty()


func test_houses_are_solid_on_every_copy_of_a_row() -> void:
	var row := 1
	var houses: PackedFloat32Array = _game.land._data.rows[row].buildings
	assert_int(houses.size()).is_greater(City.STRIDE)
	var middle := Vector3(houses[0] + FortunLand.START.x, 0.0, houses[1] + FortunLand.START.y + row * FortunLand.PERIOD.y)
	middle.y = _game.land.height_at(middle.x, middle.z) + houses[5] * 0.5
	for by: Vector3 in [Vector3.ZERO, Vector3(FortunLand.PERIOD.x, 0.0, -FortunLand.PERIOD.y)]:
		assert_bool(_game.land.building_at(middle + by)).is_true()
		assert_bool(_game.land.building_at(middle + by + Vector3.UP * houses[5])).is_false()
