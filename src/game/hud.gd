class_name Hud
extends Control
## Flight instruments, aim marks and enemy markers. In the cockpit it leaves out what the jet's own displays show there.

## The green of the cockpit's screens.
const INK := Color("#6dff8f")
## The aim marks: yellow, because white is lost against clouds and houses.
const RETICLE := Color("#FFD100")
const WARNING := Color("#ff6b4a")
const ENEMY := Color("#ff8a65")
const BOMBER := Color("#ffd35c")
const GUN_MARK_DISTANCE := 600.0
const LEAD_RANGE := 1500.0
## Closer than this the base needs no marker, which would only cover the runway.
const BASE_IN_SIGHT := 4000.0
## Share of the gear's speed limit from which to warn.
const GEAR_WARNING := 0.9
const LOCKED := Color("#ff3b30")
const SEEKER := Color("#7dff8a")
const GROUND := Color("#ffb38a")
const ANTI_AIR := Color("#ff4d5e")
const FRIENDLY := Color("#5fe08f")
## Ground targets further away than this are not marked.
const GROUND_MARK_RANGE := 20000.0
const FONT := preload("res://assets/fonts/ShareTechMono-Regular.ttf")
## The two cockpit screens in the bottom corners: munitions at the left, the radar at the right. The size of the frame, its gap to the
## screen's edge, and how wide the frame is around the glass.
const FRAME := preload("res://assets/textures/cockpit_frame/small_frame.png")
const FRAME_SIZE := Vector2(318.0, 318.0)
const FRAME_EDGE := 14.0
const FRAME_BORDER := 34.0
const GLASS := Color("#04140a")
## The tallest line in the list of munitions. They get lower when there are many.
const MUNITION_LINE := 29.0
## The tapes for speed and altitude: how far from the middle of the screen, half their height, pixels between two marks, and how much
## of each, in km/h and metres, those pixels are.
const TAPE := Vector2(330.0, 160.0)
const TAPE_MARK := 40.0
const TAPE_STEP := Vector2(25.0, 100.0)
## The picture of the jet's damage: pixels per metre, and the middle of it from the bottom left corner of the screen, in the cockpit view.
const JET_SCALE := 13.0
const JET_PLACE := Vector2(92.0, -118.0)
## The size the radar's picture is drawn for.
const SCOPE := Vector2(230.0, 230.0)
## The radar's zones in the sky, in War Thunder's green and width, and how much of each side the corners of the close combat zone take up.
const SCAN := Color("#47e827")
const SCAN_WIDTH := 3.3
const ACM_CORNER := 0.1
## The corners of the broken box around the target chosen in TWS: 0.4 of its 52 pixels, as in War Thunder.
const TWS_CORNER := 20.8
const HURT := Color("#ffd35c")
const RUINED := Color("#d3261b")

var player: PlayerPilot
var enemies: Array[Aircraft] = []
var message := ""
## The mission being flown. Both are null in the sandbox.
var scramble: Scramble
var hold: HoldTheLine

var _hit_flash := 0.0


## Shows the hit mark for a moment.
func flash_hit() -> void:
	_hit_flash = 0.15


func _process(delta: float) -> void:
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if player == null or player.aircraft == null:
		return
	var plane := player.aircraft
	if plane.alive:
		if player.pod_view:
			_draw_pod_view(plane)
		else:
			_draw_aim(plane)
			for enemy in enemies:
				if enemy.alive:
					_draw_enemy(plane, enemy)
			_draw_base(plane)
			if not player.inside():
				_draw_seeker(plane)
			if plane.radar != null:
				_draw_scan(plane)
		_draw_interest(plane)
		if plane.pod != null and (plane.pod.camera or not plane.ground_weapons.is_empty()):
			_draw_ground_targets(plane)
		_draw_impact(plane)
		if plane.chosen != null:
			_draw_chosen(plane)
		if plane.radar != null:
			_draw_radar(plane)
		_draw_warning()
		if not player.inside(): # the jet's own displays have these there
			_draw_munitions(plane)
			_draw_tapes(plane.model)
	_draw_instruments(plane)
	if hold != null and hold.radio.text != "" and Settings.values.radio:
		_text(Vector2(0.0, size.y * 0.26), hold.radio.text, 22, WARNING if hold.radio.urgency == Radio.URGENT else FRIENDLY,
				HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if message != "":
		_text(Vector2(0.0, size.y * 0.32), message, 30, INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_aim(plane: Aircraft) -> void:
	var here := plane.get_global_transform_interpolated()
	var target := here.origin - player.aim.z * GUN_MARK_DISTANCE
	if not player.is_position_behind(target):
		draw_arc(player.unproject_position(target), 16.0, 0.0, TAU, 32, RETICLE, 2.0, true)
	var nose := here.origin - here.basis.z * GUN_MARK_DISTANCE
	if not player.is_position_behind(nose) and (not player.inside() or _hit_flash > 0.0): # there the jet's HUD has its own
		var at := player.unproject_position(nose)
		var colour := WARNING if _hit_flash > 0.0 else RETICLE
		for arm: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(at + arm * 4.0, at + arm * 11.0, colour, 2.0, true)


func _draw_enemy(plane: Aircraft, enemy: Aircraft) -> void:
	var there := enemy.get_global_transform_interpolated().origin
	var gap := there.distance_to(plane.model.position)
	var at := player.unproject_position(there)
	var bomber := scramble != null and enemy in scramble.bombers
	var colour := BOMBER if bomber else ENEMY
	if player.is_position_behind(there) or not get_rect().grow(-30.0).has_point(at):
		_draw_arrow(there, colour, 1.4 if bomber else 1.0)
		return
	var ranging := player.works("Radar")
	draw_rect(Rect2(at - Vector2.ONE * 14.0, Vector2.ONE * 28.0), colour, false, 1.5)
	var marked := plane.radar.target() if plane.radar != null else null
	var over := -32.0 if marked != null and marked.plane == enemy else -20.0 # clear of the radar's mark
	_text(at + Vector2(-60.0, over), ("Bomber  " if bomber else "") + ("%.1f km" % (gap / 1000.0) if ranging else ""), 14, colour, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	if gap < LEAD_RANGE and ranging:
		# Same distance as the gun mark, so putting one on the other lines up the shot.
		var origin := plane.get_global_transform_interpolated().origin
		var lead := origin + (plane.lead_point(enemy) - plane.model.position).normalized() * GUN_MARK_DISTANCE
		if not player.is_position_behind(lead):
			draw_circle(player.unproject_position(lead), 5.0, colour, false, 2.0, true)


## Shows the way home from afar.
func _draw_base(plane: Aircraft) -> void:
	var base := _base()
	if not _is_marked(base):
		return
	var gap := base.distance_to(plane.model.position)
	if gap < BASE_IN_SIGHT:
		return
	var at := player.unproject_position(base)
	if player.is_position_behind(base) or not get_rect().grow(-30.0).has_point(at):
		_draw_arrow(base, INK, 0.8)
		return
	draw_line(at + Vector2(-9.0, 0.0), at + Vector2(9.0, 0.0), INK, 2.0, true)
	_text(at + Vector2(-80.0, -10.0), "%s  %.1f km" % [_base_name(), gap / 1000.0], 14, INK,
			HORIZONTAL_ALIGNMENT_CENTER, 160.0)


## Whether what is at this place gets a marker.
func _is_marked(_there: Vector3) -> bool:
	return true


## Where to land.
func _base() -> Vector3:
	return Airbase.middle()


func _base_name() -> String:
	return "Base"


## The pod's cross, with what it looks at.
func _draw_pod_view(plane: Aircraft) -> void:
	var middle := size * 0.5
	for arm: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(middle + arm * 24.0, middle + arm * 110.0, RETICLE, 2.0)
	var at := plane.pod.point
	_text(Vector2(0.0, size.y * 0.12), "Targeting pod  x%d    %s" % [roundi(plane.pod.wide_fov / player.fov),
			"%.1f km" % (at.distance_to(plane.model.position) / 1000.0) if at.is_finite() else "sky"],
			18, INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Like War Thunder: a red square on the point of interest.
func _draw_interest(plane: Aircraft) -> void:
	var there := plane.interest
	if not there.is_finite() or player.is_position_behind(there):
		return
	var at := player.unproject_position(there)
	draw_rect(Rect2(at - Vector2.ONE * 10.0, Vector2.ONE * 20.0), LOCKED, false, 2.5)
	if not player.pod_view: # it would cover the cross
		_text(at + Vector2(-60.0, 28.0), "%.1f km" % (there.distance_to(plane.model.position) / 1000.0), 14, LOCKED,
				HORIZONTAL_ALIGNMENT_CENTER, 120.0)


## Where the bomb or rocket hits if released now: a circle with a dot, and a line to it from the nose.
func _draw_impact(plane: Aircraft) -> void:
	if not plane.impact.is_finite() or player.is_position_behind(plane.impact):
		return
	var at := player.unproject_position(plane.impact)
	draw_circle(at, 14.0, SEEKER, false, 2.0, true)
	draw_circle(at, 2.5, SEEKER, true, -1.0, true)
	var here := plane.get_global_transform_interpolated()
	var nose := here.origin - here.basis.z * GUN_MARK_DISTANCE
	if player.pod_view or player.is_position_behind(nose):
		return
	var from := player.unproject_position(nose)
	if from.distance_to(at) > 40.0:
		draw_line(from.move_toward(at, 14.0), at.move_toward(from, 14.0), Color(SEEKER, 0.6), 1.5, true)


## Small diamonds on the enemy targets that are left, red triangles on anti-air vehicles, and circles on friendly ones. The one in the pod's cross gets brackets, red once locked.
func _draw_ground_targets(plane: Aircraft) -> void:
	var nearest: GroundTarget = null
	var on_screen := false
	for target in plane.heat.ground_targets:
		var there := target.centre()
		var gap := there.distance_to(plane.model.position)
		if not target.alive or gap > GROUND_MARK_RANGE or (target != plane.pod.target and not _is_marked(there)):
			continue
		if target.team != plane.team and (nearest == null or gap < nearest.centre().distance_to(plane.model.position)):
			nearest = target
		var at := player.unproject_position(there)
		if player.is_position_behind(there) or not get_rect().grow(-30.0).has_point(at):
			continue
		if target.team == plane.team:
			draw_circle(at + Vector2.UP * 22.0, 6.0, FRIENDLY, false, 2.0, true)
			continue
		on_screen = true
		if target == plane.pod.target:
			_draw_brackets(at, LOCKED if plane.pod.locked else SEEKER)
			_text(at + Vector2(-100.0, 48.0), "%s  %.1f km" % [target.title, gap / 1000.0], 14, GROUND, HORIZONTAL_ALIGNMENT_CENTER, 200.0)
		else:
			var over := at + Vector2.UP * 22.0
			if target.anti_air() != null:
				draw_colored_polygon([over + Vector2.UP * 9.0, over + Vector2(8.0, 6.0), over + Vector2(-8.0, 6.0)], ANTI_AIR)
				continue
			draw_colored_polygon([over + Vector2.UP * 5.0, over + Vector2.RIGHT * 5.0, over + Vector2.DOWN * 5.0, over + Vector2.LEFT * 5.0], GROUND)
	if nearest != null and not on_screen:
		_draw_arrow(nearest.centre(), GROUND, 1.0)


func _draw_brackets(at: Vector2, colour: Color, arm := 12.0) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip := at + corner * 26.0
		draw_line(tip, tip - Vector2(corner.x * arm, 0.0), colour, 2.5)
		draw_line(tip, tip - Vector2(0.0, corner.y * arm), colour, 2.5)


## The chosen radar missile or ground weapon, and why it cannot be launched or that it can.
func _draw_chosen(plane: Aircraft) -> void:
	var problem := plane.hold_fire()
	if problem == "" and plane.chosen is RadarMissileSpec: # like War Thunder it can be launched from too far away
		var contact := plane.radar.target()
		var way := contact.position - plane.model.position
		var coming := -contact.velocity.normalized().dot(way.normalized())
		if way.length() > (plane.chosen as RadarMissileSpec).reach(plane.model.position.y, coming):
			problem = "TOO FAR"
	var ground := plane.chosen as GroundWeaponSpec
	if ground != null and ground.laser:
		_text(Vector2(0.0, size.y * 0.86), "LASER ON" if plane.laser_on else "LASER OFF (R)", 18, LOCKED if plane.laser_on else INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0.0, size.y * 0.83), "%s    %s" % [plane.chosen.title, problem if problem != "" else "LAUNCH"], 22,
			SEEKER if problem == "" else HURT, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## One of the cockpit's screens, switched on. Returns the glass.
func _draw_frame(frame: Rect2) -> Rect2:
	var glass := frame.grow(-FRAME_BORDER)
	draw_rect(glass, GLASS)
	draw_texture_rect(FRAME, frame, false)
	return glass


## Everything carried and how many are left, with the throttle and the fuel under it. What Space launches is lit, what is used up is dim.
func _draw_munitions(plane: Aircraft) -> void:
	var glass := _draw_frame(Rect2(Vector2(FRAME_EDGE, size.y - FRAME_EDGE - FRAME_SIZE.y), FRAME_SIZE)).grow(-10.0)
	var left := plane.munitions()
	var titles: Array[String] = []
	var counts: Array[int] = []
	var lit := -1
	for spec in left:
		if spec == plane.ready_spec():
			lit = titles.size()
		titles.append(spec.title)
		counts.append(left[spec])
	titles.append_array(["Flares", "Chaff"])
	counts.append_array([plane.flares, plane.chaff])
	var line := minf(MUNITION_LINE, (glass.size.y - 52.0) / titles.size())
	var type := roundi(line * 0.69)
	for i in titles.size():
		var box := Rect2(glass.position + Vector2(0.0, i * line), Vector2(glass.size.x, line))
		var colour := INK
		if i == lit:
			draw_rect(box, INK)
			colour = GLASS
		if counts[i] == 0:
			colour.a = 0.4
		var at := box.position + Vector2(8.0, line * 0.74)
		draw_string(FONT, at, titles[i], HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 60.0, type, colour)
		draw_string(FONT, at, "%d" % counts[i], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 16.0, type, colour)
	var under := Vector2(glass.position.x + 8.0, glass.end.y - 26.0)
	draw_string(FONT, under, _throttle_text(plane.model).to_upper() if plane.model.afterburner() else "THROTTLE " + _throttle_text(plane.model).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, INK)
	draw_string(FONT, under + Vector2(0.0, 22.0), "FUEL " + _fuel_text(plane.model).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, glass.size.x - 8.0, 16, INK)


## Speed at the left and altitude at the right of the middle, on scales that run past a box with the number.
func _draw_tapes(model: FlightModel) -> void:
	var speed := model.velocity.length() * 3.6
	var middle := size * 0.5 - Vector2(0.0, 60.0)
	_draw_tape(middle, -1.0, "KM/H", speed, TAPE_STEP.x, ["M %.2f" % (model.velocity.length() / FlightModel.SPEED_OF_SOUND), "%.1f G" % model.g_load])
	_draw_tape(middle, 1.0, "METRES", model.position.y, TAPE_STEP.y, ["%+d M/S" % roundi(model.velocity.y)])


## side is -1 at the left, 1 at the right.
func _draw_tape(middle: Vector2, side: float, unit: String, value: float, step: float, under: Array[String]) -> void:
	var edge := middle + Vector2(TAPE.x * side, 0.0)
	draw_line(edge + Vector2(0.0, -TAPE.y), edge + Vector2(0.0, TAPE.y), INK, 2.5)
	var marks := int(TAPE.y / TAPE_MARK)
	var first := floori(value / step)
	for i in range(first - marks, first + marks + 2):
		var y := (value / step - i) * TAPE_MARK
		if absf(y) <= TAPE.y:
			draw_line(edge + Vector2(0.0, y), edge + Vector2(side * (14.0 if posmod(i, 2) == 1 else 24.0), y), INK, 2.5)
	var far := edge.x + side * 170.0
	var box: PackedVector2Array = [Vector2(far, edge.y - 22.0), edge + Vector2(side * 40.0, -22.0), edge + Vector2(side * 18.0, 0.0), edge + Vector2(side * 40.0, 22.0), Vector2(far, edge.y + 22.0)]
	draw_colored_polygon(box, Color(GLASS, 0.75))
	box.append(box[0])
	draw_polyline(box, INK, 2.5, true)
	var from := minf(far, edge.x + side * 40.0)
	draw_string(FONT, Vector2(from, edge.y + 12.0), "%d" % roundi(value), HORIZONTAL_ALIGNMENT_CENTER, 130.0, 34, INK)
	var aligned := HORIZONTAL_ALIGNMENT_LEFT if side < 0.0 else HORIZONTAL_ALIGNMENT_RIGHT
	_text(Vector2(from, edge.y - 38.0), unit, 22, INK, aligned, 130.0)
	for i in under.size():
		_text(Vector2(from, edge.y + 52.0 + i * 28.0), under[i], 22, INK, aligned, 130.0)


## At the edge of the screen, pointing the way to turn to something out of view.
func _draw_arrow(there: Vector3, colour: Color, scale_by: float) -> void:
	var local := player.global_transform.affine_inverse() * there
	var way := Vector2(local.x, -local.y).normalized()
	var edge := size * 0.5 + way * (size.y * 0.42)
	var across := way.orthogonal() * 7.0 * scale_by
	draw_colored_polygon([edge + way * 12.0 * scale_by, edge + across, edge - across], colour)


## Like War Thunder: a green ring while the seeker cools, flashing while it searches, solid red on the target once
## locked, with a wide ring for how far the uncaged seeker can follow.
func _draw_seeker(plane: Aircraft) -> void:
	var seeker := plane.seeker()
	if seeker == null or seeker.state == Seeker.State.OFF:
		return
	var spec := plane.missiles[0].spec
	var here := plane.get_global_transform_interpolated()
	if seeker.state == Seeker.State.LOCKED:
		var look := seeker.look
		if is_instance_valid(seeker.target): # smoother than the seeker, which moves in physics steps
			look = (seeker.target.get_global_transform_interpolated().origin - here.origin).normalized()
		_ring(here.origin, look, spec.field_of_view * 0.5, LOCKED, 2.5)
		_ring(here.origin, -here.basis.z, spec.rail_gimbal, Color(LOCKED, 0.35), 1.5)
	elif seeker.state == Seeker.State.COOLING or Time.get_ticks_msec() % 400 < 260:
		var slaved := plane.radar != null and plane.radar.mode == Radar.Mode.TRACK and seeker.state == Seeker.State.SEARCHING
		_ring(here.origin, seeker.look if slaved else -here.basis.z, spec.field_of_view * 0.5, SEEKER, 2.0)


## A circle in the world, half_angle degrees around a direction.
func _ring(from: Vector3, way: Vector3, half_angle: float, colour: Color, width: float) -> void:
	var side := way.cross(Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT).normalized()
	var up := side.cross(way)
	var spread := tan(deg_to_rad(half_angle))
	var last := Vector2.INF
	for i in 65:
		var turn := TAU * i / 64.0
		var point := from + (way + (side * cos(turn) + up * sin(turn)) * spread) * GUN_MARK_DISTANCE
		var at := Vector2.INF if player.is_position_behind(point) else player.unproject_position(point)
		if last != Vector2.INF and at != Vector2.INF:
			draw_line(last, at, colour, width, true)
		last = at


## The radar's mark on the chosen target, and above the picture what the aircraft's radar missiles in the air are doing.
func _draw_radar(plane: Aircraft) -> void:
	var radar := plane.radar
	var frame := Rect2(size - FRAME_SIZE - Vector2.ONE * FRAME_EDGE, FRAME_SIZE)
	if not player.inside(): # there it is on one of the screens
		RadarScope.draw(self, _draw_frame(frame), plane)
	if radar.mode == Radar.Mode.ACM and not radar.helmet_aimed: # the helmet sight shows where that one is
		_draw_acm_zone(plane)
	var marked := radar.target() # null in search, which like War Thunder marks its choice only on the picture
	if marked != null:
		var locked := radar.mode == Radar.Mode.TRACK
		# The aircraft itself moves more smoothly than what the radar knows of it.
		var there := marked.plane.get_global_transform_interpolated().origin if locked else marked.position
		if not player.is_position_behind(there):
			_draw_brackets(player.unproject_position(there), LOCKED if locked else SEEKER, 12.0 if locked else TWS_CORNER)
	var line := 0
	for child in plane.heat.get_children():
		var missile := child as RadarMissile
		if missile != null and missile.shooter == plane:
			_text(frame.position + Vector2(0.0, -12.0 - 20.0 * line), "%s  %s  %.1f km" % [missile.spec.title,
					"ACTIVE" if missile.homing else "GUIDED" if missile.linked else "ALONE",
					missile.position.distance_to(missile.point) / 1000.0], 14, SEEKER if missile.homing else INK, HORIZONTAL_ALIGNMENT_RIGHT, FRAME_SIZE.x)
			line += 1


## Like War Thunder: flashing corners around the close combat zone, in front of the aircraft.
func _draw_acm_zone(plane: Aircraft) -> void:
	var zone := plane.radar.spec.acm_zones[plane.radar.acm_zone]
	var colour := Color(SCAN, Time.get_ticks_msec() % 250 / 250.0)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip := Vector2(0.0, zone.z) + corner * Vector2(zone.x, zone.y)
		_sky_line(plane, tip, tip - Vector2(corner.x * zone.x * 2.0 * ACM_CORNER, 0.0), colour)
		_sky_line(plane, tip, tip - Vector2(0.0, corner.y * zone.y * 2.0 * ACM_CORNER), colour)


## Like War Thunder: a line as high as the zone the radar scans that goes with the beam from side to side, and one as wide as the zone
## that goes with it from bar to bar.
func _draw_scan(plane: Aircraft) -> void:
	var radar := plane.radar
	if radar.mode != Radar.Mode.SEARCH and radar.mode != Radar.Mode.TWS:
		return
	var area := radar.scan_area()
	var colour := Color(SCAN, 0.3)
	_sky_line(plane, Vector2(radar.beam.x, area.position.y), Vector2(radar.beam.x, area.end.y), colour)
	_sky_line(plane, Vector2(area.position.x, radar.beam.y), Vector2(area.end.x, radar.beam.y), colour)


## A line in the world between two directions of the radar's scan, in degrees to the right and up, as far as its antenna reaches.
func _sky_line(plane: Aircraft, start: Vector2, end: Vector2, colour: Color) -> void:
	var here := plane.get_global_transform_interpolated()
	var axes := plane.radar.frame(here.basis)
	var points := PackedVector2Array()
	for i in 33: # in pieces, because a line across the sky is curved on the screen
		var way := Radar.direction(axes, start.lerp(end, i / 32.0))
		var there := here.origin + way * GUN_MARK_DISTANCE
		if plane.radar.reaches(here.basis, way) and not player.is_position_behind(there):
			points.append(player.unproject_position(there))
	if points.size() > 1:
		draw_polyline(points, colour, SCAN_WIDTH, true)


## The nearest missile coming at the player, and the enemy radar that has locked on.
func _draw_warning() -> void:
	var locker := player.locked_by()
	if locker != null:
		var from := locker.get_global_transform_interpolated().origin
		if player.is_position_behind(from) or not get_rect().has_point(player.unproject_position(from)):
			_draw_arrow(from, WARNING, 1.3)
		_text(Vector2(0.0, size.y * 0.16), "RADAR LOCK", 22, WARNING, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var missile := player.incoming()
	if missile == null:
		return
	var there := missile.get_global_transform_interpolated().origin
	var at := player.unproject_position(there)
	if player.is_position_behind(there) or not get_rect().grow(-30.0).has_point(at):
		_draw_arrow(there, LOCKED, 1.8)
	else:
		draw_polyline([at + Vector2.UP * 14.0, at + Vector2.RIGHT * 14.0, at + Vector2.DOWN * 14.0,
				at + Vector2.LEFT * 14.0, at + Vector2.UP * 14.0], LOCKED, 2.0, true)
	var gap := there.distance_to(player.aircraft.model.position)
	var text := "MISSILE  %.1f km" % (gap / 1000.0)
	if missile is RadarMissile: # at 90 degrees its radar loses the jet
		text += "  %d°" % roundi(rad_to_deg(player.aircraft.model.velocity.angle_to(missile.position - player.aircraft.model.position)))
	_text(Vector2(0.0, size.y * 0.2), text, 28, LOCKED, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_instruments(plane: Aircraft) -> void:
	var model := plane.model
	var lines := ["Flaps     %s" % _flaps_text(model), "Gear      %s" % _gear_text(model)]
	if player.inside(): # outside they are under the munitions
		lines = ["Throttle  %s" % _throttle_text(model), "Fuel      %s" % _fuel_text(model)] + lines
	if model.spec.air_brake_drag > 0.0:
		lines.append("Air brake  %s" % _air_brake_text(model))
	if model.spec.chute_drag_area > 0.0:
		lines.append("Chute     %s" % ["Packed", "Open", "Gone"][model.chute])
	for i in lines.size():
		_text(Vector2(24.0, 40.0 + i * 24.0), lines[i], 18, INK)
	_draw_damage(plane)
	if plane.rearming > 0.0:
		_text(Vector2(0.0, size.y * 0.72), "Rearming  %d s" % ceili(plane.rearming), 24, INK, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if plane.alive and model.stall > 0.05 and not model.on_ground():
		_text(Vector2(0.0, size.y * 0.72), "STALL", 28, WARNING, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if plane.alive and model.gear > 0.0 and model.indicated_speed() > GEAR_WARNING * model.spec.gear_speed:
		_text(Vector2(0.0, size.y * 0.76), "TOO FAST FOR GEAR", 28, WARNING, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if scramble != null:
		_text(Vector2(0.0, 40.0), "Bombers  %d" % scramble.bombers_left(), 18, BOMBER, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24.0)
		_text(Vector2(0.0, 64.0), "Fighters  %d" % scramble.fighters_left(), 18, ENEMY, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24.0)
		if scramble.bombers_left() > 0:
			_text(Vector2(0.0, 88.0), "Nearest bomber to base  %.1f km" % (scramble.closest() / 1000.0), 18, INK,
					HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24.0)
		return
	if hold != null:
		var tally := {
			"Enemy vehicles  %d" % hold.hostiles_left(): GROUND,
			"Anti-air  %d" % hold.anti_air_left(): ANTI_AIR,
			"Our vehicles  %d" % hold.friendlies_left(): FRIENDLY,
			"Fighters  %d" % hold.fighters_left(): ENEMY,
			"Wave  %d of %d" % [hold.wave, hold.tanks.size()]: INK,
		}
		if hold.next_wave_in() > 0.0:
			tally["Next wave  %d:%02d" % [int(hold.next_wave_in()) / 60, int(hold.next_wave_in()) % 60]] = INK
		if hold.hostiles_left() > 0:
			tally["Nearest to our line  %.1f km" % (hold.closest() / 1000.0)] = INK
		for i in tally.size():
			_text(Vector2(0.0, 40.0 + i * 24.0), tally.keys()[i], 18, tally.values()[i], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24.0)
		return
	var left := enemies.filter(func(enemy: Aircraft) -> bool: return enemy.alive).size()
	_text(Vector2(0.0, 40.0), "Enemies  %d" % left, 18, INK, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24.0)
	var standing := plane.heat.ground_targets.filter(func(target: GroundTarget) -> bool: return target.alive).size()
	_text(Vector2(0.0, 64.0), "Ground targets  %d" % standing, 18, GROUND, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 24.0)


## Like War Thunder: the jet from above, each part yellow to red as it is shot up and only an outline once it is off.
## What is under the skin shows once it is hurt. Beside it is what no longer works.
func _draw_damage(plane: Aircraft) -> void:
	var damage := plane.damage_model
	if damage == null:
		return
	var middle := Vector2(0.0 if player.inside() else FRAME_SIZE.x + FRAME_EDGE, size.y) + JET_PLACE
	var place := Transform2D(0.0, Vector2.ONE * JET_SCALE, 0.0, middle)
	for inside: bool in [false, true]:
		for part: DamageModel.Part in damage.parts.values():
			var condition := part.condition()
			if part.spec.inside != inside or (inside and (condition == 1.0 or part.gone)):
				continue
			var outline: PackedVector2Array = place * part.outline
			var colour := Color(INK, 0.35) if condition == 1.0 else HURT.lerp(RUINED, 1.0 - condition)
			if not part.gone:
				draw_colored_polygon(outline, colour)
			outline.append(outline[0])
			draw_polyline(outline, RUINED if part.gone else Color(0.0, 0.0, 0.0, 0.45), 1.0, true)
	if not plane.alive:
		return
	var warnings := damage.warnings()
	for i in warnings.size():
		var flashing := warnings[i].ends_with("FIRE") and Time.get_ticks_msec() % 500 < 200
		if not flashing:
			_text(middle + Vector2(76.0, 88.0 - (warnings.size() - 1 - i) * 22.0), warnings[i], 17, WARNING)


func _throttle_text(model: FlightModel) -> String:
	return "Afterburner" if model.afterburner() else "0 %, brakes" if model.braking and model.on_wheels() else "%d %%" % roundi(model.throttle * 100.0)


func _fuel_text(model: FlightModel) -> String:
	return "%d kg%s" % [roundi(model.total_fuel()), _fuel_time(model)]


## How long the fuel lasts at this throttle, leaks left out.
func _fuel_time(model: FlightModel) -> String:
	if model.fuel_flow() == 0.0:
		return ""
	var seconds := int(model.total_fuel() / model.fuel_flow())
	return ", %d:%02d min" % [seconds / 60, seconds % 60]


func _flaps_text(model: FlightModel) -> String:
	var text: String = ["Raised", "Take-off", "Landing"][model.flap_setting]
	if model.chosen_flaps() > model.most_flaps():
		return text + ", held up by speed"
	return text if is_equal_approx(model.flaps, model.chosen_flaps()) else text + ", moving"


func _air_brake_text(model: FlightModel) -> String:
	var text := "Open" if model.air_brakes_open else "Closed"
	return text if model.air_brakes == float(model.air_brakes_open) else text + ", moving"


func _gear_text(model: FlightModel) -> String:
	if model.gear_lost:
		return "Torn off"
	if model.gear == 0.0 and not model.gear_down:
		return "Up"
	return "%s, %d of %d km/h indicated" % [
			"Up, moving" if not model.gear_down else "Down" if model.gear == 1.0 else "Down, moving",
			roundi(model.indicated_speed() * 3.6), roundi(model.spec.gear_speed * 3.6)]


func _text(at: Vector2, text: String, font_size: int, colour: Color,
		alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	write(self, at, text, font_size, colour, alignment, width)


## Text with a dark edge, on any Control that is being drawn.
static func write(on: Control, at: Vector2, text: String, font_size: int, colour: Color,
		alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font: Font = on.get_theme_default_font() if on is HelmetDisplay else FONT # the helmet has War Thunder's look
	on.draw_string_outline(font, at, text, alignment, width, font_size, 5, Color(0.0, 0.0, 0.0, 0.55))
	on.draw_string(font, at, text, alignment, width, font_size, colour)
