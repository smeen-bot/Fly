class_name Forest
extends Node3D
## The woods: spruce and pine in the valleys, birch towards the treeline. Every tree is a flat picture of itself that faces
## the camera (TreePicture). They are scenery: nothing collides with them or is hidden by them.
## tools/models/trees.gd makes the trees.

const MODELS := "res://assets/models/trees/"
enum { SPRUCE, SLIM_SPRUCE, PINE, BIRCH }
const KINDS: Array[String] = ["spruce", "spruce_slim", "pine", "birch"]
## No tree stands higher than this, and none below SHORE.
const TREELINE := 600.0
const SHORE := 6.0
## The tallest tree there is, in metres.
const TALLEST := 21.0
## Trees tried in each cell of the terrain. Those that the wood is too thin for are left out.
## More of them would be slow: woods cover a third of the land, and every tree has a shadow.
const TRIED := 90
## They are drawn in squares this wide, a multiple of the terrain's cell.
const CHUNK := 2048.0

## How many trees stand on the map.
var count := 0

## The transforms of the trees in a chunk, as MultiMesh.buffer wants them, by Vector3i(kind, column, row).
var _trees := {}


## Covers the terrain with trees, the same ones every time. Call once, after Terrain.generate().
func plant(terrain: Terrain) -> void:
	var rows: Array[Dictionary] = []
	rows.resize(Terrain.CELLS)
	var task := WorkerThreadPool.add_group_task(func(row: int) -> void: rows[row] = _plant_row(terrain, row), Terrain.CELLS)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for row in rows:
		for key: Vector3i in row:
			if not _trees.has(key):
				_trees[key] = PackedFloat32Array()
			_trees[key].append_array(row[key])
			count += row[key].size() / 12
	_show_pictures(1500.0)


## True on the airbase and where the enemy column drives in Hold the Line.
static func is_open(x: float, z: float) -> bool:
	return Airbase.on_site(x, z) or CoastRoad.is_near(Vector2(x, z))


## The trees of one row of the terrain's cells. Runs on several threads at once.
func _plant_row(terrain: Terrain, row: int) -> Dictionary:
	var planted := {}
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(Terrain.SEED, row))
	var size := Terrain.CELL_SIZE
	var north := row * size - Terrain.HALF_SIZE
	for column in Terrain.CELLS:
		var west := column * size - Terrain.HALF_SIZE
		var heights := Vector4(terrain.height_at(west, north), terrain.height_at(west + size, north),
				terrain.height_at(west, north + size), terrain.height_at(west + size, north + size))
		if maxf(maxf(heights.x, heights.y), maxf(heights.z, heights.w)) < SHORE \
				or minf(minf(heights.x, heights.y), minf(heights.z, heights.w)) > TREELINE:
			continue
		var slope := Vector2(heights.y + heights.w - heights.x - heights.z, heights.z + heights.w - heights.x - heights.y).length() / (2.0 * size)
		var steep := smoothstep(0.95, 0.55, slope)
		var middle := Vector2(west + size * 0.5, north + size * 0.5)
		var careful := Airbase.on_site(middle.x, middle.y, size) or CoastRoad.is_near(middle, size)
		for i in TRIED:
			var u := random.randf()
			var v := random.randf()
			var x := west + u * size
			var z := north + v * size
			var wood := terrain.wood_at(x, z)
			if random.randf() > wood * steep:
				continue
			var y := terrain.height_at(x, z)
			if y < SHORE or random.randf() < smoothstep(TREELINE - 90.0, TREELINE, y) or careful and is_open(x, z):
				continue
			var key := Vector3i(_kind(random.randf(), y, wood), floori(x / CHUNK), floori(z / CHUNK))
			var grown := random.randf_range(0.6, 1.15) * lerpf(1.0, 0.7, smoothstep(120.0, TREELINE, y)) # stunted higher up
			var turned := Vector2.from_angle(random.randf() * TAU) * grown
			if not planted.has(key):
				planted[key] = PackedFloat32Array()
			planted[key].append_array(PackedFloat32Array([turned.x, 0.0, turned.y, x, 0.0, grown, 0.0, y, -turned.y, 0.0, turned.x, z]))
	return planted


## Which kind grows at a height, deep in a wood (1) or at its edge (0). chance is random, from 0 to 1.
static func _kind(chance: float, height: float, wood: float) -> int:
	var birch := lerpf(lerpf(0.3, 0.04, wood), 0.85, smoothstep(250.0, 550.0, height))
	if chance < birch:
		return BIRCH
	chance = (chance - birch) / (1.0 - birch)
	var pine := lerpf(0.5, 0.2, wood)
	return PINE if chance < pine else SPRUCE if chance < lerpf(pine, 1.0, 0.55) else SLIM_SPRUCE


## Beyond shadows_reach, the sun's directional_shadow_max_distance, trees shade themselves.
func _show_pictures(shadows_reach: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	var looks: Array[ShaderMaterial] = []
	var shadows: Array[ShaderMaterial] = []
	for kind in KINDS:
		var picture: TreePicture = load(MODELS + kind + "_picture.res")
		looks.append(_picture_material(picture, preload("res://src/world/trees/tree_far.gdshader")))
		looks[-1].set_shader_parameter("surface_tex", picture.surface)
		looks[-1].set_shader_parameter("shadow_map_range", shadows_reach)
		shadows.append(_picture_material(picture, preload("res://src/world/trees/tree_shadow.gdshader")))
	for chunk: Vector3i in _trees:
		var trees := MultiMesh.new()
		trees.transform_format = MultiMesh.TRANSFORM_3D
		trees.mesh = quad
		trees.instance_count = _trees[chunk].size() / 12
		trees.buffer = _trees[chunk]
		var box := AABB(Vector3(chunk.y * CHUNK, 0.0, chunk.z * CHUNK), Vector3(CHUNK, TREELINE + TALLEST, CHUNK)).grow(TALLEST)
		_show(trees, box, looks[chunk.x], GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_show(trees, box, shadows[chunk.x], GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


func _picture_material(picture: TreePicture, shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("albedo_alpha_tex", picture.albedo)
	material.set_shader_parameter("normal_depth_tex", picture.normal_depth)
	material.set_shader_parameter("bounding_center", picture.center)
	material.set_shader_parameter("bounding_radius", picture.radius)
	return material


func _show(trees: MultiMesh, box: AABB, look: ShaderMaterial, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = trees
	node.custom_aabb = box
	node.material_override = look
	node.cast_shadow = shadow
	add_child(node)
