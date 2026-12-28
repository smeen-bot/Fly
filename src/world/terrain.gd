class_name Terrain
extends Node3D
## A snowy Norwegian coast cut by fjords, made from noise. The same heights drive ground collision and the ground
## that the Terrain3D add-on draws.

const CELLS := 320
const CELL_SIZE := 128.0
const HALF_SIZE := CELLS * CELL_SIZE * 0.5
const PEAK := 1100.0
## How far a point may stand above the average of the 8 around it. Lower is rounder.
const POINTED := 130.0
## Finer points per cell, smoothed between the ones made from noise. Odd, so that those keep their places.
const FINER := 9
const SPACING := CELL_SIZE / FINER
const FINE_WIDTH := (CELLS + 1) * FINER
const SEA_FLOOR := -60.0
## Terrain3D keeps the ground in square regions. This many points along one, and along the 4 x 4 that hold our map.
const REGION := 1024
const DRAWN := REGION * 4
const TEXTURE_SIZE := 512
const SHORE := Color("#8a8d92")
## Half-width of a fjord and of the steep wall beside it, in noise units.
const FJORD := 0.05
const WALL := 0.16
const CLOUDS := 90

@export var world_seed := 7

var _heights := PackedFloat32Array()
## The smoothed heights. The first point is half a cell (FINER / 2 points) outside the map.
var _fine := PackedFloat32Array()


func _ready() -> void:
	generate()
	_add_ground()
	_add_sea()
	_add_trees()
	_add_clouds()


## Fills in the heights. Only needed directly when there is no tree, as in tests.
func generate() -> void:
	var hills := FastNoiseLite.new()
	hills.seed = world_seed
	hills.frequency = 0.00015
	hills.fractal_octaves = 5
	var ridges := FastNoiseLite.new()
	ridges.seed = world_seed + 1
	ridges.frequency = 0.00011
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 5
	# Fjords run along the lines where this noise crosses zero.
	var fjords := FastNoiseLite.new()
	fjords.seed = world_seed + 3
	fjords.frequency = 0.00006
	fjords.fractal_octaves = 2
	_heights.resize((CELLS + 1) * (CELLS + 1))
	for row in CELLS + 1:
		for column in CELLS + 1:
			var x := column * CELL_SIZE - HALF_SIZE
			var z := row * CELL_SIZE - HALF_SIZE
			var shore := Vector2(x, z).length() / HALF_SIZE + hills.get_noise_2d(z, x) * 0.35
			var land := (1.0 - smoothstep(0.6, 0.9, shore)) * smoothstep(FJORD, WALL, absf(fjords.get_noise_2d(x, z)))
			var hill := (hills.get_noise_2d(x, z) + 0.45) * 420.0
			var ridge := maxf(ridges.get_noise_2d(x, z) + 0.15, 0.0) ** 2 * PEAK
			_heights[row * (CELLS + 1) + column] = Airbase.level(x, z, lerpf(SEA_FLOOR, maxf(hill, 8.0) + ridge, land))
	_round_peaks()
	var fine := Image.create_from_data(CELLS + 1, CELLS + 1, false, Image.FORMAT_RF, _heights.to_byte_array())
	fine.resize(FINE_WIDTH, FINE_WIDTH, Image.INTERPOLATE_CUBIC)
	_fine = fine.get_data().to_float32_array()


## Every octave of the ridge noise peaks at the same few spots, which leaves needles hundreds of metres high.
func _round_peaks() -> void:
	var width := CELLS + 1
	var sharp := true
	while sharp: # lowering a needle can leave its neighbours pointed
		sharp = false
		for row in range(1, CELLS):
			for column in range(1, CELLS):
				var i := row * width + column
				var around := (_heights[i - width - 1] + _heights[i - width] + _heights[i - width + 1] + _heights[i - 1]
						+ _heights[i + 1] + _heights[i + width - 1] + _heights[i + width] + _heights[i + width + 1]) / 8.0
				if _heights[i] > around + POINTED + 1.0: # the metre makes it settle
					_heights[i] = around + POINTED
					sharp = true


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


## True if no ground stands between two points.
func clear_between(from: Vector3, to: Vector3) -> bool:
	if minf(from.y, to.y) > PEAK * 2.0:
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
		if way.y >= 0.0 and at.y > PEAK * 2.0:
			break
		clear = gone
		gone += maxf(above * 0.3, 5.0) # slopes are gentle enough not to be stepped over
	return Vector3.INF


## Draws the detailed ground around a node instead of around the camera, for looking far away. null for the camera.
func detail_around(node: Node3D) -> void:
	$Ground.clipmap_target = node


## Snow, with bare rock where it is steep and grey ground along the shore.
func _add_ground() -> void:
	var ground := Terrain3D.new()
	ground.name = "Ground"
	ground.collision_mode = Terrain3DCollision.DISABLED # the game asks height_at() instead
	ground.vertex_spacing = SPACING
	ground.mesh_size = 64
	ground.free_editor_textures = false # they are made here, so they could not be loaded again
	ground.assets = Terrain3DAssets.new()
	ground.material = Terrain3DMaterial.new()
	add_child(ground)
	ground.change_region_size(REGION)
	ground.assets.set_texture_asset(0, _texture("Rock", Color("#4b4f56"), Color("#6a6d72"), 0.02, 3))
	ground.assets.set_texture_asset(1, _texture("Snow", Color("#c8d1da"), Color("#e2e8ee"), 0.008, 4))
	ground.material.world_background = Terrain3DMaterial.NONE
	ground.material.auto_shader_enabled = true
	for setting: Array in [["auto_base_texture", 0], ["auto_overlay_texture", 1], ["auto_slope", 1.6], ["auto_height_reduction", 0.0]]:
		ground.material.set_shader_param(setting[0], setting[1])
	var tints := Image.create(CELLS + 1, CELLS + 1, false, Image.FORMAT_RGBA8)
	for i in _heights.size():
		tints.set_pixel(i % (CELLS + 1), i / (CELLS + 1), Color(Color.WHITE if _heights[i] > 12.0 else SHORE, 0.5))
	tints.resize(FINE_WIDTH, FINE_WIDTH, Image.INTERPOLATE_BILINEAR)
	var heights := Image.create_from_data(FINE_WIDTH, FINE_WIDTH, false, Image.FORMAT_RF, _fine.to_byte_array())
	var margin := (DRAWN - CELLS * FINER) / 2
	var corner := -HALF_SIZE - margin * SPACING
	ground.data.import_images([_amid(heights, margin, Color(SEA_FLOOR, 0.0, 0.0)), null, _amid(tints, margin, Color(SHORE, 0.5))],
			Vector3(corner, 0.0, corner), 0.0, 1.0)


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


## Clouds give a sense of speed at height, where the ground hardly seems to move.
func _add_clouds() -> void:
	var puff := SphereMesh.new()
	puff.radial_segments = 16
	puff.rings = 8
	var random := RandomNumberGenerator.new()
	random.seed = world_seed + 2
	var spots: Array[Transform3D] = []
	for i in CLOUDS:
		var centre := Vector3(random.randf_range(-HALF_SIZE, HALF_SIZE), random.randf_range(3000.0, 4200.0),
				random.randf_range(-HALF_SIZE, HALF_SIZE))
		for j in 7:
			var size := random.randf_range(150.0, 380.0)
			var offset := Vector3(random.randf_range(-350.0, 350.0), random.randf_range(-20.0, 40.0), random.randf_range(-200.0, 200.0))
			spots.append(Transform3D(Basis.from_scale(Vector3(size, size * 0.45, size)), centre + offset))
	var clouds := _scatter(puff, Color("#f4f7fa"), spots)
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _scatter(mesh: Mesh, colour: Color, spots: Array[Transform3D]) -> MultiMeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 1.0
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	add_child(node)
	return node
