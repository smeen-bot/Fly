class_name Airbase
extends Node3D
## A Norwegian air force base on levelled ground by the sea: runway 34/16, a taxiway, and an apron with
## shelters, a hangar, a control tower and what else a base needs around it.
## Where it lies is static, so the terrain can level the ground and aircraft can find the pavement without this node.
## Local -Z is the direction of runway 34, +X its right. The buildings are scenery: nothing collides with them.

## Middle of the runway. Both approaches are over open sea.
const SITE := Vector3(16500.0, 35.0, 500.0)
const HEADING := 345.0
const RUNWAY := Rect2(-22.5, -1500.0, 45.0, 3000.0)
const TAXIWAY := Rect2(-161.5, -1500.0, 23.0, 3000.0)
const APRON := Rect2(-341.5, -250.0, 180.0, 500.0)
## All the paved ground. The pieces touch without overlapping.
const PAVED: Array[Rect2] = [
	RUNWAY, TAXIWAY, APRON,
	Rect2(-138.5, -1500.0, 116.0, 23.0), Rect2(-138.5, -11.5, 116.0, 23.0), Rect2(-138.5, 1477.0, 116.0, 23.0),
]
## Level ground, and how far around it the slopes back to the old ground reach.
## Wider than what stands on it by more than a terrain cell.
const LEVELLED := Rect2(-650.0, -2000.0, 900.0, 4000.0)
const SLOPES := 700.0
## The ground lies this far below the pavement, so the two do not flicker.
const KERB := 0.15
## How far from the runway end an aircraft starts.
const START := 60.0

const ASPHALT := Color("#45484d")
const CONCRETE := Color("#7f8285")
const SNOW := Color("#d5dde5")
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
	"1": ["right_up", "right_down"],
	"3": ["top", "middle", "bottom", "right_up", "right_down"],
	"4": ["left_up", "middle", "right_up", "right_down"],
	"6": ["top", "middle", "bottom", "left_up", "left_down", "right_down"],
}

var _surface: SurfaceTool


## Where the base stands and which way it faces.
static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(HEADING)), SITE)


## The start of runway 34, on the pavement and facing along it.
static func runway_start() -> Transform3D:
	return frame().translated_local(Vector3(0.0, 0.0, RUNWAY.end.y - START))


## Height of the pavement at a point seen from above, or -INF off it.
static func pavement_at(point: Vector3) -> float:
	var local := _to_local(point.x, point.z)
	for piece in PAVED:
		if piece.has_point(local):
			return SITE.y
	return -INF


## True on the levelled ground, where nothing should grow.
static func on_site(x: float, z: float) -> bool:
	return LEVELLED.has_point(_to_local(x, z))


## The height of the ground after building the base, from its height before.
static func level(x: float, z: float, height: float) -> float:
	var local := _to_local(x, z)
	var away := local.distance_to(local.clamp(LEVELLED.position, LEVELLED.end))
	return lerpf(SITE.y - KERB, height, smoothstep(0.0, SLOPES, away))


static func _to_local(x: float, z: float) -> Vector2:
	return (Vector2(x, z) - Vector2(SITE.x, SITE.z)).rotated(-deg_to_rad(HEADING))


func _ready() -> void:
	transform = frame()
	_add_pavement()
	_add_lights()
	_add_buildings()


func _add_pavement() -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in PAVED:
		_paint(piece, Color.TRANSPARENT, 0.0)
	for z in range(-1140, 1141, 60): # centre line
		_paint(Rect2(-0.45, z - 15.0, 0.9, 30.0), PAINT)
	for side: float in [-1.0, 1.0]:
		_paint(Rect2(side * 21.0 - 0.45, RUNWAY.position.y, 0.9, RUNWAY.size.y), PAINT)
	_paint_runway_end(1.0, "34")
	_paint_runway_end(-1.0, "16")
	_paint_taxi_lines()
	var mesh := MeshInstance3D.new()
	mesh.mesh = _surface.commit()
	mesh.material_override = _pavement_material()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _pavement_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PAVEMENT
	for surface: String in ["asphalt", "concrete"]:
		for map: String in ["color", "normal", "roughness"]:
			material.set_shader_parameter("%s_%s" % [surface, map], load(TEXTURES + "%s_%s.jpg" % [surface, map]))
	material.set_shader_parameter("asphalt_tint", ASPHALT)
	material.set_shader_parameter("concrete_tint", CONCRETE)
	material.set_shader_parameter("snow_tint", SNOW)
	var pieces := PackedVector4Array()
	for piece in PAVED:
		pieces.append(Vector4(piece.position.x, piece.position.y, piece.end.x, piece.end.y))
	material.set_shader_parameter("pieces", pieces)
	return material


## Yellow lines: along the taxiway, over to the runway, in to each shelter and the hangar, and where to hold short.
func _paint_taxi_lines() -> void:
	var middle := TAXIWAY.get_center().x
	_paint(Rect2(middle - 0.15, TAXIWAY.position.y + 11.5, 0.3, TAXIWAY.size.y - 23.0), YELLOW)
	for piece in PAVED.slice(3):
		_paint(Rect2(middle, piece.get_center().y - 0.15, RUNWAY.position.x - middle, 0.3), YELLOW)
		for i in 2: # two whole lines on the side to wait at, two broken ones towards the runway
			_paint(Rect2(-62.0 + i * 0.6, piece.position.y + 1.5, 0.3, piece.size.y - 3.0), YELLOW)
			for dash in 11:
				_paint(Rect2(-60.8 + i * 0.6, piece.position.y + 1.5 + dash * 1.9, 0.3, 0.95), YELLOW)
	for building: Array in BUILDINGS:
		if building[0] in ["shelter", "shelter_open", "maintenance_hangar"]:
			_paint(Rect2(APRON.position.x + 3.0, building[2] - 0.15, middle - APRON.position.x - 3.0, 0.3), YELLOW)
			_paint(Rect2(APRON.position.x + 22.0, building[2] - 3.0, 0.3, 6.0), YELLOW) # nose wheel stops here


## Threshold stripes, number and aiming points, read by a pilot landing from that end. end is 1 for the +Z end.
func _paint_runway_end(end: float, number: String) -> void:
	for side: float in [-1.0, 1.0]:
		for stripe in 6:
			_paint_facing(end, Rect2(side * (3.2 + stripe * 3.2) - 0.9, 1450.0, 1.8, 30.0))
		_paint_facing(end, Rect2(side * 9.0 - 3.0, 1140.0, 6.0, 45.0))
		for bars: Array in [[1320.0, 3], [1020.0, 2], [870.0, 1]]: # touchdown zone
			for i in bars[1]:
				_paint_facing(end, Rect2(side * (7.0 + i * 3.0) - 0.9, bars[0], 1.8, 22.5))
	for i in number.length():
		for bar: String in DIGITS[number[i]]:
			var box: Rect2 = BARS[bar]
			var middle := Vector2(-5.0 + 10.0 * i, 1424.0)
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


func _add_lights() -> void:
	var white: Array[Vector3] = []
	var green: Array[Vector3] = []
	var red: Array[Vector3] = []
	var blue: Array[Vector3] = []
	for z in range(-1500, 1501, 60):
		for side: float in [-1.0, 1.0]:
			white.append(Vector3(side * 24.5, 0.4, z))
			blue.append(Vector3(TAXIWAY.get_center().x + side * 13.0, 0.4, z))
	for end: float in [-1.0, 1.0]:
		for i in 11:
			green.append(Vector3(-20.0 + i * 4.0, 0.4, end * 1503.0))
			red.append(Vector3(-20.0 + i * 4.0, 0.4, end * 1506.0))
		for row in range(1, 10): # approach lights, with one wide bar
			for i in range(-2, 3) if row != 5 else range(-7, 8):
				white.append(Vector3(i * 2.0, 0.6, end * (1506.0 + row * 30.0)))
	_scatter_lights(white, Color("#fff3cf"))
	_scatter_lights(green, Color("#4dff88"))
	_scatter_lights(red, Color("#ff4a3d"))
	_scatter_lights(blue, Color("#4d8dff"))


func _scatter_lights(spots: Array[Vector3], colour: Color) -> void:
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
	add_child(node)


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
