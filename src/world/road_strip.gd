class_name RoadStrip
extends Airbase
## A straight piece of the road through Fortunsdalen where jets land to refuel, rearm and be repaired, as Norwegian
## crews practise on public roads. A fuel truck and an ammunition truck stand beside it, with cones and edge lights.
## Local -Z is up the valley. The scenery: nothing collides with it.

## The road, 1,500 by 20 m, with a wider place at each end to turn round.
const PAVED: Array[Rect2] = [Rect2(-10.0, -750.0, 20.0, 1500.0), Rect2(-22.0, -750.0, 12.0, 60.0), Rect2(10.0, -750.0, 12.0, 60.0),
		Rect2(-22.0, 690.0, 12.0, 60.0), Rect2(10.0, 690.0, 12.0, 60.0)]
## Level ground, which tools/maps/fortun.py made.
const LEVELLED := Rect2(-55.0, -780.0, 110.0, 1560.0)
## The crew works on a jet that stopped this close to the trucks, along the road, and to the middle of it, on the grass too.
const CREW_REACH := 300.0
const CREW_ASIDE := 22.0
## Where the trucks stand: x and z.
const FUEL_TRUCK := Vector2(17.5, -14.0)
const AMMUNITION_TRUCK := Vector2(17.5, 12.0)
const GREEN := Color("#3f4a37")
const ORANGE := Color("#e8601c")
const TYRE := Color("#17181a")


func _ready() -> void:
	pass # place() builds it


## Builds it where the land has kept room for it.
func place(on: Strip) -> void:
	_strip = on
	_end = on.paved[0].end.y
	_edge = on.paved[0].end.x
	transform = on.frame()
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in on.paved:
		_paint(piece, Color.TRANSPARENT, 0.0)
	for z in range(-740, 740, 12): # a Norwegian road's yellow middle line and white edges
		_paint(Rect2(-0.08, z, 0.16, 9.0), YELLOW)
	for side: float in [-1.0, 1.0]:
		_paint(Rect2(side * (_edge - 0.6) - 0.1, -_end, 0.2, _end * 2.0), PAINT)
		_paint(Rect2(-_edge + 1.0, side * (_end - 65.0) - 0.4, _edge * 2.0 - 2.0, 0.8), PAINT) # thresholds
		_paint(Rect2(2.0, side * CREW_REACH - 0.3, _edge - 3.0, 0.6), YELLOW) # stop between these
	var mesh := MeshInstance3D.new()
	mesh.mesh = _surface.commit()
	mesh.material_override = _pavement_material()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	var white: Array[Vector3] = []
	var ends: Array[Vector3] = []
	for z in range(-int(_end), int(_end) + 1, 50):
		for side: float in [-1.0, 1.0]:
			white.append(Vector3(side * (_edge + (1.5 if absf(z) < 690.0 else 13.5)), 0.4, z))
	for i in 9:
		for end: float in [-1.0, 1.0]:
			ends.append(Vector3(-10.0 + i * 2.5, 0.4, end * (_end + 2.0)))
	_scatter_lights(self, white, Color("#fff3cf"))
	_scatter_lights(self, ends, Color("#4dff88"))
	_add_cones()
	_add_truck(FUEL_TRUCK, true)
	_add_truck(AMMUNITION_TRUCK, false)


## True while something at this point is where the crew works. The point is on the map.
func is_with_crew(at: Vector3) -> bool:
	var local := _strip.to_local(at.x, at.z)
	return absf(local.y) < CREW_REACH and absf(local.x) < CREW_ASIDE


func _add_cones() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.22
	cone.height = 0.75
	cone.radial_segments = 8
	cone.material = _material(ORANGE)
	for z in range(-40, 41, 8):
		_add_part(self, cone, Vector3(_edge + 1.8, 0.37, z))


## An army truck, 8 m long, facing up the valley: a cab, wheels, and a fuel tank or a covered bed.
func _add_truck(at: Vector2, fuel: bool) -> void:
	var truck := Node3D.new()
	truck.position = Vector3(at.x, 0.0, at.y)
	add_child(truck)
	var paint := _material(GREEN)
	_add_part(truck, _box(Vector3(2.4, 0.35, 8.0), paint), Vector3(0.0, 0.95, 0.0))
	_add_part(truck, _box(Vector3(2.4, 1.9, 2.0), paint), Vector3(0.0, 2.05, -2.9))
	_add_part(truck, _box(Vector3(2.1, 0.7, 0.1), _material(TYRE)), Vector3(0.0, 2.45, -3.92))
	if fuel:
		var tank := CylinderMesh.new()
		tank.top_radius = 1.1
		tank.bottom_radius = 1.1
		tank.height = 5.4
		tank.material = paint
		_add_part(truck, tank, Vector3(0.0, 2.2, 1.1), Vector3(PI * 0.5, 0.0, 0.0))
	else:
		_add_part(truck, _box(Vector3(2.4, 2.1, 5.4), _material(GREEN.lightened(0.12))), Vector3(0.0, 2.2, 1.1))
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.55
	wheel.bottom_radius = 0.55
	wheel.height = 0.4
	wheel.radial_segments = 16
	wheel.material = _material(TYRE)
	for side: float in [-1.0, 1.0]:
		for z: float in [-2.8, 1.6, 2.9]:
			_add_part(truck, wheel, Vector3(side * 1.05, 0.55, z), Vector3(0.0, 0.0, PI * 0.5))


func _box(size: Vector3, material: Material) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	return box


func _add_part(to: Node3D, mesh: Mesh, at: Vector3, turned := Vector3.ZERO) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation = turned
	to.add_child(part)
