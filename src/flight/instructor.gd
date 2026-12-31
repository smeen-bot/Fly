class_name Instructor
## The autopilot behind mouse aim: turns "point the nose there" into stick and rudder.
## Banks to put the lift where the turn needs it, pulls within the aircraft's g and stall limits,
## and uses rudder for small corrections. Computer pilots fly through it too.

## Nose rate asked for per radian of aim error.
const PITCH_GAIN := 2.5
const ROLL_GAIN := 5.0
## How hard rate errors are corrected, per second.
const RATE_GAIN := 4.0
## How fast the angle of attack may close on its limit, per second.
const LIMIT_GAIN := 4.0
## Yaw rate per radian of sideslip.
const SLIP_GAIN := 2.0
## Seconds ahead the roll looks.
const ROLL_OUT_LEAD := 0.2
## Nose rate asked of the rudder per radian of aim error.
const RUDDER_GAIN := 2.5
## Replaces PITCH_GAIN and RUDDER_GAIN for the nose when flying smooth. Lower trails the aim more.
const SMOOTH_GAIN := 1.6
## With smooth, aim errors in radians: below the first only the rudder turns, past the second the bank is full.
const BANK_START := deg_to_rad(15.0)
const BANK_FULL := deg_to_rad(45.0)
## Pull towards wings level in m/s^2. A larger aim error outweighs it and the aircraft banks.
const LEVEL_PULL := FlightModel.GRAVITY
## Nose wheel, as a share of full, per radian of aim error on the ground.
const TAXI_GAIN := 3.0


## Stick for this moment (x nose up, y nose right, z roll right) to bring the nose to the unit vector aim.
## smooth is for the player: the nose trails the aim, small aim errors are left to the rudder and wider ones bank
## gradually. It tracks a turning target less tightly.
## coordinated leaves the aim out of the rudder, which then only keeps sideslip away: for when a key does the pulling.
static func steer(model: FlightModel, aim: Vector3, smooth := false, coordinated := false) -> Vector3:
	var spec := model.spec
	var speed := maxf(model.velocity.length(), 30.0)
	var control := maxf(model.control_ratio(), 0.02)
	var damping := model.damping_ratio()
	var forward := -model.basis.z
	var local := aim * model.basis
	var error := forward.angle_to(aim)
	var large := smoothstep(0.1, 0.35, error)

	# Roll: point the lift at the target, or level out when nearly on it.
	# Judged from where the nose will be shortly, so the wings start levelling before it arrives.
	var spin := model.basis * Vector3(model.rates.x, -model.skid, 0.0) * ROLL_OUT_LEAD
	# Sideslip is left out: a nose the rudder pushed aside swings back without banking.
	var nose := (forward + spin.cross(forward)).normalized().rotated(model.basis.y, -model.beta)
	var off := nose.angle_to(aim)
	var want := (aim - nose * aim.dot(nose)).normalized() * minf(off, 1.0) * speed * PITCH_GAIN
	if smooth:
		want *= smoothstep(BANK_START, BANK_FULL, off)
	if want.y < 0.0:
		want.y *= 0.35 # push gently down instead of rolling inverted
	want = (want + Vector3.UP * LEVEL_PULL) * model.basis
	var roll_error := atan2(want.x, want.y)
	var roll_rate := roll_error * ROLL_GAIN * minf(Vector2(want.x, want.y).length() / 8.0, 1.0)
	var roll := (roll_rate * spec.roll_damping * damping + RATE_GAIN * (roll_rate - model.rates.z)
			+ model.pressure_ratio() * FlightModel.SLIP_ROLL * model.beta) \
			/ (maxf(model.roll_control_ratio(), 0.02) * spec.aileron)

	# Pitch: turn the nose at a rate that shrinks with the error.
	var pitch_rate := atan2(local.y, -local.z) * (SMOOTH_GAIN if smooth else PITCH_GAIN)
	# Far off the aim, wait for the roll before pulling or pushing.
	pitch_rate *= lerpf(1.0, maxf(cos(roll_error), 0.0), large)
	var pitch := pull(model, pitch_rate)

	# Rudder: roll around the flight path instead of the nose, so no sideslip builds up in a turn.
	# A small aim error is all the rudder's: it holds the nose there against the sideslip.
	var small := 0.0 if coordinated else 1.0 - (smoothstep(BANK_START, BANK_FULL, error) if smooth else large)
	var side_pull := -FlightModel.GRAVITY * model.basis.x.y / speed
	var yaw_rate := model.rates.z * tan(clampf(model.alpha, -0.5, 0.5)) + side_pull + SLIP_GAIN * model.beta * (1.0 - small) \
			+ atan2(local.x, -local.z) * (SMOOTH_GAIN if smooth else RUDDER_GAIN) * small
	var yaw := (yaw_rate * spec.yaw_damping * damping + RATE_GAIN * (yaw_rate - model.rates.y)
			- model.pressure_ratio() * spec.yaw_stability * sin(model.beta) * small) / (control * spec.rudder)
	return Vector3(pitch, yaw, roll).clampf(-1.0, 1.0)


## Stick for rolling on the wheels: steers the nose to the aim, and lifts it off once the tail has the power to.
static func taxi(model: FlightModel, aim: Vector3) -> Vector3:
	var local := aim * model.basis
	return Vector3(
			pull(model, atan2(local.y, -local.z) * SMOOTH_GAIN),
			clampf(atan2(local.x, -local.z) * TAXI_GAIN, -1.0, 1.0),
			0.0)


## Elevator for a nose rate in radians per second, held within the aircraft's g and angle of attack limits.
## This is the F-16's flight computer: the keyboard goes through it too.
static func pull(model: FlightModel, pitch_rate: float) -> float:
	var spec := model.spec
	var speed := maxf(model.velocity.length(), 30.0)
	var pressure := maxf(model.pressure_ratio(), 0.02)
	var g_per_radian := pressure * 0.5 * FlightModel.SEA_LEVEL_DENSITY * AircraftSpec.REFERENCE_SPEED ** 2 \
			* spec.wing_area * spec.lift_slope / (model.mass() * FlightModel.GRAVITY)
	var zero_lift := model.zero_lift()
	var limit := deg_to_rad(spec.max_alpha)
	var max_g := spec.max_g * minf(spec.mass / model.mass(), 1.0)
	var highest := minf(max_g / g_per_radian + zero_lift, limit)
	var lowest := maxf(spec.min_g / g_per_radian + zero_lift, -limit)
	# At this rate the angle of attack stays as it is; faster raises it towards the limit.
	# Rolling turns sideslip into angle of attack, which the last term makes up for.
	var steady := (model.g_load - model.basis.y.y) * FlightModel.GRAVITY / speed + model.rates.z * tan(model.beta)
	var rate := clampf(pitch_rate, steady + (lowest - model.alpha) * LIMIT_GAIN, steady + (highest - model.alpha) * LIMIT_GAIN)
	return clampf((pressure * spec.pitch_stability * sin(model.alpha) + model.damping_ratio() * spec.pitch_damping * rate
			+ RATE_GAIN * (rate - model.rates.x)) / (maxf(model.control_ratio(), 0.02) * spec.elevator), -1.0, 1.0)
