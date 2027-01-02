extends "res://tools/models/build.gd"
## Builds the airbase's buildings, the three ground targets that are buildings, and the clutter in assets/models/clutter.
## Run: Godot --headless --path . -s res://tools/models/build_airbase.gd   (add "-- NAME..." for only some of MAKERS)
## Every building's front faces -z, with the middle of its foot at the origin. All of it wears building.tres, one material for everything:
## _add() gives each face its metres across and down, its layer of surfaces.gdshaderinc, and how far its edges are, for the wear.

const LOOK := "res://src/world/building.tres"
const LAYERS: Array[String] = ["concrete", "cladding", "steel", "boards", "plaster", "tiles", "felt", "upright_boards", "glass", "lit"]
const PALE := Color("#85847d")
const GREENISH := Color("#575c50")
const DOOR := Color("#56614f")
const WHITE := Color("#c3c3bb")
const PANE := Color("#1b242a")
const LAMP := Color("#ffcf94")
const GALVANISED := Color("#8b9092")
const YELLOW := Color("#b98a1c")
const RED := Color("#682a23")
const DARK_STEEL := Color("#343a3f")
const RUBBER := Color("#1c1d1e")
## Blocks get their edges cut this wide, in metres, or this share of their thinnest side.
const BEVEL := 0.035
const BEVEL_SHARE := 0.14
## Further from an edge than any face is wide.
const NO_EDGE := 99.0

var MAKERS := {
	"shelter": _shelter.bind(false), "shelter_open": _shelter.bind(true), "maintenance_hangar": _maintenance_hangar,
	"control_tower": _control_tower, "squadron_building": _squadron_building, "fire_station": _fire_station, "fuel_depot": _fuel_depot,
	"radar_dome": _radar_dome, "floodlight_mast": _floodlight_mast, "blast_wall": _blast_wall, "windsock": _windsock,
	"warehouse": _warehouse, "fuel_tank": _fuel_tank, "ammunition": _ammunition,
	"clutter/container": _container, "clutter/barrier": _barrier, "clutter/fence": _fence, "clutter/fence_post": _fence_post,
	"clutter/power_cart": _power_cart, "clutter/drums": _drums, "clutter/crates": _crates, "clutter/extinguisher": _extinguisher,
	"clutter/car": _car, "clutter/van": _van, "clutter/lamp_post": _lamp_post, "clutter/cable_drum": _cable_drum,
	"clutter/skip": _skip, "clutter/flagpole": _flagpole, "clutter/taxi_sign": _taxi_sign, "clutter/runway_light": _runway_light,
	"clutter/cone": _cone, "clutter/truck_fuel": _truck.bind(true), "clutter/truck_cargo": _truck.bind(false),
	"clutter/snow_pole": _snow_pole, "clutter/guard_rail": _guard_rail, "clutter/power_pole": _power_pole, "clutter/wires": _wires,
	"clutter/bale": _bale, "clutter/mailboxes": _mailboxes, "clutter/road_sign": _road_sign, "clutter/tow_bar": _tow_bar,
	"clutter/work_stand": _work_stand, "clutter/chocks": _chocks,
}

## How worn the faces being added are, from 0 to 1.
var _age := 0.5
## Set while the faces being added go round an axis: where it is, with its basis' y along it, and the radius that metres are counted at.
var _axis := Transform3D.IDENTITY
var _radius := 0.0
## Edges of up to this much count as round, as the cosine between the faces.
var _round := 0.76


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "clutter"))
	var wanted := OS.get_cmdline_user_args()
	for title: String in MAKERS:
		if wanted.is_empty() or title.get_file() in wanted:
			_age = 0.5
			MAKERS[title].call()
			_save(title, {})
	quit()


# --- Faces with everything that the material needs ---

func _add(surface: String, faces: PackedVector3Array, colour := Color.WHITE) -> void:
	var into: Dictionary = _surfaces.get_or_add("all", {"points": PackedVector3Array(), "normals": PackedVector3Array(), "colours": PackedColorArray(),
			"tangents": PackedFloat32Array(), "uvs": PackedVector2Array(), "kinds": PackedVector2Array(), "rims": PackedFloat32Array()})
	var layer := LAYERS.find(surface)
	assert(layer >= 0, surface)
	var flat := PackedVector3Array()
	var around := {}
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		flat.append(normal)
		for k in 3:
			around.get_or_add(faces[i + k].snappedf(0.0001), []).append(normal)
	# Faces in one plane share their edges, and those round an axis only the upper and lower ones.
	var places := PackedVector2Array()
	var groups := {}
	var keys := []
	for f in flat.size():
		var facing := flat[f].normalized()
		var key: Variant = 0 if _radius > 0.0 else [facing.snappedf(0.05), snappedf(facing.dot(faces[f * 3]), 0.02)]
		keys.append(key)
		for k in 3:
			var at := _metres(faces[f * 3 + k], facing, (faces[f * 3] + faces[f * 3 + 1] + faces[f * 3 + 2]) / 3.0)
			places.append(at)
			groups[key] = (groups[key] as Rect2).expand(at) if groups.has(key) else Rect2(at, Vector2.ZERO)
	for f in flat.size():
		if flat[f].length() < 1e-9:
			continue
		var facing := flat[f].normalized()
		var span: Rect2 = groups[keys[f]]
		for k: int in [0, 2, 1]: # Godot's front faces run clockwise
			var corner := faces[f * 3 + k]
			var normal := Vector3.ZERO
			for other: Vector3 in around[corner.snappedf(0.0001)]:
				if other.normalized().dot(facing) > _round:
					normal += other
			normal = normal.normalized()
			var at := places[f * 3 + k]
			var across := _across(corner if _radius > 0.0 else Vector3.ZERO, facing)
			across = across.slide(normal).normalized()
			into.points.append(corner)
			into.normals.append(normal)
			into.colours.append(colour)
			into.tangents.append_array([across.x, across.y, across.z, 1.0])
			into.uvs.append(at)
			into.kinds.append(Vector2(layer, _age))
			into.rims.append_array([at.x - span.position.x, span.end.x - at.x, at.y - span.position.y, span.end.y - at.y] if _radius == 0.0 \
					else [NO_EDGE, NO_EDGE, at.y - span.position.y, span.end.y - at.y])


## The way to the right on a face, seen from in front of it.
func _across(point: Vector3, facing: Vector3) -> Vector3:
	if _radius > 0.0:
		return _axis.basis.y.cross(point - _axis.origin).normalized()
	return Vector3.RIGHT if absf(facing.y) > 0.75 else Vector3.UP.cross(facing).normalized()


## Metres across and down a face. middle is any point inside it, which keeps its corners on one side of the seam round an axis.
func _metres(point: Vector3, facing: Vector3, middle: Vector3) -> Vector2:
	if _radius > 0.0:
		var local := _axis.affine_inverse() * point
		var main := _axis.affine_inverse() * middle
		var turn := atan2(main.x, main.z)
		return Vector2((turn + wrapf(atan2(local.x, local.z) - turn, -PI, PI)) * _radius, -local.y)
	if absf(facing.y) > 0.75:
		return Vector2(point.x, point.z * signf(facing.y))
	return Vector2(point.dot(_across(point, facing)), -point.y)


## Adds something round, whose axis is upright through this point or as it is told.
func _add_round(surface: String, faces: PackedVector3Array, colour: Color, at: Vector3, radius: float, axis := Vector3.UP) -> void:
	_radius = radius
	_axis = Transform3D(Basis(Quaternion(Vector3.UP, axis)), at)
	_add(surface, faces, colour)
	_radius = 0.0


## A block with its edges cut, which catch the light as real ones do.
func _add_block(surface: String, low: Vector3, high: Vector3, colour := Color.WHITE, place := Transform3D.IDENTITY) -> void:
	var size := (high - low).abs()
	var cut := minf(minf(size.x, minf(size.y, size.z)) * BEVEL_SHARE, BEVEL)
	if cut < 0.006:
		_add(surface, place * _block(low, high), colour)
		return
	_round = 0.6
	_add(surface, place * _cut_block(low, high, cut), colour)
	_round = 0.76


func _cut_block(low: Vector3, high: Vector3, cut: float) -> PackedVector3Array:
	var middle := (low + high) * 0.5
	var half := (high - low).abs() * 0.5
	# The corner of the face along one axis that is nearest to a corner of the block.
	var point := func(axis: int, side: Vector3) -> Vector3:
		var inner := half - Vector3.ONE * cut
		inner[axis] = half[axis]
		return middle + inner * side
	var faces := PackedVector3Array()
	var polygon := func(corners: Array[Vector3]) -> void:
		var out := (corners[1] - corners[0]).cross(corners[2] - corners[0])
		if out.dot(corners[0] + corners[2] - middle * 2.0) < 0.0:
			corners.reverse()
		for i in range(1, corners.size() - 1):
			faces.append_array([corners[0], corners[i], corners[i + 1]])
	for axis in 3:
		var next := (axis + 1) % 3
		var last := (axis + 2) % 3
		for a: float in [-1.0, 1.0]:
			var ring: Array[Vector3] = []
			for turn: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var side := Vector3.ZERO
				side[axis] = a
				side[next] = turn.x
				side[last] = turn.y
				ring.append(point.call(axis, side))
			polygon.call(ring)
			for b: float in [-1.0, 1.0]: # the edge between this face and the next axis' one
				var first := Vector3.ZERO
				first[axis] = a
				first[next] = b
				first[last] = -1.0
				var second := first
				second[last] = 1.0
				var strip: Array[Vector3] = [point.call(axis, first), point.call(axis, second), point.call(next, second), point.call(next, first)]
				polygon.call(strip)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var side := Vector3(x, y, z)
				var tip: Array[Vector3] = [point.call(0, side), point.call(1, side), point.call(2, side)]
				polygon.call(tip)
	return faces


func _add_rod(from: Vector3, to: Vector3, radius: float, colour := DARK_STEEL, points := 6) -> void:
	var way := (to - from).normalized()
	var place := Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.9 else Vector3.UP), from)
	var faces := place * _loft([_ring(-from.distance_to(to), 0.0, radius, radius, -radius, 2.0, points), _ring(0.0, 0.0, radius, radius, -radius, 2.0, points)])
	_add_round("steel", faces, colour, from, maxf(radius, 0.1), way)


func _save(file: String, _materials: Dictionary, _size := 1.0) -> void:
	var data: Dictionary = _surfaces["all"]
	var custom := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in data.points.size():
		tool.set_normal(data.normals[i])
		tool.set_tangent(Plane(data.tangents[i * 4], data.tangents[i * 4 + 1], data.tangents[i * 4 + 2], 1.0))
		tool.set_color(data.colours[i])
		tool.set_uv(data.uvs[i])
		tool.set_uv2(data.kinds[i])
		tool.set_custom(0, Color(data.rims[i * 4], data.rims[i * 4 + 1], data.rims[i * 4 + 2], data.rims[i * 4 + 3]))
		tool.add_vertex(data.points[i])
	tool.index()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays(), [], {}, load(LOOK), "all", custom)
	importer.generate_lods(60.0, 25.0, [])
	_surfaces.clear()
	var mesh := importer.get_mesh()
	print(file, ": ", data.points.size() / 3, " triangles, ", mesh.get_aabb(), " saved: ",
			error_string(ResourceSaver.save(mesh, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)))


# --- Parts that buildings share ---

func _tilted(at: Vector3, up: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, up), at)


## An arch standing on the ground across the z axis, anticlockwise seen from behind.
func _arch(z: float, half: float, height: float) -> PackedVector3Array:
	var ring := PackedVector3Array([Vector3(half, -0.6, z)])
	for i in 25:
		var angle := PI * i / 24.0
		ring.append(Vector3(signf(cos(angle)) * pow(absf(cos(angle)), 0.8) * half, pow(sin(angle), 0.8) * height, z))
	ring.append(Vector3(-half, -0.6, z))
	return ring


func _wall(at: Vector3, degrees: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), at)


## A round or many-sided post through pairs of height and radius, from the bottom up.
func _upright(at: Vector3, profile: Array, points: int) -> PackedVector3Array:
	var down := []
	for i in range(profile.size() - 1, -1, -1): # -z becomes up
		down.append([-profile[i][0], profile[i][1]])
	return Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at) * _turn(Vector3.ZERO, down, points)


## Windows in a row along a wall, set back in their frames. The wall's origin is at its foot, and it faces its own -z.
func _windows(wall: Transform3D, from: float, to: float, count: int, low: float, size: Vector2, seed_number: int) -> void:
	for i in count:
		_window(wall, lerpf(from, to, (i + 0.5) / count), low, size, (i * 7 + seed_number * 5) % 11 < 2)


func _window(wall: Transform3D, x: float, low: float, size: Vector2, lit := false, frame := WHITE) -> void:
	var half := size.x * 0.5
	var high := low + size.y
	_add("lit" if lit else "glass", wall * _block(Vector3(x - half, low, -0.03), Vector3(x + half, high, 0.0)), LAMP.darkened(0.25) if lit else PANE)
	for side: float in [-1.0, 1.0]:
		_add_block("steel", Vector3(x + side * (half + 0.03) - 0.06, low - 0.08, -0.12), Vector3(x + side * (half + 0.03) + 0.06, high + 0.08, 0.02), frame, wall)
	_add_block("steel", Vector3(x - 0.035, low, -0.09), Vector3(x + 0.035, high, 0.0), frame, wall)
	_add_block("steel", Vector3(x - half, high - 0.03, -0.12), Vector3(x + half, high + 0.08, 0.02), frame, wall)
	_add_block("steel", Vector3(x - half, low - 0.08, -0.12), Vector3(x + half, low + 0.03, 0.02), frame, wall)
	_add_block("steel", Vector3(x - half - 0.14, low - 0.13, -0.22), Vector3(x + half + 0.14, low - 0.08, 0.02), GALVANISED, wall)


## A door for people, with a step, a handle and a lamp under a small roof.
func _doorway(wall: Transform3D, x: float, colour := DARK_STEEL) -> void:
	for side: float in [-0.6, 0.6]:
		_add_block("steel", Vector3(x + side - 0.07, 0.0, -0.1), Vector3(x + side + 0.07, 2.3, 0.05), WHITE, wall)
	_add_block("steel", Vector3(x - 0.67, 2.17, -0.1), Vector3(x + 0.67, 2.32, 0.05), WHITE, wall)
	_add_block("steel", Vector3(x - 0.53, 0.03, -0.05), Vector3(x + 0.53, 2.17, 0.0), colour, wall)
	_add("glass", wall * _block(Vector3(x - 0.2, 1.3, -0.065), Vector3(x + 0.2, 1.9, -0.05)), PANE)
	_add_block("steel", Vector3(x + 0.36, 1.0, -0.12), Vector3(x + 0.44, 1.14, -0.05), GALVANISED, wall)
	_add_block("concrete", Vector3(x - 0.9, -0.6, -1.0), Vector3(x + 0.9, 0.06, 0.0), PALE, wall)
	_add_block("steel", Vector3(x - 1.0, 2.62, -1.1), Vector3(x + 1.0, 2.72, 0.05), DARK_STEEL, wall)
	for side: float in [-0.9, 0.9]:
		_add_rod(wall * Vector3(x + side, 2.65, -1.0), wall * Vector3(x + side, 3.1, 0.0), 0.02)
	_add("lit", wall * _block(Vector3(x - 0.2, 2.45, -0.2), Vector3(x + 0.2, 2.58, 0.0)), LAMP)


## A pipe that takes rain from the roof down a wall.
func _downpipe(wall: Transform3D, x: float, high: float) -> void:
	_add_rod(wall * Vector3(x, 0.1, -0.1), wall * Vector3(x, high, -0.1), 0.055, GALVANISED, 8)
	for y in range(1, int(high), 2):
		_add_block("steel", Vector3(x - 0.09, y, -0.17), Vector3(x + 0.09, y + 0.06, 0.0), GALVANISED, wall)


## A flat-roofed block between its lowest and highest corners, with a plinth, a parapet with flashing, and felt on the roof.
func _hall(low: Vector3, high: Vector3, surface: String, colour: Color) -> void:
	_add(surface, _block(Vector3(low.x, -0.6, low.z), high), colour)
	_add_block("concrete", Vector3(low.x - 0.12, -0.6, low.z - 0.12), Vector3(high.x + 0.12, 0.6, high.z + 0.12), PALE)
	_add("felt", _block(Vector3(low.x, high.y, low.z), Vector3(high.x, high.y + 0.1, high.z)), Color("#4a4b4a"))
	for side: float in [0.0, 1.0]:
		var x := lerpf(low.x, high.x, side)
		var z := lerpf(low.z, high.z, side)
		_add_block("steel", Vector3(x - 0.22, high.y - 0.12, low.z - 0.22), Vector3(x + 0.22, high.y + 0.5, high.z + 0.22), DARK_STEEL)
		_add_block("steel", Vector3(low.x + 0.22, high.y - 0.12, z - 0.22), Vector3(high.x - 0.22, high.y + 0.5, z + 0.22), DARK_STEEL)


## A box with a grille and a fan that handles a roof's or a wall's air.
func _air_box(at: Vector3, size: Vector3) -> void:
	_add_block("steel", at, at + size, GALVANISED)
	for i in 6:
		var y := at.y + size.y * (0.15 + 0.12 * i)
		_add_block("steel", Vector3(at.x + 0.3, y, at.z - 0.05), Vector3(at.x + size.x - 0.3, y + size.y * 0.07, at.z), DARK_STEEL)
	var middle := at + size * Vector3(0.5, 1.0, 0.5)
	_add_round("steel", _upright(middle, [[0.0, 0.55], [0.25, 0.55], [0.25, 0.42], [0.1, 0.0]], 16), DARK_STEEL, middle, 0.5)


func _ladder(foot: Vector3, high: float, cage := false) -> void:
	for side: float in [-0.25, 0.25]:
		_add_rod(foot + Vector3(side, 0, 0), foot + Vector3(side, high, 0), 0.035, YELLOW)
	for rung in int(high / 0.4):
		_add_rod(foot + Vector3(-0.25, 0.3 + rung * 0.4, 0), foot + Vector3(0.25, 0.3 + rung * 0.4, 0), 0.02, YELLOW, 4)
	if cage:
		for hoop in int((high - 2.0) / 1.2):
			var last := Vector3.ZERO
			for i in 6:
				var angle := PI * i / 5.0
				var next := foot + Vector3(cos(angle) * 0.4, 2.3 + hoop * 1.2, -sin(angle) * 0.7)
				if i > 0:
					_add_rod(last, next, 0.018, YELLOW, 4)
				last = next


# --- The airbase ---

## A hardened aircraft shelter: a concrete arch behind a thicker front, with two steel doors on rails. An open one is hollow.
func _shelter(open: bool) -> void:
	_age = 0.75
	var along := Vector3.BACK
	var front := _arch(0.0, 13.4, 10.4)
	var mouth := _arch(0.0, 9.0, 7.4)
	_add_round("concrete", _loft([front, _arch(1.8, 13.4, 10.4)], false), PALE, Vector3.ZERO, 11.0, along)
	_add("concrete", _loft([front, mouth], false, true), PALE)
	_add("concrete", _loft([_arch(1.8, 13.4, 10.4), _arch(1.8, 9.0, 7.4)], false), PALE)
	_add_round("concrete", _loft([_arch(1.8, 12.4, 9.4), _arch(36.0, 12.4, 9.4)], false), GREENISH, Vector3.ZERO, 11.0, along)
	_add("concrete", _loft([_arch(35.99, 12.4, 9.4), _arch(36.0, 12.4, 9.4)]), GREENISH)
	_add_round("concrete", _loft([mouth, _arch(1.9, 9.0, 7.4)], false, true), PALE.darkened(0.3), Vector3.ZERO, 8.0, along)
	for i in 8: # ribs over the joints between the castings
		var z := 4.5 + i * 4.3
		_add_round("concrete", _loft([_arch(z - 0.35, 12.45, 9.45), _arch(z - 0.25, 12.6, 9.6), _arch(z + 0.25, 12.6, 9.6), _arch(z + 0.35, 12.45, 9.45)], false),
				GREENISH.darkened(0.12), Vector3.ZERO, 11.0, along)
	for z: float in [8.0, 25.0]: # cowls that let air in
		_add_round("steel", _upright(Vector3(0, 9.2, z), [[0.0, 0.5], [0.7, 0.5], [0.7, 0.8], [1.0, 0.75], [1.15, 0.0]], 14), GALVANISED.darkened(0.3), Vector3(0, 9.2, z), 0.6)
	for side: float in [-1.0, 1.0]: # walls that take the open doors, and a drain along the foot
		_add_block("concrete", Vector3(side * 16.2 - 3.0, -0.6, 0.3), Vector3(side * 16.2 + 3.0, 4.2, 1.1), PALE.darkened(0.08))
		_add_block("concrete", Vector3(side * 13.0 - 0.35, -0.6, 1.9), Vector3(side * 13.0 + 0.35, 0.18, 36.0), PALE.darkened(0.2))
		_shelter_door(side * (14.2 if open else 4.72), side)
	for x: float in [-19.0, -13.0, 13.0, 19.0]: # posts that carry the upper rail
		if absf(x) > 15.0:
			_add_block("steel", Vector3(x - 0.2, -0.6, -0.1), Vector3(x + 0.2, 7.95, 0.3), DARK_STEEL)
			_add_rod(Vector3(x, 7.5, 0.2), Vector3(x - signf(x) * 3.0, 4.2, 0.7), 0.08)
		_add_block("steel", Vector3(x - 0.3, 7.5, -0.2), Vector3(x + 0.3, 8.1, 0.4), DARK_STEEL)
	_add_block("steel", Vector3(-19.2, 7.78, -0.75), Vector3(19.2, 8.15, -0.15), DARK_STEEL) # a hood over the rollers
	_add_block("steel", Vector3(-19.2, -0.1, -0.65), Vector3(19.2, 0.04, -0.5), GALVANISED)
	_add_block("steel", Vector3(-19.2, -0.1, -0.3), Vector3(19.2, 0.04, -0.15), GALVANISED)
	# Where the exhaust leaves, with louvres, and the way in for people.
	_add_block("concrete", Vector3(-3.5, -0.6, 35.5), Vector3(3.5, 5.0, 40.0), PALE.darkened(0.1))
	_add("steel", _block(Vector3(-2.4, 0.6, 39.9), Vector3(2.4, 4.2, 40.02)), DARK)
	for i in 9:
		_add_block("steel", Vector3(-2.4, 0.7 + i * 0.4, 39.98), Vector3(2.4, 0.82 + i * 0.4, 40.1), DARK_STEEL)
	_add_block("concrete", Vector3(12.0, -0.6, 27.0), Vector3(14.2, 2.9, 30.0), PALE.darkened(0.1))
	_doorway(_wall(Vector3(14.2, 0, 27.0), -90.0), 1.5)
	# Lamps, a siren and cables on the front.
	for x: float in [-7.5, 7.5]:
		_add_block("steel", Vector3(x - 0.35, 8.5, -0.35), Vector3(x + 0.35, 8.8, 0.1), DARK_STEEL)
		_add("lit", _block(Vector3(x - 0.3, 8.46, -0.33), Vector3(x + 0.3, 8.5, -0.02)), LAMP)
		_add_rod(Vector3(x, 8.65, -0.04), Vector3(0, 9.4, -0.04), 0.025)
	_add_block("steel", Vector3(-0.35, 9.2, -0.18), Vector3(0.35, 9.7, 0.05), GALVANISED)
	if open:
		_shelter_hall()
	else: # dark behind the gap between the doors
		_add("steel", _block(Vector3(-9.0, -0.6, 1.6), Vector3(9.0, 7.3, 1.78)), Color("#0b0c0e"))


func _shelter_door(middle: float, side: float) -> void:
	_add("cladding", _block(Vector3(middle - 4.6, 0.15, -0.55), Vector3(middle + 4.6, 7.7, -0.25)), DOOR)
	for i in 5:
		var x := middle - 4.58 + i * 2.29
		_add_block("steel", Vector3(x - 0.12, 0.1, -0.74), Vector3(x + 0.12, 7.8, -0.5), DOOR.darkened(0.2))
	for y: float in [0.25, 2.1, 3.95, 5.8, 7.6]:
		_add_block("steel", Vector3(middle - 4.7, y - 0.11, -0.7), Vector3(middle + 4.7, y + 0.11, -0.5), DOOR.darkened(0.2))
	for x: float in [-3.6, -1.2, 1.2, 3.6]: # wheels on the lower rail
		_add_block("steel", Vector3(middle + x - 0.25, 0.02, -0.68), Vector3(middle + x + 0.25, 0.32, -0.2), DARK_STEEL)
	_add_rod(Vector3(middle - side * 4.2, 1.0, -0.85), Vector3(middle - side * 4.2, 1.9, -0.85), 0.03, YELLOW)


## The inside of an open shelter, painted white up to the lamps, and darker the further in as less light gets there.
func _shelter_hall() -> void:
	_age = 0.35
	var stops: Array[float] = [1.9, 5.0, 10.0, 17.0, 26.0, 34.0]
	for i in stops.size() - 1:
		var light := lerpf(0.55, 0.12, i / 4.0)
		_add_round("concrete", _loft([_arch(stops[i], 9.0, 7.4), _arch(stops[i + 1], 9.0, 7.4)], false, true), Color("#a9a89f") * Color(light, light, light), Vector3.ZERO, 8.0, Vector3.BACK)
		_add("concrete", PackedVector3Array([Vector3(-9, 0.02, stops[i]), Vector3(-9, 0.02, stops[i + 1]), Vector3(9, 0.02, stops[i + 1]),
				Vector3(-9, 0.02, stops[i]), Vector3(9, 0.02, stops[i + 1]), Vector3(9, 0.02, stops[i])]), Color("#6f7370") * Color(light, light, light))
	_add("concrete", PackedVector3Array([Vector3(-9, 0.02, -0.15), Vector3(-9, 0.02, 1.9), Vector3(9, 0.02, 1.9), Vector3(-9, 0.02, -0.15), Vector3(9, 0.02, 1.9), Vector3(9, 0.02, -0.15)]), PALE)
	_add("concrete", _loft([_arch(34.0, 9.0, 7.4), _arch(34.05, 9.0, 7.4)]), Color("#191a19"))
	for z: float in [4.0, 9.0, 14.0, 19.0, 24.0]:
		for x: float in [-4.0, 4.0]:
			_add_block("steel", Vector3(x - 0.2, 6.25, z - 1.2), Vector3(x + 0.2, 6.4, z + 1.2), DARK_STEEL)
			_add("lit", _block(Vector3(x - 0.14, 6.2, z - 1.1), Vector3(x + 0.14, 6.25, z + 1.1)), Color("#e8efe6"))
	for side: float in [-1.0, 1.0]: # cupboards and benches along the walls
		for z: float in [7.0, 9.2, 15.0, 17.2]:
			_add_block("steel", Vector3(side * 7.9 - 0.4, 0.02, z), Vector3(side * 7.9 + 0.4, 1.7 if z < 9.0 else 0.95, z + 1.8), RED.darkened(0.45) if side > 0.0 else Color("#2c3a44"))


func _maintenance_hangar() -> void:
	_age = 0.55
	var wall := Color("#66737a")
	var trim := Color("#39434a")
	var gable := func(z: float, half: float, eaves: float, ridge: float, foot: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(half, foot, z), Vector3(half, eaves, z), Vector3(0, ridge, z),
				Vector3(-half, eaves, z), Vector3(-half, foot, z)])
	_add("cladding", _loft([gable.call(0.6, 28.0, 13.0, 17.0, -0.6), gable.call(42.0, 28.0, 13.0, 17.0, -0.6)]), wall)
	for side: float in [-1.0, 1.0]: # the plinth stops at the doors
		_add_block("concrete", Vector3(side * 28.15, -0.6, 0.42), Vector3(side * 23.9, 1.3, 1.2), PALE)
		_add_block("concrete", Vector3(side * 28.15, -0.6, 0.45), Vector3(side * 27.6, 1.3, 42.15), PALE)
		for z: float in [0.55, 41.95]: # corners
			_add_block("steel", Vector3(side * 28.0 - 0.18, 1.3, z - 0.12), Vector3(side * 28.0 + 0.18, 13.0, z + 0.12), trim)
		for i in 7: # steel frames that show on the outside, and pipes for the rain
			_add_block("steel", Vector3(side * 28.0 - 0.02, 1.3, 2.8 + i * 6.0), Vector3(side * 28.14, 12.8, 3.1 + i * 6.0), wall.darkened(0.25))
		for z: float in [5.0, 23.0, 40.0]:
			if side < 0.0 or z < 6.0 or z > 36.0:
				_downpipe(_wall(Vector3(side * 28.0, 0.0, z), -90.0 * side), 0.0, 12.8)
		_add_block("steel", Vector3(side * 28.85 - 0.16, 12.72, -0.2), Vector3(side * 28.85 + 0.16, 12.96, 42.8), GALVANISED) # gutter
	_add_block("concrete", Vector3(-28.15, -0.6, 41.6), Vector3(28.15, 1.3, 42.15), PALE)
	var roof := func(z: float, reach: float, low: float, thick: float) -> PackedVector3Array:
		var drop := reach / 7.0
		return PackedVector3Array([Vector3(reach, 17.0 - drop + low, z), Vector3(reach, 17.0 - drop + low + thick, z), Vector3(0, 17.0 + low + thick, z),
				Vector3(-reach, 17.0 - drop + low + thick, z), Vector3(-reach, 17.0 - drop + low, z), Vector3(0, 17.0 + low, z)])
	# The roof's ribs run down it, so its metres are counted along the ridge.
	_add("cladding", _loft([roof.call(-0.2, 28.8, -0.05, 0.3), roof.call(42.8, 28.8, -0.05, 0.3)], false), Color("#4b5359"))
	for z: float in [-0.24, 42.74]:
		for side: float in [-1.0, 1.0]: # in two halves, because an end with a bend in it cannot be closed
			var half := func(at: float) -> PackedVector3Array:
				return PackedVector3Array([Vector3(0, 16.7, at), Vector3(side * 28.9, 12.57, at), Vector3(side * 28.9, 13.19, at), Vector3(0, 17.32, at)])
			var board := _loft([half.call(z), half.call(z + 0.1)])
			_add("steel", board if _volume(board) > 0.0 else _flipped(board), trim)
	_add_block("steel", Vector3(-0.35, 17.2, -0.2), Vector3(0.35, 17.36, 42.8), trim)
	for z: float in [7.0, 16.0, 25.0, 34.0]: # vents on the ridge and panes in the roof
		_add_block("steel", Vector3(-1.1, 17.0, z - 1.1), Vector3(1.1, 18.0, z + 1.1), GALVANISED)
		_add_block("steel", Vector3(-1.35, 18.0, z - 1.35), Vector3(1.35, 18.3, z + 1.35), GALVANISED.darkened(0.2))
		for side: float in [-1.0, 1.0]:
			var slope := Transform3D(Basis(Vector3.BACK, -side * atan(1.0 / 7.0)), Vector3(side * 14.0, 15.28, z + 4.0))
			_add_block("steel", Vector3(-3.1, -0.05, -0.8), Vector3(3.1, 0.06, 0.8), trim, slope)
			_add("glass", slope * _block(Vector3(-3.0, 0.0, -0.7), Vector3(3.0, 0.08, 0.7)), Color("#5c6a70"))
	# Six sliding doors on two rails, each in a steel frame with a strip of windows.
	_add_block("steel", Vector3(-24.0, 11.0, -0.35), Vector3(24.0, 12.3, 0.7), trim)
	_add_block("steel", Vector3(-23.85, -0.3, -0.3), Vector3(23.85, 0.03, 0.6), GALVANISED.darkened(0.3))
	var door := Color("#54687a")
	for i in 6:
		var x := -22.8 + i * 7.6
		var z := -0.15 if i % 2 == 0 else 0.2
		_add("cladding", _block(Vector3(x, 0.1, z), Vector3(x + 7.7, 11.1, z + 0.25)), door)
		for edge: float in [x + 0.14, x + 3.85, x + 7.56]:
			_add_block("steel", Vector3(edge - 0.13, 0.08, z - 0.09), Vector3(edge + 0.13, 11.1, z + 0.02), door.darkened(0.3))
		for y: float in [0.3, 3.4, 6.7, 8.75, 10.9]:
			_add_block("steel", Vector3(x + 0.1, y - 0.12, z - 0.07), Vector3(x + 7.6, y + 0.12, z + 0.02), door.darkened(0.3))
		for pane in 4:
			var left := x + 0.42 + pane * 1.75
			_add("lit" if i in [1, 4] else "glass", _block(Vector3(left, 6.9, z - 0.03), Vector3(left + 1.55, 8.55, z)), LAMP.darkened(0.3) if i in [1, 4] else PANE)
			_add_block("steel", Vector3(left + 1.55, 6.8, z - 0.06), Vector3(left + 1.75, 8.65, z), door.darkened(0.3))
		for wheel: float in [1.2, 6.4]:
			_add_block("steel", Vector3(x + wheel - 0.3, 0.02, z - 0.06), Vector3(x + wheel + 0.3, 0.3, z + 0.3), DARK_STEEL)
	for x: float in [-25.8, -12.0, 0.0, 12.0, 25.8]: # lamps over the doors
		_add_rod(Vector3(x, 12.9, 0.55), Vector3(x, 12.9, -0.25), 0.04)
		_add_block("steel", Vector3(x - 0.35, 12.72, -0.49), Vector3(x + 0.35, 12.92, 0.01), DARK_STEEL)
		_add("lit", _block(Vector3(x - 0.3, 12.68, -0.46), Vector3(x + 0.3, 12.72, -0.02)), LAMP)
	_doorway(_wall(Vector3(-28.0, 0.0, 12.0), 90.0), 0.0)
	_air_box(Vector3(-30.4, 0.1, 18.0), Vector3(1.9, 2.0, 3.2))
	# Offices and stores along one side.
	_hall(Vector3(28.0, 0.0, 6.0), Vector3(35.0, 4.6, 36.0), "plaster", PALE.lightened(0.15))
	_windows(_wall(Vector3(28.0, 0.0, 6.0), 0.0), 2.6, 6.6, 2, 1.3, Vector2(1.4, 1.4), 2)
	_doorway(_wall(Vector3(28.0, 0.0, 6.0), 0.0), 1.4)
	_windows(_wall(Vector3(35.0, 0.0, 6.0), -90.0), 1.0, 29.0, 9, 1.3, Vector2(1.6, 1.4), 1)
	_air_box(Vector3(30.5, 4.7, 14.0), Vector3(2.4, 1.1, 1.6))
	_air_box(Vector3(30.5, 4.7, 26.0), Vector3(2.4, 1.1, 1.6))


func _control_tower() -> void:
	_age = 0.45
	_hall(Vector3(-16, 0, 0), Vector3(14, 7.4, 14), "concrete", PALE.lightened(0.1))
	_add_block("steel", Vector3(-16.1, 3.72, -0.08), Vector3(14.1, 3.86, 14.08), DARK_STEEL)
	for storey in 2:
		var low := 1.3 + storey * 3.4
		_windows(_wall(Vector3.ZERO, 0.0), -15.0, 1.0, 6, low, Vector2(1.7, 1.4), storey + 1)
		_windows(_wall(Vector3(-16, 0, 14), 90.0), 1.0, 13.0, 4, low, Vector2(1.7, 1.4), storey + 3)
		_windows(_wall(Vector3(14, 0, 0), -90.0), 1.0, 13.0, 4, low, Vector2(1.7, 1.4), storey)
		_windows(_wall(Vector3(14, 0, 14), 180.0), 1.0, 29.0, 9, low, Vector2(1.7, 1.4), storey + 5)
	_doorway(_wall(Vector3.ZERO, 0.0), 3.0)
	_downpipe(_wall(Vector3.ZERO, 0.0), -15.6, 7.3)
	_downpipe(_wall(Vector3(14, 0, 14), 180.0), 29.6, 7.3)
	_air_box(Vector3(-13.0, 7.5, 4.0), Vector3(3.4, 1.4, 2.2))
	_air_box(Vector3(-8.0, 7.5, 9.0), Vector3(2.4, 1.1, 1.8))
	var at := Vector3(7.5, 0, 6)
	_add("concrete", _upright(at, [[-0.6, 4.1], [21.5, 4.1], [24.2, 6.2], [24.8, 6.2]], 8), PALE.lightened(0.12))
	for y: float in [10.0, 14.0, 18.0]: # bands between the castings, and a window for each landing of the stairs
		_add("concrete", _upright(at, [[y - 0.12, 4.1], [y - 0.08, 4.2], [y + 0.08, 4.2], [y + 0.12, 4.1]], 8), PALE)
		for turn: float in [0.0, 90.0, 180.0, 270.0]:
			var landing := Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), at) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -4.1 * cos(PI / 8.0)))
			_window(landing, 0.0, y + 1.0, Vector2(0.8, 1.8), y == 14.0 and turn == 0.0, DARK_STEEL)
	# Gallery with a railing, then the cab, whose glass leans out so that it does not mirror the instruments.
	_add("steel", _upright(at, [[24.8, 0.0], [24.8, 7.5], [24.85, 7.6], [25.05, 7.6], [25.1, 7.5], [25.1, 0.0]], 8), Color("#6a7074"))
	_add("concrete", _upright(at, [[25.1, 5.6], [26.2, 5.6]], 8), PALE.lightened(0.12))
	_add("glass", _upright(at, [[26.2, 5.5], [29.4, 6.4]], 8), Color("#20303a"))
	_add("steel", _upright(at, [[29.4, 0.0], [29.4, 7.2], [29.5, 7.35], [30.1, 7.4], [30.3, 7.2], [30.3, 0.0]], 8), Color("#4d555a"))
	_add("lit", _upright(at, [[29.3, 0.0], [29.3, 5.2], [29.38, 5.2]], 8), LAMP.darkened(0.55))
	for i in 8:
		var corner := Vector3(cos(TAU * (i + 0.5) / 8.0), 0.0, sin(TAU * (i + 0.5) / 8.0))
		var next := Vector3(cos(TAU * (i + 1.5) / 8.0), 0.0, sin(TAU * (i + 1.5) / 8.0))
		var low := at + Vector3.UP * 26.2
		_add_rod(low + corner * 5.52, low + corner * 6.42 + Vector3.UP * 3.2, 0.1)
		for part: float in [0.25, 0.5, 0.75]:
			_add_rod(low + corner.lerp(next, part) * 5.52, low + corner.lerp(next, part) * 6.42 + Vector3.UP * 3.2, 0.045)
		var deck := at + Vector3.UP * 25.1
		for part: float in [0.0, 0.33, 0.67]:
			_add_rod(deck + corner.lerp(next, part) * 7.4, deck + corner.lerp(next, part) * 7.4 + Vector3.UP * 1.1, 0.035, WHITE)
		for y: float in [0.1, 0.55, 1.1]:
			_add_rod(deck + corner * 7.4 + Vector3.UP * y, deck + next * 7.4 + Vector3.UP * y, 0.03, WHITE)
	for mast: Array in [[Vector3(-2.5, 0, 1.0), 7.0], [Vector3(2.0, 0, -2.5), 4.5], [Vector3(2.8, 0, 2.2), 5.5], [Vector3(-3.5, 0, -2.5), 3.0]]:
		_add_rod(at + mast[0] + Vector3.UP * 30.3, at + mast[0] + Vector3.UP * (30.3 + mast[1]), 0.05, GALVANISED)
		for y: float in [0.6, 0.8]:
			_add_rod(at + mast[0] + Vector3(-0.6, 30.3 + mast[1] * y, 0), at + mast[0] + Vector3(0.6, 30.3 + mast[1] * y, 0), 0.025, GALVANISED, 4)
	_add_round("plaster", _upright(at + Vector3(0, 30.5, 0), [[-0.3, 0.7], [0.3, 0.7], [0.5, 1.4], [1.1, 1.5], [1.7, 0.9], [1.9, 0.0]], 16), WHITE, at, 1.4)
	_ladder(at + Vector3(0, 7.6, -4.3), 17.0, true)


func _squadron_building() -> void:
	_age = 0.5
	var red := Color("#6b3f38")
	_hall(Vector3(-22, 0, 0), Vector3(22, 7.6, 14), "upright_boards", red)
	_add_block("steel", Vector3(-22.06, 3.9, -0.06), Vector3(22.06, 4.05, 14.06), WHITE.darkened(0.15))
	for x: float in [-22.0, 22.0]:
		for z: float in [0.0, 14.0]:
			_add_block("boards", Vector3(x - 0.14, 0.6, z - 0.14), Vector3(x + 0.14, 7.5, z + 0.14), WHITE)
	for storey in 2:
		var low := 1.4 + storey * 3.5
		_windows(_wall(Vector3.ZERO, 0.0), -21.0, -3.5, 6, low, Vector2(1.8, 1.5), storey)
		_windows(_wall(Vector3.ZERO, 0.0), 3.5, 21.0, 6, low, Vector2(1.8, 1.5), storey + 3)
		_windows(_wall(Vector3(22, 0, 14), 180.0), 1.0, 43.0, 14, low, Vector2(1.8, 1.5), storey + 1)
		_windows(_wall(Vector3(-22, 0, 14), 90.0), 2.0, 12.0, 3, low, Vector2(1.8, 1.5), storey + 2)
		_windows(_wall(Vector3(22, 0, 0), -90.0), 2.0, 12.0, 3, low, Vector2(1.8, 1.5), storey + 4)
	# The entrance: a glazed stairwell under a canopy.
	_add_block("concrete", Vector3(-3.0, -0.6, -0.9), Vector3(3.0, 8.4, 1.0), PALE.lightened(0.1))
	_add("lit", _block(Vector3(-1.9, 0.1, -0.95), Vector3(1.9, 2.5, -0.8)), LAMP.darkened(0.45))
	_add("glass", _block(Vector3(-1.9, 3.3, -0.95), Vector3(1.9, 7.6, -0.8)), PANE)
	for x: float in [-1.9, -0.63, 0.63, 1.9]:
		_add_block("steel", Vector3(x - 0.06, 0.06, -1.05), Vector3(x + 0.06, 7.65, -0.88), DARK_STEEL)
	for y: float in [0.1, 2.5, 3.3, 4.7, 6.1, 7.6]:
		_add_block("steel", Vector3(-1.95, y - 0.06, -1.03), Vector3(1.95, y + 0.06, -0.88), DARK_STEEL)
	_add_block("steel", Vector3(-3.4, 2.8, -3.2), Vector3(3.4, 3.1, -0.8), DARK_STEEL)
	_add_block("concrete", Vector3(-3.4, -0.6, -3.2), Vector3(3.4, 0.08, -0.8), PALE)
	for x: float in [-3.1, 3.1]:
		_add_rod(Vector3(x, -0.3, -3.0), Vector3(x, 2.8, -3.0), 0.08, DARK_STEEL, 10)
		_downpipe(_wall(Vector3.ZERO, 0.0), x * 6.9, 7.5)
	_air_box(Vector3(-13.0, 7.7, 5.0), Vector3(4.5, 1.9, 3.0))
	_air_box(Vector3(9.0, 7.7, 5.0), Vector3(4.5, 1.9, 3.0))
	_add_rod(Vector3(-5.0, 7.7, 10.0), Vector3(-5.0, 12.0, 10.0), 0.05, GALVANISED)
	for x: float in [-3.0, 0.0, 3.0]:
		_add_round("steel", _upright(Vector3(x, 7.7, 11.0), [[0.0, 0.18], [0.9, 0.18], [0.9, 0.3], [1.1, 0.0]], 10), GALVANISED, Vector3(x, 7.7, 11.0), 0.2)


func _fire_station() -> void:
	_age = 0.5
	_hall(Vector3(-15, 0, 0), Vector3(8, 6.6, 17), "cladding", Color("#757b7c"))
	_hall(Vector3(8, 0, 1), Vector3(15, 4.0, 15), "plaster", PALE.lightened(0.1))
	for i in 3:
		var x := -11.3 + i * 7.4
		for side: float in [-2.65, 2.65]:
			_add_block("concrete", Vector3(x + side - 0.18, 0.0, -0.32), Vector3(x + side + 0.18, 5.3, 0.1), WHITE)
		_add_block("concrete", Vector3(x - 2.83, 5.05, -0.32), Vector3(x + 2.83, 5.4, 0.1), WHITE)
		for panel in 5: # a folding door, glazed at head height
			_add_block("steel", Vector3(x - 2.48, 0.05 + panel, -0.2), Vector3(x + 2.48, 1.02 + panel, 0.0), RED)
			if panel == 2:
				for pane in 4:
					_add("glass", _block(Vector3(x - 2.3 + pane * 1.17, 0.2 + panel, -0.21), Vector3(x - 1.25 + pane * 1.17, 0.88 + panel, -0.15)), PANE)
		_add_block("steel", Vector3(x - 2.5, 5.55, -0.49), Vector3(x + 2.5, 5.7, 0.0), DARK_STEEL)
		_add("lit", _block(Vector3(x - 0.5, 5.5, -0.46), Vector3(x + 0.5, 5.55, -0.34)), LAMP)
		for side: float in [-2.95, 2.95]: # posts that guard the doorway
			_add_round("steel", _upright(Vector3(x + side, 0, -0.38), [[-0.6, 0.11], [1.0, 0.11], [1.05, 0.0]], 10), YELLOW, Vector3(x + side, 0, -0.38), 0.11)
	_windows(_wall(Vector3(8, 0, 1), 0.0), 2.6, 6.6, 2, 1.3, Vector2(1.5, 1.4), 1)
	_doorway(_wall(Vector3(8, 0, 1), 0.0), 1.4)
	_windows(_wall(Vector3(15, 0, 1), -90.0), 1.0, 13.0, 4, 1.3, Vector2(1.6, 1.4), 2)
	_windows(_wall(Vector3(-15, 0, 17), 90.0), 1.5, 15.5, 4, 3.6, Vector2(1.9, 1.2), 4)
	_downpipe(_wall(Vector3(-15, 0, 17), 90.0), 16.4, 6.5)
	_hall(Vector3(9, 0, 9), Vector3(13, 14.5, 13), "boards", RED) # where hoses hang to dry
	_window(_wall(Vector3(11, 0, 9), 0.0), 0.0, 11.5, Vector2(1.6, 2.0))
	_add_round("steel", _upright(Vector3(-13.5, 7.0, 2.0), [[0.0, 0.07], [3.0, 0.07], [3.0, 0.3], [3.5, 0.3], [3.7, 0.0]], 12), GALVANISED, Vector3(-13.5, 7.0, 2.0), 0.2) # siren
	_air_box(Vector3(-8.0, 6.7, 8.0), Vector3(3.0, 1.3, 2.0))
	_air_box(Vector3(0.0, 6.7, 8.0), Vector3(3.0, 1.3, 2.0))


## A steel tank on a concrete ring: plates in courses, a stair winding up it, a rail round the roof and a vent.
func _tank_at(at: Vector3, radius: float, high: float, colour: Color) -> void:
	_add_round("concrete", _upright(at, [[-4.0, radius + 0.35], [0.22, radius + 0.35], [0.3, radius + 0.25], [0.3, radius]], 32), PALE, at, radius)
	_add_round("steel", _upright(at, [[0.3, radius], [high, radius]], 32), colour, at, radius)
	_add("steel", _upright(at, [[high, radius], [high + radius * 0.16, 0.0]], 32), colour.darkened(0.18))
	for course in range(1, 4):
		var y := high * course / 4.0
		_add_round("steel", _upright(at, [[y - 0.05, radius], [y - 0.03, radius + 0.04], [y + 0.03, radius + 0.04], [y + 0.05, radius]], 32), colour.darkened(0.15), at, radius)
	_add_round("steel", _upright(at, [[high - 0.15, radius], [high - 0.12, radius + 0.12], [high + 0.05, radius + 0.12], [high + 0.08, radius]], 32), colour.darkened(0.25), at, radius)
	_add_round("steel", _upright(at, [[high + radius * 0.15, 0.35], [high + radius * 0.16 + 0.5, 0.35], [high + radius * 0.16 + 0.5, 0.55], [high + radius * 0.16 + 0.7, 0.0]], 12), DARK_STEEL, at, 0.4)
	var last := Vector3.INF
	for i in 24: # the rail
		var spot := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0) * (radius - 0.1) + Vector3.UP * high
		_add_rod(spot, spot + Vector3.UP * 1.0, 0.025, YELLOW, 4)
		var next := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 1) / 24.0) * (radius - 0.1) + Vector3.UP * (high + 1.0)
		_add_rod(spot + Vector3.UP, next, 0.025, YELLOW, 4)
	for i in int(high / 0.28): # the stair
		var out := Vector3.FORWARD.rotated(Vector3.UP, 0.4 + i * 0.3 / radius)
		var tread := Transform3D(Basis.looking_at(out), at + out * (radius + 0.45) + Vector3.UP * (0.3 + i * 0.28))
		_add_block("steel", Vector3(-0.17, -0.02, -0.4), Vector3(0.17, 0.02, 0.4), GALVANISED, tread)
		var hand := tread * Vector3(0, 1.0, -0.4)
		if i % 3 == 0:
			_add_rod(tread * Vector3(0, 0, -0.4), hand, 0.02, YELLOW, 4)
			if last != Vector3.INF:
				_add_rod(last, hand, 0.022, YELLOW, 4)
			last = hand


## Three tanks inside a wall that holds a leak, and the pump house in front.
func _fuel_depot() -> void:
	_age = 0.7
	for side: float in [-1.0, 1.0]:
		_add_block("concrete", Vector3(side * 25.0 - 0.2, -0.6, 8.0), Vector3(side * 25.0 + 0.2, 1.5, 26.0), PALE)
	for z: float in [8.0, 26.0]:
		_add_block("concrete", Vector3(-25.2, -0.6, z - 0.2), Vector3(25.2, 1.5, z + 0.2), PALE)
	_add("concrete", _block(Vector3(-25.0, -0.6, 8.0), Vector3(25.0, 0.05, 26.0)), PALE.darkened(0.25))
	for x: float in [-16.0, 0.0, 16.0]:
		_tank_at(Vector3(x, 0, 17), 6.0, 8.0, Color("#a9ada8"))
		_add_rod(Vector3(x + 2.0, 0.6, 11.5), Vector3(x + 2.0, 0.6, 6.0), 0.16, GALVANISED, 10)
		_add_round("steel", _upright(Vector3(x + 2.0, 0.5, 7.0), [[0.0, 0.2], [0.55, 0.12], [0.6, 0.4], [0.68, 0.4], [0.7, 0.0]], 12), RED, Vector3(x + 2.0, 0.5, 7.0), 0.3) # valve
	for y: float in [0.6, 1.0]:
		_add_rod(Vector3(-14.0, y, 6.0), Vector3(18.0, y, 6.0), 0.16, GALVANISED if y < 0.8 else YELLOW.darkened(0.2), 10)
	for i in 9:
		_add_block("concrete", Vector3(-14.2 + i * 4.0, -0.6, 5.75), Vector3(-13.8 + i * 4.0, 0.42, 6.25), PALE)
		_add_block("steel", Vector3(-14.05 + i * 4.0, 0.4, 5.9), Vector3(-13.95 + i * 4.0, 0.9, 6.1), DARK_STEEL)
	_hall(Vector3(-4, 0, 1), Vector3(4, 3.4, 5), "plaster", PALE.lightened(0.1))
	_doorway(_wall(Vector3(0, 0, 1), 0.0), -2.0)
	_windows(_wall(Vector3(0, 0, 1), 0.0), -0.5, 3.5, 2, 1.2, Vector2(1.3, 1.1), 1)
	_air_box(Vector3(-1.0, 3.5, 2.0), Vector3(2.0, 0.9, 1.5))


## A surveillance radar under a dome of flat panels with ribs between them.
func _radar_dome() -> void:
	_age = 0.5
	_add("concrete", _upright(Vector3.ZERO, [[-0.6, 5.6], [9.0, 5.6], [9.0, 7.0], [9.6, 7.0], [9.6, 0.0]], 16), PALE)
	_hall(Vector3(-5, 0, -9), Vector3(5, 3.6, -3), "plaster", PALE.lightened(0.1))
	_doorway(_wall(Vector3(0, 0, -9), 0.0), 0.0)
	_windows(_wall(Vector3(0, 0, -9), 0.0), 1.5, 4.5, 1, 1.3, Vector2(1.3, 1.2), 2)
	var ball := SphereMesh.new()
	ball.radius = 8.0
	ball.height = 16.0
	ball.radial_segments = 18
	ball.rings = 9
	var corners := ball.get_faces()
	var ribs := {}
	for i in range(0, corners.size(), 3):
		var panel := PackedVector3Array([corners[i], corners[i + 2], corners[i + 1]]) # this mesh runs clockwise
		for k in 3:
			panel[k].y += 15.5
		if minf(panel[0].y, minf(panel[1].y, panel[2].y)) > 7.0:
			_add("plaster", panel, Color("#bfc2be").darkened(0.05 * ((i / 3) % 3))) # one at a time, so that they stay flat
			for k in 3:
				var from := panel[k].snappedf(0.001)
				var to := panel[(k + 1) % 3].snappedf(0.001)
				if from.distance_to(to) > 0.1 and not ribs.has([to, from]) and not ribs.has([from, to]):
					ribs[[from, to]] = true
					_add_rod(from, to, 0.035, WHITE, 4)
	for i in 16: # rail round the deck
		var spot := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 6.9 + Vector3.UP * 9.6
		var next := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 1) / 16.0) * 6.9 + Vector3.UP * 9.6
		_add_rod(spot, spot + Vector3.UP * 1.1, 0.03, YELLOW, 4)
		_add_rod(spot + Vector3.UP * 1.1, next + Vector3.UP * 1.1, 0.03, YELLOW, 4)
	_ladder(Vector3(0, 3.8, -5.9), 6.5, true)


func _floodlight_mast() -> void:
	_add_round("concrete", _upright(Vector3.ZERO, [[-0.6, 0.9], [0.65, 0.9], [0.7, 0.85], [0.7, 0.0]], 16), PALE, Vector3.ZERO, 0.9)
	_add_round("steel", _upright(Vector3.ZERO, [[0.7, 0.45], [0.75, 0.45], [0.75, 0.32], [23.0, 0.16], [23.0, 0.0]], 12), GALVANISED, Vector3.ZERO, 0.3)
	_add_block("steel", Vector3(-0.25, 1.2, -0.42), Vector3(0.25, 2.1, -0.25), GALVANISED)
	_ladder(Vector3(0, 2.6, 0.42), 18.0)
	_add_block("steel", Vector3(-2.5, 20.3, -0.1), Vector3(2.5, 20.38, 0.9), DARK_STEEL)
	for x: float in [-2.4, 0.0, 2.4]:
		_add_rod(Vector3(x, 20.38, 0.85), Vector3(x, 21.4, 0.85), 0.025, GALVANISED, 4)
	_add_rod(Vector3(-2.4, 21.4, 0.85), Vector3(2.4, 21.4, 0.85), 0.025, GALVANISED, 4)
	for y: float in [21.2, 22.6]:
		_add_block("steel", Vector3(-2.4, y - 0.08, -0.25), Vector3(2.4, y + 0.08, 0.0), DARK_STEEL)
		for i in 4:
			var lamp := _tilted(Vector3(-1.95 + i * 1.3, y, -0.45), -0.6)
			_add_block("steel", Vector3(-0.48, -0.38, -0.15), Vector3(0.48, 0.38, 0.2), DARK_STEEL, lamp)
			_add("lit", lamp * _block(Vector3(-0.4, -0.3, -0.18), Vector3(0.4, 0.3, -0.14)), Color("#fff0d8"))


## Concrete walls that stop splinters from one shelter reaching the next.
func _blast_wall() -> void:
	_age = 0.9
	for i in 8:
		var x := -10.6 + i * 3.02
		_add("concrete", _loft([_box_ring(-1.1, 1.48, 0.25, -0.6, x), _box_ring(-0.35, 1.48, 0.7, -0.6, x), _box_ring(-0.18, 1.44, 4.12, -0.6, x),
				_box_ring(-0.12, 1.4, 4.2, -0.6, x), _box_ring(0.12, 1.4, 4.2, -0.6, x), _box_ring(0.18, 1.44, 4.12, -0.6, x),
				_box_ring(0.35, 1.48, 0.7, -0.6, x), _box_ring(1.1, 1.48, 0.25, -0.6, x)]), PALE.darkened(0.06 * (i * 5 % 4)))
		for side: float in [-0.7, 0.7]: # what the crane lifts them by
			_add_rod(Vector3(x + side - 0.08, 4.18, 0), Vector3(x + side, 4.36, 0), 0.02, DARK_STEEL, 4)
			_add_rod(Vector3(x + side, 4.36, 0), Vector3(x + side + 0.08, 4.18, 0), 0.02, DARK_STEEL, 4)


func _windsock() -> void:
	_add_round("concrete", _upright(Vector3.ZERO, [[-0.6, 0.7], [0.4, 0.7], [0.4, 0.0]], 12), PALE, Vector3.ZERO, 0.7)
	_add_round("steel", _upright(Vector3.ZERO, [[0.4, 0.09], [6.6, 0.06], [6.6, 0.0]], 10), WHITE, Vector3.ZERO, 0.1)
	for i in 3:
		_add_round("steel", _upright(Vector3.ZERO, [[1.0 + i * 1.8, 0.092], [1.9 + i * 1.8, 0.088]], 10), RED, Vector3.ZERO, 0.1)
	var sock := _tilted(Vector3(0, 6.3, 0), -0.22)
	_age = 0.0
	for i in 5:
		var ring := func(part: float) -> PackedVector3Array:
			var radius := lerpf(0.45, 0.2, part / 5.0) * (1.0 + 0.04 * sin(part * 9.0))
			return _ring(-0.2 - part * 0.72, 0.0, radius, radius, -radius, 2.0, 14)
		for inside: bool in [false, true]:
			_add("plaster", sock * _loft([ring.call(i + 1.0), ring.call(i + 0.5), ring.call(i * 1.0)], false, inside), Color("#b8471a") if i % 2 == 0 else Color("#c9c9c3"))


# --- Ground targets. They reach 4 m into the ground, for sites that are not quite level. ---

func _warehouse() -> void:
	_age = 0.8
	var rings := []
	for z: float in [-15.0, 15.0]:
		rings.append(PackedVector3Array([Vector3(8, -4, z), Vector3(8, 6, z), Vector3(0, 9, z), Vector3(-8, 6, z), Vector3(-8, -4, z)]))
	_add("cladding", _loft(rings), Color("#646a5f"))
	var roof := []
	for z: float in [-15.6, 15.6]:
		roof.append(PackedVector3Array([Vector3(8.6, 5.8, z), Vector3(8.6, 6.05, z), Vector3(0, 9.3, z), Vector3(-8.6, 6.05, z), Vector3(-8.6, 5.8, z), Vector3(0, 9.0, z)]))
	_add("cladding", _loft(roof), Color("#43494c"))
	_add_block("steel", Vector3(-0.3, 9.15, -15.6), Vector3(0.3, 9.34, 15.6), DARK_STEEL)
	for side: float in [-1.0, 1.0]:
		_add_block("concrete", Vector3(side * 8.1 - 0.15, -4.0, -15.1), Vector3(side * 8.1 + 0.15, 0.9, 15.1), PALE)
		_add_block("steel", Vector3(side * 8.55 - 0.13, 5.72, -15.6), Vector3(side * 8.55 + 0.13, 5.92, 15.6), GALVANISED)
		_windows(_wall(Vector3(side * 8.0, 0, 15.0 * side), -90.0 * side) * Transform3D(Basis.IDENTITY, Vector3(-30.0, 0, 0)), 1.0, 29.0, 6, 3.6, Vector2(2.0, 1.0), 3)
		for z: float in [-15.0, 15.0]:
			_add_block("steel", Vector3(side * 8.0 - 0.14, 0.9, z - 0.14), Vector3(side * 8.0 + 0.14, 5.9, z + 0.14), DARK_STEEL)
	for side: float in [-1.0, 1.0]:
		var z := side * 15.0
		_add_block("concrete", Vector3(-8.2, -4.0, z - 0.12), Vector3(-3.3, 0.9, z + 0.12), PALE)
		_add_block("concrete", Vector3(3.3, -4.0, z - 0.12), Vector3(8.2, 0.9, z + 0.12), PALE)
		for i in 10:
			_add_block("steel", Vector3(-3.0, i * 0.5, z - 0.12), Vector3(3.0, i * 0.5 + 0.48, z + 0.12), Color("#3a4245"))
		for x: float in [-3.15, 3.15]:
			_add_block("steel", Vector3(x - 0.15, -0.2, z - 0.2), Vector3(x + 0.15, 5.2, z + 0.2), YELLOW)
		_add_block("steel", Vector3(-3.3, 5.0, z - 0.2), Vector3(3.3, 5.25, z + 0.2), DARK_STEEL)
	for z: float in [-9.0, 0.0, 9.0]:
		_add_block("steel", Vector3(-0.8, 8.9, z - 0.8), Vector3(0.8, 9.9, z + 0.8), GALVANISED)


func _fuel_tank() -> void:
	_age = 0.7
	_tank_at(Vector3.ZERO, 5.5, 7.0, Color("#8d918d"))


func _ammunition() -> void:
	_age = 0.6
	_add_block("concrete", Vector3(-6, -4, -4), Vector3(6, 0.9, 4), PALE.darkened(0.15))
	for row in 2:
		for column in 4:
			for layer in 2 + (row + column) % 2:
				_crate(Vector3(-5.2 + column * 2.7, 0.92 + layer * 1.05, -2.9 + row * 3.2), Vector3(2.3, 1.0, 2.6), Color("#504f38") if (column + layer) % 2 == 0 else Color("#5f583d"))


## A wooden crate with battens and rope handles on skids.
func _crate(at: Vector3, size: Vector3, colour: Color) -> void:
	_add("boards", _block(at + Vector3(0.03, 0.1, 0.03), at + size - Vector3(0.03, 0.03, 0.03)), colour)
	for x: float in [0.0, 0.5, 1.0]:
		var left := at.x + x * (size.x - 0.12)
		_add_block("boards", Vector3(left, at.y, at.z), Vector3(left + 0.12, at.y + size.y, at.z + size.z), colour.darkened(0.15))
	for y: float in [0.12, size.y - 0.14]:
		_add_block("boards", at + Vector3(0, y, -0.01), at + Vector3(size.x, y + 0.11, size.z + 0.01), colour.darkened(0.08))


# --- Clutter. What can have many colours is white here and coloured where it is put up. ---

## A 20 foot container: walls of ribbed steel in a frame, with doors at the front.
func _container() -> void:
	_age = 0.85
	var w := Color.WHITE
	_add("cladding", _block(Vector3(-1.16, 0.16, -2.98), Vector3(1.16, 2.5, 2.98)), w)
	for x: float in [-1.14, 1.14]:
		for z: float in [-2.95, 2.95]:
			_add_block("steel", Vector3(x - 0.08, 0.0, z - 0.08), Vector3(x + 0.08, 2.59, z + 0.08), w.darkened(0.12))
		for y: float in [0.1, 2.5]:
			_add_block("steel", Vector3(x - 0.06, y - 0.08, -2.95), Vector3(x + 0.06, y + 0.08, 2.95), w.darkened(0.12))
	for z: float in [-2.97, 2.97]:
		for y: float in [0.1, 2.5]:
			_add_block("steel", Vector3(-1.14, y - 0.09, z - 0.06), Vector3(1.14, y + 0.09, z + 0.06), w.darkened(0.12))
	for x: float in [-0.8, -0.35, 0.35, 0.8]: # bars that lock the doors
		_add_rod(Vector3(x, 0.15, -3.05), Vector3(x, 2.45, -3.05), 0.022, GALVANISED)
		_add_block("steel", Vector3(x - 0.05, 1.05, -3.1), Vector3(x + 0.22, 1.1, -3.04), GALVANISED)
	_add_block("steel", Vector3(-0.025, 0.2, -3.03), Vector3(0.025, 2.42, -2.96), RUBBER)


func _barrier() -> void:
	_age = 0.95
	var profile := func(z: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(0.3, -0.1, z), Vector3(0.3, 0.08, z), Vector3(0.13, 0.33, z), Vector3(0.09, 0.86, z), Vector3(0.06, 0.9, z),
				Vector3(-0.06, 0.9, z), Vector3(-0.09, 0.86, z), Vector3(-0.13, 0.33, z), Vector3(-0.3, 0.08, z), Vector3(-0.3, -0.1, z)])
	_add("concrete", _loft([profile.call(-1.48), profile.call(1.48)]), Color.WHITE)


## 3 m of fence along x: a welded mesh, as thin bars, with barbed wire on arms that lean out.
func _fence() -> void:
	_age = 0.2
	for i in 5:
		_add("steel", _block(Vector3(0.05, 0.1 + i * 0.55, -0.006), Vector3(2.95, 0.112 + i * 0.55, 0.006)), GALVANISED.darkened(0.2))
	for i in 24:
		_add("steel", _block(Vector3(0.06 + i * 0.125, 0.05, -0.004), Vector3(0.068 + i * 0.125, 2.4, 0.004)), GALVANISED.darkened(0.2))
	for i in 3:
		_add("steel", _block(Vector3(0, 2.52 + i * 0.13, -0.13 - i * 0.11), Vector3(3.0, 2.53 + i * 0.13, -0.12 - i * 0.11)), GALVANISED.darkened(0.3))


func _fence_post() -> void:
	_add_block("steel", Vector3(-0.035, -0.5, -0.035), Vector3(0.035, 2.45, 0.035), GALVANISED)
	_add_rod(Vector3(0, 2.43, 0), Vector3(0, 2.84, -0.37), 0.022, GALVANISED, 4)
	_add_block("concrete", Vector3(-0.15, -0.5, -0.15), Vector3(0.15, 0.05, 0.15), PALE)


func _wheel(at: Vector3, radius: float, width: float) -> void:
	var tyre := Transform3D(Basis(Vector3.UP, PI * 0.5), at)
	_add("plaster", tyre * _turn(Vector3.ZERO, [[-width * 0.5, radius * 0.6], [-width * 0.5, radius * 0.9], [-width * 0.36, radius], [width * 0.36, radius], [width * 0.5, radius * 0.9], [width * 0.5, radius * 0.6]], 16), RUBBER)
	_add("steel", tyre * _turn(Vector3.ZERO, [[-width * 0.42, 0.0], [-width * 0.42, radius * 0.25], [-width * 0.3, radius * 0.6]], 12), GALVANISED.darkened(0.3))
	_add("steel", tyre * _turn(Vector3.ZERO, [[width * 0.3, radius * 0.6], [width * 0.42, radius * 0.25], [width * 0.42, 0.0]], 12), GALVANISED.darkened(0.3))


## A generator on wheels that powers a parked jet.
func _power_cart() -> void:
	_age = 0.7
	_add_block("steel", Vector3(-0.85, 0.4, -1.4), Vector3(0.85, 1.55, 1.4), YELLOW)
	_add_block("steel", Vector3(-0.9, 0.32, -1.5), Vector3(0.9, 0.45, 1.5), DARK_STEEL)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			_add_block("steel", Vector3(side * 0.86 - 0.02, 0.7 + i * 0.12, 0.1), Vector3(side * 0.86 + 0.02, 0.76 + i * 0.12, 1.2), DARK_STEEL)
		_add_block("steel", Vector3(side * 0.86 - 0.015, 0.6, -1.2), Vector3(side * 0.86 + 0.015, 1.4, -0.1), YELLOW.darkened(0.12))
		for z: float in [-1.0, 1.0]:
			_wheel(Vector3(side * 0.75, 0.3, z), 0.3, 0.2)
	_add_round("steel", _upright(Vector3(0.4, 1.55, 0.8), [[0.0, 0.07], [0.5, 0.07], [0.5, 0.0]], 8), DARK_STEEL, Vector3(0.4, 1.55, 0.8), 0.1)
	_add_rod(Vector3(0, 0.4, -1.5), Vector3(0, 0.55, -2.6), 0.04, DARK_STEEL)
	_add_block("steel", Vector3(-0.3, 1.1, -1.43), Vector3(0.3, 1.45, -1.39), DARK_STEEL)


func _drum(at: Vector3, colour: Color) -> void:
	_add_round("steel", _upright(at, [[0.0, 0.0], [0.0, 0.29], [0.28, 0.29], [0.3, 0.305], [0.32, 0.29], [0.58, 0.29], [0.6, 0.305], [0.62, 0.29], [0.88, 0.29], [0.88, 0.27], [0.86, 0.27], [0.86, 0.0]], 16), colour, at, 0.3)


func _drums() -> void:
	_age = 0.95
	for i in 7:
		_drum(Vector3(-0.95 + (i % 4) * 0.62 + (i / 4) * 0.3, 0.15, -0.3 + (i / 4) * 0.56), [Color("#33475a"), Color("#33475a"), RED, Color("#40493a")][i % 4])
	_pallet(Vector3(0, 0, 0), 2.6, 1.3)


func _pallet(at: Vector3, long: float, deep: float) -> void:
	for i in 7:
		_add_block("boards", at + Vector3(-long * 0.5 + i * long / 7.0, 0.11, -deep * 0.5), at + Vector3(-long * 0.5 + (i + 0.8) * long / 7.0, 0.14, deep * 0.5), Color("#8a7a5f"))
	for z: float in [-deep * 0.5, -0.05, deep * 0.5 - 0.1]:
		_add_block("boards", at + Vector3(-long * 0.5, 0.0, z), at + Vector3(long * 0.48, 0.11, z + 0.1), Color("#75674f"))


func _crates() -> void:
	_age = 0.7
	_pallet(Vector3.ZERO, 2.6, 1.6)
	_crate(Vector3(-1.2, 0.15, -0.7), Vector3(1.1, 0.7, 1.3), Color("#555a42"))
	_crate(Vector3(0.0, 0.15, -0.7), Vector3(1.2, 0.5, 1.3), Color("#555a42"))
	_crate(Vector3(0.05, 0.66, -0.6), Vector3(1.1, 0.5, 1.1), Color("#61603f"))


## A big fire extinguisher on two wheels, as stands by every parked jet.
func _extinguisher() -> void:
	_age = 0.5
	_add_round("steel", _upright(Vector3(0, 0.25, 0), [[0.0, 0.0], [0.03, 0.14], [0.12, 0.18], [0.85, 0.18], [0.97, 0.1], [1.02, 0.04], [1.08, 0.0]], 16), RED, Vector3.ZERO, 0.2)
	for side: float in [-0.27, 0.27]:
		_wheel(Vector3(side, 0.2, 0.12), 0.2, 0.08)
		_add_rod(Vector3(side * 0.8, 0.2, 0.15), Vector3(side * 0.8, 1.35, 0.32), 0.018, DARK_STEEL)
	_add_rod(Vector3(-0.22, 1.35, 0.32), Vector3(0.22, 1.35, 0.32), 0.018, DARK_STEEL)


## Skin over a car's outline seen from the side: z and heights of roof line and floor, narrower above the doors.
func _body(stations: Array, colour: Color, half: float) -> void:
	var rings := []
	for s: Array in stations: # z, top, width share
		var wide: float = half * s[2]
		var top: float = s[1]
		var belt := minf(top, 0.92)
		var upper := wide * (0.97 if top < 1.0 else 0.80)
		rings.append(PackedVector3Array([Vector3(wide * 0.9, 0.28, s[0]), Vector3(wide, 0.42, s[0]), Vector3(wide, belt - 0.08, s[0]), Vector3(wide * 0.97, belt, s[0]),
				Vector3(upper, top - 0.05, s[0]), Vector3(upper * 0.9, top, s[0]), Vector3(-upper * 0.9, top, s[0]), Vector3(-upper, top - 0.05, s[0]),
				Vector3(-wide * 0.97, belt, s[0]), Vector3(-wide, belt - 0.08, s[0]), Vector3(-wide, 0.42, s[0]), Vector3(-wide * 0.9, 0.28, s[0])]))
	_round = 0.6
	_add("plaster", _loft(rings), colour)
	_round = 0.76


## An estate car. Its paint is white, for the colour of the place.
func _car() -> void:
	_age = 0.05
	_body([[-2.25, 0.62, 0.86], [-2.15, 0.78, 0.95], [-1.1, 0.95, 1.0], [-0.45, 1.42, 1.0], [0.0, 1.47, 1.0], [1.6, 1.44, 1.0], [2.05, 1.05, 0.98], [2.25, 0.8, 0.94], [2.3, 0.5, 0.92]], Color.WHITE, 0.9)
	_car_parts(-2.25, 2.3, Vector2(-1.45, 1.35), 0.9, [[-0.95, -0.5, 1.02, 1.36]], [[-0.35, 0.45], [0.53, 1.35]], [1.02, 1.36])


func _van() -> void:
	_age = 0.15
	_body([[-2.55, 0.7, 0.9], [-2.45, 0.95, 0.97], [-1.9, 1.12, 1.0], [-1.1, 1.92, 1.02], [-0.8, 1.98, 1.02], [2.4, 1.98, 1.02], [2.5, 1.9, 1.0]], Color.WHITE, 0.97)
	_car_parts(-2.55, 2.5, Vector2(-1.65, 1.5), 0.97, [[-1.72, -1.16, 1.22, 1.84]], [[-1.0, -0.1]], [1.15, 1.75])


## Panes, lamps, wheels and bumpers. panes: the windscreen as z and height at its foot and top. sides: from and to along z.
func _car_parts(front: float, back: float, axles: Vector2, half: float, panes: Array, sides: Array, heights: Array) -> void:
	for p: Array in panes:
		var foot: float = half * 0.78
		_add("glass", _loft([PackedVector3Array([Vector3(foot, p[2], p[0] - 0.02), Vector3(foot * 0.92, p[3], p[1] - 0.02), Vector3(-foot * 0.92, p[3], p[1] - 0.02), Vector3(-foot, p[2], p[0] - 0.02)]),
				PackedVector3Array([Vector3(foot, p[2], p[0] + 0.1), Vector3(foot * 0.92, p[3], p[1] + 0.1), Vector3(-foot * 0.92, p[3], p[1] + 0.1), Vector3(-foot, p[2], p[0] + 0.1)])]), PANE)
	for side: float in [-1.0, 1.0]:
		for s: Array in sides:
			_add("glass", _block(Vector3(side * half * 0.9 - 0.05, heights[0], s[0]), Vector3(side * half * 0.9 + 0.03, heights[1], s[1])), PANE)
		for z: float in [axles.x, axles.y]:
			_wheel(Vector3(side * (half - 0.1), 0.33, z), 0.33, 0.22)
		_add_block("steel", Vector3(side * half * 0.72 - 0.17, 0.62, front - 0.02), Vector3(side * half * 0.72 + 0.17, 0.74, front + 0.14), WHITE)
		_add_block("steel", Vector3(side * half * 0.78 - 0.1, 0.72, back - 0.12), Vector3(side * half * 0.78 + 0.1, 0.98, back + 0.03), RED)
		_add_block("plaster", Vector3(side * (half + 0.1) - 0.09, heights[0] - 0.04, panes[0][0] + 0.5), Vector3(side * (half + 0.1) + 0.09, heights[0] + 0.12, panes[0][0] + 0.6), RUBBER)
	_add_block("plaster", Vector3(-half * 0.9, 0.3, front - 0.06), Vector3(half * 0.9, 0.5, front + 0.15), RUBBER)
	_add_block("plaster", Vector3(-half * 0.9, 0.32, back - 0.15), Vector3(half * 0.9, 0.52, back + 0.05), RUBBER)
	_add_block("steel", Vector3(-0.26, 0.52, back - 0.05), Vector3(0.26, 0.63, back + 0.06), WHITE)


func _lamp_post() -> void:
	_add_round("steel", _upright(Vector3.ZERO, [[-0.4, 0.1], [0.9, 0.1], [0.95, 0.07], [7.0, 0.05], [7.0, 0.0]], 8), GALVANISED, Vector3.ZERO, 0.1)
	_add_rod(Vector3(0, 6.95, 0), Vector3(0, 7.25, -1.4), 0.035, GALVANISED)
	_add_block("steel", Vector3(-0.14, 7.2, -2.0), Vector3(0.14, 7.32, -1.3), DARK_STEEL)
	_add("lit", _block(Vector3(-0.1, 7.17, -1.95), Vector3(0.1, 7.2, -1.45)), LAMP)


func _cable_drum() -> void:
	_age = 0.8
	var lying := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.75, 0))
	for x: float in [-0.45, 0.4]:
		_add("upright_boards", lying * _turn(Vector3.ZERO, [[x, 0.0], [x, 0.75], [x + 0.06, 0.75], [x + 0.06, 0.0]], 20), Color("#7c6b50"))
	_add("steel", lying * _turn(Vector3.ZERO, [[-0.4, 0.5], [0.4, 0.5]], 20), RUBBER)


func _skip() -> void:
	_age = 1.0
	var ring := func(y: float, grow: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(1.6 + grow, -y, -0.85), Vector3(1.6 + grow, -y, 0.85), Vector3(-1.6 - grow, -y, 0.85), Vector3(-1.6 - grow, -y, -0.85)])
	var up := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	var rings := []
	for s: Array in [[1.35, 0.35], [0.1, -0.15]]:
		rings.append(PackedVector3Array([Vector3(1.6 + s[1], 0.85, -s[0]), Vector3(-1.6 - s[1], 0.85, -s[0]), Vector3(-1.6 - s[1], -0.85, -s[0]), Vector3(1.6 + s[1], -0.85, -s[0])]))
	var skin := _loft(rings, false)
	_add("steel", up * (skin if _volume(_loft(rings)) > 0.0 else _flipped(skin)), Color.WHITE)
	_add("steel", _block(Vector3(-1.8, 1.0, -0.8), Vector3(1.8, 1.05, 0.8)), Color("#3a362e")) # what is in it
	for z: float in [-0.87, 0.87]:
		_add_block("steel", Vector3(-1.97, 1.27, z - 0.05), Vector3(1.97, 1.38, z + 0.05), Color.WHITE)
		for x: float in [-0.8, 0.0, 0.8]:
			_add_block("steel", Vector3(x - 0.05, 0.15, z - 0.05), Vector3(x + 0.05, 1.3, z + 0.05), Color.WHITE)
	for x: float in [-1.95, 1.95]:
		_add_block("steel", Vector3(x - 0.05, 1.27, -0.9), Vector3(x + 0.05, 1.38, 0.9), Color.WHITE)


## The Norwegian flag in a light wind.
func _flagpole() -> void:
	_age = 0.1
	_add_round("plaster", _upright(Vector3.ZERO, [[-0.4, 0.09], [12.0, 0.045], [12.0, 0.08], [12.12, 0.08], [12.16, 0.0]], 10), WHITE, Vector3.ZERO, 0.1)
	# 22 by 16 squares: red 6, white 1, blue 2, white 1, red 12 along it, and red 6, white 1, blue 2, white 1, red 6 down it.
	var along := [0, 6, 7, 9, 10, 14, 18, 22]
	var down := [0, 6, 7, 9, 10, 16]
	var point := func(x: float, y: float) -> Vector3:
		var part := x / 22.0
		return Vector3(0.06 + x * 0.16, 11.9 - y * 0.16 - part * part * 0.5, sin(part * 7.0 + y * 0.05) * 0.28 * part)
	for i in along.size() - 1:
		for j in down.size() - 1:
			var blue: bool = along[i] == 7 or down[j] == 7
			var white: bool = along[i] in [6, 9] or down[j] in [6, 9]
			var colour := Color("#14224d") if blue else WHITE if white else Color("#a3152a")
			var a: Vector3 = point.call(along[i], down[j])
			var b: Vector3 = point.call(along[i + 1], down[j])
			var c: Vector3 = point.call(along[i + 1], down[j + 1])
			var d: Vector3 = point.call(along[i], down[j + 1])
			_age = 0.0
			_add("plaster", PackedVector3Array([a, c, b, a, d, c]), colour)
			_add("plaster", PackedVector3Array([a, b, c, a, c, d]), colour)


## A lit sign by a taxiway; what it says is a decal.
func _taxi_sign() -> void:
	_add_block("steel", Vector3(-1.1, 0.25, -0.12), Vector3(1.1, 1.05, 0.12), Color("#26282a"))
	for x: float in [-0.8, 0.8]:
		_add_rod(Vector3(x, -0.3, 0), Vector3(x, 0.28, 0), 0.04, GALVANISED)
	_add_block("concrete", Vector3(-1.2, -0.4, -0.3), Vector3(1.2, 0.03, 0.3), PALE)


## The stand of a runway light. The bulb itself glows apart from it.
func _runway_light() -> void:
	_add_round("steel", _upright(Vector3.ZERO, [[-0.4, 0.14], [0.02, 0.14], [0.05, 0.05], [0.3, 0.045], [0.32, 0.11], [0.38, 0.11], [0.38, 0.0]], 10), YELLOW, Vector3.ZERO, 0.1)


func _cone() -> void:
	_age = 0.3
	var orange := Color("#b8430f")
	_add_block("plaster", Vector3(-0.2, 0.0, -0.2), Vector3(0.2, 0.045, 0.2), RUBBER)
	for s: Array in [[0.04, 0.155, 0.3, 0.105, orange], [0.3, 0.107, 0.45, 0.077, WHITE], [0.45, 0.075, 0.72, 0.028, orange]]:
		_add_round("plaster", _upright(Vector3.ZERO, [[s[0], s[1]], [s[2], s[3]], [s[2], 0.0]], 14), s[4], Vector3.ZERO, 0.1)


## An army truck, 8 m long, with a fuel tank or a canvas cover.
func _truck(fuel: bool) -> void:
	_age = 0.6
	var green := Color("#414a37")
	for x: float in [-0.45, 0.45]:
		_add_block("steel", Vector3(x - 0.09, 0.75, -3.9), Vector3(x + 0.09, 1.02, 3.95), DARK_STEEL)
	# Cab: door lines, panes, mirrors, grille, lamps and steps.
	_round = 0.6
	_add("steel", _loft([_box_ring(-3.98, 1.17, 1.75, 0.75), _box_ring(-3.92, 1.22, 1.95, 0.72), _box_ring(-3.62, 1.2, 2.95, 0.72), _box_ring(-3.5, 1.16, 3.05, 0.72), _box_ring(-1.95, 1.16, 3.05, 0.72), _box_ring(-1.88, 1.12, 2.98, 0.76)]), green)
	_round = 0.76
	_add("glass", _loft([PackedVector3Array([Vector3(1.05, 2.0, -3.94), Vector3(1.0, 2.82, -3.69), Vector3(-1.0, 2.82, -3.69), Vector3(-1.05, 2.0, -3.94)]),
			PackedVector3Array([Vector3(1.05, 2.0, -3.8), Vector3(1.0, 2.82, -3.55), Vector3(-1.0, 2.82, -3.55), Vector3(-1.05, 2.0, -3.8)])]), PANE)
	for side: float in [-1.0, 1.0]:
		_add("glass", _block(Vector3(side * 1.19 - 0.02, 2.0, -3.4), Vector3(side * 1.19 + 0.02, 2.75, -2.45)), PANE)
		_add_block("steel", Vector3(side * 1.2 - 0.02, 0.95, -3.45), Vector3(side * 1.2 + 0.02, 1.93, -2.4), green.darkened(0.1))
		_add_block("steel", Vector3(side * 1.42 - 0.1, 2.0, -3.75), Vector3(side * 1.42 + 0.1, 2.5, -3.68), DARK_STEEL)
		_add_rod(Vector3(side * 1.2, 2.5, -3.6), Vector3(side * 1.42, 2.45, -3.7), 0.02)
		_add_block("steel", Vector3(side * 0.9 - 0.18, 0.85, -4.06), Vector3(side * 0.9 + 0.18, 1.08, -3.95), WHITE)
		_add_block("steel", Vector3(side * 1.05 - 0.2, 0.45, -3.3), Vector3(side * 1.05 + 0.2, 0.55, -2.5), DARK_STEEL)
		for z: float in [-2.9, 1.55, 2.95]:
			_wheel(Vector3(side * 1.02, 0.55, z), 0.55, 0.38)
			_add_block("steel", Vector3(side * 1.05 - 0.22, 1.16, z - 0.65), Vector3(side * 1.05 + 0.22, 1.21, z + 0.65), green.darkened(0.15))
		_add_block("steel", Vector3(side * 0.95 - 0.25, 0.55, -0.9), Vector3(side * 0.95 + 0.25, 1.05, 0.5), green.darkened(0.2)) # tank and tool box
	for i in 5:
		_add_block("steel", Vector3(-0.6, 1.12 + i * 0.11, -4.03), Vector3(0.6, 1.18 + i * 0.11, -3.95), DARK_STEEL)
	_add_block("steel", Vector3(-1.2, 0.55, -4.12), Vector3(1.2, 0.8, -3.9), DARK_STEEL)
	if fuel:
		var ring := func(z: float, share: float) -> PackedVector3Array: return _ring(z, 0.0, 1.16 * share, 2.15 + 0.92 * share, 2.15 - 0.92 * share, 2.5, 24)
		_add_round("steel", _loft([ring.call(-1.6, 0.7), ring.call(-1.5, 0.95), ring.call(-1.4, 1.0), ring.call(3.75, 1.0), ring.call(3.85, 0.95), ring.call(3.95, 0.7)]), green, Vector3(0, 2.15, 0), 1.1, Vector3.BACK)
		for z: float in [-0.4, 1.2, 2.8]:
			_add_round("steel", _loft([ring.call(z - 0.05, 1.0), ring.call(z - 0.03, 1.025), ring.call(z + 0.03, 1.025), ring.call(z + 0.05, 1.0)], false), green.darkened(0.2), Vector3(0, 2.15, 0), 1.1, Vector3.BACK)
			_add_round("steel", _upright(Vector3(0, 3.05, z), [[0.0, 0.28], [0.1, 0.28], [0.14, 0.0]], 12), green.darkened(0.2), Vector3(0, 3.05, z), 0.3)
		_add_block("steel", Vector3(-0.35, 3.04, -1.3), Vector3(0.35, 3.08, 3.7), GALVANISED.darkened(0.3))
		_add_block("steel", Vector3(-0.9, 1.0, 3.95), Vector3(0.9, 2.0, 4.15), green.darkened(0.15)) # pumps
		_add_rod(Vector3(-0.5, 1.5, 4.2), Vector3(0.5, 1.5, 4.2), 0.13, RUBBER, 10)
	else:
		_add_block("steel", Vector3(-1.22, 1.05, -1.65), Vector3(1.22, 1.75, 3.95), green)
		for i in 6:
			for side: float in [-1.23, 1.23]:
				_add_block("steel", Vector3(side - 0.03, 1.05, -1.6 + i * 1.1), Vector3(side + 0.03, 1.77, -1.5 + i * 1.1), green.darkened(0.2))
		var rings := []
		for i in 11: # canvas that sags between its hoops
			var sag := 0.05 if i % 2 == 1 else 0.0
			rings.append(_ring(-1.6 + i * 0.55, 0.0, 1.2 - sag, 3.15 - sag, 1.3, 5.0, 20))
		_add("plaster", _loft(rings), green.lightened(0.06))


# --- Beside Norwegian roads ---

## Snow poles mark the road for the ploughs.
func _snow_pole() -> void:
	_age = 0.2
	_add_round("plaster", _upright(Vector3.ZERO, [[-0.3, 0.025], [1.9, 0.022], [1.9, 0.0]], 6), Color("#a83c10"), Vector3.ZERO, 0.1)
	for y: float in [1.35, 1.65]:
		_add_round("plaster", _upright(Vector3.ZERO, [[y, 0.03], [y + 0.14, 0.03]], 6), WHITE, Vector3.ZERO, 0.1)


## 4 m of steel rail along z. The road is towards -x.
func _guard_rail() -> void:
	_age = 0.45
	var outline := func(z: float) -> PackedVector3Array:
		var ring := PackedVector3Array()
		for p: Array in [[0.0, 0.46], [0.07, 0.52], [0.07, 0.56], [0.0, 0.61], [0.0, 0.65], [0.07, 0.7], [0.07, 0.74], [0.0, 0.8]]:
			ring.append(Vector3(-p[0], p[1], z))
		for p: Array in [[0.0, 0.8], [0.0, 0.46]]:
			ring.append(Vector3(0.015, p[1], z))
		return ring
	var rail := _loft([outline.call(-2.0), outline.call(2.0)])
	_add("steel", rail if _volume(rail) > 0.0 else _flipped(rail), GALVANISED)
	for z: float in [-1.0, 1.0]:
		_add_block("steel", Vector3(0.015, -0.5, z - 0.05), Vector3(0.12, 0.72, z + 0.05), GALVANISED.darkened(0.15))


func _power_pole() -> void:
	_age = 0.6
	_add_round("upright_boards", _upright(Vector3.ZERO, [[-1.0, 0.16], [9.5, 0.1], [9.55, 0.0]], 10), Color("#55483a"), Vector3.ZERO, 0.15)
	_add_block("boards", Vector3(-1.3, 8.9, -0.08), Vector3(1.3, 9.05, 0.08), Color("#55483a"))
	for x: float in [-1.15, 0.0, 1.15]:
		var foot := Vector3(x, 9.05 if x != 0.0 else 9.5, 0)
		_add_round("plaster", _upright(foot, [[0.0, 0.03], [0.1, 0.03], [0.1, 0.07], [0.16, 0.05], [0.18, 0.07], [0.26, 0.05], [0.3, 0.0]], 8), Color("#4a2a1d"), foot, 0.1)
	for side: float in [-1.0, 1.0]:
		_add_rod(Vector3(side * 0.9, 8.9, 0), Vector3(0, 8.2, 0), 0.025, GALVANISED)


## Three wires over 1 m of z, to be drawn out from pole to pole. They hang through at the middle.
func _wires() -> void:
	_age = 0.0
	for x: float in [-1.15, 0.0, 1.15]:
		var high := 9.35 if x != 0.0 else 9.8
		for i in 8:
			var at := func(k: int) -> Vector3:
				var part := k / 8.0
				return Vector3(x, high - 3.2 * part * (1.0 - part), part)
			var a: Vector3 = at.call(i)
			var b: Vector3 = at.call(i + 1)
			for thick: Vector3 in [Vector3(0.012, 0, 0), Vector3(0, 0.012, 0)]:
				_add("steel", PackedVector3Array([a - thick, a + thick, b + thick, a - thick, b + thick, b - thick]), RUBBER)
				_add("steel", PackedVector3Array([a - thick, b + thick, a + thick, a - thick, b - thick, b + thick]), RUBBER)


## Hay wrapped in white plastic, as lies on every Norwegian field.
func _bale() -> void:
	_age = 0.0
	var lying := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.6, 0))
	_add("plaster", lying * _turn(Vector3.ZERO, [[-0.62, 0.0], [-0.6, 0.35], [-0.56, 0.54], [-0.46, 0.62], [0.0, 0.645], [0.46, 0.62], [0.56, 0.54], [0.6, 0.35], [0.62, 0.0]], 18), Color("#b9bcb8"))


func _mailboxes() -> void:
	_age = 0.5
	for x: float in [-0.75, 0.75]:
		_add_block("boards", Vector3(x - 0.05, -0.4, -0.05), Vector3(x + 0.05, 1.15, 0.05), Color("#6b5c46"))
	_add_block("boards", Vector3(-0.95, 1.1, -0.15), Vector3(0.95, 1.15, 0.2), Color("#6b5c46"))
	for i in 4:
		var x := -0.72 + i * 0.47
		_add_block("steel", Vector3(x - 0.19, 1.15, -0.16), Vector3(x + 0.19, 1.45, 0.2), [Color("#2c4a35"), Color("#8c2a22"), Color("#2c4a35"), Color("#33383c")][i])
		_add_block("steel", Vector3(x - 0.2, 1.43, -0.2), Vector3(x + 0.2, 1.48, 0.22), [Color("#2c4a35"), Color("#8c2a22"), Color("#2c4a35"), Color("#33383c")][i].darkened(0.2))


## A yellow signpost; its back is bare metal.
func _road_sign() -> void:
	for x: float in [-0.8, 0.8]:
		_add_rod(Vector3(x, -0.4, 0.06), Vector3(x, 2.9, 0.06), 0.035, GALVANISED, 8)
	_add_block("steel", Vector3(-1.15, 1.9, -0.02), Vector3(1.15, 2.85, 0.02), RUBBER)
	_add("plaster", _block(Vector3(-1.1, 1.95, -0.026), Vector3(1.1, 2.8, -0.02)), Color("#c9981a"))
	for y: float in [2.15, 2.5]: # two lines of writing, too far off to read
		_add("plaster", _block(Vector3(-0.9, y, -0.029), Vector3(0.35, y + 0.14, -0.026)), RUBBER)
		_add("plaster", _block(Vector3(0.65, y, -0.029), Vector3(0.9, y + 0.14, -0.026)), RUBBER)


func _tow_bar() -> void:
	_age = 0.7
	_add_rod(Vector3(0, 0.3, -2.2), Vector3(0, 0.3, 2.0), 0.05, YELLOW, 8)
	for side: float in [-1.0, 1.0]:
		_add_rod(Vector3(0, 0.3, -1.6), Vector3(side * 0.35, 0.3, -2.3), 0.035, YELLOW)
		_wheel(Vector3(side * 0.35, 0.16, 0.4), 0.16, 0.09)
	_add_rod(Vector3(-0.35, 0.16, 0.4), Vector3(0.35, 0.16, 0.4), 0.025, DARK_STEEL)


## Steps for working on a jet.
func _work_stand() -> void:
	_age = 0.7
	_add_block("steel", Vector3(-0.6, 1.5, -0.7), Vector3(0.6, 1.57, 0.5), GALVANISED)
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.65, 0.45]:
			_add_rod(Vector3(x, 0.1, z), Vector3(x, 1.5, z), 0.03, YELLOW)
			_add_rod(Vector3(x, 1.5, z), Vector3(x, 2.5, z), 0.022, YELLOW)
			_wheel(Vector3(x, 0.1, z), 0.1, 0.06)
		for y: float in [2.0, 2.5]:
			_add_rod(Vector3(x, y, -0.65), Vector3(x, y, 0.45), 0.02, YELLOW)
		_add_rod(Vector3(x, 0.05, 1.7), Vector3(x, 1.55, 0.5), 0.035, YELLOW)
		_add_rod(Vector3(x, 1.0, 1.7), Vector3(x, 2.5, 0.5), 0.022, YELLOW)
	for i in 5:
		_add_block("steel", Vector3(-0.55, 0.3 + i * 0.25, 1.4 - i * 0.2), Vector3(0.55, 0.33 + i * 0.25, 1.62 - i * 0.2), GALVANISED)


func _chocks() -> void:
	for z: float in [-0.45, 0.45]:
		_add("plaster", _loft([PackedVector3Array([Vector3(0.3, 0, z - 0.12), Vector3(0.3, 0.16, z), Vector3(0.3, 0, z + 0.12)]), PackedVector3Array([Vector3(-0.3, 0, z - 0.12), Vector3(-0.3, 0.16, z), Vector3(-0.3, 0, z + 0.12)])]), YELLOW)
	_add_rod(Vector3(0.32, 0.03, -0.45), Vector3(0.32, 0.03, 0.45), 0.015, RUBBER, 4)
