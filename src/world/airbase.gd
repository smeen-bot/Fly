class_name Airbase
extends Node3D
## Sola, on levelled ground by the sea: two runways, a taxiway, and an apron with shelters, a hangar, a control tower and
## what else an air force base needs around it.
## Where it lies is static, so the terrain can level the ground and aircraft can find the pavement without this node.
## Local -Z is the direction of the first runway, +X its right. Aircraft with contact points crash into the buildings.

## A runway with the pavement that belongs to it, on level ground.
class Strip:
	## Middle of the runway.
	var middle: Vector3
	## Degrees from the map's north, and the numbers painted on the runway for that direction and the other.
	var heading: float
	var numbers: Array[String]
	## All the paved ground, in the strip's own frame: the runway, then the taxiway, the apron and what joins them.
	## The pieces touch without overlapping.
	var paved: Array[Rect2]
	## Level ground, and how far around it the slopes back to the old ground reach.
	## Wider than what stands on it by more than a terrain cell.
	var levelled: Rect2
	var slopes: float

	func _init(at: Vector3, facing: float, names: Array[String], pieces: Array[Rect2], level_ground: Rect2, slope: float) -> void:
		middle = at
		heading = facing
		numbers = names
		paved = pieces
		levelled = level_ground
		slopes = slope

	func frame() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, -deg_to_rad(heading)), middle)

	func to_local(x: float, z: float) -> Vector2:
		return (Vector2(x, z) - Vector2(middle.x, middle.z)).rotated(-deg_to_rad(heading))

	func is_paved(x: float, z: float) -> bool:
		var local := to_local(x, z)
		return paved.any(func(piece: Rect2) -> bool: return piece.has_point(local))

	## The height of the ground after building the strip, from its height before.
	func level(x: float, z: float, height: float) -> float:
		var local := to_local(x, z)
		var away := local.distance_to(local.clamp(levelled.position, levelled.end))
		return lerpf(middle.y - KERB, height, smoothstep(0.0, slopes, away))


## The runways where they really are, from OpenStreetMap; tools/maps/stavanger.py has the map's middle. Headings are from
## the map's north, 2.9 degrees east of true north. The taxiway and apron are ours. All of it is as high as where they cross.
static var _strips: Array[Strip] = [
	Strip.new(Vector3(-15500.0, 7.0, 4000.0), 109.2, ["10", "28"], _with_apron(45.0, 2448.0), Rect2(-520.0, -1290.0, 590.0, 2580.0), 150.0),
	Strip.new(Vector3(-14765.5, 7.0, 3718.0), 2.0, ["36", "18"], [Rect2(-30.0, -1352.0, 60.0, 2704.0)], Rect2(-70.0, -1420.0, 140.0, 2840.0), 150.0),
]
## What building_at() looks through, in the first strip's own frame.
static var _boxes: Array[AABB] = []
## The ground lies this far below the pavement, so the two do not flicker.
const KERB := 0.15
## How far from the runway end an aircraft starts.
const START := 60.0

const ASPHALT := Color("#45484d")
const CONCRETE := Color("#7f8285")
const PAINT := Color("#d9dcdc")
const YELLOW := Color("#c99a26")
const PAVEMENT := preload("res://src/world/pavement.gdshader")
const TEXTURES := "res://assets/textures/airbase/"
const MODELS := "res://assets/models/"
## What stands round the apron and by the runway, built by tools/models/build.gd: model, x and z in the airbase's own frame,
## and the degrees it is turned. A model's front faces -Z, so -90 looks east over the apron and 180 looks south.
const BUILDINGS := [
	["shelter", -342.4, -215.0, -90.0], ["shelter_open", -342.4, -155.0, -90.0], ["shelter", -342.4, -95.0, -90.0],
	["shelter_open", -342.4, -35.0, -90.0], ["maintenance_hangar", -342.0, 40.0, -90.0], ["fire_station", -342.0, 115.0, -90.0],
	["squadron_building", -346.0, 185.0, -90.0], ["control_tower", -300.0, 262.0, 0.0],
	["fuel_depot", -240.0, -262.0, 180.0], ["radar_dome", -470.0, 300.0, 0.0],
	["blast_wall", -359.0, -185.0, 0.0], ["blast_wall", -359.0, -125.0, 0.0], ["blast_wall", -359.0, -65.0, 0.0],
	["blast_wall", -359.0, -5.0, 0.0],
	["floodlight_mast", -344.0, -246.0, -120.0], ["floodlight_mast", -344.0, -125.0, -90.0], ["floodlight_mast", -344.0, 82.0, -90.0],
	["floodlight_mast", -344.0, 246.0, -60.0], ["floodlight_mast", -200.0, 253.0, 0.0], ["floodlight_mast", -200.0, -253.0, 180.0],
	["windsock", -60.0, 1130.0, 60.0], ["windsock", -60.0, -1130.0, 60.0],
]
## Bars of a seven-segment digit, in units of its half-width and half-height: x, y (up), width, height.
const BARS := {
	"top": Rect2(-1.0, 0.8, 2.0, 0.2), "middle": Rect2(-1.0, -0.1, 2.0, 0.2), "bottom": Rect2(-1.0, -1.0, 2.0, 0.2),
	"left_up": Rect2(-1.0, 0.0, 0.5, 1.0), "left_down": Rect2(-1.0, -1.0, 0.5, 1.0),
	"right_up": Rect2(0.5, 0.0, 0.5, 1.0), "right_down": Rect2(0.5, -1.0, 0.5, 1.0),
}
const DIGITS := {
	"0": ["top", "bottom", "left_up", "left_down", "right_up", "right_down"],
	"1": ["right_up", "right_down"],
	"2": ["top", "middle", "bottom", "right_up", "left_down"],
	"3": ["top", "middle", "bottom", "right_up", "right_down"],
	"4": ["left_up", "middle", "right_up", "right_down"],
	"6": ["top", "middle", "bottom", "left_up", "left_down", "right_down"],
	"8": ["top", "middle", "bottom", "left_up", "left_down", "right_up", "right_down"],
}

var _surface: SurfaceTool
## The strip being built, half the length of its runway and half its width.
var _strip: Strip
var _end := 0.0
var _edge := 0.0


## A runway this wide and long with a taxiway beside it, three ways across and an apron.
static func _with_apron(width: float, length: float) -> Array[Rect2]:
	var end := length * 0.5
	var edge := width * 0.5
	return [Rect2(-edge, -end, width, length), Rect2(-161.5, -end, 23.0, length), Rect2(-341.5, -250.0, 180.0, 500.0),
			Rect2(-138.5, -end, 138.5 - edge, 23.0), Rect2(-138.5, -11.5, 138.5 - edge, 23.0), Rect2(-138.5, end - 23.0, 138.5 - edge, 23.0)]


## The first has the apron, and is the one to start from.
static func strips() -> Array[Strip]:
	return _strips


## Where the base stands and which way it faces.
static func frame() -> Transform3D:
	return strips()[0].frame()


## Middle of the first runway.
static func middle() -> Vector3:
	return strips()[0].middle


## The start of the first runway, on the pavement and facing along it.
static func runway_start() -> Transform3D:
	return frame().translated_local(Vector3(0.0, 0.0, strips()[0].paved[0].end.y - START))


## Height of the pavement at a point seen from above, or -INF off it.
static func pavement_at(point: Vector3) -> float:
	for strip in strips():
		if strip.is_paved(point.x, point.z):
			return strip.middle.y
	return -INF


## True inside a building, each as a box. The open shelters, which a jet can taxi into, and the windsocks do not count.
static func building_at(point: Vector3) -> bool:
	var at := frame().affine_inverse() * point
	if not strips()[0].levelled.has_point(Vector2(at.x, at.z)) or at.y > 60.0:
		return false
	if _boxes.is_empty():
		for building: Array in BUILDINGS:
			if building[0] not in ["shelter_open", "windsock"]:
				_boxes.append(Transform3D(Basis(Vector3.UP, deg_to_rad(building[3])), Vector3(building[1], 0.0, building[2])) \
						* (load(MODELS + building[0] + ".res") as Mesh).get_aabb())
	return _boxes.any(func(box: AABB) -> bool: return box.has_point(at))


## True on the levelled ground, where nothing should grow, or within margin metres of it.
static func on_site(x: float, z: float, margin := 0.0) -> bool:
	return strips().any(func(strip: Strip) -> bool: return strip.levelled.grow(margin).has_point(strip.to_local(x, z)))


func _ready() -> void:
	transform = frame()
	for strip in strips():
		_strip = strip
		_end = strip.paved[0].end.y
		_edge = strip.paved[0].end.x
		var place := Node3D.new()
		place.transform = transform.affine_inverse() * strip.frame()
		add_child(place)
		_add_pavement(place)
		_add_lights(place)
	_add_buildings()


func _add_pavement(place: Node3D) -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in _strip.paved:
		_paint(piece, Color.TRANSPARENT, 0.0)
	for z in range(360 - int(_end), int(_end) - 359, 60): # centre line
		_paint(Rect2(-0.45, z - 15.0, 0.9, 30.0), PAINT)
	for side: float in [-1.0, 1.0]:
		_paint(Rect2(side * (_edge - 1.5) - 0.45, -_end, 0.9, _end * 2.0), PAINT)
	_paint_runway_end(1.0, _strip.numbers[0])
	_paint_runway_end(-1.0, _strip.numbers[1])
	if _strip.paved.size() > 1:
		_paint_taxi_lines()
	var mesh := MeshInstance3D.new()
	mesh.mesh = _surface.commit()
	mesh.material_override = _pavement_material()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position.y = 0.0 if _strip == strips()[0] else -0.06 # its paint stays under the first runway where they cross
	place.add_child(mesh)


func _pavement_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PAVEMENT
	for surface: String in ["asphalt", "concrete"]:
		for map: String in ["color", "normal", "roughness"]:
			material.set_shader_parameter("%s_%s" % [surface, map], load(TEXTURES + "%s_%s.jpg" % [surface, map]))
	material.set_shader_parameter("asphalt_tint", ASPHALT)
	material.set_shader_parameter("concrete_tint", CONCRETE)
	var pieces := PackedVector4Array()
	for piece in _strip.paved:
		pieces.append(Vector4(piece.position.x, piece.position.y, piece.end.x, piece.end.y))
	while pieces.size() < 6: # the shader's PIECES
		pieces.append(Vector4.ONE * 1e6)
	material.set_shader_parameter("pieces", pieces)
	material.set_shader_parameter("touchdown", _end - 370.0)
	return material


## Yellow lines: along the taxiway, over to the runway, in to each shelter and the hangar, and where to hold short.
func _paint_taxi_lines() -> void:
	var taxiway := _strip.paved[1]
	var apron := _strip.paved[2]
	var middle := taxiway.get_center().x
	_paint(Rect2(middle - 0.15, taxiway.position.y + 11.5, 0.3, taxiway.size.y - 23.0), YELLOW)
	for piece: Rect2 in _strip.paved.slice(3):
		_paint(Rect2(middle, piece.get_center().y - 0.15, -_edge - middle, 0.3), YELLOW)
		for i in 2: # two whole lines on the side to wait at, two broken ones towards the runway
			_paint(Rect2(-62.0 + i * 0.6, piece.position.y + 1.5, 0.3, piece.size.y - 3.0), YELLOW)
			for dash in 11:
				_paint(Rect2(-60.8 + i * 0.6, piece.position.y + 1.5 + dash * 1.9, 0.3, 0.95), YELLOW)
	for building: Array in BUILDINGS:
		if building[0] in ["shelter", "shelter_open", "maintenance_hangar"]:
			_paint(Rect2(apron.position.x + 3.0, building[2] - 0.15, middle - apron.position.x - 3.0, 0.3), YELLOW)
			_paint(Rect2(apron.position.x + 22.0, building[2] - 3.0, 0.3, 6.0), YELLOW) # nose wheel stops here


## Threshold stripes, number and aiming points, read by a pilot landing from that end. end is 1 for the +Z end.
func _paint_runway_end(end: float, number: String) -> void:
	for side: float in [-1.0, 1.0]:
		for stripe in int(_edge / 3.7):
			_paint_facing(end, Rect2(side * (3.2 + stripe * 3.2) - 0.9, _end - 50.0, 1.8, 30.0))
		_paint_facing(end, Rect2(side * 9.0 - 3.0, _end - 360.0, 6.0, 45.0))
		for bars: Array in [[_end - 180.0, 3], [_end - 480.0, 2], [_end - 630.0, 1]]: # touchdown zone
			for i in bars[1]:
				_paint_facing(end, Rect2(side * (7.0 + i * 3.0) - 0.9, bars[0], 1.8, 22.5))
	for i in number.length():
		for bar: String in DIGITS[number[i]]:
			var box: Rect2 = BARS[bar]
			var middle := Vector2(-5.0 + 10.0 * i, _end - 76.0)
			_paint_facing(end, Rect2(middle.x + box.position.x * 3.0, middle.y - box.end.y * 9.0, box.size.x * 3.0, box.size.y * 9.0))


func _paint_facing(end: float, piece: Rect2) -> void:
	_paint(piece if end > 0.0 else Rect2(-piece.end, piece.size), PAINT)


## Adds a flat rectangle, just above the pavement unless told otherwise.
func _paint(piece: Rect2, colour: Color, height := 0.04) -> void:
	var corners := [piece.position, Vector2(piece.end.x, piece.position.y), piece.end, Vector2(piece.position.x, piece.end.y)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		_surface.set_normal(Vector3.UP)
		_surface.set_color(colour.srgb_to_linear())
		_surface.add_vertex(Vector3(corners[i].x, height, corners[i].y))


func _add_lights(place: Node3D) -> void:
	var white: Array[Vector3] = []
	var green: Array[Vector3] = []
	var red: Array[Vector3] = []
	var blue: Array[Vector3] = []
	for z in range(-int(_end), int(_end) + 1, 60):
		for side: float in [-1.0, 1.0]:
			white.append(Vector3(side * (_edge + 2.0), 0.4, z))
			if _strip.paved.size() > 1:
				blue.append(Vector3(_strip.paved[1].get_center().x + side * 13.0, 0.4, z))
	for end: float in [-1.0, 1.0]:
		for i in 11:
			green.append(Vector3(-20.0 + i * 4.0, 0.4, end * (_end + 3.0)))
			red.append(Vector3(-20.0 + i * 4.0, 0.4, end * (_end + 6.0)))
		for row in range(1, 10): # approach lights, with one wide bar
			for i in range(-2, 3) if row != 5 else range(-7, 8):
				white.append(Vector3(i * 2.0, 0.6, end * (_end + 6.0 + row * 30.0)))
	_scatter_lights(place, white, Color("#fff3cf"))
	_scatter_lights(place, green, Color("#4dff88"))
	_scatter_lights(place, red, Color("#ff4a3d"))
	_scatter_lights(place, blue, Color("#4d8dff"))


## Leaves out the lights that would stand on another strip's pavement.
func _scatter_lights(place: Node3D, all: Array[Vector3], colour: Color) -> void:
	var others := strips().filter(func(strip: Strip) -> bool: return strip != _strip)
	var spots := all.filter(func(spot: Vector3) -> bool:
		var at := _strip.frame() * spot
		return not others.any(func(strip: Strip) -> bool: return strip.is_paved(at.x, at.z)))
	var bulb := SphereMesh.new()
	bulb.radius = 0.3
	bulb.height = 0.6
	bulb.radial_segments = 8
	bulb.rings = 4
	bulb.material = _material(colour)
	bulb.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = bulb
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	place.add_child(node)


func _add_buildings() -> void:
	for building: Array in BUILDINGS:
		var node := MeshInstance3D.new()
		node.mesh = load(MODELS + building[0] + ".res")
		node.position = Vector3(building[1], 0.0, building[2])
		node.rotation_degrees.y = building[3]
		add_child(node)


func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	return material
