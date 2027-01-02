class_name City
extends Node3D
## The buildings of a real place, as houses with pitched roofs and flat-roofed blocks on their real outlines. The mesh has
## what shows against the sky: eaves, chimneys, parapets and fans. Windows, doors and boards are drawn by city.gdshader.
## Aircraft with contact points crash into them; nothing else does.

const LOOK := preload("res://src/world/city.tres")
## Numbers for each building in RealLand.buildings.
const STRIDE := 6
## Drawn in squares this wide, up to this far away.
const CHUNK := 2048.0
const SEEN := 16000.0
## Larger or higher ones than this, in square metres and metres, have a flat roof.
const HOUSE_AREA := 350.0
const HOUSE_HEIGHT := 12.0
## Smaller houses than this are garages and sheds, and larger red ones than the next are barns, in square metres.
const SHED_AREA := 45.0
const BARN_AREA := 110.0
## Wide and low blocks are halls of steel.
const HALL_AREA := 900.0
const HALL_HEIGHT := 10.0
## Most houses by this coast are white.
const HOUSE_WALLS: Array[Color] = [Color("#b9b9b4"), Color("#b9b9b4"), Color("#b0b1ad"), Color("#aca48c"), Color("#8d9497"), Color("#593431"), Color("#737774")]
const RED := 5
const BLOCK_WALLS: Array[Color] = [Color("#9a9b98"), Color("#848685"), Color("#aaaaa5"), Color("#756a62"), Color("#6b7075")]

## What a building is, which city.gdshader draws, and the parts of its mesh. The shader has the same numbers.
enum { HOUSE, BARN, BLOCK, HALL }
enum { WALL, ROOF, ROOF_EDGE, FLAT_ROOF, CHIMNEY, FAN, PARAPET }
## The share of a house's height that its walls reach up to.
const EAVES := 0.62
## The finer parts of a building are left out from about 800 m away for every metre of this.
const COARSE := 1.6

## Metres between the lines of the grid in which holds() looks buildings up.
const LOOK_UP := 128.0

## How many stand on the map.
var count := 0

## The buildings that reach into each square of that grid, each as its box: from the world to a cube of 1 m around the origin.
var _boxes: Dictionary[Vector2i, Array] = {}


## Stands the buildings on the ground, except on the airbase, which has its own, and where Hold the Line needs the ground. Call once, after Terrain.generate().
## In the country nothing has a flat roof: what is large there is a barn.
func raise(terrain: Terrain, buildings: PackedFloat32Array, country := false) -> void:
	var chunks := {}
	for i in range(0, buildings.size(), STRIDE):
		var x := buildings[i]
		var z := buildings[i + 1]
		if Forest.is_open(x, z):
			continue
		var length := buildings[i + 3]
		var width := buildings[i + 4]
		var height := buildings[i + 5]
		var area := length * width
		var flat := not country and (area > HOUSE_AREA or height > HOUSE_HEIGHT)
		var key := Vector3i(int(flat), floori(x / CHUNK), floori(z / CHUNK))
		if not chunks.has(key):
			chunks[key] = PackedFloat32Array()
		var walls := BLOCK_WALLS if flat else HOUSE_WALLS
		var luck := hash(Vector2(x, z))
		var chosen := luck % walls.size()
		if country and area > HOUSE_AREA:
			chosen = RED
		var colour := walls[chosen].srgb_to_linear()
		var kind := HOUSE
		if flat:
			kind = HALL if area > HALL_AREA and height < HALL_HEIGHT else BLOCK
		elif area < SHED_AREA or chosen == RED and area > BARN_AREA:
			kind = BARN
		var along := Vector2.from_angle(buildings[i + 2]) # anticlockwise seen from above, and z points south
		chunks[key].append_array(PackedFloat32Array([
			along.x * length, 0.0, along.y * width, x,
			0.0, height, 0.0, terrain.height_at(x, z),
			-along.y * length, 0.0, along.x * width, z,
			colour.r, colour.g, colour.b, kind + (luck / 7 % 90) / 100.0]))
		count += 1
		_remember(Transform3D(Basis(Vector3(along.x, 0.0, along.y) * length, Vector3.UP * height, Vector3(-along.y, 0.0, along.x) * width),
				Vector3(x, terrain.height_at(x, z) + height * 0.5, z)))
	var meshes: Array[ArrayMesh] = [_house(), _block()]
	for key: Vector3i in chunks:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = meshes[key.x]
		many.instance_count = chunks[key].size() / 16
		many.buffer = chunks[key]
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = LOOK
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


# --- The meshes: 1 m long (x), wide and high, which each building draws out to its size. CUSTOM0 is how far a corner lies from there in real
# metres, whatever the size, and CUSTOM0.w the part it belongs to. ---

## Walls, a roof with eaves 0.45 m out and 0.22 m thick, and a chimney. city.gdshader puts the roof at its slope.
func _house() -> ArrayMesh:
	var parts := Parts.new()
	_walls(parts, EAVES)
	for side: float in [-0.5, 0.5]:
		parts.face([Vector3(side, EAVES, -0.5), Vector3(side, EAVES, 0.5), Vector3(side, 1.0, 0.0)], [], Vector3(signf(side), 0, 0), WALL)
	for side: float in [-1.0, 1.0]:
		var out := 0.45 * side
		var ridge := Vector3(0.5, 1.0, 0.0)
		var eave := Vector3(0.5, EAVES, 0.5 * side)
		var left := Vector3(-1, 1, 1)
		for top: float in [0.22, 0.0]: # the tiles, and the boards under them
			parts.face([ridge * left, ridge, eave, eave * left], [Vector3(-0.35, top, 0), Vector3(0.35, top, 0), Vector3(0.35, top, out), Vector3(-0.35, top, out)],
					Vector3(0, 1.0 if top > 0.0 else -1.0, side * 0.001), ROOF if top > 0.0 else ROOF_EDGE, top > 0.0)
		parts.face([eave * left, eave, eave, eave * left], [Vector3(-0.35, 0, out), Vector3(0.35, 0, out), Vector3(0.35, 0.22, out), Vector3(-0.35, 0.22, out)],
				Vector3(0, 0, side), ROOF_EDGE, false)
		for end: float in [-1.0, 1.0]:
			var turned := Vector3(end, 1, 1)
			parts.face([ridge * turned, eave * turned, eave * turned, ridge * turned], [Vector3(0.35 * end, 0, 0), Vector3(0.35 * end, 0, out), Vector3(0.35 * end, 0.22, out), Vector3(0.35 * end, 0.22, 0)],
					Vector3(end, 0, 0), ROOF_EDGE, false)
	_box(parts, Vector3(0.22, 1.0, 0.0), Vector3(-0.4, -1.0, -0.4), Vector3(0.4, 0.95, 0.4), CHIMNEY)
	return parts.mesh()


## Walls that end in a parapet, a roof behind it, and two fans and a stair's head on the roof.
func _block() -> ArrayMesh:
	var parts := Parts.new()
	_walls(parts, 1.0)
	parts.face([Vector3(-0.5, 1, -0.5), Vector3(0.5, 1, -0.5), Vector3(0.5, 1, 0.5), Vector3(-0.5, 1, 0.5)],
			[Vector3(0, -0.5, 0), Vector3(0, -0.5, 0), Vector3(0, -0.5, 0), Vector3(0, -0.5, 0)], Vector3.UP, FLAT_ROOF)
	var turn := [Vector3(-0.5, 1, -0.5), Vector3(0.5, 1, -0.5), Vector3(0.5, 1, 0.5), Vector3(-0.5, 1, 0.5)]
	for i in 4:
		var a: Vector3 = turn[i]
		var b: Vector3 = turn[(i + 1) % 4]
		var inner := func(corner: Vector3, low: float) -> Vector3: return Vector3(-signf(corner.x) * 0.3, low, -signf(corner.z) * 0.3)
		parts.face([a, b, b, a], [Vector3.ZERO, Vector3.ZERO, inner.call(b, 0.0), inner.call(a, 0.0)], Vector3.UP, PARAPET, false)
		parts.face([a, b, b, a], [inner.call(a, 0.0), inner.call(b, 0.0), inner.call(b, -0.5), inner.call(a, -0.5)], -((a + b) * Vector3(1, 0, 1)).normalized(), PARAPET, false)
	_box(parts, Vector3(-0.22, 1.0, 0.1), Vector3(-1.3, -0.5, -0.9), Vector3(1.3, 0.9, 0.9), FAN)
	_box(parts, Vector3(0.1, 1.0, -0.2), Vector3(-0.8, -0.5, -0.8), Vector3(0.8, 0.6, 0.8), FAN)
	_box(parts, Vector3(0.28, 1.0, 0.15), Vector3(-1.5, -0.5, -2.2), Vector3(1.5, 2.1, 2.2), FAN)
	return parts.mesh()


## They go down into the ground, for slopes.
func _walls(parts: Parts, high: float) -> void:
	for side: float in [-0.5, 0.5]:
		parts.face([Vector3(-0.5, -0.6, side), Vector3(0.5, -0.6, side), Vector3(0.5, high, side), Vector3(-0.5, high, side)], [], Vector3(0, 0, signf(side)), WALL)
		parts.face([Vector3(side, -0.6, -0.5), Vector3(side, -0.6, 0.5), Vector3(side, high, 0.5), Vector3(side, high, -0.5)], [], Vector3(signf(side), 0, 0), WALL)


## A box between two corners in metres from a place on the building, without a floor.
func _box(parts: Parts, at: Vector3, low: Vector3, high: Vector3, part: int) -> void:
	for axis in 3:
		for side in 2:
			if axis == 1 and side == 0:
				continue
			var corners: Array[Vector3] = []
			for turn: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var corner := low
				corner[axis] = high[axis] if side == 1 else low[axis]
				corner[(axis + 1) % 3] = high[(axis + 1) % 3] if turn.x == 1 else low[(axis + 1) % 3]
				corner[(axis + 2) % 3] = high[(axis + 2) % 3] if turn.y == 1 else low[(axis + 2) % 3]
				corners.append(corner)
			var out := Vector3.ZERO
			out[axis] = 1.0 if side == 1 else -1.0
			parts.face([at, at, at, at], corners, out, part, false)


## The faces of a mesh so far.
class Parts:
	var _points := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _offsets := PackedFloat32Array()
	var _all := PackedInt32Array()
	## What is still drawn far away.
	var _main := PackedInt32Array()

	## Adds a flat face. offsets, in metres, may be empty.
	func face(corners: Array[Vector3], offsets: Array[Vector3], out: Vector3, part: int, main := true) -> void:
		var first := _points.size()
		for i in corners.size():
			var offset := offsets[i] if not offsets.is_empty() else Vector3.ZERO
			_points.append(corners[i])
			_normals.append(out.normalized())
			_offsets.append_array([offset.x, offset.y, offset.z, part])
		# As on a building of 10 m, to tell which way round the corners run. Godot's front faces run clockwise.
		var real := func(i: int) -> Vector3: return _points[first + i] * 10.0 + Vector3(_offsets[(first + i) * 4], _offsets[(first + i) * 4 + 1], _offsets[(first + i) * 4 + 2])
		var clockwise: bool = (real.call(1) - real.call(0)).cross(real.call(2) - real.call(0)).dot(out) < 0.0
		for i in range(1, corners.size() - 1):
			var triangle := [first, first + i, first + i + 1] if clockwise else [first, first + i + 1, first + i]
			_all.append_array(triangle)
			if main:
				_main.append_array(triangle)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_CUSTOM0] = _offsets
		arrays[Mesh.ARRAY_INDEX] = _all
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {COARSE: _main}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return made
