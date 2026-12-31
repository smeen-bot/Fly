class_name FlightModel
extends RefCounted
## Rigid-body flight of one aircraft: lift, drag, stall, thrust and control moments.
## Holds no nodes, so tests can fly it directly. Forward is -Z, right is +X.

const GRAVITY := 9.81
const SEA_LEVEL_DENSITY := 1.225
const DENSITY_SCALE_HEIGHT := 9000.0
const SPEED_OF_SOUND := 340.0
const DRAG_RISE_WIDTH := 0.2
const MAX_THROTTLE := 1.1
## Thrust falls with air density to this power.
const THRUST_LAPSE := 0.6
## Going faster than this adds no more thrust.
const RAM_MACH := 0.9
## Roll away from sideslip in rad/s^2 per radian at REFERENCE_SPEED.
const SLIP_ROLL := 1.5
## How hard the legs hold the aircraft upright, per second squared and per second, and how fast steering answers.
const LEG_STIFFNESS := 60.0
const LEG_SWAY_DAMPING := 12.0
const STEERING_RATE := 8.0
## With less of its power left than this, the engine cannot light the afterburner. Estimate.
const WEAK_ENGINE := 0.6
## Flame starts to show behind the nozzle at this throttle.
const PLUME_THROTTLE := 0.85

enum Flaps { RAISED, TAKE_OFF, LANDING }
enum Chute { PACKED, OUT, GONE }

var spec: AircraftSpec
var position := Vector3.ZERO
var basis := Basis.IDENTITY
var velocity := Vector3.ZERO
## Radians per second: x nose up, y nose right, z roll right.
var rates := Vector3.ZERO
## 0 to 1 is dry thrust; above 1, up to MAX_THROTTLE, lights the afterburner.
var throttle := 1.0
## Newtons the engine gives now. It follows the throttle over spec.spool_time.
var thrust := -1.0
## Angle of attack and sideslip in radians.
var alpha := 0.0
var beta := 0.0
## 0 = wing flying, 1 = fully stalled.
var stall := 0.0
## Load factor along the aircraft's up axis: 1 in level flight.
var g_load := 1.0
## Kilograms and square metres of drag hung under the wings. Zero is the clean jet the spec describes.
var load_mass := 0.0
var load_drag_area := 0.0
## Kilogram-metres those loads weigh the right wing down with. Negative is the left.
var load_moment := 0.0
## Kilograms left, if spec.start_fuel is not 0.
var fuel := 0.0
## What damage has left, 1 = all of it: lift of each wing section (left root to tip, then right), stick authority in
## the order of rates, engine power, and the steadying of the stabilisers (x) and fin (y).
var wing := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
var controls := Vector3.ONE
var engine := 1.0
var steadiness := Vector2.ONE
## Newtons of lift each wing section's root has to hold now, in the same order. Leaves out what rolling adds, because
## the ailerons, which have no lift of their own here, push back about as hard.
var section_loads := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
## What the pilot chose, and how far out the flaps are now: 0 is raised, 1 is landing.
var flap_setting := Flaps.RAISED
var flaps := 0.0
## What the pilot chose, and how far out the landing gear is now, 0 to 1.
var gear_down := false
var gear := 0.0
## Torn off by going too fast. It does not come back.
var gear_lost := false
## Radians per second the sideways force of a sideslip turns the flight path right.
var skid := 0.0
## Height of the pavement below, or -INF where there is none to roll on.
var pavement := -INF
## Newtons the wheels carry. Zero in the air.
var wheel_load := 0.0
var braking := false
## The drag chute, and how full it is now, 0 to 1. Once gone it takes a stop at the base to get another.
var chute := Chute.PACKED
var chute_fill := 0.0
## What the pilot chose, and how far open the air brakes are now, 0 to 1.
var air_brakes_open := false
var air_brakes := 0.0


func _init(p_spec: AircraftSpec) -> void:
	spec = p_spec
	fuel = spec.start_fuel


## Kilograms with everything it carries.
func mass() -> float:
	return spec.mass + load_mass + fuel - spec.start_fuel


## True unless the engine is dead or out of fuel.
func running() -> bool:
	return engine > 0.0 and (fuel > 0.0 or spec.start_fuel == 0.0)


## Kilograms of fuel burnt a second at the current throttle and height.
func fuel_flow() -> float:
	if not running():
		return 0.0
	var sea_level := spec.afterburner_burn if afterburner() else lerpf(spec.idle_burn, spec.dry_burn, minf(throttle, 1.0))
	return sea_level * (density() / SEA_LEVEL_DENSITY) ** THRUST_LAPSE


## Air density in kg/m^3 at the current height.
func density() -> float:
	return SEA_LEVEL_DENSITY * exp(-maxf(position.y, 0.0) / DENSITY_SCALE_HEIGHT)


## Speed in m/s the airspeed dial shows: less than the real speed in thin air.
func indicated_speed() -> float:
	return velocity.length() * sqrt(density() / SEA_LEVEL_DENSITY)


## Moves the flaps on to the next setting: raised, take-off, landing, and round again.
func next_flaps() -> void:
	flap_setting = ((flap_setting + 1) % Flaps.size()) as Flaps


## True while the wheels carry weight.
func on_wheels() -> bool:
	return wheel_load > 0.0


## Raises or lowers the gear. It stays down while the aircraft stands on it.
func toggle_gear() -> void:
	if on_wheels():
		return
	gear_down = not gear_down and not gear_lost


## Opens the drag chute, which only works on the wheels, or cuts it loose if it is out.
func toggle_chute() -> void:
	if chute == Chute.OUT:
		_lose_chute()
	elif chute == Chute.PACKED and on_wheels() and spec.chute_drag_area > 0.0:
		chute = Chute.OUT


## Opens or closes the air brakes, if there are any.
func toggle_air_brakes() -> void:
	air_brakes_open = not air_brakes_open and spec.air_brake_drag > 0.0


## Puts a fresh drag chute in.
func pack_chute() -> void:
	chute = Chute.PACKED
	chute_fill = 0.0


## How far out the flaps would be at the chosen setting, if the speed allows it.
func chosen_flaps() -> float:
	return [0.0, spec.takeoff_flaps, 1.0][flap_setting]


## How far out the air pressure lets the flaps go at this speed.
func most_flaps() -> float:
	return 1.0 - clampf(inverse_lerp(spec.flap_speed, spec.flaps_up_speed, indicated_speed()), 0.0, 1.0)


## Angle of attack in radians at which the wing gives no lift. Flaps lower it.
func zero_lift() -> float:
	return deg_to_rad(spec.zero_lift_alpha) - spec.flap_lift * flaps / spec.lift_slope


## True while the afterburner is lit.
func afterburner() -> bool:
	return throttle > 1.0 and running() and engine > WEAK_ENGINE


## How strongly flame shows behind the nozzle, 0 to 1. Looks only: faint at full dry thrust, full with the afterburner.
func plume() -> float:
	if not running() or engine <= WEAK_ENGINE:
		return 0.0
	return clampf(inverse_lerp(PLUME_THROTTLE, MAX_THROTTLE, throttle), 0.0, 1.0) ** 2


## Thrust in newtons the engine settles at for the current throttle, speed and height.
func settled_thrust() -> float:
	if not running():
		return 0.0
	var ram := minf(velocity.length() / SPEED_OF_SOUND, RAM_MACH) ** 2
	var sea_level := spec.afterburner_thrust * (1.0 + spec.afterburner_ram * ram) if afterburner() \
			else lerpf(spec.idle_thrust, spec.dry_thrust * (1.0 + spec.dry_ram * ram), minf(throttle, 1.0))
	return engine * sea_level * (density() / SEA_LEVEL_DENSITY) ** THRUST_LAPSE


## Air pressure on the controls relative to REFERENCE_SPEED at sea level.
func pressure_ratio() -> float:
	return density() / SEA_LEVEL_DENSITY * velocity.length_squared() / AircraftSpec.REFERENCE_SPEED ** 2


## Rotation damping relative to REFERENCE_SPEED at sea level.
func damping_ratio() -> float:
	return density() / SEA_LEVEL_DENSITY * velocity.length() / AircraftSpec.REFERENCE_SPEED


## Control power relative to REFERENCE_SPEED: grows with air pressure, then stiffens in a fast dive.
func control_ratio() -> float:
	return _stiffened(spec.stiff_speed)


## The same for rolling.
func roll_control_ratio() -> float:
	return _stiffened(spec.roll_stiff_speed)


func _stiffened(stiff_speed: float) -> float:
	return pressure_ratio() / (1.0 + (velocity.length() / stiff_speed) ** 4)


## Advances the flight by delta seconds. stick is x nose up, y nose right, z roll right, each -1 to 1.
func step(delta: float, stick: Vector3) -> void:
	stick = stick.clampf(-1.0, 1.0)
	_move_flaps_and_gear(delta)
	air_brakes = move_toward(air_brakes, 1.0 if air_brakes_open else 0.0, spec.air_brake_rate * delta)
	_fill_chute(delta)
	_update_air_angles()
	var speed := maxf(velocity.length(), 0.1)
	var pressure_area := 0.5 * density() * speed * speed * spec.wing_area
	fuel = maxf(fuel - fuel_flow() * delta, 0.0)

	var attached := spec.lift_slope * (alpha - zero_lift())
	var wings := _fly_sections(speed, pressure_area)
	var lift := lift_at(alpha) - wings.x
	var drag := spec.parasite_drag + lerpf(spec.induced_drag * attached * attached, 1.8 * sin(alpha) ** 2, stall)
	drag += 0.6 * sin(beta) ** 2
	drag += (load_drag_area + spec.chute_drag_area * chute_fill) / spec.wing_area + wings.y
	drag += spec.flap_drag * flaps + spec.gear_drag * gear + spec.air_brake_drag * air_brakes
	drag += spec.drag_rise * smoothstep(spec.drag_rise_mach, spec.drag_rise_mach + DRAG_RISE_WIDTH, speed / SPEED_OF_SOUND)

	var along := velocity / speed
	var lift_axis := basis.x.cross(along).normalized()
	var force := pressure_area * (
			lift * lift_axis - drag * along - spec.side_slope * sin(beta) * along.cross(lift_axis))
	var settled := settled_thrust()
	thrust = settled if thrust < 0.0 else lerpf(settled, thrust, exp(-delta / spec.spool_time))
	force -= basis.z * thrust
	wheel_load = _press_on_wheels()
	force.y += wheel_load
	g_load = force.dot(basis.y) / (mass() * GRAVITY)
	skid = force.dot(along.cross(lift_axis)) / (mass() * speed)
	velocity += (force / mass() + Vector3.DOWN * GRAVITY) * delta
	if on_wheels():
		_grip(delta)
	position += velocity * delta

	_rotate(delta, stick, Vector2(wings.z, wings.w))


## Lift coefficient of a wing meeting the air at this angle in radians.
func lift_at(angle: float) -> float:
	return lerpf(spec.lift_slope * (angle - zero_lift()), sin(2.0 * angle) + spec.flap_lift * flaps, _stall_at(angle))


## Flies each wing section in its own air, which rolling brings from below on the falling side.
## Returns the lift coefficient lost to damage (x), drag gained (y), and the roll (z) and yaw (w) they cause in rad/s^2.
## The spec's figures already hold what a sound wing below its stall does, so that adds nothing here.
func _fly_sections(speed: float, pressure_area: float) -> Vector4:
	var sum := Vector4.ZERO
	var each := spec.wing_sections.size()
	for i in 2 * each:
		var section := spec.wing_sections[i % each]
		var arm := section.x * (-1.0 if i < each else 1.0)
		var angle := alpha + (rates.z * arm / speed if speed > 1.0 else 0.0)
		var sound := lift_at(angle)
		var lift := sound * wing[i]
		section_loads[i] = lift_at(alpha) * wing[i] * section.y * pressure_area
		sum.x += (sound - lift) * section.y
		var torn := spec.torn_drag * (1.0 - wing[i]) * section.y
		sum.y += torn
		sum.z -= (lift - spec.lift_slope * (angle - zero_lift())) * section.y * arm * pressure_area / spec.roll_inertia
		sum.w += torn * arm * pressure_area / spec.yaw_inertia
	if each > 0:
		sum.z += load_moment * g_load * GRAVITY / spec.roll_inertia
	return sum


## Newtons the legs push up with, from how far they are pressed in.
func _press_on_wheels() -> float:
	var pressed := pavement - position.y - (basis * spec.main_wheels).y
	if gear < 1.0 or pressed <= 0.0:
		return 0.0
	return mass() * maxf(GRAVITY * pressed / spec.leg_travel - spec.leg_damping * velocity.y, 0.0)


## Wheels roll forward and hold sideways.
func _grip(delta: float) -> void:
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var right := forward.cross(Vector3.UP)
	var grip := wheel_load / mass() * delta
	var along := velocity.dot(forward)
	var across := velocity.dot(right)
	var slowing := spec.rolling_friction + (spec.brake_grip if braking else 0.0)
	velocity += forward * (move_toward(along, 0.0, slowing * grip) - along)
	velocity += right * (move_toward(across, 0.0, spec.side_grip * grip) - across)


## How the wheels turn the aircraft: they steer, keep the wings level and drop the nose until its wheel is down.
func _steer_on_wheels(delta: float, steering: float) -> void:
	var weight := minf(wheel_load / (mass() * GRAVITY), 1.0)
	var speed := velocity.dot(-basis.z)
	var most := spec.side_grip * GRAVITY / maxf(absf(speed), 1.0)
	var turn := clampf(speed * tan(deg_to_rad(spec.steering_angle) * steering) / spec.wheelbase, -most, most)
	rates.y = lerpf(rates.y, turn, 1.0 - exp(-STEERING_RATE * weight * delta))
	rates.z += (LEG_STIFFNESS * basis.x.y - LEG_SWAY_DAMPING * rates.z) * weight * delta
	rates.x -= spec.nose_weight * weight * delta
	var pitch := asin(clampf(-basis.z.y, -1.0, 1.0))
	var past := pitch - clampf(pitch, deg_to_rad(spec.parked_pitch), deg_to_rad(spec.tail_scrape_pitch))
	if past != 0.0:
		rates.x -= (LEG_STIFFNESS * past + LEG_SWAY_DAMPING * rates.x) * weight * delta


func _move_flaps_and_gear(delta: float) -> void:
	var wanted := minf(chosen_flaps(), most_flaps())
	flaps = move_toward(flaps, wanted, delta * (spec.flap_lower_rate if wanted > flaps else spec.flap_raise_rate))
	gear = move_toward(gear, 1.0 if gear_down else 0.0, spec.gear_rate * delta)
	if gear > AircraftSpec.GEAR_CATCHES and indicated_speed() > spec.gear_speed:
		gear_lost = true
		gear_down = false
		gear = 0.0


func _fill_chute(delta: float) -> void:
	if chute != Chute.OUT:
		return
	chute_fill = move_toward(chute_fill, 1.0, delta / spec.chute_open_time)
	if indicated_speed() > spec.chute_speed:
		_lose_chute()


func _lose_chute() -> void:
	chute = Chute.GONE
	chute_fill = 0.0


func _update_air_angles() -> void:
	if velocity.length() < 1.0: # no air flow to speak of, so no direction it comes from
		alpha = 0.0
		beta = 0.0
		stall = 0.0
		return
	var local := velocity * basis
	alpha = atan2(-local.y, -local.z)
	beta = asin(clampf(local.x / maxf(local.length(), 0.1), -1.0, 1.0))
	stall = _stall_at(alpha)


func _stall_at(angle: float) -> float:
	var stall_start := deg_to_rad(spec.stall_alpha)
	return smoothstep(stall_start, stall_start + deg_to_rad(spec.stall_width), absf(angle))


## push is the roll (x) and yaw (y) in rad/s^2 that uneven wings and loads cause.
func _rotate(delta: float, stick: Vector3, push: Vector2) -> void:
	stick *= controls
	var control := control_ratio()
	var pressure := pressure_ratio()
	var damping := damping_ratio()
	var turn := Vector3(
			control * spec.elevator * stick.x - pressure * spec.pitch_stability * steadiness.x * sin(alpha),
			control * spec.rudder * stick.y + pressure * spec.yaw_stability * steadiness.y * sin(beta) + push.y,
			roll_control_ratio() * spec.aileron * stick.z * (1.0 - 0.7 * stall) - pressure * SLIP_ROLL * beta + push.x)
	# Wing sections lose their damping as they stall. A wing in one piece has to be told.
	var roll_damping := spec.roll_damping * (1.0 - 0.8 * stall if spec.wing_sections.is_empty() else 1.0)
	turn -= damping * rates * Vector3(spec.pitch_damping, spec.yaw_damping, roll_damping)
	# In a stall the wing on the inside of any yaw drops, which is how a spin starts.
	turn.z += stall * damping * 4.0 * rates.y
	rates += turn * delta
	if on_wheels():
		_steer_on_wheels(delta, stick.y)
	var angle := rates.length() * delta
	if angle > 0.0:
		basis = (basis * Basis(Vector3(rates.x, -rates.y, -rates.z).normalized(), angle)).orthonormalized()
