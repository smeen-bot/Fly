extends Node3D
## Swings the F-16AM's landing gear, flaps, air brakes, leading edges, stabilisers and rudder. This is the model itself; the
## aircraft is its parent. Every surface turns about its own x axis on a hinge that tools/models/f16am_665 places, and
## the same angle moves the left and right sides alike. The gear folds by the model's own animation, from up to down.

## Degrees the flaps turn down for landing. War Thunder's figure.
const FLAP_ANGLE := 20.0
## Degrees each air-brake panel swings open.
const AIR_BRAKE_ANGLE := 60.0
## Degrees each surface turns at full stick or pedal.
const ROLL_FLAP_ANGLE := 12.0
const PITCH_ANGLE := 12.0
const ROLL_STABILISER_ANGLE := 4.0
const RUDDER_ANGLE := 20.0
## The leading edge droops with the angle of attack, up to this many degrees.
const LEADING_EDGE_ANGLE := 25.0
## How fast the surfaces follow the stick, per second.
const FOLLOW := 12.0
## What slides up each leg under the jet's weight, by the wheel it carries. It rises at most the spec's leg_stop.
const STRUTS: Dictionary[String, Array] = {"NoseWheel": ["NoseFork"], "MainWheelRight": ["MainHubRight", "MainLinksRight"],
		"MainWheelLeft": ["MainHubLeft", "MainLinksLeft"]}
## The drag chute's lines: how many, and metres back to the canopy's rim and out to it.
const CHUTE_LINES := 16
const CHUTE_RIM := Vector2(11.0, 2.4)
## An empty canopy is this share of its full width, and droops this many degrees, down to the ground.
const CHUTE_LIMP := 0.2
const CHUTE_DROOP := 11.0
## Below this speed in m/s the air no longer holds the canopy fully open.
const CHUTE_FULL_SPEED := 15.0

## Shows the two big tanks under the wings. For looks only: they add no fuel, weight or drag.
@export var fuel_tanks := false

var _stick := Vector3.ZERO
var _steering := 0.0
var _parts: Dictionary[String, MeshInstance3D] = {}
var _rest: Dictionary[String, Basis] = {}
var _strut_ends: Dictionary[String, Vector3] = {}
## Legs, wheels and bays, which the closed doors hide.
var _legs: Array[MeshInstance3D] = []
var _gear_shown := -1.0

@onready var _aircraft: Aircraft = get_parent()
@onready var _gear: AnimationPlayer = $AnimationPlayer
@onready var _chute: Node3D = _aircraft.get_node("Chute")


func _ready() -> void:
	for part: MeshInstance3D in find_children("*", "MeshInstance3D"):
		_parts[part.name] = part
		_rest[part.name] = part.basis
		if (part.name.begins_with("Nose") or part.name.begins_with("Main")) and "Door" not in part.name:
			_legs.append(part)
	for wheel in STRUTS:
		_strut_ends[wheel] = _parts[STRUTS[wheel][0]].position
	for side: String in ["Right", "Left"]:
		_parts["FuelTank" + side].visible = fuel_tanks
	_parts["CanopyGlass"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # or the pilot sits in the dark
	_gear.play("gear")
	_gear.pause()
	_chute.get_node("Lines").mesh = _chute_lines()


func _process(delta: float) -> void:
	_stick = _stick.lerp(_aircraft.stick.clampf(-1.0, 1.0), 1.0 - exp(-FOLLOW * delta))
	pose(_aircraft.model.gear, _aircraft.model.flaps, _aircraft.model.alpha, _stick, _aircraft.model.air_brakes)
	_roll_wheels(delta)
	_trail_chute()


## Shows the gear and flaps out by these fractions, the leading edge for this angle of attack in radians, and the
## surfaces for this stick: x nose up, y nose right, z roll right. air_brakes is how far open those are, 0 to 1.
func pose(gear: float, flaps: float, alpha: float, stick: Vector3, air_brakes := 0.0) -> void:
	for side: float in [-1.0, 1.0]:
		var end := "Right" if side > 0.0 else "Left"
		_turn("Flap" + end, FLAP_ANGLE * flaps - ROLL_FLAP_ANGLE * stick.z * side)
		_turn("Stabiliser" + end, -PITCH_ANGLE * stick.x - ROLL_STABILISER_ANGLE * stick.z * side)
		_turn("AirBrakeUpper" + end, -AIR_BRAKE_ANGLE * air_brakes)
		_turn("AirBrakeLower" + end, AIR_BRAKE_ANGLE * air_brakes)
		_turn("LeadingEdge" + end, -clampf(rad_to_deg(alpha), 0.0, LEADING_EDGE_ANGLE))
	_turn("Rudder", RUDDER_ANGLE * stick.y)
	if gear != _gear_shown:
		_gear_shown = gear
		_gear.seek(gear * _gear.current_animation_length, true)
		for part in _legs:
			part.visible = gear > 0.0


## Rolls the wheels over the ground, stands them on it however far the legs give, and points the nose wheel where the pedals steer.
func _roll_wheels(delta: float) -> void:
	var model := _aircraft.model
	var rolling := model.on_wheels()
	_steering = lerpf(_steering, _aircraft.stick.y if rolling else 0.0, 1.0 - exp(-FOLLOW * delta))
	if model.gear < 1.0:
		return
	var fork := _parts["NoseFork"]
	fork.basis = Basis(fork.position.normalized(), deg_to_rad(_aircraft.spec.steering_angle) * clampf(_steering, -1.0, 1.0))
	var way := model.velocity.dot(-model.basis.z) * delta if rolling else 0.0
	for title in STRUTS:
		var wheel := _parts[title]
		var radius := wheel.get_aabb().size.y * 0.5
		wheel.rotate_object_local(Vector3.LEFT, way / radius)
		var end := _strut_ends[title]
		var leg: Node3D = _parts[STRUTS[title][0]].get_parent()
		var drop := -(leg.global_basis * end.normalized()).y
		var under := model.pavement - (leg.global_transform * (end + _parts[STRUTS[title][0]].basis * wheel.position)).y + radius
		var slide := clampf(under, 0.0, _aircraft.spec.leg_stop) / drop if rolling else 0.0
		for part: String in STRUTS[title]:
			_parts[part].position = end - end.normalized() * slide


## Lets the drag chute stream behind the way the aircraft moves, as full as the speed keeps it.
func _trail_chute() -> void:
	var model := _aircraft.model
	_chute.visible = model.chute == FlightModel.Chute.OUT
	if not _chute.visible:
		return
	var speed := model.velocity.length()
	var full := model.chute_fill * minf(speed / CHUTE_FULL_SPEED, 1.0)
	var width := lerpf(CHUTE_LIMP, 1.0, full)
	var way := Basis.looking_at(model.velocity * model.basis) if speed > 1.0 else Basis.IDENTITY
	_chute.basis = way * Basis(Vector3.RIGHT, deg_to_rad(CHUTE_DROOP) * (1.0 - full)) * Basis.from_scale(Vector3(width, width, 1.0))


func _chute_lines() -> ArrayMesh:
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	for i in CHUTE_LINES:
		var out := Vector2.from_angle(TAU * i / CHUTE_LINES) * CHUTE_RIM.y
		lines.add_vertex(Vector3.ZERO)
		lines.add_vertex(Vector3(out.x, out.y, CHUTE_RIM.x))
	return lines.commit()


func _turn(part: String, degrees: float) -> void:
	var surface := _parts[part]
	surface.basis = _rest[part] * Basis(Vector3.RIGHT, deg_to_rad(degrees))
	var model := _aircraft.model
	if not is_finite(model.pavement) or surface.mesh == null or _is_clear(surface):
		return
	# The ground holds it back: turn it only as far as it gets.
	var clear := 0.0
	var blocked := 1.0
	for i in 6:
		var share := (clear + blocked) * 0.5
		surface.basis = _rest[part] * Basis(Vector3.RIGHT, deg_to_rad(degrees * share))
		if _is_clear(surface):
			clear = share
		else:
			blocked = share
	surface.basis = _rest[part] * Basis(Vector3.RIGHT, deg_to_rad(degrees * clear))


## True if no corner of the box around a surface is below the ground.
func _is_clear(surface: MeshInstance3D) -> bool:
	var model := _aircraft.model
	var place := Transform3D(model.basis, model.position) * transform * surface.transform
	var ground := model.ground_at(model.position)
	var box := surface.mesh.get_aabb()
	for i in 8:
		if not ground.is_point_over(place * box.get_endpoint(i)):
			return false
	return true
