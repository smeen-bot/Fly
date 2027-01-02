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
	_add_depot()


## True while something at this point is where the crew works. The point is on the map.
func is_with_crew(at: Vector3) -> bool:
	var local := _strip.to_local(at.x, at.z)
	return absf(local.y) < CREW_REACH and absf(local.x) < CREW_ASIDE


## Trucks that face up the valley, and what the crew has put out round them.
func _add_depot() -> void:
	var standing := func(x: float, z: float, degrees: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), Vector3(x, 0.0 if absf(x) < _edge else -KERB, z))
	var cones: Array[Transform3D] = []
	for z in range(-40, 41, 8):
		cones.append(standing.call(_edge + 1.8, z, 0.0))
	var things := {"truck_fuel": [standing.call(FUEL_TRUCK.x, FUEL_TRUCK.y, 0.0)], "truck_cargo": [standing.call(AMMUNITION_TRUCK.x, AMMUNITION_TRUCK.y, 0.0)],
			"cone": cones, "crates": [standing.call(15.5, 19.0, 10.0), standing.call(18.5, 19.5, 80.0), standing.call(15.0, 4.5, 90.0)], "drums": [standing.call(15.0, -22.0, 0.0)],
			"power_cart": [standing.call(14.5, -4.0, 20.0)], "extinguisher": [standing.call(13.0, -18.0, 90.0), standing.call(13.0, 8.0, 90.0)],
			"chocks": [standing.call(8.0, -2.0, 0.0)], "work_stand": [standing.call(14.5, 0.5, 90.0)]}
	for kind: String in things:
		var places: Array[Transform3D] = []
		places.assign(things[kind])
		Clutter.scatter(self, kind, places, 2000.0 if kind.begins_with("truck") else 700.0)
	for spot: Array in [[3.0, -8.0, 4.0], [-2.0, 3.0, 2.5], [5.0, 14.0, 3.0]]:
		Clutter.mark(self, "oil_%d" % (1 + int(spot[2]) % 2), Transform3D(Basis(Vector3.UP, spot[0]), Vector3(spot[0], 0.0, spot[1])), Vector2.ONE * spot[2], 250.0)
