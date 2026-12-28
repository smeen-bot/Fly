extends SceneTree
## Grows the trees in assets/models/trees, draws their textures and takes their pictures for the distance.
## Run, with a window because it draws: Godot --path . -s res://tools/models/trees.gd
## Two Norway spruces, a Scots pine and a downy birch, in snow. Metres, foot at the origin. Shaped from knowledge of the
## species; no one else's model or texture is used.

const TreeBaker := preload("res://tools/models/tree_baker.gd")
const OUT := "res://assets/models/trees/"
const CELL := 512
enum { SPRUCE, SPRUCE_SNOW, BIRCH, PINE, PINE_SNOW, PINE_SIDE } # cells of the foliage picture, three to a row

var _random := RandomNumberGenerator.new()
var _bark: SurfaceTool
var _leaves: SurfaceTool


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(OUT)
	var foliage: Texture2D = await _picture(OUT + "foliage.res", Vector2i(CELL * 3, CELL * 2), _draw_foliage)
	var bark: Texture2D = await _picture(OUT + "bark.res", Vector2i(768, 1024), _draw_bark)
	for kind in Forest.KINDS:
		var mesh := _grow(kind, foliage, bark)
		var picture: TreePicture = await TreeBaker.bake_scene(root, mesh)
		ResourceSaver.save(picture, OUT + kind + "_picture.res", ResourceSaver.FLAG_COMPRESS)
		for surface in mesh.get_surface_count(): # the baker needed plain materials
			var material := ShaderMaterial.new()
			material.shader = load("res://src/world/trees/tree_near.gdshader")
			material.set_shader_parameter("albedo", [bark, foliage][surface])
			material.set_shader_parameter("leaf", float(surface))
			material.set_shader_parameter("crown_center", picture.center)
			mesh.surface_set_material(surface, material)
		ResourceSaver.save(mesh, OUT + kind + ".res", ResourceSaver.FLAG_COMPRESS)
		print(kind, " ", mesh.get_aabb().size)
	quit()


func _grow(kind: String, foliage: Texture2D, bark: Texture2D) -> ArrayMesh:
	_random.seed = hash(kind)
	_bark = SurfaceTool.new()
	_leaves = SurfaceTool.new()
	_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"spruce": _spruce(16.0, 2.9, 0.4)
		"spruce_slim": _spruce(17.0, 1.75, 1.6)
		"pine": _pine()
		"birch": _birch()
	var mesh := ArrayMesh.new()
	for part: Array in [[_bark, bark, false], [_leaves, foliage, true]]:
		var material := StandardMaterial3D.new()
		material.albedo_texture = part[1]
		material.roughness = 0.9
		if part[2]:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		part[0].index()
		part[0].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


# --- Species ---

## Norway spruce: whorls of boughs that point up at the top and hang under the snow lower down.
func _spruce(height: float, reach: float, skirt: float) -> void:
	_limb([Vector3.ZERO, Vector3(0.05, height * 0.5, 0), Vector3(0, height, 0)], 0.2, 0.015, 0, 7)
	var y := skirt
	var turn := 0.0
	while y < height - 0.7:
		var up := y / height
		var count := 6 if up < 0.75 else 5
		for i in count:
			turn += TAU / count + _random.randf_range(-0.25, 0.25)
			var bough := reach * pow(1.0 - up, 0.75) * minf(1.0, 0.72 + up * 2.0) * _random.randf_range(0.72, 1.12) + 0.22
			_bough(Vector3(0, y + _random.randf_range(-0.2, 0.2), 0), turn, bough, lerpf(-0.62, 0.55, pow(up, 1.6)) + _random.randf_range(-0.1, 0.1))
		turn += 0.5
		y += lerpf(0.55, 0.3, up)
	for i in 3: # the leader
		var side := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0) * 0.2
		var foot := Vector3(0, height - 1.0, 0)
		_sheet([[foot - side, foot + side], [foot - side + Vector3.UP * 1.25, foot + side + Vector3.UP * 1.25]], SPRUCE, 0.2)


func _bough(foot: Vector3, turn: float, length: float, slope: float) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, turn)
	var side := out.cross(Vector3.UP) * length * 0.42
	var needles := []
	var snow := []
	var curtain := []
	for i in 4:
		var s := i / 3.0
		var spine := foot + out * length * s * 0.95 + Vector3.UP * length * (slope * s + 0.28 * s * s * (1.0 if slope < 0.0 else 0.3))
		var hang := Vector3.DOWN * side.length() * 0.45
		var twist := Vector3.UP * _random.randf_range(-0.05, 0.05) * length
		needles.append([spine - side + hang + twist, spine, spine + side + hang - twist])
		var lift := Vector3.UP * (0.03 + 0.05 * sin(s * PI))
		snow.append([spine - side + hang + twist + lift * 0.5, spine + lift, spine + side + hang - twist + lift * 0.5])
		curtain.append([spine, spine + Vector3.DOWN * length * 0.27])
	_sheet(needles, SPRUCE, 0.7)
	_sheet(snow, SPRUCE_SNOW, 1.6)
	_sheet(curtain, SPRUCE, 0.1, 0.5)


## Scots pine: a long bare stem, rust red higher up, and a ragged crown of separate needle clouds.
func _pine() -> void:
	var height := 15.0
	var stem: Array[Vector3] = []
	for i in 7:
		stem.append(Vector3(sin(i * 0.9) * 0.16, height * i / 6.0, cos(i * 1.3) * 0.13 - 0.13))
	_limb(stem, 0.2, 0.04, 1, 8)
	for i in 6: # dead stubs
		_limb_from(_along(stem, _random.randf_range(0.28, 0.5)), _random.randf() * TAU, _random.randf_range(0.4, 0.9), 0.1, 0.02, 1)
	var turn := 0.0
	for i in 24:
		var up := lerpf(0.5, 0.97, i / 23.0)
		turn += 2.4 + _random.randf_range(-0.4, 0.4)
		var length := lerpf(2.7, 0.7, pow((up - 0.5) * 2.0, 1.3)) * _random.randf_range(0.65, 1.15)
		var limb := _limb_from(_along(stem, up), turn, length, lerpf(0.15, 0.75, up) + _random.randf_range(-0.15, 0.2), 0.05, 1)
		for s: float in [0.45, 0.65, 0.85, 1.0]:
			var spread := Vector3(_random.randf_range(-1, 1), _random.randf_range(-0.1, 0.35), _random.randf_range(-1, 1)) * 0.7 * s
			_cloud(_along(limb, s) + spread, _random.randf_range(0.6, 0.95))
	_cloud(Vector3(0, height, 0), 0.75)


func _cloud(at: Vector3, size: float) -> void:
	var turn := Basis(Vector3.UP, _random.randf() * TAU).rotated(Vector3(1, 0, 0), _random.randf_range(-0.3, 0.3))
	for layer in 2: # needles, then the snow lying on them
		var dome := []
		for x in 3:
			var row := []
			for z in 3:
				var flat := Vector3(x - 1, 0, z - 1)
				row.append(at + turn * (flat * size * (1.0 - 0.12 * layer) + Vector3.UP * size * (0.3 - 0.22 * flat.length_squared() + 0.09 * layer)))
			dome.append(row)
		_sheet(dome, PINE + layer, 0.8 + layer)
	for i in 3:
		var side := turn * Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0) * size * 0.95
		_sheet([[at - side + Vector3.UP * size * 0.7, at - side - Vector3.UP * size * 0.6], [at + side + Vector3.UP * size * 0.7, at + side - Vector3.UP * size * 0.6]], PINE_SIDE, 0.3)


## Downy birch in winter: a few white stems and a haze of bare, frosted twigs.
func _birch() -> void:
	for trunk in 3:
		var height: float = [8.5, 7.2, 5.6][trunk]
		var lean: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, trunk * 2.2) * [0.5, 1.3, 1.5][trunk]
		var stem: Array[Vector3] = []
		for i in 6:
			var s := i / 5.0
			stem.append(lean * (0.1 + pow(s, 0.8)) + Vector3(sin(s * 5.0 + trunk) * 0.12, height * s, cos(s * 4.0 + trunk) * 0.12))
		_limb(stem, 0.095 - trunk * 0.015, 0.012, 2, 7)
		var turn := trunk * 1.7
		for i in 15 - trunk * 2:
			var up := lerpf(0.26, 0.97, i / (14.0 - trunk * 2))
			turn += 2.4 + _random.randf_range(-0.4, 0.4)
			var length := lerpf(2.1, 0.6, up) * _random.randf_range(0.75, 1.2)
			var limb := _limb_from(_along(stem, up), turn, length, _random.randf_range(0.7, 1.2), 0.022, 2)
			for s: float in [0.3, 0.6, 0.85]:
				var foot := _along(limb, s)
				var out := (Vector3.RIGHT.rotated(Vector3.UP, turn + _random.randf_range(-1.0, 1.0)) + Vector3.UP * _random.randf_range(0.5, 1.1)).normalized() * length * 0.95
				for cross in 2:
					var side := out.cross(Vector3.UP).normalized().rotated(out.normalized(), cross * PI / 2.0 + 0.4) * length * 0.42
					_sheet([[foot - side, foot + side], [foot - side + out, foot + side + out]], BIRCH, 0.5)


# --- Geometry ---

func _along(points: Array[Vector3], s: float) -> Vector3:
	var at := clampf(s, 0.0, 0.999) * (points.size() - 1)
	return points[int(at)].lerp(points[int(at) + 1], at - int(at))


func _limb_from(foot: Vector3, turn: float, length: float, slope: float, radius: float, bark: int) -> Array[Vector3]:
	var out := Vector3.RIGHT.rotated(Vector3.UP, turn)
	var bend := Vector3(_random.randf_range(-1, 1), _random.randf_range(-0.4, 0.4), _random.randf_range(-1, 1)) * length * 0.13
	var points: Array[Vector3] = [foot, foot + (out + Vector3.UP * slope) * length * 0.5 + bend, foot + (out + Vector3.UP * slope * 1.3) * length]
	_limb(points, radius, radius * 0.3, bark, 4)
	return points


## A tapering tube. The bark picture runs up the tree's height, one strip per kind of bark.
func _limb(points: Array[Vector3], from: float, to: float, bark: int, sides: int) -> void:
	for i in points.size() - 1:
		var low := points[i]
		var high := points[i + 1]
		for k in sides:
			var corners: Array[Array] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var normal := Vector3.RIGHT.rotated(Vector3.UP, TAU * ((k + corner.x) % sides) / sides)
				var axis := (points[mini(i + corner.y + 1, points.size() - 1)] - points[maxi(i + corner.y - 1, 0)]).normalized()
				if absf(axis.y) < 0.95:
					normal = Quaternion(Vector3.UP, axis) * normal
				var s := (i + corner.y) / (points.size() - 1.0)
				var at := (high if corner.y else low) + normal * lerpf(from, to, s)
				corners.append([at, normal, Vector2((bark + lerpf(0.02, 0.98, (k + corner.x) / float(sides))) / 3.0, 1.0 - clampf(at.y / 17.0, 0.0, 0.99))])
			_triangle(_bark, corners[0], corners[1], corners[2])
			_triangle(_bark, corners[0], corners[2], corners[3])


## A bent card through rows of points. The picture's u runs along the rows, v across them from `v_from`.
func _sheet(rows: Array, cell: int, upward: float, v_from := 0.0) -> void:
	for i in rows.size() - 1:
		var across: int = rows[0].size() - 1
		for j in across:
			var corners: Array[Array] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var at: Vector3 = rows[i + corner.x][j + corner.y]
				var normal := (Vector3(at.x, 0.0, at.z).limit_length(1.0) + Vector3.UP * upward).normalized()
				var uv := Vector2((i + corner.x) / (rows.size() - 1.0), lerpf(v_from, 1.0, (j + corner.y) / float(across)))
				uv = uv * 0.98 + Vector2.ONE * 0.01
				corners.append([at, normal, Vector2((cell % 3 + uv.x) / 3.0, (cell / 3 + uv.y) / 2.0)])
			_triangle(_leaves, corners[0], corners[1], corners[2])
			_triangle(_leaves, corners[0], corners[2], corners[3])


## Wound so that the front is the side the normals point to.
func _triangle(to: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	var facing: Vector3 = (b[0] - a[0]).cross(c[0] - a[0])
	for corner: Array in ([a, b, c] if facing.dot(a[1] + b[1] + c[1]) < 0.0 else [a, c, b]):
		to.set_normal(corner[1])
		to.set_uv(corner[2])
		to.add_vertex(corner[0])


# --- Pictures ---

## Draws with the 2D renderer, once, and keeps the result in `path`.
func _picture(path: String, size: Vector2i, draw: Callable) -> Texture2D:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.msaa_2d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	canvas.draw.connect(draw.bind(canvas))
	view.add_child(canvas)
	root.add_child(view)
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	image.convert(Image.FORMAT_RGBA8)
	for y in size.y: # the background was black: take it out of the soft edges
		for x in size.x:
			var c := image.get_pixel(x, y)
			if c.a > 0.0 and c.a < 1.0:
				image.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
	image.fix_alpha_edges()
	image.generate_mipmaps()
	var texture := PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer = true
	texture.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	ResourceSaver.save(texture, path, ResourceSaver.FLAG_COMPRESS)
	texture.take_over_path(path)
	return texture


func _shade(random: RandomNumberGenerator, color: Color, by := 0.25) -> Color:
	var f := random.randf_range(1.0 - by, 1.0 + by)
	return Color(color.r * f, color.g * f, color.b * f)


func _draw_foliage(canvas: Node2D) -> void:
	for snow: int in 2: # the same bough twice, so that the snow lies on its twigs
		var random := RandomNumberGenerator.new()
		random.seed = 7
		var origin := Vector2(snow * CELL, 0)
		_draw_twig(canvas, random, origin + Vector2(0, 256), origin + Vector2(500, 256), Color(0.125, 0.185, 0.125), 14.0, snow == 1)
		var x := 8.0
		while x < 485.0:
			for way: float in [-1.0, 1.0]:
				var length := 236.0 * minf(1.0, 0.45 + x / 170.0) * pow(1.0 - x / 512.0, 0.7) * random.randf_range(0.78, 1.0)
				var foot := origin + Vector2(x, 256)
				var tip := foot + Vector2(random.randf_range(0.4, 0.9), way).normalized() * length
				tip.x = minf(tip.x, origin.x + 500.0)
				tip.y = clampf(tip.y, 12.0, 500.0)
				_draw_twig(canvas, random, foot, tip, Color(0.125, 0.185, 0.125), 14.0, snow == 1)
			x += random.randf_range(17.0, 31.0)
	var random := RandomNumberGenerator.new()
	random.seed = 3
	_draw_birch(canvas, random, Vector2(CELL * 2 + 6, 256), 0.0, 330.0, 4.5, 0)
	for snow: int in 2: # Scots pine from above: brushes of long needles
		random.seed = 11
		var middle := Vector2(256 + snow * CELL, CELL + 256)
		for i in 40:
			var at := middle + Vector2.from_angle(i * 2.4) * sqrt(i / 40.0) * 205.0
			_draw_brush(canvas, random, at, at - middle, snow == 1)
	random.seed = 12
	for i in 34: # and from the side, with snow on the upper brushes
		var at := Vector2(CELL * 2 + 256, CELL + 256) + Vector2.from_angle(i * 2.4) * Vector2(200.0, 165.0) * sqrt(i / 34.0)
		_draw_brush(canvas, random, at, Vector2(0, -100), false)
		if at.y < CELL + 230:
			_draw_brush(canvas, random, at - Vector2(0, 22), Vector2.ZERO, true)


func _draw_twig(canvas: Node2D, random: RandomNumberGenerator, from: Vector2, to: Vector2, green: Color, needle: float, snow: bool) -> void:
	var length := from.distance_to(to)
	var along := (to - from) / maxf(length, 1.0)
	var steps := int(length / 3.4)
	if not snow:
		canvas.draw_line(from, to, Color(0.2, 0.15, 0.11), 3.0)
	var lies := random.randf() * 10.0
	for i in steps:
		var s := i / float(steps)
		var at := from + along * length * s
		for way: float in [-1.0, 1.0]:
			var tip := at + along.rotated(way * random.randf_range(0.6, 1.1)) * needle * random.randf_range(0.7, 1.25)
			var color := _shade(random, green.lerp(Color(0.18, 0.25, 0.16), s * 0.5), 0.3)
			if not snow:
				canvas.draw_line(at, tip, color, 1.7)
				if random.randf() < 0.05: # rime
					canvas.draw_circle(tip, 3.0, Color(0.8, 0.84, 0.9))
		var clump := sin(lies + s * length * 0.045) + random.randf_range(-0.5, 0.5)
		var radius := random.randf_range(6.0, 12.0) * (1.0 - s * 0.45)
		if snow and clump > -0.35:
			var white := random.randf_range(0.86, 0.96)
			canvas.draw_circle(at + Vector2(random.randf_range(-7, 7), random.randf_range(-7, 7)), radius, Color(white * 0.95, white * 0.975, white))


func _draw_brush(canvas: Node2D, random: RandomNumberGenerator, at: Vector2, lean: Vector2, snow: bool) -> void:
	var size := random.randf_range(38.0, 52.0)
	for i in 42:
		var tip := at + (Vector2.from_angle(random.randf() * TAU) + lean / 260.0) * size * random.randf_range(0.6, 1.0)
		var color := _shade(random, Color(0.15, 0.215, 0.145), 0.35)
		if not snow:
			canvas.draw_line(at, tip, color, 1.7)
	for i in 16:
		var spot := at + Vector2.from_angle(random.randf() * TAU) * size * 0.55 * random.randf()
		var white := random.randf_range(0.86, 0.96)
		var radius := random.randf_range(5.0, 11.0)
		if snow:
			canvas.draw_circle(spot, radius, Color(white * 0.95, white * 0.975, white))


func _draw_birch(canvas: Node2D, random: RandomNumberGenerator, from: Vector2, angle: float, length: float, width: float, depth: int) -> void:
	var at := from
	var steps := 5
	for i in steps:
		var next := at + Vector2.from_angle(angle) * length / steps
		var edge := Rect2(CELL * 2 + 6, 8, CELL - 14, CELL - 16)
		if not edge.has_point(next):
			return
		canvas.draw_line(at, next, _shade(random, Color(0.23, 0.18, 0.175), 0.2), maxf(width, 1.5))
		if random.randf() < 0.3: # frost
			canvas.draw_line(at + Vector2(0, -width * 0.4), next + Vector2(0, -width * 0.4), Color(0.8, 0.84, 0.9), maxf(width * 0.5, 1.4))
		if depth < 3:
			for way: float in [-1.0, 1.0]:
				if random.randf() < 0.62:
					_draw_birch(canvas, random, next, angle + way * random.randf_range(0.3, 0.6), length * random.randf_range(0.38, 0.6), width * 0.6, depth + 1)
		angle += random.randf_range(-0.14, 0.14)
		at = next


## Three strips, each from the crown (top) to the root (bottom): spruce, pine, birch.
func _draw_bark(canvas: Node2D) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for y in 1024:
		var up := 1.0 - y / 1024.0
		canvas.draw_rect(Rect2(0, y, 256, 1), Color(0.27, 0.23, 0.2))
		canvas.draw_rect(Rect2(256, y, 256, 1), Color(0.3, 0.245, 0.215).lerp(Color(0.52, 0.32, 0.21), smoothstep(0.2, 0.55, up)))
		canvas.draw_rect(Rect2(512, y, 256, 1), Color(0.25, 0.22, 0.2).lerp(Color(0.8, 0.78, 0.74), smoothstep(0.0, 0.05, up)))
	for i in 5000:
		var strip := random.randi() % 2
		var at := Vector2(strip * 256 + random.randf_range(2, 250), random.randf() * 1024.0)
		var dark := random.randf() < 0.6
		canvas.draw_rect(Rect2(at, Vector2(random.randf_range(2, 5), random.randf_range(5, 20))), Color(0, 0, 0, 0.3) if dark else Color(1, 0.95, 0.9, 0.12))
	for i in 420: # the birch's dark scars
		var size := Vector2(random.randf_range(12, 60), random.randf_range(1.5, 4.5))
		canvas.draw_rect(Rect2(Vector2(514 + random.randf() * (250 - size.x), random.randf() * 1024.0), size), Color(0.13, 0.11, 0.1, random.randf_range(0.5, 0.95)))
