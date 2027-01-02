class_name GroundCover
extends Node3D
## Grass, heather and boulders on the land around the camera. Scenery, like the trees: nothing hits them.
## Squares of them follow the camera, and the shaders work out what stands at each place from the ground's height and colour, so it is the same
## at every visit and costs the processor almost nothing. All of it is hidden once the camera is higher above the ground than it can be seen from.

const TUFT := preload("res://src/world/tuft.gdshader")
const BOULDER := preload("res://src/world/boulder.gdshader")
## Each goes into 1,536 m a whole number of times.
const GRASS_SPACING := 0.75
const HEATHER_SPACING := 4.0
const BOULDER_SPACING := 16.0

var _layers: Array[Layer] = []
var _terrain: Terrain


## One kind of thing: a grid of squares around the camera, each of them square metres wide.
class Layer:
	var nodes: Array[MultiMeshInstance3D] = []
	var across: int
	var square: float
	var seen: float


	## Where the square in this column and row of the grid belongs to be around a point: the nearest of the places it repeats at.
	func place(column: int, row: int, around: Vector3) -> Vector3:
		var wide := across * square
		return Vector3(column * square + roundf((around.x - (column + 0.5) * square) / wide) * wide, 0.0,
				row * square + roundf((around.z - (row + 0.5) * square) / wide) * wide)


func _init() -> void:
	process_priority = 100 # after the camera has moved
	process_mode = PROCESS_MODE_ALWAYS
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF


## Puts it on the land that ground draws, off these strips. Call once, after Terrain3D has the maps.
func scatter(terrain: Terrain, ground: Terrain3D, strips: Array[Airbase.Strip]) -> void:
	_terrain = terrain
	var tufts := load(Terrain.TEXTURES % "tufts")
	_add_layer(_cards(3), _look(TUFT, {tufts = tufts, size = Vector2(1.0, 0.42)}), GRASS_SPACING, 24.0, 6)
	_add_layer(_cards(3), _look(TUFT, {tufts = tufts, size = Vector2(1.9, 0.85), heather = true}), HEATHER_SPACING, 96.0, 6)
	_add_layer(_boulder(), _look(BOULDER, {colours = load(Terrain.TEXTURES % "colours"), reliefs = load(Terrain.TEXTURES % "reliefs")}), BOULDER_SPACING, 128.0, 8)
	_layers[-1].nodes.map(func(node: MultiMeshInstance3D) -> void: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	var corners := PackedVector4Array()
	var sizes := PackedVector2Array()
	for strip in strips:
		for piece in strip.paved:
			var corner := strip.frame() * Vector3(piece.position.x, 0.0, piece.position.y)
			var side := strip.frame().basis.x
			corners.append(Vector4(corner.x, corner.z, side.x, side.z))
			sizes.append(piece.size)
	for layer in _layers:
		var look: RID = layer.nodes[0].material_override.get_rid()
		for setting: Array in [["_vertex_spacing", ground.vertex_spacing], ["_vertex_density", 1.0 / ground.vertex_spacing], ["_region_size", float(ground.region_size)],
				["_region_texel_size", 1.0 / ground.region_size], ["_region_map", ground.data.get_region_map()], ["_height_maps", ground.data.get_height_maps_rid()],
				["_color_maps", ground.data.get_color_maps_rid()], ["paved", corners], ["paved_size", sizes], ["paved_count", corners.size()]]:
			RenderingServer.material_set_param(look, setting[0], setting[1])


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var above := eye.y - _terrain.height_at(eye.x, eye.z)
	for layer in _layers:
		var shown := above < layer.seen
		for i in layer.nodes.size():
			layer.nodes[i].visible = shown
			if shown:
				layer.nodes[i].position = layer.place(i % layer.across, i / layer.across, eye)


func _look(shader: Shader, settings: Dictionary) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = shader
	for setting: String in settings:
		look.set_shader_parameter(setting, settings[setting])
	return look


func _add_layer(mesh: Mesh, look: ShaderMaterial, spacing: float, square: float, across: int) -> void:
	var layer := Layer.new()
	layer.across = across
	layer.square = square
	layer.seen = square * (across - 1) * 0.5
	look.set_shader_parameter("spacing", spacing)
	look.set_shader_parameter("seen", layer.seen)
	var cells := MultiMesh.new()
	cells.transform_format = MultiMesh.TRANSFORM_3D
	cells.mesh = mesh
	var along := roundi(square / spacing)
	cells.instance_count = along * along
	for i in cells.instance_count:
		cells.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(i % along, 0.0, i / along) * spacing))
	for i in across * across:
		var node := MultiMeshInstance3D.new()
		node.multimesh = cells
		node.material_override = look
		node.custom_aabb = AABB(Vector3(0.0, -5.0, 0.0), Vector3(square, _terrain.peak + 10.0, square)).grow(3.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		layer.nodes.append(node)
	_layers.append(layer)


## Upright cards through one middle, a metre wide and high.
static func _cards(count: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var side := Vector3.RIGHT.rotated(Vector3.UP, PI * i / count) * 0.5
		for corner: Vector2 in [Vector2(-1, 0), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(1, 0)]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(corner.x * 0.5 + 0.5, 1.0 - corner.y))
			tool.add_vertex(side * corner.x + Vector3.UP * corner.y)
	tool.index()
	return tool.commit()


## A ball with flat faces cut off it, whose edges stay a little round.
static func _boulder() -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 11
	ball.rings = 6
	var parts := ball.get_mesh_arrays()
	var points: PackedVector3Array = parts[Mesh.ARRAY_VERTEX]
	var random := RandomNumberGenerator.new()
	random.seed = Terrain.SEED
	var cuts: Array[Plane] = []
	for i in 11:
		cuts.append(Plane(Vector3(random.randfn(), random.randfn(), random.randfn()).normalized(), random.randf_range(0.26, 0.4)))
	for i in points.size():
		for cut in cuts:
			points[i] -= cut.normal * maxf(cut.distance_to(points[i]), 0.0) * 0.92
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in parts[Mesh.ARRAY_INDEX]:
		tool.add_vertex(points[i])
	tool.index()
	tool.generate_normals()
	return tool.commit()
