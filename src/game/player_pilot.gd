class_name PlayerPilot
extends Camera3D
## The player: the mouse moves an aim point, the camera looks along it and the Instructor flies the nose to it.
## Keys take over one axis at a time. Pulling still goes through the g and angle of attack limits.

## Switched to the targeting pod's picture or back.
signal pod_view_changed(on: bool)
## Switched to the pilot's eyes in the cockpit or back to the chase camera.
signal cockpit_view_changed(on: bool)

## Nose rate in radians per second asked for by the pitch keys: more than the limits ever allow.
const FULL_PULL := 5.0
## How fast a held pitch key builds up to that, in radians per second squared at REFERENCE_SPEED. It falls with the cube of speed.
## Both fitted to War Thunder's pulls from 690 to 1150 km/h indicated (tools/flight_recorder). Pushing the same way is a guess.
const PULL_BUILD_UP := 1.4
## Metres within which the F-16AM warns of a missile. Estimate.
const WARNING_RANGE := 5000.0
## Share of the pod's picture around its cross in which it picks up a target, and the degrees when not looking through it.
const POD_SNAP := 0.06
const AIM_SNAP := 1.5
## Furthest away a point of interest can be placed with the aim circle, in metres.
const INTEREST_REACH := 25000.0
## Degrees per second the radar's scan turns up, down or sideways.
const SCAN_RATE := 30.0
## Metres from the eye in the cockpit at which things start to be drawn. The cockpit itself is drawn apart, by Cockpit.
const COCKPIT_NEAR := 0.1

## Radians per pixel of mouse movement.
@export var mouse_sensitivity := 0.0016
## Moving the mouse up looks down, as with a stick.
@export var invert_mouse := false
@export var distance := 24.0
@export var height := 6.0
## Throttle change per second.
@export var throttle_rate := 0.5
## Field of view in degrees when zoomed in. Zoomed out it is the camera's own fov.
@export var zoom_fov := 25.0
## How fast the zoom settles, per second.
@export var zoom_rate := 12.0
## Zoomed out, the camera's own fov widens to fast_fov between these speeds in m/s.
@export var fast_fov := 85.0
@export var cruise_speed := 240.0
@export var fast_speed := 400.0
## Metres the camera hangs back against the pull for each g beyond level flight, at most, and how fast it follows, per second.
@export var lag_per_g := 0.15
@export var most_lag := 1.5
@export var lag_rate := 4.0

@export_group("Cockpit")
## The pilot's eyes, in metres in the aircraft: where the model's PilotEye is.
@export var eye := Vector3(0.0, 0.88, -3.9)
## War Thunder's cockpit fields of view, 90 and zoomed in 30 degrees across a 16:9 screen, as degrees from top to bottom. That they are meant across is a guess.
@export var cockpit_fov := 58.7
@export var cockpit_zoom_fov := 17.1
## How far the head turns, in degrees: to each side, up and down. War Thunder's.
@export var look_side := 160.0
@export var look_up := 85.0
@export var look_down := 55.0
## Seconds the head takes to follow the aim circle, and the mouse in free look. War Thunder's smoothing.
@export var head_delay := 0.15
@export var free_look_delay := 0.05
## Metres the head sinks for each g beyond level flight, and at most. Estimates: more would push the HUD out of view.
@export var sink_per_g := 0.003
@export var most_sink := 0.03
## Metres the head leans aside to look back past the seat. War Thunder's.
@export var lean_back := 0.12

var aircraft: Aircraft
## Camera orientation; its -Z is where the player is aiming.
var aim := Basis.IDENTITY
## Looking through the targeting pod. The jet then keeps flying where the player last aimed.
var pod_view := false
## Sitting in the cockpit, unless the pod's picture covers it. See inside().
var cockpit_view := false
## The pilot's eyes in the aircraft's axes, while inside().
var head := Transform3D.IDENTITY

## Radians the view is turned to the left and up: from the aim in the chase camera, from the nose in the cockpit.
var _look := Vector2.ZERO
## Where the camera hangs now because of the g, in metres in the world.
var _lag := Vector3.ZERO
var _zoomed := false
## Q or E was pressed with Left Alt, so it does not steer until it is let go.
var _yaw_taken := false
## The nose rate the held pitch key asks for now.
var _pull := 0.0
## Radians the head is turned to the left and up, and metres it has sunk.
var _turned := Vector2.ZERO
var _sink := 0.0
## The radar's scan was just centred, and its keys are not all up yet.
var _centred := false

@onready var _wide_fov := fov
@onready var _chase_near := near


## Takes over an aircraft and aims straight ahead of it.
func take(p_aircraft: Aircraft) -> void:
	aircraft = p_aircraft
	aircraft.pilot = self
	aim = aircraft.model.basis
	_look = Vector2.ZERO
	_lag = Vector3.ZERO


## The zoomed out field of view of the chase camera in degrees at the aircraft's speed.
func chase_fov() -> float:
	return lerpf(_wide_fov, fast_fov, smoothstep(cruise_speed, fast_speed, aircraft.model.velocity.length()))


## Where the chase camera settles because of the g, in metres in the world. It only moves the camera, never turns it.
func settled_lag() -> Vector3:
	return -aircraft.model.basis.y * clampf((aircraft.model.g_load - 1.0) * lag_per_g, -most_lag, most_lag)


## The missile the warning system sees coming, or null.
func incoming() -> Missile:
	if aircraft == null or not aircraft.alive or aircraft.heat == null or not works("Avionics"):
		return null
	return aircraft.heat.incoming(aircraft, WARNING_RANGE, true)


## An enemy whose radar has locked the player's aircraft, as the warning system hears it, or null.
func locked_by() -> Aircraft:
	if aircraft == null or not aircraft.alive or aircraft.heat == null or not works("Avionics"):
		return null
	for plane in aircraft.heat.aircraft:
		if plane.team != aircraft.team and plane.radar != null and plane.radar.locked_on(aircraft):
			return plane
	return null


## True unless this part of the aircraft is shot to pieces.
func works(part: String) -> bool:
	return aircraft.damage_model == null or aircraft.damage_model.works(part)


## Switches between the normal view and the targeting pod's, if the aircraft carries one.
func toggle_pod_view() -> void:
	if aircraft.pod == null or not aircraft.pod.camera:
		return
	pod_view = not pod_view
	aircraft.pod.watched = pod_view
	if not pod_view and not aircraft.pod.locked:
		aircraft.pod.settle()
	for part: String in ["Model", "Pylons"]: # they would block the picture
		aircraft.get_node(part).visible = not pod_view
	_change_view()
	pod_view_changed.emit(pod_view)


## Switches between the chase camera and the cockpit. The aim, and so the flying, stays as it is.
func toggle_cockpit_view() -> void:
	if pod_view:
		toggle_pod_view()
	cockpit_view = not cockpit_view
	_look = Vector2.ZERO
	_turned = head_turn(-aim.z * aircraft.model.basis)
	_sink = 0.0
	aircraft.get_node("Model").find_child("Interior").visible = not cockpit_view
	_change_view()
	cockpit_view_changed.emit(cockpit_view)


## True while looking out of the pilot's eyes.
func inside() -> bool:
	return cockpit_view and not pod_view


## Radians to the left and up the head turns to look along a direction in the aircraft's axes, as far as it goes.
func head_turn(way: Vector3) -> Vector2:
	var side := atan2(-way.x, -way.z)
	var most := deg_to_rad(look_side)
	if absf(side) > most: # behind the seat: stay on the shoulder it looks over now
		side = most * (signf(_turned.x) if _turned.x != 0.0 else signf(side))
	return Vector2(side, clampf(asin(clampf(way.normalized().y, -1.0, 1.0)), -deg_to_rad(look_down), deg_to_rad(look_up)))


func _change_view() -> void:
	_zoomed = false
	fov = _wide()
	near = COCKPIT_NEAR if inside() else _chase_near


## The zoomed out field of view of the view in use.
func _wide() -> float:
	return aircraft.pod.wide_fov if pod_view else cockpit_fov if cockpit_view else chase_fov()


## Puts the point of interest on the ground under the aim circle, or in the pod's cross when looking through it.
## Aimed at the sky it does nothing.
func place_interest() -> void:
	var at: Vector3
	if pod_view:
		at = aircraft.pod.point
	else:
		# From the camera, so that it lands where the circle is on the screen.
		var circle := aircraft.get_global_transform_interpolated().origin - aim.z * Hud.GUN_MARK_DISTANCE
		at = aircraft.terrain.meet(global_position, global_position.direction_to(circle), INTEREST_REACH)
	if at.is_finite():
		aircraft.set_interest(at)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: Vector2 = -event.screen_relative * mouse_sensitivity * minf(fov / _wide_fov, 1.0) # no faster at high speed
		if invert_mouse:
			turn.y = -turn.y
		if pod_view:
			aircraft.pod.turn(turn)
		elif Input.is_action_pressed("free_look"):
			_look += turn
		elif inside(): # up on the screen is not up in the world
			aim = (Basis(global_basis.y, turn.x) * Basis(global_basis.x, turn.y) * aim).orthonormalized()
		else:
			aim = (aim * Basis(Vector3.UP, turn.x) * Basis(Vector3.RIGHT, turn.y)).orthonormalized()
	elif event.is_action_pressed("zoom"):
		_zoomed = not _zoomed
	elif aircraft != null and aircraft.alive:
		if event.is_action_pressed("launch_missile"):
			aircraft.press_launch()
		elif event.is_action_pressed("pod_view") and not Input.is_action_pressed("combo"):
			toggle_pod_view()
		elif _work_radar(event):
			pass
		elif Input.is_action_pressed("combo"):
			# Left Alt + key. A new one needs its own action here and in the Input Map.
			if event.is_action_pressed("cockpit_view"):
				toggle_cockpit_view()
			elif event.is_action_pressed("seeker"):
				aircraft.toggle_seeker()
			elif event.is_action_pressed("next_weapon"):
				aircraft.choose_next()
			elif event.is_action_pressed("lock_target") and aircraft.pod != null:
				aircraft.pod.toggle_lock()
			elif event.is_action_pressed("clear_interest"):
				aircraft.set_interest(Vector3.INF)
			elif event.is_action_pressed("chute"):
				aircraft.model.toggle_chute()
			elif event.is_action_pressed("air_brakes"):
				aircraft.model.toggle_air_brakes()
			elif event.is_action_pressed("drop_munitions"):
				aircraft.drop_munitions()
		elif event.is_action_pressed("place_interest"):
			place_interest()
		elif event.is_action_pressed("flaps"):
			aircraft.model.next_flaps()
		elif event.is_action_pressed("gear"):
			aircraft.model.toggle_gear()
		elif event.is_action_pressed("laser"):
			aircraft.toggle_laser()
		elif event.is_action_pressed("drop_tanks"):
			aircraft.drop_tanks()


## The arrow keys turn the radar's scan, unless it follows a target. Up and down together centre it.
func _turn_scan(delta: float) -> void:
	var up := Input.is_action_pressed("radar_up")
	var down := Input.is_action_pressed("radar_down")
	if up and down:
		aircraft.radar.centre_scan()
		_centred = true
	elif not up and not down:
		_centred = false
	if _centred or aircraft.radar.follows(): # the key let go of last must not turn it away again
		return
	aircraft.radar.turn_up(Input.get_axis("radar_down", "radar_up") * SCAN_RATE * delta)
	aircraft.radar.turn_side(Input.get_axis("radar_left", "radar_right") * SCAN_RATE * delta)


## True if the event was one of the radar's keys. Two of them go with Left Alt.
func _work_radar(event: InputEvent) -> bool:
	var radar := aircraft.radar
	if radar == null:
		return false
	if Input.is_action_pressed("combo"):
		if event.is_action_pressed("radar_power"):
			radar.toggle_power()
		elif event.is_action_pressed("radar_scope"):
			radar.next_scope()
		else:
			return false
	elif event.is_action_pressed("radar_tws"):
		radar.toggle_tws()
	elif event.is_action_pressed("radar_acm"):
		radar.toggle_acm(inside())
	elif event.is_action_pressed("radar_select"):
		radar.select_next(aircraft.model.position)
	elif event.is_action_pressed("radar_lock"):
		radar.toggle_lock(aircraft.model.position)
	elif event.is_action_pressed("radar_zone"):
		radar.next_zone()
	else:
		return false
	return true


func _process(delta: float) -> void:
	if aircraft == null:
		return
	if pod_view and not aircraft.alive:
		toggle_pod_view()
	if cockpit_view and not aircraft.alive:
		toggle_cockpit_view()
	var near_fov := aircraft.pod.zoom_fov if pod_view else cockpit_zoom_fov if cockpit_view else zoom_fov
	fov = lerpf(fov, near_fov if _zoomed else _wide(), minf(zoom_rate * delta, 1.0))
	if attributes != null: # looking past the jet, which is then out of focus
		attributes.dof_blur_near_enabled = _zoomed and not pod_view and not cockpit_view
	_lag = _lag.lerp(settled_lag(), 1.0 - exp(-lag_rate * delta))
	# Bring the horizon level again, except when looking nearly straight up or down.
	var tilt := atan2(aim.x.y, aim.y.y)
	var level := 1.0 - absf(aim.z.y)
	aim = (aim * Basis(Vector3.BACK, -tilt * minf(3.0 * level * delta, 1.0))).orthonormalized()
	if inside():
		_look_from_cockpit(delta)
		return
	if not Input.is_action_pressed("free_look"):
		_look = _look.lerp(Vector2.ZERO, minf(10.0 * delta, 1.0))
	if pod_view:
		_look_through_pod()
		return
	var view := aim * Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, _look.y)
	var eye := aircraft.get_global_transform_interpolated().origin + view * Vector3(0.0, height, distance) + _lag
	eye.y = maxf(eye.y, aircraft.terrain.height_at(eye.x, eye.z) + 2.0)
	global_transform = Transform3D(view, eye)


## The head is fixed to the aircraft in every manoeuvre. It turns to the aim circle, or in free look where the mouse turns it.
func _look_from_cockpit(delta: float) -> void:
	var here := aircraft.get_global_transform_interpolated()
	var free := Input.is_action_pressed("free_look")
	if free:
		var most := Vector2(deg_to_rad(look_side), deg_to_rad(look_up))
		_look = _look.clamp(Vector2(-most.x, -deg_to_rad(look_down)), most)
		_turned = _turned.lerp(_look, 1.0 - exp(-delta / free_look_delay))
	else:
		_turned = _turned.lerp(head_turn(-aim.z * here.basis), 1.0 - exp(-delta / head_delay))
		_look = _turned # where free look starts from
	var pull := (aircraft.model.g_load - 1.0) * sink_per_g
	_sink = lerpf(_sink, clampf(pull, -most_sink, most_sink), 1.0 - exp(-lag_rate * delta))
	var back := smoothstep(PI * 0.5, deg_to_rad(look_side), absf(_turned.x))
	head = Transform3D(Basis(Vector3.UP, _turned.x) * Basis(Vector3.RIGHT, _turned.y),
			eye + Vector3(-signf(_turned.x) * back * lean_back, -_sink, 0.0))
	global_transform = here * head


func _look_through_pod() -> void:
	var pod := aircraft.pod
	pod.snap = fov * POD_SNAP
	var here := aircraft.get_global_transform_interpolated()
	var eye := here * (pod.position + TargetingPod.LENS)
	# The point and the nose are steadier than the pod's direction, which moves in physics steps.
	var way := pod.look
	if not pod.held:
		way = -here.basis.z
	elif pod.point.is_finite():
		way = pod.point - eye
	global_transform = Transform3D(Basis.looking_at(way), eye)


## Sets the aircraft's controls for this physics step.
func fly(delta: float) -> void:
	aircraft.model.throttle = clampf(
			aircraft.model.throttle + Input.get_axis("throttle_down", "throttle_up") * throttle_rate * delta,
			0.0, FlightModel.MAX_THROTTLE)
	var model := aircraft.model
	model.braking = model.throttle == 0.0 and Input.is_action_pressed("throttle_down")
	var pitch := Input.get_axis("pitch_down", "pitch_up")
	if pitch * _pull <= 0.0: # let go of, or the other way
		_pull = 0.0
	if pitch != 0.0:
		var build_up := PULL_BUILD_UP * (AircraftSpec.REFERENCE_SPEED / maxf(model.velocity.length(), 30.0)) ** 3
		_pull = move_toward(_pull, pitch * FULL_PULL, build_up * delta)
		pitch = Instructor.pull(model, _pull)
	var yaw := Input.get_axis("yaw_left", "yaw_right")
	_yaw_taken = yaw != 0.0 and (_yaw_taken or Input.is_action_pressed("combo"))
	if _yaw_taken:
		yaw = 0.0
	if yaw != 0.0:
		aim = Basis(Vector3.UP, -model.rates.y * delta) * aim if model.on_wheels() else skidded(aim, model, delta)
	if pod_view and (pitch != 0.0 or Input.get_axis("roll_left", "roll_right") != 0.0):
		aim = model.basis # without the aim circle to steer by, keep the course the keys leave it on
	if aircraft.pod != null:
		aircraft.pod.follow(-model.basis.z)
		if not pod_view:
			aircraft.pod.snap = AIM_SNAP
	var steered := Instructor.taxi(model, -aim.z) if model.on_wheels() else Instructor.steer(model, -aim.z, true, pitch != 0.0)
	aircraft.stick = blend(steered, Vector3(
			pitch,
			yaw,
			Input.get_axis("roll_left", "roll_right")))
	if aircraft.radar != null:
		_turn_scan(delta)
	aircraft.helmet = -global_basis.z if inside() else Vector3.ZERO
	aircraft.firing = Input.is_action_pressed("fire")
	aircraft.launching = Input.is_action_pressed("launch_missile")
	aircraft.flaring = Input.is_action_pressed("flare")


## The aim carried along as the rudder turns the flight path, so the Instructor does not bank back to where it was.
static func skidded(p_aim: Basis, model: FlightModel, delta: float) -> Basis:
	return Basis(model.basis.y, -model.skid * delta) * p_aim


## The Instructor's stick, with every axis the player holds a key for replaced.
static func blend(instructor: Vector3, keys: Vector3) -> Vector3:
	for axis in 3:
		if keys[axis] != 0.0:
			instructor[axis] = keys[axis]
	return instructor
