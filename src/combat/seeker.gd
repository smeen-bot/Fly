class_name Seeker
extends RefCounted
## The eye of one missile: cools, searches, locks and follows, first on the rail and then in flight.

enum State { OFF, COOLING, SEARCHING, LOCKED }

var state := State.OFF
## What it is locked on: an Aircraft or a Flare.
var target: Node3D
## Unit vector it looks along.
var look := Vector3.FORWARD
## Turn of the line of sight in radians per second, as a rotation vector.
var turn := Vector3.ZERO
## Closing speed on the target in m/s.
var closing := 0.0

var _spec: MissileSpec
var _on_time := 0.0
## Seconds since it last saw the target.
var _blind := 0.0


func _init(spec: MissileSpec) -> void:
	_spec = spec


func switch_on() -> void:
	state = State.COOLING
	_on_time = 0.0


func switch_off() -> void:
	state = State.OFF
	target = null


## One step on the rail of an aircraft: looks along its nose, where the helmet sight points, or at the radar's locked target, until something hot is in view.
func search(delta: float, field: HeatField, carrier: Aircraft) -> void:
	if state == State.OFF:
		return
	_on_time += delta
	if _on_time > _spec.warm_up + _spec.work_time:
		switch_off()
		return
	if state == State.LOCKED:
		follow(delta, field, carrier.model.position, carrier.model.velocity, -carrier.model.basis.z,
				_spec.rail_gimbal, carrier)
		return
	look = -carrier.model.basis.z
	if carrier.helmet != Vector3.ZERO and carrier.helmet.angle_to(look) < deg_to_rad(_spec.rail_gimbal):
		look = carrier.helmet
	if carrier.radar != null and carrier.radar.mode == Radar.Mode.TRACK: # the radar points it at its target
		var way := (carrier.radar.selected.position - carrier.model.position).normalized()
		if way.angle_to(-carrier.model.basis.z) < deg_to_rad(_spec.rail_gimbal):
			look = way
	if _on_time < _spec.warm_up:
		return
	state = State.SEARCHING
	var heat := _pick(field, carrier.model.position, _spec.field_of_view, carrier)
	if heat != null:
		lock(heat.source, look)


## Looks along way at something and holds on to it.
func lock(on: Node3D, way: Vector3) -> void:
	state = State.LOCKED
	target = on
	look = way
	turn = Vector3.ZERO
	_blind = 0.0


## Keeps looking at the target. Falls back to SEARCHING when the lock is lost.
func follow(delta: float, field: HeatField, eye: Vector3, velocity: Vector3, forward: Vector3, gimbal: float,
		ignore: Aircraft = null) -> void:
	if turn != Vector3.ZERO:
		look = look.rotated(turn.normalized(), turn.length() * delta).normalized()
	var width := _spec.gate_width if _spec.gate_width > 0.0 and _blind == 0.0 else _spec.field_of_view
	var heat := _pick(field, eye, width, ignore)
	if heat == null:
		_blind += delta
	else:
		_blind = 0.0
		target = heat.source
		var gap := heat.position - eye
		var drift := heat.velocity - velocity
		look = look.slerp(gap.normalized(), minf(deg_to_rad(_spec.track_rate) * delta / maxf(look.angle_to(gap), 0.0001), 1.0))
		turn = (gap.cross(drift) / gap.length_squared()).limit_length(deg_to_rad(_spec.track_rate))
		closing = -drift.dot(gap.normalized())
	if _blind > _spec.coast_time or look.angle_to(forward) > deg_to_rad(gimbal):
		state = State.SEARCHING
		target = null


## The strongest heat in view. None while a flare has made a flare-rejecting seeker shut its eye.
func _pick(field: HeatField, eye: Vector3, width: float, ignore: Aircraft) -> HeatField.Heat:
	var seen := field.seen(_spec, eye, look, deg_to_rad(width) * 0.5, ignore)
	if _spec.flare_reject > 0.0:
		var jets := seen.filter(func(heat: HeatField.Heat) -> bool: return heat.source is Aircraft)
		for heat in seen:
			if heat.source is Flare and (jets.is_empty() or heat.strength > _spec.flare_reject * jets[0].strength):
				return null
	return seen[0] if not seen.is_empty() else null
