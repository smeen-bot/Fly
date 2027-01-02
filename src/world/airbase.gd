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
const CONCRETE := Color("#8e8d87")
const PAINT := Color("#d9dcdc")
const YELLOW := Color("#c99a26")
const PAVEMENT := preload("res://src/world/pavement.gdshader")
const LIGHT := preload("res://src/world/runway_light.gdshader")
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
## The service road behind the buildings, with its car park and the way to the gate and the apron. Only to look at: no jet fits there.
const SERVICE: Array[Rect2] = [Rect2(-412.0, -300.0, 7.0, 620.0), Rect2(-505.0, 86.0, 93.0, 8.0), Rect2(-405.0, 86.0, 63.5, 8.0), Rect2(-405.0, 160.0, 24.0, 54.0)]
## The fence round the base, as x and z. It is open at the gate.
const FENCE: Array[Array] = [
	[Vector2(-176, -330), Vector2(-500, -330), Vector2(-500, 84)], [Vector2(-500, 96), Vector2(-500, 345), Vector2(-176, 345)]]
## Smaller things round the apron, by their kind in Clutter: x, z and degrees. Clear of the yellow lines that jets follow.
const CLUTTER := {
	"container": [[-430, -262, 2], [-430, -259.2, 1], [-430, -256.4, 0], [-430, -246, 3], [-441, -262, 0], [-441, -259.2, 92], [-452, -240, 45], [-398, -60, 90],
		[-396, 55, 0], [-396, 58, 1], [-372, 148, 0]],
	"skip": [[-398, 20, 0], [-366, 140, 90]], "cable_drum": [[-424, -240, 20], [-424, -237.5, 60], [-426, -235, 0]],
	"crates": [[-336, -18, 5], [-336, 10, 80], [-436, -240, 0], [-436, -236, 10], [-336, -174, 0], [-420, -262, 0]],
	"drums": [[-336, -138, 0], [-337, -52, 90], [-262, -258, 0], [-259, -258, 0], [-337, 71, 90], [-444, -240, 30]],
	"extinguisher": [[-338.5, -204, -90], [-338.5, -144, -90], [-338.5, -84, -90], [-338.5, -24, -90], [-338.5, 14.5, -90], [-338.5, 65.5, -90], [-252, -258, 180]],
	"power_cart": [[-334, -165, 60], [-334, -46, 100], [-333, 12, 80], [-333, 8, 84], [-333, 4, 90]],
	"work_stand": [[-335, 68, 200], [-335, -141, 90]], "tow_bar": [[-333, 73, 90], [-333, 75, 92], [-334, -106, 10]],
	"chocks": [[-322, -153, 90], [-322, -33, 90], [-336, -48, 40], [-336, 16, 70], [-322, 42, 90]],
	"barrier": [[-496, 82, 90], [-490, 99, 90], [-482, 84, 90], [-262, -254, 90], [-217, -254, 90], [-217, -257.2, 90], [-262, -250.6, 90], [-340, 84, 0], [-340, 96, 0]],
	"cone": [[-338, 78, 0], [-335, 79.5, 0], [-332, 80, 0], [-329, 79.5, 0], [-326, 78, 0], [-338, 99, 0], [-334, 99, 0]],
	"van": [[-384, 196, 90], [-384, 110, 2], [-366, 78, 90], [-409.5, -120, 0]],
	"truck_fuel": [[-225, -244, 90], [-213, -244, 90]], "truck_cargo": [[-384, -232, 0], [-388, -232, 0], [-407.3, 40, 180], [-452, -262, 90]],
	"flagpole": [[-338.5, 212, 0], [-494, 100, 0]],
}
## Stands by the ways onto the runway, turned to whoever taxies there, by what is written on them.
const SIGNS := {"runway": -64.5, "taxi": -132.0}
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
	_add_clutter()
	_add_marks()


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
		for piece in SERVICE:
			_paint(piece, Color.TRANSPARENT, -0.02)
		for space in 19: # the car park
			_paint(Rect2(-388.0, 160.0 + space * 3.0 - 0.06, 5.0, 0.12), PAINT)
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
		material.set_shader_parameter(surface + "_height", load("res://assets/textures/buildings/%s_height.png" % surface))
	material.set_shader_parameter("wear", load("res://assets/textures/buildings/wear.png"))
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
	var stands: Array[Transform3D] = []
	for spot: Vector3 in spots:
		stands.append(Transform3D(Basis.IDENTITY, spot - Vector3.UP * 0.4))
	Clutter.scatter(place, "runway_light", stands, 250.0)
	var bulb := SphereMesh.new()
	bulb.radius = 0.3
	bulb.height = 0.6
	bulb.radial_segments = 8
	bulb.rings = 4
	var look := ShaderMaterial.new()
	look.shader = LIGHT
	look.set_shader_parameter("colour", colour)
	bulb.material = look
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


func _add_clutter() -> void:
	for kind: String in CLUTTER:
		var places: Array[Transform3D] = []
		for thing: Array in CLUTTER[kind]:
			places.append(_standing(thing[0], thing[1], thing[2]))
		if kind == "container": # some stand on others
			places.append_array([places[0].translated(Vector3.UP * 2.59), places[1].translated(Vector3.UP * 2.59), places[8].translated(Vector3.UP * 2.59)])
		Clutter.scatter(self, kind, places, 2500.0 if kind in ["container", "flagpole", "truck_fuel", "truck_cargo"] else 900.0)
	var cars: Array[Transform3D] = []
	for space in 18:
		if hash(space) % 3 > 0:
			cars.append(_standing(-385.4, 161.5 + space * 3.0, 90.0 if hash(space) % 5 > 0 else -90.0))
	Clutter.scatter(self, "car", cars, 900.0)
	var lamps: Array[Transform3D] = []
	for z in range(-280, 320, 40):
		lamps.append(_standing(-413.0, z, -90.0))
	Clutter.scatter(self, "lamp_post", lamps, 1200.0)
	var panels: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	for corners in FENCE:
		var line := PackedVector2Array(corners)
		for i in line.size() - 1:
			var way := line[i].direction_to(line[i + 1])
			var turned := Basis(Vector3.UP, -way.angle()) # a panel reaches 3 m along its x
			for step in int(line[i].distance_to(line[i + 1]) / 3.0) + 1:
				var at := line[i] + way * step * 3.0
				posts.append(Transform3D(turned, Vector3(at.x, -KERB, at.y)))
				if step < int(line[i].distance_to(line[i + 1]) / 3.0):
					panels.append(posts[-1])
	Clutter.scatter(self, "fence", panels, 700.0)
	Clutter.scatter(self, "fence_post", posts, 700.0)


## On the pavement or beside it, turned this many degrees.
func _standing(x: float, z: float, degrees: float) -> Transform3D:
	var paved := strips()[0].paved.any(func(piece: Rect2) -> bool: return piece.has_point(Vector2(x, z))) \
			or SERVICE.any(func(piece: Rect2) -> bool: return piece.has_point(Vector2(x, z)))
	return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), Vector3(x, 0.0 if paved else -KERB, z))


## Numbers and signs on the walls, and what jets and carts leave on the ground.
func _add_marks() -> void:
	var number := 21
	for building: Array in BUILDINGS:
		var front := Transform3D(Basis(Vector3.UP, deg_to_rad(building[3])), Vector3(building[1], 0.0, building[2]))
		var ground := func(x: float, z: float, degrees: float) -> Transform3D:
			return front * Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), Vector3(x, 0.0, z))
		match building[0]:
			"shelter", "shelter_open":
				Clutter.mark(self, "shelter_%d" % number, Clutter.on_wall(front, Vector3(0.0, 9.1, 0.0)), Vector2(2.4, 1.8), 700.0, 3.0)
				Clutter.mark(self, "shelter_%d" % number, ground.call(5.0, -14.0, 180.0), Vector2(4.0, 3.0), 500.0)
				Clutter.mark(self, "stripes", ground.call(0.0, -1.6, 0.0), Vector2(18.0, 0.6), 400.0)
				Clutter.mark(self, "oil_%d" % (1 + number % 2), ground.call(0.8, -19.0, number * 77.0), Vector2(4.0, 4.0), 300.0)
				Clutter.mark(self, "oil_%d" % (1 + (number + 1) % 2), ground.call(-3.0, -11.0, number * 40.0), Vector2(2.2, 2.2), 200.0)
				Clutter.mark(self, "no_smoking", Clutter.on_wall(front, Vector3(-9.6, 2.2, 0.0)), Vector2(1.2, 0.6), 200.0, 3.0)
				number += 1
			"maintenance_hangar":
				Clutter.mark(self, "station", Clutter.on_wall(front, Vector3(0.0, 14.2, 0.6)), Vector2(18.0, 1.7), 1200.0, 1.0)
				Clutter.mark(self, "stripes", ground.call(-12.0, -1.3, 0.0), Vector2(24.0, 0.8), 400.0)
				Clutter.mark(self, "stripes", ground.call(12.0, -1.3, 0.0), Vector2(24.0, 0.8), 400.0)
				for i in 5:
					Clutter.mark(self, "oil_%d" % (1 + i % 2), ground.call(-16.0 + i * 8.3, -8.0 - i * 5 % 9, i * 70.0), Vector2.ONE * (2.0 + i % 3), 250.0)
			"fire_station":
				Clutter.mark(self, "fire_station", Clutter.on_wall(front, Vector3(-3.5, 6.05, 0.0)), Vector2(7.5, 0.7), 500.0, 0.6)
			"fuel_depot":
				for x: float in [-14.0, 0.0, 14.0]:
					Clutter.mark(self, "oil_1", ground.call(x, -18.0, x * 9.0), Vector2(5.0, 5.0), 300.0)
	# Where jets turn off the taxiway, and where they swing round on the apron.
	for spot: Array in [[-155.0, -95.0, 0.0], [-155.0, 40.0, 0.0], [-205.0, -140.0, 90.0], [-240.0, 20.0, 200.0], [-300.0, 70.0, 250.0], [-210.0, 150.0, 30.0], [-280.0, 160.0, 120.0]]:
		Clutter.mark(self, "tyres", _standing(spot[0], spot[1], spot[2]), Vector2(20.0, 20.0), 500.0)
	var stands: Array[Transform3D] = []
	for piece: Rect2 in strips()[0].paved.slice(3):
		for what: String in SIGNS:
			var stand := _standing(SIGNS[what], piece.end.y + 3.0 if piece.position.y < 0.0 else piece.position.y - 3.0, 90.0) # its front faces the taxiway
			stands.append(stand)
			Clutter.mark(self, what, Clutter.on_wall(stand, Vector3(0.0, 0.65, -0.12)), Vector2(2.16, 0.78), 250.0, 0.1)
	Clutter.scatter(self, "taxi_sign", stands, 600.0)


func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	return material
