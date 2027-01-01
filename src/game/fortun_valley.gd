class_name FortunValley
extends Sortie
## Ground attack through the looping valley from Skjolden to Fortun (FortunLand). Light vehicles and Tunguskas stand and drive along
## the road, and a highway strip in the first row refuels and rearms the jet while its engine runs.
## A jump moves the player and everything around the player by whole rows, so that nothing seems to happen.
## Described in design/gdd/game-concept.md. 0 starts again on the strip, 9 in the air, and F3 shows the row.

const PLAYER := preload("res://src/aircraft/f16am.tscn")
const LOADOUT := preload("res://src/aircraft/f16am_ground_attack.tscn")
const EXPLOSION := preload("res://src/combat/explosion.tscn")
const AIR_BURST := preload("res://src/combat/air_burst.tscn")
const BMP := preload("res://src/combat/targets/ifv.tscn")
const BTR := preload("res://src/combat/targets/btr82a.tscn")
const TUNGUSKA := preload("res://src/combat/targets/tunguska.tscn")
## A driving column from the front, and what is parked by the road one by one.
const COLUMN: Array[PackedScene] = [BMP, BTR, TUNGUSKA, BMP]
const PARKED: Array[PackedScene] = [BTR, BMP, BTR, BMP]
## The waves of the sea, in metres. Each goes into a jump a whole number of times, or nearly: 1,536 m does.
const WAVES: Array[float] = [768.0, 1536.0 / 9.0, 1536.0 / 46.0, 1536.0 / 216.0]
## The finest ripples follow the jumps up to this many periods, to stay exact. Then they change at once, every fourth lap.
const RIPPLES := 16

@export var start_speed := 220.0
@export var start_height := 400.0
## Seconds from a crash to the next try.
@export var retry := 4.0
@export_group("Enemies")
## m/s along the road, and metres from one vehicle to the next.
@export var drive_speed := 6.0
@export var spacing := 40.0
## Metres from the shared stretch and from the highway strip within which there are none.
@export var off_the_jump := 900.0
@export var off_the_strip := 3000.0
## Metres from the middle of the road to a parked vehicle.
@export var parked_aside := 11.0
## Seconds between looks at whether a destroyed vehicle can be replaced unseen.
@export var look_every := 0.5
@export_group("Hot refuel")
## Kilos of fuel a second, and seconds for each other job.
@export var fuel_rate := 60.0
@export var job_time := 3.0

## Static, both, so that they survive reloading the scene.
static var from_strip := false
static var with_enemies := true

var player: Aircraft
var jumps := 0
## How far the player has been moved in all. The clouds are drawn as if this had not happened.
var shift := Vector3.ZERO
var posts: Array[Post] = []

var _row := 0
var _since_look := 0.0
var _job := 0.0
## What the crew did last.
var _done := ""

@onready var land: FortunLand = $Terrain
@onready var _pilot: PlayerPilot = $PlayerPilot
@onready var _heat: HeatField = $HeatField


## A place for one enemy vehicle, who is there now, and where it goes.
class Post:
	var scene: PackedScene
	var row: int
	## On the first copy of the row, seen from above.
	var place: Vector2
	var facing: Vector2
	var stops: Array[Vector2] = []
	var vehicle: GroundTarget
	## Its row was entered again, so it is replaced once out of sight.
	var due := false


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("thermal_view", false)
	$Strip.place(land.strip())
	$Bullets.terrain = land
	$Bullets.ground_targets = _heat.ground_targets
	$Bullets.struck.connect(_on_struck)
	_heat.terrain = land
	_heat.sun = $Sun
	_heat.aircraft = $Bullets.targets
	_heat.struck.connect(_on_struck)
	_heat.burst.connect(_explode.bind(AIR_BURST))
	_heat.blasted.connect(_on_blasted)
	_prepare(EXPLOSION)
	_prepare(AIR_BURST)
	_add_player()
	if with_enemies:
		for row in FortunLand.ROWS:
			_add_posts(row)
	for post in posts:
		_man(post)
	var waves: TidewaterWaveSpectrum = $Terrain/Sea.spectrum.duplicate()
	waves.cascade_sizes = PackedFloat32Array(WAVES)
	$Terrain/Sea.spectrum = waves
	_capture_mouse()


func _add_player() -> void:
	player = PLAYER.instantiate()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.fit(LOADOUT)
	player.terrain = land
	player.bullets = $Bullets
	player.heat = _heat
	player.rearms_itself = false
	if from_strip:
		player.park(land.strip().frame().translated_local(Vector3(0.0, 0.0, land.strip().paved[0].end.y - 40.0)))
	else: # over the real fjord, with Skjolden ahead
		player.launch(Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(FortunLand.START.x + 3300.0, start_height, FortunLand.START.y + 2450.0)), start_speed)
	player.downed.connect(_on_downed)
	player.stranded.connect(_on_stranded)
	player.crashed.connect(_explode.bind(EXPLOSION))
	add_child(player)
	$Bullets.targets.append(player)
	_row = FortunLand.row_at(player.model.position)
	_pilot.take(player)
	_pilot.pod_view_changed.connect(_show_pod_view)
	_hud.player = _pilot
	_hud.get_node("HelmetDisplay").player = _pilot
	$CockpitView.begin(_pilot, $Sun)


## Two columns that drive up the valley and stop, and vehicles parked by the road, all where they are allowed to be.
func _add_posts(row: int) -> void:
	var road := land.road(row)
	var gap := ceili(spacing / road[0].distance_to(road[1]))
	var parked := PARKED.duplicate()
	for piece in _free_pieces(row, road):
		# A column drives through the first three quarters, and the rest of the piece has parked ones.
		var from := piece.x + int((piece.y - piece.x) * 0.05)
		var to := piece.x + int((piece.y - piece.x) * 0.75)
		for i in COLUMN.size():
			if row == 0 and piece.x < road.size() / 2 and COLUMN[i] == TUNGUSKA:
				continue # it would shoot the player down right after the start
			var start := from + (COLUMN.size() - 1 - i) * gap
			var post := _new_post(COLUMN[i], row, road[start], road[start].direction_to(road[start + 1]))
			for at in range(start + 1, to - i * gap, 2):
				post.stops.append(road[at])
		for share: float in [0.83, 0.95]:
			var at := piece.x + int((piece.y - piece.x) * share)
			var ahead := road[at].direction_to(road[at + 1])
			var aside := ahead.orthogonal() * parked_aside
			# On the side that is less steep.
			if absf(_rise(road[at], aside)) > absf(_rise(road[at], -aside)):
				aside = -aside
			_new_post(parked.pop_front(), row, road[at] + aside, ahead)


func _rise(from: Vector2, by: Vector2) -> float:
	var height := land.height_at(from.x + by.x, from.y + by.y)
	return height - land.height_at(from.x, from.y) if height > 1.0 else INF # not into the water


## Two pieces of a row's road, from one point's number to another's, that are far enough from the jumps and from the strip.
func _free_pieces(row: int, road: PackedVector2Array) -> Array[Vector2i]:
	var pieces: Array[Vector2i] = []
	var strip := land.strip().middle
	for i in road.size() - 1:
		var x := road[i].x - FortunLand.START.x
		if x > FortunLand.SHARED + off_the_jump and x < FortunLand.PERIOD.x - off_the_jump \
				and (row > 0 or road[i].distance_to(Vector2(strip.x, strip.z)) > off_the_strip):
			if pieces.is_empty() or pieces[-1].y != i - 1:
				pieces.append(Vector2i(i, i))
			pieces[-1].y = i
	if pieces.size() == 1: # nothing in between: cut it in half
		var middle := (pieces[0].x + pieces[0].y) / 2
		pieces = [Vector2i(pieces[0].x, middle), Vector2i(middle + 1, pieces[0].y)]
	return pieces


func _new_post(scene: PackedScene, row: int, place: Vector2, facing: Vector2) -> Post:
	var post := Post.new()
	post.scene = scene
	post.row = row
	post.place = place
	post.facing = facing
	posts.append(post)
	return post


## Puts a new vehicle at a post, on the copy nearest the player, instead of the wreck there may be.
func _man(post: Post) -> void:
	if post.vehicle != null:
		_heat.ground_targets.erase(post.vehicle)
		post.vehicle.queue_free()
	var by := FortunLand.to_nearest(Vector3(post.place.x, 0.0, post.place.y), player.model.position)
	var vehicle: GroundTarget = post.scene.instantiate()
	vehicle.transform = Transform3D(Basis.looking_at(Vector3(post.facing.x, 0.0, post.facing.y)), Vector3(post.place.x, 0.0, post.place.y) + by)
	vehicle.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(vehicle)
	vehicle.settle(land)
	vehicle.reset_physics_interpolation()
	vehicle.destroyed.connect(_on_vehicle_destroyed)
	vehicle.show_heat(_pilot.pod_view)
	_heat.ground_targets.append(vehicle)
	if vehicle.anti_air() != null:
		vehicle.anti_air().bullets = $Bullets
		vehicle.anti_air().heat = _heat
	if not post.stops.is_empty():
		var stops: Array[Vector2] = []
		for stop in post.stops:
			stops.append(stop + Vector2(by.x, by.z))
		vehicle.drive(stops, drive_speed)
	post.vehicle = vehicle
	post.due = false


## Runs before everything else's own step, which then carries on from the new place.
func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	var by := FortunLand.jump_from(player.model.position)
	if player.alive and by != Vector3.ZERO:
		_jump(by)
	var row := FortunLand.row_at(player.model.position)
	if row != _row:
		_row = row
		for post in posts:
			if post.row == row and not post.vehicle.alive:
				post.due = true
	for post in posts:
		_bring_near(post.vehicle)
	_since_look += delta
	if _since_look > look_every:
		_since_look = 0.0
		for post in posts:
			if post.due and _is_unseen(post):
				_man(post)
	_serve(delta)


## Moves a vehicle to the copy of its place that is nearest the player, unless a weapon or the pod holds on to it.
func _bring_near(vehicle: GroundTarget) -> void:
	var by := FortunLand.to_nearest(vehicle.position, player.model.position)
	if by == Vector3.ZERO or player.pod.locked and player.pod.target == vehicle:
		return
	for child in _heat.get_children():
		if child is GroundWeapon and child.target == vehicle:
			return
	_move_vehicle(vehicle, by)


func _move_vehicle(vehicle: GroundTarget, by: Vector3) -> void:
	vehicle.position += by
	vehicle.reset_physics_interpolation()
	for i in vehicle._stops.size():
		vehicle._stops[i] += Vector2(by.x, by.z)


## True if mountains hide both the wreck and where the next one starts from the jet, which has the pod, and from the camera.
func _is_unseen(post: Post) -> bool:
	var start := Vector3(post.place.x, land.height_at(post.place.x, post.place.y), post.place.y)
	start += FortunLand.to_nearest(start, player.model.position)
	for eye: Vector3 in [player.model.position, _pilot.global_position]:
		for spot: Vector3 in [post.vehicle.position, start]:
			for up: float in [2.0, 40.0]: # the smoke too
				if land.clear_between(eye, spot + Vector3.UP * up):
					return false
	return true


## The crew's work on a jet that has stopped by the trucks: fuel all the time, and the other jobs one after another.
func _serve(delta: float) -> void:
	var stopped: bool = player.alive and player.model.on_wheels() and player.model.velocity.length() < 0.5 and $Strip.is_with_crew(player.model.position)
	if not stopped:
		if _done != "":
			_hud.message = ""
		_job = 0.0
		_done = ""
		return
	var fuelled := player.refuel(fuel_rate * delta)
	if _done == "":
		_done = "Crew at work, keep the engine running"
	_job += delta
	if _job >= job_time:
		_job = 0.0
		var job := player.refill()
		_done = job if job != "" else "Ready" if fuelled else "Refuelling"
	_hud.message = "%s. Fuel %d kg" % [_done, roundi(player.model.fuel)]


func _process(_delta: float) -> void:
	$SkyEye.global_position = _pilot.global_position - shift
	(_hud as FortunHud).strip = land.strip().middle + FortunLand.to_nearest(land.strip().middle, player.model.position)
	$Strip.position = (_hud as FortunHud).strip
	$Screen/Debug.text = "Row %d    Jumps %d" % [_row + 1, jumps]


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		$Screen/Debug.visible = not $Screen/Debug.visible
	elif event.is_action_pressed("start_in_air"):
		_start_again(false)
	elif event.is_action_pressed("start_on_runway"):
		_start_again(true)


## Moves the player and everything that is around the player or remembers a place.
func _jump(by: Vector3) -> void:
	jumps += 1
	shift += by
	player.model.position += by
	player.position = player.model.position
	player.interest += by
	player.pod.point += by
	player.pod.spot.global_position += by
	player.reset_physics_interpolation()
	_pilot.global_position += by # the ground, the sea and the sky look for it before it follows by itself
	for post in posts:
		_move_vehicle(post.vehicle, by)
	for child in _heat.get_children(): # missiles, bombs, flares, chaff, and trails left behind, which stay at the origin
		if child is SmokeTrail:
			continue
		(child as Node3D).position += by
		(child as Node3D).reset_physics_interpolation()
		if child is GroundWeapon:
			child.point += by
	for trail: SmokeTrail in find_children("*", "SmokeTrail", true, false):
		for i in trail._points.size():
			trail._points[i] += by
	for shot: Bullets.Round in $Bullets._rounds:
		shot.position += by
	for child in get_children():
		if child is PyroluxEffect3D:
			child.shift(by)
	var sea := ($Terrain/Sea as TidewaterOcean).get_water_material()
	if sea != null: # there is none without a screen
		sea.set_shader_parameter("world_shift", Vector2(fmod(shift.x, RIPPLES * FortunLand.PERIOD.x), shift.z))


## Switches everything that looks different through the targeting pod.
func _show_pod_view(on: bool) -> void:
	$PodScreen/Thermal.visible = on
	RenderingServer.global_shader_parameter_set("thermal_view", on)
	land.detail_around(player.pod.spot if on else null)
	for target in _heat.ground_targets:
		target.show_heat(on)


func _on_struck(shooter: Node3D, _target: Node3D) -> void:
	if shooter == player:
		_hud.flash_hit()


func _on_blasted(shooter: Aircraft, at: Vector3, spec: GroundWeaponSpec, hurt: bool) -> void:
	_explode(at, spec.explosion)
	if hurt and shooter == player:
		_hud.flash_hit()


func _on_vehicle_destroyed(vehicle: GroundTarget) -> void:
	# Its smoke rises straight up, and moves along with it in a jump.
	var smoke: GPUParticles3D = vehicle.get_node("Smoke")
	smoke.local_coords = true
	smoke.global_basis = Basis.IDENTITY
	_explode(vehicle.position, EXPLOSION)


func _on_downed(aircraft: Aircraft) -> void:
	$Bullets.targets.erase(aircraft)
	_hud.message = "You went down"
	_try_again()


func _on_stranded(_aircraft: Aircraft) -> void:
	_hud.message = "Belly landing. You walked away"
	_try_again()


func _try_again() -> void:
	get_tree().create_timer(retry, false).timeout.connect(_start_again.bind(from_strip)) # not the tree itself, which would outlive this try


func _start_again(on_strip: bool) -> void:
	from_strip = on_strip
	get_tree().paused = false
	get_tree().reload_current_scene()


func _restart_last() -> void:
	_start_again(from_strip)


func _pause_choices() -> Dictionary[String, Callable]:
	var choices := super()
	choices["Turn enemies off" if with_enemies else "Turn enemies on"] = _switch_enemies
	return choices


## Starts again, which spares clearing up locks and missiles in the air.
func _switch_enemies() -> void:
	with_enemies = not with_enemies
	_restart_last()
