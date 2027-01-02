class_name Road
## Builds main roads that follow the ground, for road.gdshader.

const LOOK := preload("res://src/world/road.gdshader")
## Corners across, in metres from the middle. The outer ones are in the ground, under the edge of the gravel.
const ACROSS: Array[float] = [-5.0, -3.8, -1.9, 0.0, 1.9, 3.8, 5.0]
const STEP := 4.0
## Metres above the highest that the ground can be drawn.
const LIFT := 0.07
## One mesh is at most this long, so that what is out of sight need not be drawn.
const LONGEST := 480.0
## Beyond this the ground's colour stands in for it.
const SEEN := 3500.0


static func look() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LOOK
	for map: String in ["color", "normal", "roughness"]:
		material.set_shader_parameter("asphalt_" + map, load("res://assets/textures/airbase/asphalt_%s.jpg" % map))
	material.set_shader_parameter("asphalt_height", load("res://assets/textures/buildings/asphalt_height.png"))
	material.set_shader_parameter("wear", load("res://assets/textures/buildings/wear.png"))
	material.set_shader_parameter("asphalt_tint", Color("#54555a"))
	return material


## Points every STEP metres or a little less along a line, as x and z with metres gone as the third number, with its corners rounded.
static func along(line: PackedVector2Array, rounding := 0) -> PackedVector3Array:
	var even := PackedVector2Array()
	for i in line.size() - 1:
		var steps := maxi(1, ceili(line[i].distance_to(line[i + 1]) / STEP - 0.01)) # so that rounding cannot tip it
		for step in steps:
			even.append(line[i].lerp(line[i + 1], float(step) / steps))
	even.append(line[-1])
	for turn in rounding:
		var last := even.duplicate()
		for i in range(1, even.size() - 1):
			even[i] = (last[i - 1] + last[i] * 2.0 + last[i + 1]) * 0.25
	var points := PackedVector3Array()
	var gone := 0.0
	for i in even.size():
		gone += even[i].distance_to(even[i - 1]) if i > 0 else 0.0
		points.append(Vector3(even[i].x, even[i].y, gone))
	return points


## Meshes of a road through points from along(), on ground whose highest at x and z is given by a function. Each mesh's corners count from its
## own origin, which comes with it. Leaves the road out where is_open says that something else lies there.
static func meshes(points: PackedVector3Array, ground: Callable, is_open: Callable) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	var material := look()
	var first := 0
	for i in points.size():
		var open: bool = not is_open.call(points[i].x, points[i].y)
		var last := i == points.size() - 1
		if open and not last and points[i].z - points[first].z < LONGEST:
			continue
		var end := i + 1 if open else i
		if end - first > 1:
			found.append(_piece(points, first, end, ground, material))
		first = i if open else i + 1
	return found


static func _piece(points: PackedVector3Array, first: int, end: int, ground: Callable, material: Material) -> MeshInstance3D:
	var origin := Vector3(points[first].x, ground.call(points[first].x, points[first].y), points[first].y)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(first, end):
		# From the neighbours in the whole road, so that the pieces meet.
		var ahead := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var right := Vector3(-ahead.y, 0.0, ahead.x).normalized()
		for aside in ACROSS:
			var at := Vector3(points[i].x, 0.0, points[i].y) + right * aside
			at.y = ground.call(at.x, at.z) + (LIFT if absf(aside) < 4.0 else -0.15)
			surface.set_uv(Vector2(aside, points[i].z))
			surface.add_vertex(at - origin)
	var wide := ACROSS.size()
	for i in end - first - 1:
		for j in wide - 1:
			var a := i * wide + j
			for index in [a, a + wide, a + 1, a + 1, a + wide, a + wide + 1]:
				surface.add_index(index)
	surface.generate_normals()
	surface.generate_tangents()
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = origin
	node.visibility_range_end = SEEN
	return node
