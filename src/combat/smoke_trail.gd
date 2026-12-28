class_name SmokeTrail
extends MeshInstance3D
## A ribbon of smoke behind something too fast for particles, which would leave gaps.

@export var emitting := false
@export var life := 4.0
## Metres across when new and when it has faded.
@export var start_width := 0.4
@export var end_width := 4.0
@export var colour := Color(0.95, 0.96, 0.98, 0.5)

## How thick the smoke given off now is, 0 to 1.
var strength := 1.0

var _points: Array[Vector3] = []
var _ages: Array[float] = []
var _strengths: Array[float] = []
var _left_behind := false


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if mesh == null: # detach() moves it in the tree
		mesh = ImmediateMesh.new()
	custom_aabb = AABB(Vector3.ONE * -50000.0, Vector3.ONE * 100000.0)


## Stays behind to fade when its parent goes, then frees itself.
func detach() -> void:
	emitting = false
	_left_behind = true
	reparent(get_parent().get_parent())


func _process(delta: float) -> void:
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] > life:
		_ages.pop_front()
		_points.pop_front()
		_strengths.pop_front()
	if emitting:
		_points.append((get_parent() as Node3D).get_global_transform_interpolated().origin)
		_ages.append(0.0)
		_strengths.append(strength)
	elif _points.is_empty() and _left_behind:
		queue_free()
	_draw_ribbon()


func _draw_ribbon() -> void:
	var ribbon := mesh as ImmediateMesh
	ribbon.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if _points.size() < 2 or camera == null:
		return
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _points.size():
		var along := _points[mini(i + 1, _points.size() - 1)] - _points[maxi(i - 1, 0)]
		var part := _ages[i] / life
		var side := along.cross(camera.global_position - _points[i]).normalized() * lerpf(start_width, end_width, part) * 0.5
		ribbon.surface_set_color(Color(colour, colour.a * (1.0 - part) * _strengths[i]))
		ribbon.surface_add_vertex(_points[i] + side)
		ribbon.surface_set_color(Color(colour, colour.a * (1.0 - part) * _strengths[i]))
		ribbon.surface_add_vertex(_points[i] - side)
	ribbon.surface_end()
