class_name GroundTarget
extends Node3D
## A vehicle or building that can be destroyed. The wreck remains: a vehicle smokes for a while, a building for good.
## It stays where it is and does not shoot, unless a mission calls drive() and fight().

signal destroyed(target: GroundTarget)
## Its shot hit something there.
signal fired(at: Vector3)

## Radians a second it turns while driving.
const TURN_RATE := 0.5
## Seconds a vehicle's wreck gives off smoke. The last puffs take another 12 to fade.
const SMOKE_TIME := 20.0

## Its look through the targeting pod. The purple is a code that thermal.gdshader turns into white-hot.
static var _hot: StandardMaterial3D
static var _charred: StandardMaterial3D

@export var title := "Tank"
@export var max_health := 100.0
## Leans with the slope it stands on, as vehicles do and buildings do not.
@export var leans := false
## Bullets bounce off, as from tanks and buildings.
@export var gun_proof := true
## 0 is the player's side, 1 the enemy.
@export var team := 1

var health := 0.0
var alive := true

var _seen_hot := false
var _box: AABB
## The model and, on some vehicles, the turret on it.
var _meshes: Array[MeshInstance3D] = []
var _terrain: Terrain
## Where it still has to drive, as x and z on the map, and at how many m/s.
var _stops: Array[Vector2] = []
var _speed := 0.0
## Which way it is heading, seen from above.
var _heading := Vector2.ZERO
var _foes: Array[GroundTarget] = []
var _gun_range := 0.0
var _damage := 0.0
var _reload := 0.0
var _next_shot := 0.0


func _ready() -> void:
	set_physics_process(false)
	health = max_health
	_meshes.assign([$Model] + $Model.get_children())
	_box = $Model.get_aabb()
	for turret in $Model.get_children():
		_box = _box.merge(turret.transform * turret.get_aabb())
	if _hot == null:
		_hot = StandardMaterial3D.new()
		_hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hot.albedo_color = Color(1.0, 0.0, 1.0, 0.75)
		_hot.emission_enabled = true
		_hot.emission = Color(0.5, 0.0, 0.5)
		_hot.disable_fog = true
		_charred = StandardMaterial3D.new()
		_charred.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_charred.albedo_color = Color(0.03, 0.03, 0.03, 0.88)


## Stands it on the ground below it.
func settle(terrain: Terrain) -> void:
	_terrain = terrain
	position.y = terrain.height_at(position.x, position.z)
	if not leans:
		return
	var across := Vector3(4.0, 0.0, 0.0)
	var along := Vector3(0.0, 0.0, 4.0)
	across.y = terrain.height_at(position.x + 2.0, position.z) - terrain.height_at(position.x - 2.0, position.z)
	along.y = terrain.height_at(position.x, position.z + 2.0) - terrain.height_at(position.x, position.z - 2.0)
	var up := along.cross(across).normalized()
	basis = Basis.looking_at(-basis.z.slide(up), up)


## Sends it past these points on the map, given as x and z. Call after settle().
func drive(stops: Array[Vector2], speed: float) -> void:
	_stops = stops
	_speed = speed
	_heading = Vector2(-basis.z.x, -basis.z.z).normalized()
	set_physics_process(true)


## Makes it shoot at the nearest of these within reach metres whenever it stands still, once every reload seconds.
## The first shot comes after the share first of that. The caller may add foes to the array later.
func fight(foes: Array[GroundTarget], reach: float, damage: float, reload: float, first: float) -> void:
	_foes = foes
	_gun_range = reach
	_damage = damage
	_reload = reload
	_next_shot = reload * first
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if not _stops.is_empty():
		_roll(delta)
	elif not _foes.is_empty():
		_shoot(delta)


func _roll(delta: float) -> void:
	var here := Vector2(position.x, position.z)
	var there := here.move_toward(_stops[0], _speed * delta)
	if there == _stops[0]:
		_stops.pop_front()
	else:
		_heading = _heading.rotated(clampf(_heading.angle_to(_stops[0] - here), -TURN_RATE * delta, TURN_RATE * delta))
	transform = Transform3D(Basis.looking_at(Vector3(_heading.x, 0.0, _heading.y)), Vector3(there.x, 0.0, there.y))
	settle(_terrain)


func _shoot(delta: float) -> void:
	var foe: GroundTarget = null
	var closest := _gun_range
	for other in _foes:
		var gap := position.distance_to(other.position)
		if other.alive and gap < closest:
			foe = other
			closest = gap
	if foe == null:
		return
	_next_shot -= delta
	if _next_shot <= 0.0:
		_next_shot += _reload
		fired.emit(foe.centre())
		foe.hit(_damage)


## The weapons it has against aircraft, or null.
func anti_air() -> AntiAir:
	return get_node_or_null("AntiAir")


## The middle of it, in the world.
func centre() -> Vector3:
	return transform * _box.get_center()


## Metres from a point to its nearest surface, or 0 inside.
func gap_to(at: Vector3) -> float:
	var local := transform.affine_inverse() * at
	return local.distance_to(local.clamp(_box.position, _box.end))


## Where something moving between two points hits it, or null if it misses.
func touched_by(from: Vector3, to: Vector3) -> Variant:
	var inverse := transform.affine_inverse()
	var at: Variant = _box.intersects_segment(inverse * from, inverse * to)
	return null if at == null else transform * (at as Vector3)


## Takes damage. At zero health it burns out.
func hit(damage: float) -> void:
	if not alive:
		return
	health = maxf(health - damage, 0.0)
	if health == 0.0:
		alive = false
		set_physics_process(false)
		$Smoke.emitting = true
		if leans: # a vehicle
			get_tree().create_timer(SMOKE_TIME, false).timeout.connect($Smoke.set_emitting.bind(false))
		show_heat(_seen_hot)
		destroyed.emit(self)


## Glows as the targeting pod sees it, or looks as it does to the eye.
func show_heat(on: bool) -> void:
	_seen_hot = on
	for mesh in _meshes:
		mesh.material_overlay = _hot if on else null if alive else _charred
