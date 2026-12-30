extends Terrain
## Throwaway test: two fjords side by side that loop into each other. Along the rows is +X, across them +Z.
## Row 0 lies at negative Z and row 1 at positive Z. Past the ends and sides the rows go on as copies, in the order
## 0, 1, 0, 1 along X and one step further for every row across, so a jump lands in land that looks the same all around.

const GRID := 16.0
## Metres from one shared stretch to the next, and from one row to the next.
const PERIOD := Vector2(8192.0, 5120.0)
## Length of the stretch that both rows start and end with.
const SHARED := 2048.0
## The first corner of row 0, and how far along the shared stretch the jump is.
const START := Vector2(-(PERIOD.x + SHARED) * 0.5, -PERIOD.y)
const JUMP_AT := SHARED * 0.5
const SEEDS: Array[int] = [28, 5]
const POINTS := Vector2i(512, 320) # PERIOD / GRID
const HALF_DRAWN := DRAWN * GRID * 0.5
## Metres from the middle of the fjord to the foot of its walls and to their top.
const SHORE_AT := 200.0
const TOP_AT := 560.0
## The fjord's middle through the shared stretch, with 900 m on either side that is the same in both rows too,
## or the walls just inside the stretch would differ. Metres from the stretch's corner.
const LEAD_IN: Array[Vector2] = [Vector2(-900.0, 1350.0), Vector2(0.0, 1350.0), Vector2(930.0, 1250.0),
		Vector2(1024.0, 2560.0), Vector2(1118.0, 3870.0), Vector2(2048.0, 3770.0), Vector2(2948.0, 3770.0)]

## Heights at the points of one period of each row, starting with the shared stretch, and their colours.
var _tiles: Array[PackedFloat32Array] = []
var _colours: Array[Image] = []


func _ready() -> void:
	generate()
	_add_ground()
	_add_sea()


## Where to move something at this point to: nothing until it passes the jump at either end of its row.
static func jump_from(at: Vector3) -> Vector3:
	var across := PERIOD.y if at.z < 0.0 else -PERIOD.y
	var line := jump_line(at.z)
	if at.x >= line + PERIOD.x:
		return Vector3(-PERIOD.x, 0.0, across)
	if at.x < line:
		return Vector3(PERIOD.x, 0.0, across)
	return Vector3.ZERO


## The jump at the start of a row, as the x it is at for this z. Straight across the fjord, which runs mostly sideways there,
## so that nobody jumps while they can still see around a bend. Above the mountains it bends back to stay inside the shared stretch.
static func jump_line(z: float) -> float:
	var aside := fposmod(z, PERIOD.y) - PERIOD.y * 0.5
	var leg := LEAD_IN[4] - LEAD_IN[3]
	return START.x + JUMP_AT + clampf(-aside * leg.y / leg.x, -700.0, 700.0)


func generate() -> void:
	var shared := _noise(1, 0.0005)
	for row in SEEDS.size():
		_tiles.append(_raise(row, shared))
	for row in SEEDS.size():
		_colours.append(_paint(row))


func height_at(x: float, z: float) -> float:
	if absf(x) >= HALF_DRAWN or absf(z) >= HALF_DRAWN:
		return 0.0
	var column := floori(x / GRID)
	var row := floori(z / GRID)
	var u := x / GRID - column
	var v := z / GRID - row
	var right := _point(column + 1, row)
	var below := _point(column, row + 1)
	# Two triangles per square, as in Terrain.
	var here := _point(column, row) if u + v < 1.0 else _point(column + 1, row + 1)
	var height := here + (right - here) * u + (below - here) * v if u + v < 1.0 \
			else here + (below - here) * (1.0 - u) + (right - here) * (1.0 - v)
	return maxf(height, 0.0)


## The height at a grid point counted from the world's origin.
func _point(column: int, row: int) -> float:
	column -= int(START.x / GRID)
	row -= int(START.y / GRID)
	var tile := posmod(floori(column / float(POINTS.x)) + floori(row / float(POINTS.y)), 2)
	return _tiles[tile][posmod(row, POINTS.y) * POINTS.x + posmod(column, POINTS.x)]


func _noise(number: int, frequency: float) -> PackedFloat32Array:
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = frequency
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.55
	var values := PackedFloat32Array()
	values.resize(POINTS.x * POINTS.y)
	for j in POINTS.y:
		var fade_z := smoothstep(0.7, 1.0, float(j) / POINTS.y)
		for i in POINTS.x:
			var x := i * GRID
			var z := j * GRID
			var fade_x := smoothstep(0.7, 1.0, float(i) / POINTS.x)
			# Faded into itself one period back, so that it repeats without a seam.
			var value := noise.get_noise_2d(x, z)
			if fade_x > 0.0:
				value = lerpf(value, noise.get_noise_2d(x - PERIOD.x, z), fade_x)
			if fade_z > 0.0:
				var before := noise.get_noise_2d(x, z - PERIOD.y)
				if fade_x > 0.0:
					before = lerpf(before, noise.get_noise_2d(x - PERIOD.x, z - PERIOD.y), fade_x)
				value = lerpf(value, before, fade_z)
			values[j * POINTS.x + i] = value
	return values


func _raise(row: int, shared: PackedFloat32Array) -> PackedFloat32Array:
	var own := _noise(SEEDS[row], 0.0008)
	var away := _distances(_middle(row))
	var heights := PackedFloat32Array()
	heights.resize(away.size())
	for j in POINTS.y:
		var z := j * GRID
		var across := smoothstep(0.0, 500.0, z) * (1.0 - smoothstep(PERIOD.y - 500.0, PERIOD.y, z))
		for i in POINTS.x:
			var x := i * GRID
			var differs := across * smoothstep(SHARED, SHARED + 600.0, x) * (1.0 - smoothstep(PERIOD.x - 600.0, PERIOD.x, x))
			var n := j * POINTS.x + i
			var mountain := clampf(660.0 + shared[n] * 420.0 + own[n] * 380.0 * differs, 480.0, PEAK - 5.0)
			# The noise also bends the foot of the walls in and out.
			var wall := smoothstep(SHORE_AT, TOP_AT, away[n] + shared[n] * 130.0 * smoothstep(100.0, 400.0, away[n]))
			heights[n] = lerpf(SEA_FLOOR, mountain, wall)
	return heights


## Points along the middle of the fjord, one period and a bit of what is before and after it.
func _middle(row: int) -> PackedVector2Array:
	var random := RandomNumberGenerator.new()
	random.seed = SEEDS[row]
	var ways := LEAD_IN.duplicate()
	ways.append(Vector2(3100.0, 3770.0))
	for i in 3:
		ways.append(Vector2(4050.0 + i * 1070.0, PERIOD.y * 0.5 + random.randf_range(-1000.0, 1000.0)))
	ways.append(Vector2(PERIOD.x - 1052.0, 1350.0))
	for way: Vector2 in LEAD_IN.slice(0, 4):
		ways.append(way + Vector2(PERIOD.x, 0.0))
	var curve := Curve2D.new()
	for i in ways.size():
		var bend: Vector2 = (ways[mini(i + 1, ways.size() - 1)] - ways[maxi(i - 1, 0)]) / 6.0
		curve.add_point(ways[i], -bend, bend)
	return curve.tessellate_even_length(6, 30.0)


## Metres from every point to the nearest of these, up to TOP_AT and what the noise can add.
func _distances(line: PackedVector2Array) -> PackedFloat32Array:
	var reach := TOP_AT + 200.0
	var away := PackedFloat32Array()
	away.resize(POINTS.x * POINTS.y)
	away.fill(reach)
	for at in line:
		for j in range(maxi(ceili((at.y - reach) / GRID), 0), mini(floori((at.y + reach) / GRID) + 1, POINTS.y)):
			for i in range(maxi(ceili((at.x - reach) / GRID), 0), mini(floori((at.x + reach) / GRID) + 1, POINTS.x)):
				var n := j * POINTS.x + i
				away[n] = minf(away[n], at.distance_to(Vector2(i, j) * GRID))
	return away


## Winter grass, brown further up and grey where it is steep or by the water. The alpha is Terrain3D's roughness.
func _paint(row: int) -> Image:
	var image := Image.create(POINTS.x, POINTS.y, false, Image.FORMAT_RGBA8)
	var corner := Vector2i(int(START.x / GRID), int(START.y / GRID) + row * POINTS.y)
	for j in POINTS.y:
		for i in POINTS.x:
			var at := corner + Vector2i(i, j)
			var height := _point(at.x, at.y)
			var slope := Vector2(_point(at.x + 1, at.y) - height, _point(at.x, at.y + 1) - height).length() / GRID
			var colour := Color("#5d6b3c").lerp(Color("#7d7355"), smoothstep(250.0, 800.0, height))
			colour = colour.lerp(Color("#77777a"), smoothstep(0.7, 1.5, slope))
			image.set_pixel(i, j, Color(colour.lerp(SHORE, 1.0 - smoothstep(2.0, 14.0, height)), 0.5))
	return image


## One picture of all the land that is drawn, from the pictures of both rows.
func _spread(tiles: Array[Image]) -> Image:
	var whole := Image.create(DRAWN, DRAWN, false, tiles[0].get_format())
	var first := Vector2i((START + Vector2.ONE * HALF_DRAWN) / GRID)
	for k in range(-4, 5):
		for r in range(-6, 8):
			whole.blit_rect(tiles[posmod(k + r, 2)], Rect2i(Vector2i.ZERO, POINTS), first + Vector2i(k, r) * POINTS)
	return whole


func _heights() -> Image:
	var tiles: Array[Image] = []
	for tile in _tiles:
		tiles.append(Image.create_from_data(POINTS.x, POINTS.y, false, Image.FORMAT_RF, tile.to_byte_array()))
	return _spread(tiles)


func _add_ground() -> void:
	var ground := Terrain3D.new()
	ground.name = "Ground"
	ground.collision_mode = Terrain3DCollision.DISABLED
	ground.vertex_spacing = GRID
	ground.mesh_size = 128
	ground.free_editor_textures = false
	ground.assets = Terrain3DAssets.new()
	ground.material = Terrain3DMaterial.new()
	add_child(ground)
	ground.change_region_size(REGION)
	# Textures 64 and 32 m wide, which both go into a jump a whole number of times.
	ground.assets.set_texture_asset(0, _texture("Rock", Color("#a4a4a4"), Color("#f0f0f0"), 1.0 / 64.0, 3))
	ground.assets.set_texture_asset(1, _texture("Grass", Color("#b4b4b4"), Color("#f8f8f8"), 1.0 / 32.0, 4))
	ground.material.world_background = Terrain3DMaterial.NONE
	ground.material.auto_shader_enabled = true
	for setting: Array in [["auto_base_texture", 0], ["auto_overlay_texture", 1], ["auto_slope", 1.6], ["auto_height_reduction", 0.0]]:
		ground.material.set_shader_param(setting[0], setting[1])
	ground.data.import_images([_heights(), null, _spread(_colours)], Vector3(-HALF_DRAWN, 0.0, -HALF_DRAWN), 0.0, 1.0)


func _add_sea() -> void:
	# The points are the middles of pixels.
	$Sea.seabed = TidewaterSeabed.create_from_image(_heights(), -Vector2.ONE * (HALF_DRAWN + GRID * 0.5), Vector2.ONE * HALF_DRAWN * 2.0)
