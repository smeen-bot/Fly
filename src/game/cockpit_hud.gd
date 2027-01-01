class_name CockpitHud
extends Control
## The picture on the glass of the F-16AM's head-up display, which hud_glass.gdshader puts at its true place in the sky. The symbols, their places
## and the texts are War Thunder's HUD for the Norwegian F-16AM: ilselbit967.nut in the community datamine 2.63.0.47, in shares of the picture.

const GREEN := Color8(10, 255, 10)
## War Thunder has 40 of 1024. Larger here, because the glass of this model is smaller.
const TYPE := 0.048
const KNOTS := 1.943844
const FEET := 3.28084

## Degrees across the picture, and its middle above the nose. Fitted to the glass of the model as seen from the pilot's eye.
@export var field := 17.0
@export var middle := -4.0

var aircraft: Aircraft
## Pixels of the screen for each pixel of the picture, which keeps the lines thick enough to see.
var on_screen := 1.0

var _most_g := 1.0


## Where a direction in the aircraft's axes is in a square picture this many pixels wide, or INF behind the wings.
static func place(way: Vector3, side: float, p_field: float, p_middle: float) -> Vector2:
	if way.z >= -0.01 * way.length():
		return Vector2.INF
	var scale_by := side * 0.5 / tan(deg_to_rad(p_field) * 0.5)
	return Vector2(side * 0.5 + way.x / -way.z * scale_by, side * 0.5 - (way.y / -way.z - tan(deg_to_rad(p_middle))) * scale_by)


func _process(_delta: float) -> void:
	if aircraft != null:
		_most_g = maxf(_most_g, aircraft.model.g_load)
		queue_redraw()


func _at(way: Vector3) -> Vector2:
	return place(way, size.x, field, middle)


func _line() -> float:
	return maxf(size.x / 300.0, 1.4 / on_screen)


func _stroke(points: PackedVector2Array) -> void:
	draw_polyline(points, GREEN, _line(), true)


func _write(at: Vector2, text: String, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var type := roundi(size.x * TYPE)
	draw_string(get_theme_default_font(), at * size.x + Vector2(0.0, type * 0.8), text, alignment, width * size.x if width > 0.0 else -1.0, type, GREEN)


func _draw() -> void:
	if aircraft == null or not aircraft.alive:
		return
	var model := aircraft.model
	var here := aircraft.get_global_transform_interpolated()
	var axes := here.basis.orthonormalized()
	var seeker := aircraft.seeker()
	var heat_seeking := aircraft.chosen == null and seeker != null and seeker.state != Seeker.State.OFF
	var contact := aircraft.radar.target() if aircraft.radar != null else null
	var dogfight := heat_seeking and contact != null
	var ground := aircraft.chosen as GroundWeaponSpec
	var nose := _at(Vector3.FORWARD)
	for arm: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_stroke([nose + arm * size.x * 0.03, nose + arm * size.x * 0.012])
	_draw_course(axes)
	_draw_bank(axes)
	if not dogfight:
		_draw_path(model, axes, contact == null or heat_seeking or ground != null)
		_draw_tapes(model)
	_write(Vector2(0.2, 0.17), "%.1f" % model.g_load)
	_write(Vector2(0.1, 0.79), "%.1f" % _most_g)
	_write(Vector2(0.2, 0.695), "ARM")
	_write(Vector2(0.2, 0.745), "%.2f" % (model.velocity.length() / FlightModel.SPEED_OF_SOUND))
	_write(Vector2(0.1, 0.84), "DGFT" if dogfight else "%d SRM" % aircraft.missiles.size() if heat_seeking else ("CCIP" if ground.unguided else "CCRP") if ground != null else "EEGS")
	_draw_radar_height(model)
	if heat_seeking:
		_draw_seeker(here, axes, seeker)
	if ground != null and aircraft.ground_aim().is_finite():
		_draw_ground(aircraft.ground_aim() - here.origin, axes)
	elif contact != null:
		_draw_target(contact, here, axes, heat_seeking)
	elif heat_seeking:
		_write(Vector2(0.77, 0.83), "XXX")


## The ladder and the flight path marker. The ladder's lines are at their true height in the sky.
func _draw_path(model: FlightModel, axes: Basis, ladder: bool) -> void:
	if model.velocity.length() < 1.0:
		return
	var along := model.velocity.normalized()
	var at := _at(along * axes)
	if not at.is_finite():
		return
	at = at.clamp(size * 0.06, size * 0.94)
	var unit := size.x * 0.03
	draw_arc(at, unit * 0.3, 0.0, TAU, 24, GREEN, _line(), true)
	for arm: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
		_stroke([at + arm * unit * 0.3, at + arm * unit * (0.7 if arm == Vector2.UP else 1.0)])
	var flat := Vector3(along.x, 0.0, along.z)
	if not ladder or flat.length() < 0.02:
		return
	flat = flat.normalized()
	var side := flat.cross(Vector3.UP)
	for degrees in range(-85, 90, 5):
		var way := flat.rotated(side, deg_to_rad(degrees))
		var centre := _at(way * axes)
		var beside := _at((way + side * 0.01) * axes)
		if not centre.is_finite() or not beside.is_finite() or absf(centre.y - size.y * 0.5) > size.y * 0.75:
			continue
		var right := centre.direction_to(beside)
		var down := right.orthogonal() * (-1.0 if right.orthogonal().dot(_at(way.rotated(side, -0.01) * axes) - centre) < 0.0 else 1.0)
		var to_horizon := down if degrees > 0 else -down
		for end: float in [-1.0, 1.0]:
			var inner := centre + right * end * size.x * 0.07
			var outer := centre + right * end * size.x * (0.3 if degrees == 0 else 0.17)
			if degrees < 0:
				draw_dashed_line(inner, outer, GREEN, _line(), size.x * 0.018)
			else:
				_stroke([inner, outer])
			if degrees != 0:
				_stroke([outer, outer + to_horizon * size.x * 0.015])
				_write((outer + right * end * size.x * 0.03) / size.x - Vector2(0.05, TYPE * 0.5), str(absi(degrees)), HORIZONTAL_ALIGNMENT_CENTER, 0.1)


## Knots indicated on the left, feet on the right. Values pass a mark in the middle and stand in a box beside it.
func _draw_tapes(model: FlightModel) -> void:
	var knots := model.indicated_speed() * KNOTS
	var feet := maxf(model.position.y, 0.0) * FEET
	# Both have a line for every 3.75% of the picture: 10 knots or 100 feet.
	for i in range(-7, 8):
		var ten := roundi(knots / 10.0) + i
		var y := 0.45 - (ten * 10.0 - knots) * 0.00375
		if ten >= 0 and y > 0.2 and y < 0.7 and absf(y - 0.45) > 0.03:
			_stroke([Vector2(0.27, y) * size.x, Vector2(0.255 if ten % 5 > 0 else 0.24, y) * size.x])
			if ten % 5 == 0:
				_write(Vector2(0.12, y - TYPE * 0.5), str(ten), HORIZONTAL_ALIGNMENT_RIGHT, 0.11)
		var hundred := roundi(feet / 100.0) + i
		y = 0.45 - (hundred * 100.0 - feet) * 0.000375
		if hundred >= 0 and y > 0.2 and y < 0.7 and absf(y - 0.45) > 0.03:
			_stroke([Vector2(0.75, y) * size.x, Vector2(0.765 if hundred % 5 > 0 else 0.78, y) * size.x])
			if hundred % 5 == 0:
				_write(Vector2(0.79, y - TYPE * 0.5), "%02d.%d" % [hundred / 10, hundred % 10])
	_stroke([Vector2(0.27, 0.45) * size.x, Vector2(0.23, 0.45) * size.x])
	_write(Vector2(0.275, 0.43), "C")
	_boxed(Vector2(0.11, 0.43), "%d" % roundi(knots), 0.11)
	_boxed(Vector2(0.79, 0.43), "%d,%03d" % [int(feet) / 1000, int(feet) % 1000], 0.16)


## Text at the right of a box, both given in shares of the picture.
func _boxed(at: Vector2, text: String, width: float) -> void:
	draw_rect(Rect2(at * size.x, Vector2(width, TYPE * 1.08) * size.x), GREEN, false, _line())
	_write(at, text, HORIZONTAL_ALIGNMENT_RIGHT, width - 0.006)


func _draw_radar_height(model: FlightModel) -> void:
	var over := roundi(maxf(model.position.y - aircraft.terrain.height_at(model.position.x, model.position.z), 0.0) * FEET / 10.0) * 10
	_write(Vector2(0.75, 0.74), "R")
	_boxed(Vector2(0.79, 0.74), "%d,%03d" % [over / 1000, over % 1000], 0.16)


## The heading at the top.
func _draw_course(axes: Basis) -> void:
	var heading := HelmetDisplay.heading(-axes.z)
	_stroke([Vector2(0.5, 0.0) * size.x, Vector2(0.5, 0.02) * size.x])
	for i in range(-3, 4):
		var mark := (roundi(heading / 5.0) + i) * 5
		var x := 0.5 + (mark - heading) * 0.015
		if absf(x - 0.5) > 0.2:
			continue
		var ten := posmod(mark, 10) == 0
		_stroke([Vector2(x, 0.025) * size.x, Vector2(x, 0.045 if ten else 0.037) * size.x])
		if ten:
			_write(Vector2(x - 0.05, 0.05), "%02d" % (posmod(mark, 360) / 10), HORIZONTAL_ALIGNMENT_CENTER, 0.1)


## The scale for the bank at the bottom, with a triangle that moves along it.
func _draw_bank(axes: Basis) -> void:
	var centre := Vector2(0.5, 0.65) * size.x
	for degrees: float in [-45, -30, -20, -10, 0, 10, 20, 30, 45]:
		var way := Vector2.DOWN.rotated(-deg_to_rad(degrees))
		_stroke([centre + way * size.x * 0.27, centre + way * size.x * (0.3 if absf(degrees) in [0.0, 30.0, 45.0] else 0.285)])
	var bank := clampf(atan2(-axes.x.y, axes.y.y), -PI * 0.25, PI * 0.25)
	var tip := Vector2.DOWN.rotated(bank)
	var foot := centre + tip * size.x * 0.235
	_stroke([centre + tip * size.x * 0.265, foot + tip.orthogonal() * size.x * 0.012, foot - tip.orthogonal() * size.x * 0.012, centre + tip * size.x * 0.265])


## The circle for the heat-seeking missile, and a diamond on what it looks at.
func _draw_seeker(here: Transform3D, axes: Basis, seeker: Seeker) -> void:
	draw_arc(size * 0.5, size.x * 0.1, 0.0, TAU, 48, GREEN, _line(), true)
	var way := seeker.look
	if seeker.state == Seeker.State.LOCKED and is_instance_valid(seeker.target):
		way = seeker.target.get_global_transform_interpolated().origin - here.origin
	var at := _at(way * axes)
	if not at.is_finite():
		return
	at = at.clamp(size * 0.02, size * 0.98)
	var half := size.x * 0.02
	_stroke([at + Vector2.UP * half, at + Vector2.RIGHT * half, at + Vector2.DOWN * half, at + Vector2.LEFT * half, at + Vector2.UP * half])


## The radar's target: a square with heat seekers, otherwise a broken circle and the dot to lay on it with the gun.
func _draw_target(contact: Radar.Contact, here: Transform3D, axes: Basis, heat_seeking: bool) -> void:
	var there := contact.plane.get_global_transform_interpolated().origin if aircraft.radar.mode == Radar.Mode.TRACK else contact.position
	var gap := there - here.origin
	_write(Vector2(0.77, 0.83), distance_text(gap.length()))
	var spot := _at(gap * axes)
	if not spot.is_finite():
		return
	var at := spot.clamp(size * 0.05, size * 0.95)
	var half := size.x * 0.025
	if heat_seeking:
		draw_rect(Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), GREEN, false, _line())
		return
	for i in 12:
		draw_arc(at, half, TAU * i / 12.0, TAU * (i + 0.5) / 12.0, 4, GREEN, _line(), true)
	draw_arc(at, half * 0.75, -PI * 0.5, -PI * 0.5 + TAU * clampf(gap.length() / 3657.6, 0.0, 1.0), 24, GREEN, _line(), true)
	if gap.length() < Hud.LEAD_RANGE and at == spot: # on the target, the gun hits
		var lead := _at((aircraft.lead_point(contact.plane) - aircraft.model.position) * axes)
		if lead.is_finite():
			draw_circle(spot + _at(Vector3.FORWARD) - lead, size.x * 0.01, GREEN, false, _line(), true)


## The spot the ground weapon goes to, crossed out when it is outside the picture.
func _draw_ground(gap: Vector3, axes: Basis) -> void:
	_write(Vector2(0.77, 0.83), distance_text(gap.length()))
	var spot := _at(gap * axes)
	if not spot.is_finite():
		return
	var at := spot.clamp(size * 0.03, size * 0.97)
	var half := size.x * 0.015
	draw_rect(Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), GREEN, false, _line())
	if at != spot:
		_stroke([at - Vector2(half, half), at + Vector2(half, half)])
		_stroke([at + Vector2(-half, half), at + Vector2(half, -half)])


## Hundreds of feet up to a nautical mile, and nautical miles beyond.
static func distance_text(metres: float) -> String:
	var tens := int(metres * FEET * 0.1)
	if tens <= 607:
		return "F%03d.%d" % [tens / 10, tens % 10]
	var miles := metres / HelmetDisplay.NAUTICAL_MILE
	return "F%03d.%d" % [int(miles), int(miles * 10.0) % 10]
