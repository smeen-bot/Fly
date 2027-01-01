class_name HelmetDisplay
extends Control
## The F-16AM's helmet-mounted display in the cockpit view. It is on the pilot's visor, so its place is fixed on the screen and its marks
## follow the head. What it shows, where and in what colours is War Thunder's display for the Norwegian F-16AM: hmdtargo.nut in the
## community datamine 2.63.0.47, in shares of the screen. It shows nothing that one does not, such as missile warnings.

const GREEN := Color8(10, 255, 10)
const RED := Color8(255, 0, 0)
const LIGHT_BLUE := Color8(60, 200, 255)
const BLUE := Color8(10, 10, 255)
## Marks on targets stop at these edges and are crossed out beyond them.
const FIELD := Rect2(0.37, 0.35, 0.26, 0.35)
const KNOTS := 1.943844
const FEET := 3.28084
const NAUTICAL_MILE := 1852.0

## The display switches off when looking within this many degrees of the HUD, or of the middle of the instruments, this far below
## the nose. Worked out from War Thunder's hmdBlock spheres; that it goes by the middle of the view is a guess.
@export var hud_block := 5.7
@export var panel_block := 29.2
@export var panel_below := 37.0

var player: PlayerPilot


## True if a display that switches off near the HUD and the instruments is on, for a head looking along way in the aircraft's axes.
func shows(way: Vector3) -> bool:
	var panel := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(-panel_below))
	return way.angle_to(Vector3.FORWARD) > deg_to_rad(hud_block) and way.angle_to(panel) > deg_to_rad(panel_block)


## Where a direction in the camera's axes is on a screen of this size, also far outside it for what is behind the camera.
static func place(way: Vector3, screen: Vector2, up_down_fov: float) -> Vector2:
	var focal := screen.y * 0.5 / tan(deg_to_rad(up_down_fov) * 0.5)
	return screen * 0.5 + Vector2(way.x, -way.y) * focal / maxf(-way.z, 0.001 * way.length())


## A place on the screen held within FIELD.
static func held(at: Vector2, screen: Vector2) -> Vector2:
	return at.clamp(FIELD.position * screen, FIELD.end * screen)


func _process(_delta: float) -> void:
	visible = player != null and player.inside() and player.aircraft.alive and shows(-player.head.basis.z)
	if visible:
		queue_redraw()


func _draw() -> void:
	if player == null or player.aircraft == null:
		return
	var plane := player.aircraft
	_draw_cross()
	_draw_numbers(plane)
	_draw_heading(plane)
	var sought := _draw_seeker(plane)
	var ground := _draw_ground(plane)
	var outside := sought if sought.is_finite() else ground
	if outside.is_finite() and held(outside, size) != outside:
		var middle := size * 0.5
		draw_line(middle, middle + middle.direction_to(outside) * size.y * 0.04, RED, _line(), true)
	_draw_radar_target(plane)


func _line() -> float:
	return maxf(size.y / 540.0, 1.5)


## A size in shares of the screen's height, as whole pixels of type.
func _type(large := false) -> int:
	return roundi(size.y * (0.026 if large else 0.022))


## The broken box in the middle: what the helmet points at.
func _draw_cross() -> void:
	var side := size.y * 0.03
	var box := Rect2(size * 0.5 - Vector2(side, side) * 0.4, Vector2(side, side) * 0.8)
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], RED, _line(), side * 0.16)


func _write(at: Vector2, text: String, colour := GREEN, large := false, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	Hud.write(self, at + Vector2(0.0, _type(large) * 0.36), text, _type(large), colour, alignment, width)


## Text in a box around at.
func _boxed(at: Vector2, text: String, large := false) -> void:
	var half := Vector2(text.length() * _type(large) * 0.33, _type(large) * 0.62)
	draw_rect(Rect2(at - half, half * 2.0), GREEN, false, _line())
	_write(at - Vector2(half.x, 0.0), text, GREEN, large, HORIZONTAL_ALIGNMENT_CENTER, half.x * 2.0)


func _draw_numbers(plane: Aircraft) -> void:
	var model := plane.model
	var speed := model.velocity.length()
	var row := Vector2(0.0, _type() * 1.3)
	_boxed(Vector2(0.4, 0.46) * size, "%4d" % roundi(model.indicated_speed() * KNOTS), true)
	_write(Vector2(0.385, 0.46) * size + row * 1.2, "TS%4d" % roundi(speed * KNOTS))
	var feet := roundi(maxf(model.position.y, 0.0) * FEET)
	_boxed(Vector2(0.6, 0.46) * size, "%2d,%03d" % [feet / 1000, feet % 1000], true)
	var air := ["\u03b1 %.1f" % rad_to_deg(model.alpha), "M %.2f" % (speed / FlightModel.SPEED_OF_SOUND), "G %.1f" % model.g_load]
	for i in 3:
		_write(Vector2(0.37, 0.6) * size + row * i, air[i])
	var weapon := weapon_text(plane)
	for i in weapon.size():
		_write(Vector2(0.33, 0.68) * size + row * i, weapon[i], LIGHT_BLUE, false, HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.2)


## The kind of attack, what is ready to launch and how many, and that it is armed.
static func weapon_text(plane: Aircraft) -> PackedStringArray:
	var spec := plane.chosen
	var left := plane.munitions()
	if spec == null: # the heat-seeking missiles
		for kind in left:
			if kind is not GroundWeaponSpec and kind is not RadarMissileSpec:
				spec = kind
	if spec == null:
		return ["A-A"]
	return ["A-G" if spec is GroundWeaponSpec else "A-A", "%d %s" % [left.get(spec, 0), spec.title], "ARM"]


## Degrees clockwise from north of a direction.
static func heading(way: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(way.x, -way.z)), 360.0)


## The tape under the aircraft's heading runs with the head's.
func _draw_heading(plane: Aircraft) -> void:
	var looking := heading(-player.global_basis.z)
	var tape := Rect2(size.x * 0.4, size.y * 0.35, size.x * 0.2, size.y * 0.08)
	var per_degree := tape.size.x * 0.15 / 5.0
	for i in range(-4, 5):
		var mark := (roundi(looking / 5.0) + i) * 5
		var x := tape.get_center().x + (mark - looking) * per_degree
		if x < tape.position.x or x > tape.end.x:
			continue
		var ten := posmod(mark, 10) == 0
		draw_line(Vector2(x, tape.position.y + _type() * 1.1), Vector2(x, tape.position.y + _type() * (1.6 if ten else 1.4)), GREEN, _line())
		if ten:
			_write(Vector2(x - 40.0, tape.position.y + _type() * 0.5), "%02d" % (posmod(mark, 360) / 10), GREEN, false, HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	_boxed(Vector2(0.5, 0.32) * size, "%03d" % (roundi(heading(-plane.model.basis.z)) % 360))
	var at := Vector2(0.5, 0.41) * size
	var half := Vector2(_type() * 1.3, _type() * 0.62)
	var side := Vector2(half.y * 0.7, 0.0)
	draw_polyline([at - half + side, at + Vector2(half.x, -half.y) - side, at + Vector2(half.x, 0.0), at + half - side,
			at + Vector2(-half.x, half.y) + side, at - Vector2(half.x, 0.0), at - half + side], GREEN, _line(), true)
	draw_polyline([at + Vector2(-side.x, -half.y), at + Vector2(0.0, -half.y - side.x), at + Vector2(side.x, -half.y)], GREEN, _line(), true)
	_write(at - Vector2(half.x, 0.0), "%03d" % (roundi(looking) % 360), GREEN, false, HORIZONTAL_ALIGNMENT_CENTER, half.x * 2.0)


## Where a direction in the world is on the screen.
func _spot(way: Vector3) -> Vector2:
	return place(way * player.global_basis, size, player.fov)


## Crosses out a mark that is held at the edge.
func _cross_out(at: Vector2, half: float, colour: Color) -> void:
	draw_line(at - Vector2(half, half), at + Vector2(half, half), colour, _line(), true)
	draw_line(at + Vector2(-half, half), at + Vector2(half, -half), colour, _line(), true)


## What the heat-seeking missile looks at. INF with its seeker off.
func _draw_seeker(plane: Aircraft) -> Vector2:
	var seeker := plane.seeker()
	if seeker == null or seeker.state == Seeker.State.OFF:
		return Vector2.INF
	var way := seeker.look
	if seeker.state == Seeker.State.LOCKED and is_instance_valid(seeker.target): # smoother than the seeker, which moves in physics steps
		way = seeker.target.get_global_transform_interpolated().origin - player.global_position
	elif way.angle_to(plane.helmet) < 0.01: # it points where the head does now, not at the last physics step
		way = -player.global_basis.z
	var there := _spot(way)
	var at := held(there, size)
	var half := size.y * 0.012
	draw_rect(Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), RED, false, _line())
	if at != there:
		_cross_out(at, half, RED)
	return there


## The pod's target or the point of interest. INF without either.
func _draw_ground(plane: Aircraft) -> Vector2:
	var there := plane.interest
	if plane.pod != null and plane.pod.locked and plane.pod.target != null:
		there = plane.pod.target.centre()
	if not there.is_finite():
		return Vector2.INF
	var spot := _spot(there - player.global_position)
	var at := held(spot, size)
	var half := size.y * 0.01
	draw_rect(Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), GREEN, false, _line())
	draw_circle(at, _line(), GREEN)
	if at != spot:
		_cross_out(at, half, GREEN)
	return spot


## Range to the radar's target, the time a missile on its way there still needs, and how far a radar missile reaches.
func _draw_radar_target(plane: Aircraft) -> void:
	var contact := plane.radar.target() if plane.radar != null else null
	if contact == null:
		return
	var way := contact.position - plane.model.position
	_write(Vector2(0.54, 0.68) * size, "R %.1f NM" % (way.length() / NAUTICAL_MILE))
	for child in plane.heat.get_children():
		var missile := child as RadarMissile
		if missile != null and missile.shooter == plane and missile.target == contact.plane:
			var gap := contact.position - missile.position
			var closing := (missile.velocity - contact.velocity).dot(gap.normalized())
			if closing > 1.0:
				var seconds := int(gap.length() / closing)
				_write(Vector2(0.54, 0.68) * size + Vector2(0.0, _type() * 1.3), "T %02d:%02d" % [seconds / 60, seconds % 60])
			break
	if plane.chosen is not RadarMissileSpec: # the game knows no launch zone for the AIM-9M
		return
	var reach := (plane.chosen as RadarMissileSpec).reach(plane.model.position.y, -contact.velocity.normalized().dot(way.normalized()))
	var scale_top := reach * 1.25
	var bar := Rect2(size.x * 0.57, size.y * 0.52, size.x * 0.01, size.y * 0.15)
	for y: float in [bar.position.y, bar.end.y]:
		draw_line(Vector2(bar.position.x, y), Vector2(bar.end.x, y), BLUE, _line() * 1.5)
	var top := bar.end.y - bar.size.y * reach / scale_top
	draw_line(Vector2(bar.position.x, top), Vector2(bar.end.x, top), BLUE, _line() * 1.5)
	draw_line(Vector2(bar.get_center().x, top), Vector2(bar.get_center().x, bar.end.y), BLUE, _line() * 1.5)
	var tip := Vector2(bar.position.x, bar.end.y - bar.size.y * minf(way.length() / scale_top, 1.0))
	draw_polyline([tip + Vector2(-9.0, -6.0), tip, tip + Vector2(-9.0, 6.0)], LIGHT_BLUE, _line(), true)
