class_name City
extends Node3D
## The buildings of a real place, as simple houses with pitched roofs and flat-roofed blocks on their real outlines.
## Aircraft with contact points crash into them; nothing else does.

const SHADER := preload("res://src/world/city.gdshader")
## Numbers for each building in RealLand.buildings.
const STRIDE := 6
## Drawn in squares this wide, up to this far away.
const CHUNK := 2048.0
const SEEN := 16000.0
## Larger or higher ones than this, in square metres and metres, have a flat roof.
const HOUSE_AREA := 350.0
const HOUSE_HEIGHT := 12.0
## Most houses by this coast are white.
const HOUSE_WALLS: Array[Color] = [Color("#b9b9b4"), Color("#b9b9b4"), Color("#b0b1ad"), Color("#aca48c"), Color("#8d9497"), Color("#593431"), Color("#737774")]
const BLOCK_WALLS: Array[Color] = [Color("#9a9b98"), Color("#848685"), Color("#aaaaa5"), Color("#756a62"), Color("#6b7075")]

## Metres between the lines of the grid in which holds() looks buildings up.
const LOOK_UP := 128.0

## How many stand on the map.
var count := 0

## The buildings that reach into each square of that grid, each as its box: from the world to a cube of 1 m around the origin.
var _boxes: Dictionary[Vector2i, Array] = {}


## Stands the buildings on the ground, except on the airbase, which has its own, and where Hold the Line needs the ground. Call once, after Terrain.generate().
func raise(terrain: Terrain, buildings: PackedFloat32Array) -> void:
	var chunks := {}
	for i in range(0, buildings.size(), STRIDE):
		var x := buildings[i]
		var z := buildings[i + 1]
		if Forest.is_open(x, z):
			continue
		var length := buildings[i + 3]
		var width := buildings[i + 4]
		var height := buildings[i + 5]
		var flat := length * width > HOUSE_AREA or height > HOUSE_HEIGHT
		var key := Vector3i(int(flat), floori(x / CHUNK), floori(z / CHUNK))
		if not chunks.has(key):
			chunks[key] = PackedFloat32Array()
		var walls := BLOCK_WALLS if flat else HOUSE_WALLS
		var colour := walls[hash(Vector2(x, z)) % walls.size()].srgb_to_linear()
		var along := Vector2.from_angle(buildings[i + 2]) # anticlockwise seen from above, and z points south
		chunks[key].append_array(PackedFloat32Array([
			along.x * length, 0.0, along.y * width, x,
			0.0, height, 0.0, terrain.height_at(x, z),
			-along.y * length, 0.0, along.x * width, z,
			colour.r, colour.g, colour.b, 1.0]))
		count += 1
		_remember(Transform3D(Basis(Vector3(along.x, 0.0, along.y) * length, Vector3.UP * height, Vector3(-along.y, 0.0, along.x) * width),
				Vector3(x, terrain.height_at(x, z) + height * 0.5, z)))
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var meshes: Array[ArrayMesh] = [_building(0.62), _building(1.0)]
	for key: Vector3i in chunks:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = meshes[key.x]
		many.instance_count = chunks[key].size() / 16
		many.buffer = chunks[key]
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = material
		node.visibility_range_end = SEEN
		add_child(node)


## True if this point of the map is inside a building, whose roof counts as flat.
func holds(point: Vector3) -> bool:
	for box: Transform3D in _boxes.get(Vector2i(floori(point.x / LOOK_UP), floori(point.z / LOOK_UP)), []):
		var local := (box * point).abs()
		if maxf(local.x, maxf(local.y, local.z)) < 0.5:
			return true
	return false


func _remember(box: Transform3D) -> void:
	var around := box * AABB(Vector3.ONE * -0.5, Vector3.ONE)
	for column in range(floori(around.position.x / LOOK_UP), floori(around.end.x / LOOK_UP) + 1):
		for row in range(floori(around.position.z / LOOK_UP), floori(around.end.z / LOOK_UP) + 1):
			_boxes.get_or_add(Vector2i(column, row), []).append(box.affine_inverse())


## A building 1 m long (x), wide and high whose walls reach up to eaves, with the ridge of its roof along x. The walls go down into the
## ground, for slopes. UV.x is 1 on the roof.
func _building(eaves: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := -0.6
	for side: float in [-0.5, 0.5]:
		_face(surface, [Vector3(-0.5, low, side), Vector3(0.5, low, side), Vector3(0.5, eaves, side), Vector3(-0.5, eaves, side)], 0.0)
		_face(surface, [Vector3(side, low, -0.5), Vector3(side, low, 0.5), Vector3(side, eaves, 0.5), Vector3(side, eaves, -0.5)], 0.0)
		_face(surface, [Vector3(-0.5, eaves, side), Vector3(0.5, eaves, side), Vector3(0.5, 1.0, 0.0), Vector3(-0.5, 1.0, 0.0)], 1.0)
		if eaves < 1.0:
			_face(surface, [Vector3(side, eaves, -0.5), Vector3(side, eaves, 0.5), Vector3(side, 1.0, 0.0)], 0.0)
	return surface.commit()


## A flat face, wound so that its front is outside.
func _face(surface: SurfaceTool, corners: Array[Vector3], roof: float) -> void:
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	var middle := (corners[0] + corners[2]) * 0.5
	if normal.dot(middle - Vector3(0.0, 0.2, 0.0)) < 0.0:
		normal = -normal
	else:
		corners.reverse() # Godot's front faces run clockwise
	for i in range(1, corners.size() - 1):
		for corner: Vector3 in [corners[0], corners[i], corners[i + 1]]:
			surface.set_normal(normal)
			surface.set_uv(Vector2(roof, 0.0))
			surface.add_vertex(corner)
