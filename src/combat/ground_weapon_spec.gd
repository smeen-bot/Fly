class_name GroundWeaponSpec
extends MissileSpec
## Every number that makes one air-to-ground weapon different from another. The heat seeker's figures are not used.
## fuse_radius is how far the blast reaches: max_damage at the point of impact, min_damage at that distance.

@export_group("Ground attack")
## True if it homes on a vehicle or building the pod has locked, false if it flies to the point the pod looks at.
@export var needs_lock: bool = false
## Newtons, and for how many seconds, that a first stage pushes before the motor proper.
@export var boost_thrust: float = 0.0
@export var boost_time: float = 0.0
## Furthest off the nose, in degrees, that it can be aimed at launch.
@export var launch_angle: float = 15.0
## The launch range in metres: this much, plus the glide for every metre of height and of speed turned into height.
@export var level_reach: float = 0.0
@export var glide: float = 5.0
@export var max_reach: float = 20000.0
## Nothing steers it: it falls or flies to where the HUD's impact mark is.
@export var unguided := false
## It follows the spot of the jet's laser. One that needs the laser falls freely without it; another goes on to the last point it had.
@export var laser := false
@export var needs_laser := false
## Seconds between launches while the button is held. 0 = one for each press.
@export var ripple := 0.0
## Drag coefficient once its brakes have opened, 0.3 s after release. 0 = it has none.
@export var brake_drag := 0.0
## How many blasts it scatters, and this many metres from where it was going.
@export var bomblets := 1
@export var spread := 0.0
## What it looks like, and the wings that swing out in flight, if it has any.
@export var model: Mesh
@export var wings: Mesh
## What the explosion looks like.
@export var explosion: PackedScene


## Metres it flies when launched at a speed in m/s, this far above the target.
func reach(height: float, speed: float) -> float:
	return clampf(level_reach + glide * (height + speed * speed / (2.0 * FlightModel.GRAVITY)), 0.0, max_reach)
