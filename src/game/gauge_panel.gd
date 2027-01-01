class_name GaugePanel
extends TextureRect
## The F-16AM's front panel around the menu's screen: a picture of the 3D model in C:/GodotProjects/fly-ui-draft/pbr, with what moves on top.

## Each engine gauge: its middle, radius, where the needle stands, from 0 to 1 of the scale, and how fast it quivers.
const GAUGES: Array[Dictionary] = [
	{"at": Vector2(1458, 386), "radius": 44.0, "value": 0.38, "rate": 1.7},
	{"at": Vector2(1474, 502), "radius": 54.0, "value": 0.84, "rate": 1.0},
	{"at": Vector2(1488, 642), "radius": 64.0, "value": 0.655, "rate": 2.4},
	{"at": Vector2(1502, 800), "radius": 71.0, "value": 0.36, "rate": 0.7},
]
## The scales go this many degrees to either side of up.
const SWEEP := 125.0
const QUIVER := 1.0
const LIT := Color("#c3d9c8")
const SHADED := Color("#7f9586")
const SHADOW := Color(0.0, 0.0, 0.0, 0.45)
## Seconds for the caution light to dim and come back.
const PULSE := 2.6

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	$LampOff.modulate.a = 0.375 * (1.0 - cos(_time / PULSE * TAU))
	queue_redraw()


func _draw() -> void:
	for gauge in GAUGES:
		var wave := sin(_time * gauge.rate) + 0.6 * sin(_time * gauge.rate * 2.7)
		var turn := deg_to_rad(lerpf(-SWEEP, SWEEP, gauge.value) + QUIVER * wave * 0.6)
		var long: float = gauge.radius * 0.82
		var tail: float = gauge.radius * 0.22
		draw_set_transform(gauge.at + Vector2(1.0, 4.0), turn)
		draw_colored_polygon([Vector2(-3.6, tail), Vector2(-1.6, -long), Vector2(1.6, -long), Vector2(3.6, tail)], SHADOW)
		draw_set_transform(gauge.at, turn)
		draw_colored_polygon([Vector2(-3.6, tail), Vector2(-1.6, -long), Vector2(0.0, -long), Vector2(0.0, tail)], LIT)
		draw_colored_polygon([Vector2(0.0, tail), Vector2(0.0, -long), Vector2(1.6, -long), Vector2(3.6, tail)], SHADED)
		draw_polyline([Vector2(-3.6, tail), Vector2(-1.6, -long), Vector2(1.6, -long), Vector2(3.6, tail), Vector2(-3.6, tail)], SHADED, 0.8, true) # smooths the edges
		draw_circle(Vector2.ZERO, gauge.radius * 0.11, Color("#1c2022"), true, -1.0, true)
