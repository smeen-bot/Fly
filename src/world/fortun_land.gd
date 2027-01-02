class_name FortunLand
extends Terrain
## The valley from Skjolden to Fortun, and three like it, as rows side by side that loop into each other: the end of each leads
## into the start of the next, and the last into the first. Along the rows is +X, across them +Z.
## Past the ends and sides the rows go on as copies in the same order, one step further for every row across. So the land looks
## the same all around after a jump() from the end of one row to the start of the next, or over the mountains past the outer rows.
## Made by tools/maps/fortun.py, which has the same numbers.

const ROWS_FILE := "res://assets/maps/fortun.res"
const ROWS := 4
const GRID := 12.0
## Points of one period of each row: 19,968 by 7,680 m.
const POINTS := Vector2i(1664, 640)
const PERIOD := Vector2(1664 * GRID, 640 * GRID)
## Length of the stretch that all rows start and end with.
const SHARED := 3072.0
## The corner of the first row. The rows lie in the middle of the drawn land and clear of Sola's runways, which are at fixed places.
const START := Vector2(-(PERIOD.x + SHARED) * 0.5, -9216.0)
const JUMP_AT := SHARED * 0.5
## Terrain3D's regions along x and z, of Terrain.REGION points each, and the corner of the first.
const REGIONS := Vector2i(6, 7)
const CORNER := Vector2(-3 * REGION * GRID, -3 * REGION * GRID)
## The fjord's middle on either side of the jump, in metres from its row's corner: the corners of LEAD_IN in fortun.py. In between it
## runs straight across the row, so that nobody jumps while they can still see around a bend.
const LEG: Array[Vector2] = [Vector2(1330.0, 5130.0), Vector2(1742.0, 2550.0)]
## How far houses are drawn, in metres, and so how far out they need copies.
const TOWN_SEEN := 12000.0
## And rivers. Beyond this the ground's colour stands in for them.
const RIVERS_SEEN := 9000.0

var _data: FortunRows
var _tiles: Array[PackedFloat32Array] = []
var _strip: Airbase.Strip


## Where to move something at this point to: nothing until it passes the jump at either end of its row, or the side of the outer rows.
static func jump_from(at: Vector3) -> Vector3:
	var by := Vector3.ZERO
	var line := jump_line(at.z)
	if at.x >= line + PERIOD.x:
		by = Vector3(-PERIOD.x, 0.0, PERIOD.y)
	elif at.x < line:
		by = Vector3(PERIOD.x, 0.0, -PERIOD.y)
	var row := floori((at.z + by.z - START.y) / PERIOD.y)
	by.z -= floorf(row / float(ROWS)) * ROWS * PERIOD.y
	return by


## The jump at the start of a row, as the x it is at for this z. It crosses the fjord at a right angle, and bends back over the
## mountains to stay inside the shared stretch.
static func jump_line(z: float) -> float:
	var middle := (LEG[0] + LEG[1]) * 0.5
	var aside := fposmod(z - START.y, PERIOD.y) - middle.y
	var leg := LEG[1] - LEG[0]
	return START.x + JUMP_AT + clampf(-aside * leg.y / leg.x, -700.0, 700.0)


## The row a point is in, from 0 to ROWS - 1.
static func row_at(at: Vector3) -> int:
	var copy := copy_at(at)
	return posmod(copy.x + copy.y, ROWS)


## Which copy of a row a point is in: periods along and across from the first row.
static func copy_at(at: Vector3) -> Vector2i:
	return Vector2i(floori((at.x - START.x) / PERIOD.x), floori((at.z - START.y) / PERIOD.y))


## From a place to the one of its copies that is nearest to a point. The nearest two are never both closer than 10 km.
static func to_nearest(place: Vector3, to: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var closest := INF
	for along in range(-2, 3):
		for across in range(-1, 2):
			var by := Vector3(along * PERIOD.x, 0.0, (across * ROWS - along) * PERIOD.y)
			var gap := (place + by - to) * Vector3(1.0, 0.0, 1.0)
			if gap.length_squared() < closest:
				closest = gap.length_squared()
				best = by
	return best


## Reads the rows. Only needed directly when there is no tree, as in tests.
func generate() -> void:
	_data = load(ROWS_FILE)
	peak = 0.0
	_tiles.clear()
	for row in _data.rows:
		_tiles.append(row.heights.get_data().to_float32_array())
		peak = maxf(peak, Array(_tiles[-1]).max())
	var at := _data.strip
	_strip = Airbase.Strip.new(Vector3(START.x + at.x, at.y, START.y + at.z), at.w, [], RoadStrip.PAVED, RoadStrip.LEVELLED, 0.0)


func height_at(x: float, z: float) -> float:
	x -= START.x
	z -= START.y
	var along := floori(x / PERIOD.x)
	var across := floori(z / PERIOD.y)
	# Back to the row's own corner first, so that all copies give the same to the last bit.
	x = (x - along * PERIOD.x) / GRID
	z = (z - across * PERIOD.y) / GRID
	var column := int(x)
	var row := int(z)
	var u := x - column
	var v := z - row
	var here := 0.0
	var right := _point(along, across, column + 1, row)
	var below := _point(along, across, column, row + 1)
	if u + v < 1.0: # two triangles per square, as in Terrain
		here = _point(along, across, column, row)
		here += (right - here) * u + (below - here) * v
	else:
		here = _point(along, across, column + 1, row + 1)
		here += (below - here) * (1.0 - u) + (right - here) * (1.0 - v)
	return maxf(here, 0.0)


func highest_drawn_at(x: float, z: float) -> float:
	return _highest_drawn(x, z, GRID, START)


## The height at a point of the copy this many periods along and across, or of the next copy if it is just past the end.
func _point(along: int, across: int, column: int, row: int) -> float:
	if column == POINTS.x:
		column = 0
		along += 1
	if row == POINTS.y:
		row = 0
		across += 1
	return _tiles[posmod(along + across, ROWS)][row * POINTS.x + column]


func wood_at(x: float, z: float) -> float:
	x -= START.x
	z -= START.y
	var tile := posmod(floori(x / PERIOD.x) + floori(z / PERIOD.y), ROWS)
	return _data.rows[tile].woods.get_pixel(int(fposmod(x, PERIOD.x) / GRID), int(fposmod(z, PERIOD.y) / GRID)).r


func pavement_at(point: Vector3) -> float:
	return _strip.middle.y if _strip.is_paved(point.x, point.z) else -INF


func surface_at(point: Vector3) -> float:
	return maxf(pavement_at(point), highest_drawn_at(point.x, point.z))


func building_at(point: Vector3) -> bool:
	# On the copy that the buildings were put up on.
	var x := point.x - START.x
	var z := point.z - START.y
	var row := posmod(floori(x / PERIOD.x) + floori(z / PERIOD.y), ROWS)
	var city := get_node_or_null("City%d" % (row + 1)) as City
	return city != null and city.holds(Vector3(START.x + fposmod(x, PERIOD.x), point.y, START.y + row * PERIOD.y + fposmod(z, PERIOD.y)))


## The highway strip in the first row.
func strip() -> Airbase.Strip:
	return _strip


func _strips() -> Array[Airbase.Strip]:
	return [_strip]


## The road through a row on the map, up the valley, from the start of the shared stretch to the end of the next one.
func road(row: int) -> PackedVector2Array:
	return Transform2D(0.0, START + Vector2(0.0, row * PERIOD.y)) * _data.roads[row]


## The rivers and streams of a row, as in FortunRows, but on the map.
func rivers(row: int) -> PackedVector4Array:
	var found := _data.rivers[row].duplicate()
	for i in found.size():
		found[i] += Vector4(START.x, 0.0, START.y + row * PERIOD.y, 0.0)
	return found


## The corner of every copy of a row within reach metres of where the player can be, measured from the first one's.
static func copies(row: int, reach: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for along in range(-3, 4):
		for across in range(-ROWS, 2 * ROWS):
			if posmod(along + across, ROWS) == row and along * PERIOD.x < PERIOD.x + SHARED + reach and (along + 1) * PERIOD.x > -reach \
					and across * PERIOD.y < ROWS * PERIOD.y + reach and (across + 1) * PERIOD.y > -reach:
				found.append(Vector3(along * PERIOD.x, 0.0, across * PERIOD.y))
	return found


## True if something this wide around a point can come within reach metres of the player.
static func is_in_reach(at: Vector3, wide: float, reach: float) -> bool:
	return Rect2(START, Vector2(PERIOD.x + SHARED, ROWS * PERIOD.y)).grow(reach + wide).has_point(Vector2(at.x, at.z))


## One picture of all the land that is drawn, from those of the rows.
func _spread(tiles: Array[Image]) -> Image:
	var size := tiles[0].get_size()
	var finer := POINTS.x / size.x
	var whole := Image.create(REGIONS.x * REGION / finer, REGIONS.y * REGION / finer, false, tiles[0].get_format())
	var first := Vector2i((START - CORNER) / GRID) / finer
	for along in range(-2, 4):
		for across in range(-4, 9):
			whole.blit_rect(tiles[posmod(along + across, ROWS)], Rect2i(Vector2i.ZERO, size), first + Vector2i(along, across) * size)
	return whole


func _add_ground() -> void:
	var heights: Array[Image] = []
	var colours: Array[Image] = []
	for row in _data.rows:
		heights.append(row.heights)
		colours.append(row.ground.duplicate())
		_clear_buildings(colours[-1], row.buildings, Vector2.ZERO, GRID)
		_clear_road(colours[-1], Road.along(_data.roads[colours.size() - 1], 12), Vector2.ZERO, GRID)
	_lay_ground(_spread(heights), _spread(colours), GRID, CORNER)


## The sea knows its depth at every other point, which takes a quarter of the memory.
func _add_sea() -> void:
	var depths: Array[Image] = []
	for row in _data.rows:
		var half: Image = row.heights.duplicate()
		half.resize(POINTS.x / 2, POINTS.y / 2, Image.INTERPOLATE_BILINEAR)
		depths.append(half)
	# The points are the middles of pixels.
	$Sea.seabed = TidewaterSeabed.create_from_image(_spread(depths), CORNER - Vector2.ONE * GRID * 0.5, Vector2(REGIONS * REGION) * GRID)
	_add_rivers()


func _add_rivers() -> void:
	var look := River.look(_texture("Ripples", Color.BLACK, Color.WHITE, 1.0, 5))
	for row in ROWS:
		for mesh in River.meshes(self, rivers(row)):
			var middle := mesh.get_aabb().get_center()
			var wide := mesh.get_aabb().size.length() * 0.5
			for by in copies(row, RIVERS_SEEN):
				by.z -= row * PERIOD.y
				if is_in_reach(by + middle, wide, RIVERS_SEEN):
					var river := MeshInstance3D.new()
					river.mesh = mesh
					river.material_override = look
					river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					river.position = by
					river.visibility_range_end = RIVERS_SEEN + wide
					river.add_to_group("rivers")
					add_child(river)


func _add_trees() -> void:
	var forest := FortunForest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.plant(self)


func _add_city() -> void:
	for row in ROWS:
		var corner := Vector2(START.x, START.y + row * PERIOD.y)
		var buildings := _data.rows[row].buildings.duplicate()
		for i in range(0, buildings.size(), City.STRIDE):
			buildings[i] += corner.x
			buildings[i + 1] += corner.y
		var city := City.new()
		city.name = "City%d" % (row + 1)
		add_child(city)
		city.raise(self, buildings, true)
		for node: MultiMeshInstance3D in city.get_children():
			node.visibility_range_end = TOWN_SEEN
			for by in copies(row, TOWN_SEEN):
				by.z -= row * PERIOD.y
				if by != Vector3.ZERO and is_in_reach(by + node.multimesh.get_instance_transform(0).origin, City.CHUNK, TOWN_SEEN):
					var copy: MultiMeshInstance3D = node.duplicate()
					copy.position = by
					city.add_child(copy)


## The road through each row, and what stands beside it. All of it is the same from the start of every row, so that it stays the same over a jump.
func _add_roads() -> void:
	var taken := func(x: float, z: float) -> bool: return _strip.is_paved(x, z)
	for row in ROWS:
		var line := road(row)
		var end := line.size() - 1
		while line[end - 1].x > START.x + PERIOD.x: # back to where the next row starts
			end -= 1
		var points := Road.along(line.slice(0, end + 1), 12)
		var nodes: Array[GeometryInstance3D] = []
		nodes.append_array(Road.meshes(points, highest_drawn_at, taken))
		var beside := Roadside.along(self, points)
		for kind: String in beside:
			nodes.append_array(Clutter.scatter(self, kind, beside[kind], Roadside.SEEN[kind]))
		for node in nodes:
			if node.get_parent() == null:
				add_child(node)
			var middle := node.position + node.get_aabb().get_center()
			for by in copies(row, Road.SEEN):
				by.z -= row * PERIOD.y
				if by != Vector3.ZERO and is_in_reach(by + middle, node.get_aabb().size.length() * 0.5, Road.SEEN):
					var copy: GeometryInstance3D = node.duplicate()
					copy.position += by
					add_child(copy)
