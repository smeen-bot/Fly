class_name Bullets
extends MultiMeshInstance3D
## Every round in the air, simulated and drawn together as tracers.

## Hurt an Aircraft or a GroundTarget. The shooter is one too.
signal struck(shooter: Node3D, target: Node3D)

const LIFE := 2.0
const MAX_ROUNDS := 1024
## Ground targets are only looked for this many metres above the ground, because there are many rounds and vehicles.
const LOW := 15.0
## No ground target reaches further than this from its origin, in metres.
const WIDEST := 30.0

## Aircraft that can be hit. The game keeps this up to date.
var targets: Array[Aircraft] = []
## Vehicles and buildings that can be hit. Shared with HeatField.ground_targets.
var ground_targets: Array[GroundTarget] = []
var terrain: Terrain
var _rounds: Array[Round] = []


class Round:
	var shooter: Node3D
	var team: int
	var damage: float
	var position: Vector3
	var velocity: Vector3
	var age := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#ffd27a") * 3.0 # above the glow threshold in dogfight.tscn
	var tracer := BoxMesh.new()
	tracer.size = Vector3(0.15, 0.15, 9.0)
	tracer.material = glow
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tracer
	multimesh.instance_count = MAX_ROUNDS
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3.ONE * -50000.0, Vector3.ONE * 100000.0)


## Adds a round to the air, fired by an Aircraft or a GroundTarget. Dropped if MAX_ROUNDS are already flying.
func fire(shooter: Node3D, from: Vector3, velocity: Vector3, damage: float) -> void:
	if _rounds.size() >= MAX_ROUNDS:
		return
	var shot := Round.new()
	shot.shooter = shooter
	shot.team = shooter.team
	shot.damage = damage
	shot.position = from
	shot.velocity = velocity
	_rounds.append(shot)


## The way to where a round meets something this far away that drifts at a steady speed relative to the gun.
static func lead(way: Vector3, drift: Vector3, muzzle_speed: float) -> Vector3:
	var time := 0.0
	for i in 3: # each pass uses a better guess of the time the round needs
		time = (way + drift * time).length() / muzzle_speed
	return way + drift * time + Vector3.UP * 0.5 * FlightModel.GRAVITY * time * time


## Rounds in the air now.
func count() -> int:
	return _rounds.size()


func _physics_process(delta: float) -> void:
	_rounds = _rounds.filter(func(shot: Round) -> bool: return _advance(shot, delta))
	multimesh.visible_instance_count = _rounds.size()
	for i in _rounds.size():
		var shot := _rounds[i]
		var facing := Basis.looking_at(shot.velocity, Vector3.UP if absf(shot.velocity.normalized().y) < 0.99 else Vector3.RIGHT)
		multimesh.set_instance_transform(i, Transform3D(facing, shot.position))


## Moves one round. False when it is spent.
func _advance(shot: Round, delta: float) -> bool:
	var from := shot.position
	shot.velocity.y -= FlightModel.GRAVITY * delta
	shot.position += shot.velocity * delta
	shot.age += delta
	for target in targets:
		if target.team == shot.team:
			continue
		if target.shot_through(from, shot.position, shot.damage, delta):
			struck.emit(shot.shooter if is_instance_valid(shot.shooter) else null, target)
			return false
	var above := shot.position.y - terrain.height_at(shot.position.x, shot.position.z)
	if above < LOW and _hits_ground_target(shot, from):
		return false
	return shot.age < LIFE and above > 0.0


## True if an enemy vehicle or building stopped it, hurt or not.
func _hits_ground_target(shot: Round, from: Vector3) -> bool:
	for target in ground_targets:
		if target.alive and target.team != shot.team \
				and target.position.distance_squared_to(shot.position) < WIDEST * WIDEST \
				and target.touched_by(from, shot.position) != null:
			if not target.gun_proof:
				target.hit(shot.damage)
				struck.emit(shot.shooter if is_instance_valid(shot.shooter) else null, target)
			return true
	return false
