class_name Terrain
extends Node3D
## The real land around Stavanger, in a winter without snow, made by tools/maps.
## The same heights drive ground collision and the ground that the Terrain3D add-on draws.

const CELLS := 320
const CELL_SIZE := 128.0
const HALF_SIZE := CELLS * CELL_SIZE * 0.5
## No ground is higher.
const PEAK := 850.0
## Points of the height map per cell.
const FINER := 9
const SPACING := CELL_SIZE / FINER
const FINE_WIDTH := (CELLS + 1) * FINER
const SEA_FLOOR := -60.0
## Terrain3D keeps the ground in square regions. This many points along one, and along the 4 x 4 that hold our map.
const REGION := 1024
const DRAWN := REGION * 4
const TEXTURE_SIZE := 512
const TEXTURES := "res://assets/textures/ground/%s.png"
## The alpha of the ground's colour where GroundCover leaves out what is big. Elsewhere it is 0.5, and less in lakes.
const CLEARED := 0.75
## The same where not even grass grows: on main roads.
const ROAD := 1.0
const SHORE := Color("#8a8d92")
const LAND := "res://assets/maps/stavanger.res"
## Makes the trees come out the same every time.
const SEED := 7

## No ground of this land is higher.
var peak := PEAK

## The heights of all points. The first one is half a cell (FINER / 2 points) outside the map.
var _fine := PackedFloat32Array()
var _land: RealLand


func _ready() -> void:
	generate()
	_add_ground()
	_add_sea()
	_add_trees()
	_add_city()
	_add_roads()
	_add_ground_cover()


## Reads the heights, and levels the ground around the runways. Only needed directly when there is no tree, as in tests.
func generate() -> void:
	_land = load(LAND)
	_fine = _land.heights.get_data().to_float32_array()
	for strip in Airbase.strips():
		var around := Rect2(strip.middle.x, strip.middle.z, 0.0, 0.0).grow(strip.levelled.size.length() * 0.6 + strip.slopes)
		for row in range(int((around.position.y + HALF_SIZE) / SPACING), int((around.end.y + HALF_SIZE) / SPACING)):
			for column in range(maxi(int((around.position.x + HALF_SIZE) / SPACING), 0), int((around.end.x + HALF_SIZE) / SPACING)):
				var i := row * FINE_WIDTH + column
				_fine[i] = strip.level((column - FINER / 2) * SPACING - HALF_SIZE, (row - FINER / 2) * SPACING - HALF_SIZE, _fine[i])


## The share of the ground that woods cover at a point, from 0 to 1.
func wood_at(x: float, z: float) -> float:
	return _land.woods.get_pixel(int((x + HALF_SIZE) / SPACING + FINER / 2 + 0.5), int((z + HALF_SIZE) / SPACING + FINER / 2 + 0.5)).r


## Height in metres of the ground, or of the sea surface (0) where that is higher.
func height_at(x: float, z: float) -> float:
	if absf(x) >= HALF_SIZE or absf(z) >= HALF_SIZE:
		return 0.0
	var column := (x + HALF_SIZE) / SPACING + FINER / 2
	var row := (z + HALF_SIZE) / SPACING + FINER / 2
	var u := column - floorf(column)
	var v := row - floorf(row)
	var index := int(row) * FINE_WIDTH + int(column)
	var here := _fine[index]
	var right := _fine[index + 1]
	var below := _fine[index + FINE_WIDTH]
	var across := _fine[index + FINE_WIDTH + 1]
	# Two triangles per square, as Terrain3D draws them.
	var height := here + (right - here) * u + (below - here) * v if u + v < 1.0 \
			else across + (below - across) * (1.0 - u) + (right - across) * (1.0 - v)
	return maxf(height, 0.0)


## The most that the drawn ground can be high at a point: Terrain3D splits some squares along the other diagonal than height_at().
func highest_drawn_at(x: float, z: float) -> float:
	return _highest_drawn(x, z, SPACING, Vector2(-HALF_SIZE, -HALF_SIZE))


func _highest_drawn(x: float, z: float, spacing: float, corner: Vector2) -> float:
	var u := fposmod(x - corner.x, spacing)
	var v := fposmod(z - corner.y, spacing)
	var first := height_at(x - u, z - v)
	var last := height_at(x - u + spacing, z - v + spacing)
	var side := height_at(x - u + spacing, z - v) if u > v else height_at(x - u, z - v + spacing)
	u /= spacing
	v /= spacing
	return maxf(height_at(x, z), first + (side - first) * maxf(u, v) + (last - side) * minf(u, v))


## Height of the pavement at a point seen from above, or -INF off it.
func pavement_at(point: Vector3) -> float:
	return Airbase.pavement_at(point)


## Height of what one would stand on at a point seen from above: the pavement, or the ground as it is drawn. 0 is water.
func surface_at(point: Vector3) -> float:
	return maxf(pavement_at(point), height_at(point.x, point.z))


## The ground below a point as a plane. The edge of the pavement is no slope.
func ground_below(point: Vector3) -> Plane:
	var up := Vector3.UP
	if pavement_at(point) == -INF:
		up = Vector3(height_at(point.x - 1.0, point.z) - height_at(point.x + 1.0, point.z), 2.0,
				height_at(point.x, point.z - 1.0) - height_at(point.x, point.z + 1.0)).normalized()
	return Plane(up, Vector3(point.x, surface_at(point), point.z))


## True inside a building.
func building_at(point: Vector3) -> bool:
	var city := get_node_or_null("City") as City
	return Airbase.building_at(point) or city != null and city.holds(point)


## True if no ground stands between two points.
func clear_between(from: Vector3, to: Vector3) -> bool:
	if minf(from.y, to.y) > peak:
		return true
	var steps := int(from.distance_to(to) / CELL_SIZE)
	for i in range(1, steps):
		var point := from.lerp(to, float(i) / steps)
		if point.y < height_at(point.x, point.z):
			return false
	return true


## Where a line from a point first meets the ground or the sea, or INF if it does not within reach metres.
func meet(from: Vector3, way: Vector3, reach: float) -> Vector3:
	var clear := 0.0
	var gone := 0.0
	while gone < reach:
		var at := from + way * gone
		var above := at.y - height_at(at.x, at.z)
		if above <= 0.0:
			for i in 16: # halve the last step until it is centimetres
				var middle := (clear + gone) * 0.5
				at = from + way * middle
				if at.y > height_at(at.x, at.z):
					clear = middle
				else:
					gone = middle
			return from + way * gone
		if way.y >= 0.0 and at.y > peak:
			break
		clear = gone
		gone += maxf(above * 0.3, 5.0) # slopes are gentle enough not to be stepped over
	return Vector3.INF


## Draws the detailed ground around a node instead of around the camera, for looking far away. null for the camera.
func detail_around(node: Node3D) -> void:
	$Ground.clipmap_target = node


func _add_ground() -> void:
	var heights := Image.create_from_data(FINE_WIDTH, FINE_WIDTH, false, Image.FORMAT_RF, _fine.to_byte_array())
	var ground: Image = _land.ground.duplicate()
	_clear_buildings(ground, _land.buildings, Vector2.ONE * (HALF_SIZE + FINER / 2 * SPACING), SPACING)
	var near: Array[Rect2] = [Rect2(CoastRoad.ROUTE[0], Vector2.ZERO)]
	for corner in CoastRoad.ROUTE:
		near[0] = near[0].expand(corner)
	near[0] = near[0].grow(CoastRoad.LINE_CLEAR)
	for strip in Airbase.strips():
		near.append(Rect2(strip.middle.x, strip.middle.z, 0.0, 0.0).grow(strip.levelled.size.length() * 0.6))
	for around in near:
		for row in range(int((around.position.y + HALF_SIZE) / SPACING), int((around.end.y + HALF_SIZE) / SPACING)):
			for column in range(maxi(int((around.position.x + HALF_SIZE) / SPACING), 0), int((around.end.x + HALF_SIZE) / SPACING)):
				if Forest.is_open((column - FINER / 2) * SPACING - HALF_SIZE, (row - FINER / 2) * SPACING - HALF_SIZE):
					_clear(ground, column, row)
	_clear_road(ground, Road.along(CoastRoad.ROUTE, 60), Vector2.ONE * (HALF_SIZE + FINER / 2 * SPACING), SPACING)
	var margin := (DRAWN - CELLS * FINER) / 2
	var corner := -HALF_SIZE - margin * SPACING
	_lay_ground(_amid(heights, margin, Color(SEA_FLOOR, 0.0, 0.0)), _amid(ground, margin, Color(SHORE, 0.5)), SPACING, Vector2(corner, corner))


## Keeps stones and heather off the points of a picture of the ground that buildings stand on. from is where its first pixel is, to take off.
func _clear_buildings(ground: Image, buildings: PackedFloat32Array, from: Vector2, spacing: float) -> void:
	for i in range(0, buildings.size(), City.STRIDE):
		_clear(ground, roundi((buildings[i] + from.x) / spacing), roundi((buildings[i + 1] + from.y) / spacing))


## Keeps everything off a road through points from Road.along(), as far as the picture goes.
## shortcut: looks at the four corners around each point, so add the middle if spacing gets smaller than a road is wide, 12 m.
func _clear_road(ground: Image, points: PackedVector3Array, from: Vector2, spacing: float) -> void:
	var half := Road.ACROSS[-1] + 1.0
	for point in points:
		for aside: Vector2 in [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]:
			var at := Vector2i(((Vector2(point.x, point.y) + aside + from) / spacing).round())
			if Rect2i(Vector2i.ZERO, ground.get_size()).has_point(at):
				_clear(ground, at.x, at.y, ROAD)


func _clear(ground: Image, column: int, row: int, mark := CLEARED) -> void:
	var colour := ground.get_pixel(column, row)
	if colour.a > 0.45: # not in a lake
		ground.set_pixel(column, row, Color(colour, mark))


## Draws ground from pictures of its heights and colours, whose first pixel is at corner (x and z).
## ground.gdshader works out from them where rock, grass, heath and stones lie.
func _lay_ground(heights: Image, colours: Image, spacing: float, corner: Vector2) -> void:
	var ground := Terrain3D.new()
	ground.name = "Ground"
	ground.collision_mode = Terrain3DCollision.DISABLED # the game asks height_at() instead
	ground.vertex_spacing = spacing
	ground.mesh_size = 128 # cliffs that stand in the sea need a finer shoreline
	ground.free_editor_textures = false # they are made here, so they could not be loaded again
	ground.assets = Terrain3DAssets.new()
	ground.material = Terrain3DMaterial.new()
	add_child(ground)
	ground.change_region_size(REGION)
	ground.material.world_background = Terrain3DMaterial.NONE
	ground.material.shader_override = preload("res://src/world/ground.gdshader")
	ground.material.shader_override_enabled = true
	for texture: String in ["colours", "reliefs", "wear"]:
		ground.material.set_shader_param(texture, load(TEXTURES % texture))
	ground.data.import_images([heights, null, colours], Vector3(corner.x, 0.0, corner.y), 0.0, 1.0)
	ground.material.show_checkered = false # which it turns on as it has no textures of its own


## Puts a picture of our map in the middle of what Terrain3D draws, with one colour around it.
func _amid(picture: Image, margin: int, beyond: Color) -> Image:
	var whole := Image.create(DRAWN, DRAWN, false, picture.get_format())
	whole.fill(beyond)
	whole.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i.ONE * (margin - FINER / 2))
	return whole


## A seamless speckled texture between two colours, with a matching normal map.
func _texture(title: String, dark: Color, light: Color, scale_uv: float, seed_number: int) -> Terrain3DTextureAsset:
	var noise := FastNoiseLite.new()
	noise.seed = seed_number
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var bumps := noise.get_seamless_image(TEXTURE_SIZE, TEXTURE_SIZE)
	bumps.convert(Image.FORMAT_L8)
	var albedo := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in TEXTURE_SIZE:
		for x in TEXTURE_SIZE:
			var bump := bumps.get_pixel(x, y).r
			albedo.set_pixel(x, y, Color(dark.lerp(light, bump), bump))
	var normal := bumps.duplicate()
	normal.convert(Image.FORMAT_RGBA8)
	normal.bump_map_to_normal_map(4.0)
	for image: Image in [albedo, normal]:
		image.generate_mipmaps()
	var asset := Terrain3DTextureAsset.new()
	asset.name = title
	asset.albedo_texture = ImageTexture.create_from_image(albedo)
	asset.normal_texture = ImageTexture.create_from_image(normal)
	asset.uv_scale = scale_uv
	return asset


## Tells the sea (Tidewater) how deep it is, for calmer water and foam along the shore.
func _add_sea() -> void:
	var size := Vector2.ONE * (CELLS + 1) * CELL_SIZE # the points are the middles of pixels
	var depths := Image.create_from_data(FINE_WIDTH, FINE_WIDTH, false, Image.FORMAT_RF, _fine.to_byte_array())
	$Sea.seabed = TidewaterSeabed.create_from_image(depths, -size * 0.5, size)


func _add_trees() -> void:
	var forest := Forest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.plant(self)


func _add_city() -> void:
	var city := City.new()
	city.name = "City"
	add_child(city)
	city.raise(self, _land.buildings)


## shortcut: only road 510, which Hold the Line is fought on. tools/maps/stavanger.py can fetch the lines of the others if they should show up close too.
func _add_roads() -> void:
	for piece in Road.meshes(Road.along(CoastRoad.ROUTE, 60), highest_drawn_at, func(_x: float, _z: float) -> bool: return false):
		add_child(piece)


func _strips() -> Array[Airbase.Strip]:
	return Airbase.strips()


func _add_ground_cover() -> void:
	var cover := GroundCover.new()
	cover.name = "GroundCover"
	add_child(cover)
	cover.scatter(self, $Ground, _strips())
