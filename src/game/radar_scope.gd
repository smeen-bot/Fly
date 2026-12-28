class_name RadarScope
extends Control
## The radar's picture: on the left screen in the cockpit, or drawn by the Hud in its corner.

## The aircraft whose radar it shows. Used on its own as a screen; the Hud calls draw() instead.
var aircraft: Aircraft


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.01, 0.0))
	if aircraft != null and aircraft.radar != null:
		# Drawn at the size the Hud has it, and blown up. The keypad hides the right edge of the screen from the pilot.
		draw_set_transform(size * Vector2(0.03, 0.09), 0.0, size / Hud.SCOPE * 0.82)
		draw(self, Rect2(Vector2.ZERO, Hud.SCOPE), aircraft)


## Like War Thunder's: distance upwards against degrees to the side, with the beam, the aircraft it has passed over and what is chosen.
## Friends are green rings, enemies squares, and a line on either side marks the chosen one.
static func draw(on: Control, box: Rect2, plane: Aircraft) -> void:
	var radar := plane.radar
	on.draw_rect(box, Color(0.03, 0.08, 0.05, 0.72))
	on.draw_rect(box, Color(Hud.SEEKER, 0.6), false, 1.5)
	var reach := radar.spec.acm_reach if radar.mode == Radar.Mode.ACM else radar.spec.scopes[radar.scope]
	var side := radar.spec.gimbal_side
	for i in range(1, 4):
		var faint := Color(Hud.SEEKER, 0.15)
		on.draw_line(box.position + Vector2(0.0, box.size.y * i / 4.0), box.position + Vector2(box.size.x, box.size.y * i / 4.0), faint)
		on.draw_line(box.position + Vector2(box.size.x * i / 4.0, 0.0), box.position + Vector2(box.size.x * i / 4.0, box.size.y), faint)
	var title: String = ["OFF", "SEARCH", "TWS", "ACM", "LOCKED"][radar.mode]
	if radar.mode == Radar.Mode.ACM:
		title += "  " + radar.acm_name()
	if plane.damage_model != null and not plane.damage_model.works("Radar"):
		title = "DEAD"
	Hud.write(on, box.position + Vector2(8.0, 18.0), "%s   %s" % [radar.spec.title, title], 13, Hud.LOCKED if radar.mode == Radar.Mode.TRACK else Hud.SEEKER)
	if radar.mode != Radar.Mode.OFF:
		if radar.mode == Radar.Mode.SEARCH or radar.mode == Radar.Mode.TWS:
			var middle := radar.centre()
			var pan := roundi(middle.x)
			var aside := "%s%d\u00b0  " % ["R" if pan > 0 else "L", absi(pan)] if pan != 0 else ""
			Hud.write(on, box.position + Vector2(8.0, 36.0), "\u00b1%d\u00b0  %s%+d\u00b0" % [radar.scan_zone().x, aside, roundi(middle.y)], 13, Hud.SEEKER)
		Hud.write(on, box.position + Vector2(0.0, 36.0), "%d km" % roundi(reach / 1000.0), 13, Hud.SEEKER, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 6.0)
		if radar.mode != Radar.Mode.ACM:
			var x := box.position.x + box.size.x * (0.5 + clampf(radar.beam.x / side, -1.0, 1.0) * 0.5)
			on.draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), Color(Hud.SEEKER, 0.5), 2.0)
	var axes := radar.frame(plane.model.basis)
	for contact in radar.contacts:
		var way := contact.position - plane.model.position
		var aside := Radar.bearing(axes, way).x / side
		if contact == radar.selected and radar.reaches(plane.model.basis, way): # in a bank the antenna reaches a little further to the side than the picture
			aside = clampf(aside, -0.99, 0.99)
		var at := box.position + Vector2(box.size.x * (0.5 + aside * 0.5), box.size.y * (1.0 - way.length() / reach))
		if not box.has_point(at):
			continue
		if contact.friendly:
			on.draw_circle(at, 4.0, Hud.FRIENDLY, false, 1.5, true)
			continue
		var locked := contact == radar.selected and radar.mode == Radar.Mode.TRACK
		on.draw_rect(Rect2(at - Vector2(5.0, 3.0), Vector2(10.0, 6.0)), Hud.LOCKED if locked else Hud.SEEKER)
		if locked:
			on.draw_rect(Rect2(at - Vector2.ONE * 9.0, Vector2.ONE * 18.0), Hud.LOCKED, false, 1.5)
		elif contact == radar.selected: # like War Thunder: a line on either side
			for edge: float in [-10.0, 10.0]:
				on.draw_line(at + Vector2(edge, -9.0), at + Vector2(edge, 9.0), Hud.INK, 2.0)
	var chosen := radar.selected
	if chosen != null:
		var way := chosen.position - plane.model.position
		Hud.write(on, Vector2(box.position.x, box.end.y + (20.0 if on is Hud else -8.0)), "%.1f km   %d m   closing %d km/h" % [way.length() / 1000.0, roundi(chosen.position.y),
				roundi((plane.model.velocity - chosen.velocity).dot(way.normalized()) * 3.6)], 13, Hud.INK, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
