class_name Forest
extends Node3D
## The woods: spruce and pine in the valleys, birch towards the treeline. Trees near the camera are meshes; further off
## each is a flat picture of itself (TreePicture). They are scenery: nothing collides with them or is hidden by them.
## tools/models/trees.gd makes the trees.

const MODELS := "res://assets/models/trees/"
enum { SPRUCE, SLIM_SPRUCE, PINE, BIRCH }
const KINDS: Array[String] = ["spruce", "spruce_slim", "pine", "birch"]
## No tree stands higher than this, and none below SHORE.
const TREELINE := 260.0
const SHORE := 6.0
## The tallest tree there is, in metres.
const TALLEST := 21.0
## Trees tried in each cell of the terrain. Those that the wood is too thin for are left out.
const TRIED := 170
## Share of them that stands outside the woods too.
const STRAY := 0.012
## Metres between which a mesh turns into its picture. The two look alike, so further out only costs frames.
const FADE := Vector2(200.0, 260.0)
## The same for its shadow, which is nearer because mesh shadows are slow to draw.
const SHADOW_FADE := Vector2(40.0, 60.0)
## Pictures are drawn in squares this wide, meshes in the PATCH squares around the camera. PATCH must not be less than
## SHADOW_FADE.y, and CHUNK is a multiple of the terrain's cell, which is a multiple of PATCH.
const CHUNK := 2048.0
const PATCH := 64.0
## Where vehicles stand and drive (src/game/ground_targets.tscn and HoldTheLine.ROUTE): from, to, and how far around it
## nothing grows, in metres.
const OPEN: Array[Array] = [
	[Vector2(450, -5400), Vector2(450, -5400), 200.0],
	[Vector2(2950, 80), Vector2(2950, 80), 180.0],
	[Vector2(9095, -3400), Vector2(9095, -3400), 180.0],
	[Vector2(6650, -3000), Vector2(7680, -3200), 150.0],
	[Vector2(7680, -3200), Vector2(8320, -3328), 150.0],
	[Vector2(8320, -3328), Vector2(9900, -3328), 170.0],
]

## How many trees stand on the map.
var count := 0

var _meshes: Array[Mesh] = []
## The transforms of the trees in a patch, as MultiMesh.buffer wants them, by Vector3i(kind, column, row).
var _trees := {}
## The meshes now shown, by the same key.
var _near := {}
## Hidden nodes for the next meshes. All are made at the start and keep their MultiMesh, as giving a node a new
## one is slow.
var _spare: Array[MultiMeshInstance3D] = []
## The patches that have meshes, counted from the one the camera is over.
var _around: Array[Vector2i] = []
var _patch := Vector2i.MAX
var _materials: Array[ShaderMaterial] = []


## Covers the terrain with trees, the same ones for the same world_seed. Call once, after Terrain.generate().
func plant(terrain: Terrain) -> void:
	var woods := FastNoiseLite.new()
	woods.seed = terrain.world_seed + 4
	woods.frequency = 0.0006
	woods.fractal_octaves = 3
	var rows: Array[Dictionary] = []
	rows.resize(Terrain.CELLS)
	var task := WorkerThreadPool.add_group_task(func(row: int) -> void: rows[row] = _plant_row(terrain, woods, row), Terrain.CELLS)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for row in rows:
		_trees.merge(row)
	for patch: PackedFloat32Array in _trees.values():
		count += patch.size() / 12
	_show_pictures()
	var reach := ceili(FADE.y / PATCH)
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			if Vector2(maxi(absi(x) - 1, 0), maxi(absi(z) - 1, 0)).length() * PATCH <= FADE.y:
				_around.append(Vector2i(x, z))
	for i in _around.size() * KINDS.size():
		_spare.append(_show(_multimesh(_meshes[0], PackedFloat32Array()), AABB()))
		_spare[-1].visible = false


## True where vehicles need a view, or the airbase is.
static func is_open(x: float, z: float) -> bool:
	return Airbase.on_site(x, z) or OPEN.any(func(strip: Array) -> bool: return _in_strip(strip, Vector2(x, z), 0.0))


static func _in_strip(strip: Array, at: Vector2, margin: float) -> bool:
	return at.distance_to(Geometry2D.get_closest_point_to_segment(at, strip[0], strip[1])) < strip[2] + margin


## The trees of one row of the terrain's cells. Runs on several threads at once.
func _plant_row(terrain: Terrain, woods: FastNoiseLite, row: int) -> Dictionary:
	var planted := {}
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(terrain.world_seed, row))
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
		var thick := Vector4(woods.get_noise_2d(west, north), woods.get_noise_2d(west + size, north),
				woods.get_noise_2d(west, north + size), woods.get_noise_2d(west + size, north + size))
		var middle := Vector2(west + size * 0.5, north + size * 0.5)
		var careful := Airbase.on_site(west, north) or Airbase.on_site(west + size, north) or Airbase.on_site(west, north + size) \
				or Airbase.on_site(west + size, north + size) or OPEN.any(func(strip: Array) -> bool: return _in_strip(strip, middle, size))
		for i in TRIED:
			var u := random.randf()
			var v := random.randf()
			var wood := smoothstep(0.02, 0.24, lerpf(lerpf(thick.x, thick.y, u), lerpf(thick.z, thick.w, u), v))
			if random.randf() > maxf(wood, STRAY) * steep:
				continue
			var x := west + u * size
			var z := north + v * size
			var y := terrain.height_at(x, z)
			if y < SHORE or random.randf() < smoothstep(TREELINE - 90.0, TREELINE, y) or careful and is_open(x, z):
				continue
			var key := Vector3i(_kind(random.randf(), y, wood), floori(x / PATCH), floori(z / PATCH))
			var grown := random.randf_range(0.6, 1.15) * lerpf(1.0, 0.7, smoothstep(120.0, TREELINE, y)) # stunted higher up
			var turned := Vector2.from_angle(random.randf() * TAU) * grown
			if not planted.has(key):
				planted[key] = PackedFloat32Array()
			planted[key].append_array(PackedFloat32Array([turned.x, 0.0, turned.y, x, 0.0, grown, 0.0, y, -turned.y, 0.0, turned.x, z]))
	return planted


## Which kind grows at a height, deep in a wood (1) or at its edge (0). chance is random, from 0 to 1.
static func _kind(chance: float, height: float, wood: float) -> int:
	var birch := lerpf(lerpf(0.3, 0.04, wood), 0.85, smoothstep(110.0, 240.0, height))
	if chance < birch:
		return BIRCH
	chance = (chance - birch) / (1.0 - birch)
	var pine := lerpf(0.5, 0.2, wood)
	return PINE if chance < pine else SPRUCE if chance < lerpf(pine, 1.0, 0.55) else SLIM_SPRUCE


## Draws every tree as a picture. Those near the camera hide themselves, in the shader.
func _show_pictures() -> void:
	var chunks := {}
	var patches := int(CHUNK / PATCH)
	for key: Vector3i in _trees:
		var chunk := Vector3i(key.x, floori(float(key.y) / patches), floori(float(key.z) / patches))
		if not chunks.has(chunk):
			chunks[chunk] = PackedFloat32Array()
		chunks[chunk].append_array(_trees[key])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	var looks: Array[ShaderMaterial] = []
	var shadows: Array[ShaderMaterial] = []
	for kind in KINDS:
		var picture: TreePicture = load(MODELS + kind + "_picture.res")
		var mesh: Mesh = load(MODELS + kind + ".res")
		_meshes.append(mesh)
		looks.append(_picture_material(picture, preload("res://src/world/trees/tree_far.gdshader")))
		shadows.append(_picture_material(picture, preload("res://src/world/trees/tree_shadow.gdshader")))
		looks[-1].set_shader_parameter("surface_tex", picture.surface)
		for surface in mesh.get_surface_count():
			_materials.append(mesh.surface_get_material(surface))
	_materials.append_array(looks)
	_materials.append_array(shadows)
	for material in _materials:
		material.set_shader_parameter("fade", SHADOW_FADE if material in shadows else FADE)
		material.set_shader_parameter("shadow_fade", SHADOW_FADE) # only the meshes have it
	for chunk: Vector3i in chunks:
		var trees := _multimesh(quad, chunks[chunk])
		var box := AABB(Vector3(chunk.y * CHUNK, 0.0, chunk.z * CHUNK), Vector3(CHUNK, TREELINE + TALLEST, CHUNK)).grow(TALLEST)
		var seen := _show(trees, box)
		seen.material_override = looks[chunk.x]
		seen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shadow := _show(trees, box)
		shadow.material_override = shadows[chunk.x]
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _picture_material(picture: TreePicture, shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("albedo_alpha_tex", picture.albedo)
	material.set_shader_parameter("normal_depth_tex", picture.normal_depth)
	material.set_shader_parameter("bounding_center", picture.center)
	material.set_shader_parameter("bounding_radius", picture.radius)
	return material


func _multimesh(mesh: Mesh, places: PackedFloat32Array) -> MultiMesh:
	var trees := MultiMesh.new()
	trees.transform_format = MultiMesh.TRANSFORM_3D
	_fill(trees, mesh, places)
	return trees


func _fill(trees: MultiMesh, mesh: Mesh, places: PackedFloat32Array) -> void:
	trees.instance_count = 0 # or a new mesh would wait for the old places to be read back from the GPU
	trees.mesh = mesh
	trees.instance_count = places.size() / 12
	trees.buffer = places


func _show(trees: MultiMesh, box: AABB) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = trees
	node.custom_aabb = box
	add_child(node)
	return node


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var viewer := camera.get_global_transform_interpolated().origin
	for material in _materials:
		material.set_shader_parameter("viewer", viewer)
	var patch := Vector2i(floori(viewer.x / PATCH), floori(viewer.z / PATCH))
	if viewer.y > TREELINE + FADE.y:
		patch = Vector2i.MAX # too high for any mesh
	if patch != _patch:
		_patch = patch
		_show_near()


## Shows the meshes of the patches within FADE.y of the one the camera is over, and drops the others. Only that patch and
## the 8 around it cast shadows.
func _show_near() -> void:
	var wanted := {}
	if _patch != Vector2i.MAX:
		for offset in _around:
			for kind in KINDS.size():
				var key := Vector3i(kind, _patch.x + offset.x, _patch.y + offset.y)
				if _trees.has(key):
					wanted[key] = true
	for key: Vector3i in _near.keys():
		if not wanted.has(key):
			_near[key].visible = false
			_spare.append(_near[key])
			_near.erase(key)
	for key: Vector3i in wanted:
		if not _near.has(key):
			var node: MultiMeshInstance3D = _spare.pop_back()
			_fill(node.multimesh, _meshes[key.x], _trees[key])
			node.custom_aabb = AABB(Vector3(key.y * PATCH, 0.0, key.z * PATCH), Vector3(PATCH, TREELINE + TALLEST, PATCH)).grow(TALLEST * 0.3)
			node.visible = true
			_near[key] = node
		var beside := maxi(absi(key.y - _patch.x), absi(key.z - _patch.y)) <= 1
		_near[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if beside \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
