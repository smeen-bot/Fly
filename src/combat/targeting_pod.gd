class_name TargetingPod
extends Node3D
## The camera pod under an aircraft that aims its ground weapons. It hangs under the Pylons node.
## It looks at the pilot's point of interest, or along the nose without one. Turned by hand, it holds that spot on the ground
## for as long as the pilot looks through it.

## Where the lens is on the model.
const LENS := Vector3(0.0, 0.0, -1.2)

## False for a jet without a pod: its plain sight finds and locks targets ahead, but has no picture and no laser.
@export var camera := true
## Furthest off the nose it can look, in degrees, and how far it sees, in metres. Estimates.
@export var gimbal := 150.0
@export var reach := 25000.0
## Field of view in degrees, and zoomed in.
@export var wide_fov := 8.0
@export var zoom_fov := 1.5

var look := Vector3.FORWARD
## The ground it looks at, or INF when it sees only sky.
var point := Vector3.INF
## The ground target in its cross, or null.
var target: GroundTarget
## It stays on its point instead of looking along the nose.
var held := false
## It follows the target until turned well away.
var locked := false
## The pilot is looking through it, so it may stay where it was turned to by hand.
var watched := false
## How close to the cross, in degrees, a target must be to be picked up.
var snap := 1.5
## Sits on the point, for the terrain to draw detail around.
var spot := Node3D.new()

## How far the pilot has turned it away from a locked target, in radians.
var _tug := Vector2.ZERO

@onready var _aircraft: Aircraft = get_parent().get_parent()


func _ready() -> void:
	spot.top_level = true
	spot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(spot)


## The lens in the world.
func eye() -> Vector3:
	return _aircraft.model.position + _aircraft.model.basis * (position + LENS)


## Where a weapon launched now should go: the target if there is one, otherwise the ground.
func aim_point() -> Vector3:
	return target.centre() if target != null else point


## Looks along a direction, unless it is holding a point.
func follow(way: Vector3) -> void:
	if not held:
		look = way


## Lets go of whatever it was on and goes back to the point of interest, or to the nose without one.
func settle() -> void:
	locked = false
	held = _aircraft.interest.is_finite()
	if held:
		point = _aircraft.interest


## Turns by these radians, x to the left and y up, and holds what it then looks at.
func turn(by: Vector2) -> void:
	if locked:
		_tug += by
		if _tug.length() < deg_to_rad(snap) * 2.0:
			return
		locked = false
	held = true
	var turned := look.rotated(Vector3.UP, by.x)
	turned = turned.rotated(turned.cross(Vector3.UP).normalized(), by.y)
	if absf(turned.y) < 0.998 and _in_reach(turned): # straight down has no up
		look = turned
	_find_ground()


## Locks the target in the cross, if there is one, or lets go of the one it has.
func toggle_lock() -> void:
	if locked:
		unlock()
		return
	locked = target != null
	held = held or locked
	_tug = Vector2.ZERO


## Lets go of the locked target, if there is one.
func unlock() -> void:
	if locked:
		locked = false
		if _aircraft.interest.is_finite() or not watched:
			settle()


## One physics step, after the aircraft has moved.
func track(delta: float) -> void:
	_tug = _tug.lerp(Vector2.ZERO, minf(2.0 * delta, 1.0))
	if locked and not target.alive:
		unlock()
	if locked:
		point = target.centre()
	elif not held and _aircraft.interest.is_finite() and _in_reach(_aircraft.interest - eye()):
		settle() # it had turned out of reach
	if held and point.is_finite():
		look = (point - eye()).normalized()
		if not _in_reach(look):
			held = false
			locked = false
	if not held or not point.is_finite():
		_find_ground()
	if not locked:
		target = _nearest()
	if point.is_finite():
		spot.global_position = point


func _in_reach(way: Vector3) -> bool:
	return way.angle_to(-_aircraft.model.basis.z) < deg_to_rad(gimbal)


func _find_ground() -> void:
	point = _aircraft.terrain.meet(eye(), look, reach)


## The live enemy target closest to the cross, near enough to it and not behind a mountain.
func _nearest() -> GroundTarget:
	var found: GroundTarget = null
	var closest := deg_to_rad(snap)
	var from := eye()
	for other in _aircraft.heat.ground_targets:
		var way := other.centre() - from
		if other.alive and other.team != _aircraft.team and way.length() < reach and look.angle_to(way) < closest \
				and _aircraft.terrain.clear_between(from, other.centre()):
			found = other
			closest = look.angle_to(way)
	return found
