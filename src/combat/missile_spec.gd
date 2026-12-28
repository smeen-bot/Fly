class_name MissileSpec
extends Resource
## Every number that makes one heat-seeking missile different from another. The defaults are the AIM-9M.
## Values are War Thunder's own (us_aim9m_sidewinder and su_r_73, read from the community datamine on 2026-12-23),
## except where a comment says estimate. SI units, angles in degrees.

@export var title := "AIM-9M"

@export_group("Seeker")
## Seconds the seeker cools before it can see, and the longest it then stays on.
@export var warm_up: float = 1.0
@export var work_time: float = 20.0
## Full width of the cone the seeker sees.
@export var field_of_view: float = 3.6
## Full width it narrows to once locked, which leaves flares outside. 0 = it does not narrow.
@export var gate_width: float = 0.0
## Furthest off the nose a lock holds on the rail, and off the missile's own nose in flight.
@export var rail_gimbal: float = 40.0
@export var gimbal: float = 45.0
## Degrees per second the seeker can turn to follow.
@export var track_rate: float = 22.0
## Metres it locks a jet from dead astern at full dry thrust, from the front, and a burning flare.
@export var rear_range: float = 11000.0
@export var front_range: float = 3000.0
@export var flare_range: float = 11000.0
## Blind this close to the sun.
@export var sun_angle: float = 10.0
## Shuts its eye when a flare is this strong compared with the target, and coasts on. 0 = flares are not noticed.
@export var flare_reject: float = 0.1
## Seconds it coasts without seeing the target before the lock is lost.
@export var coast_time: float = 3.0

@export_group("Flight")
@export var mass: float = 84.46
@export var burnt_mass: float = 57.06
@export var thrust: float = 10800.0
@export var burn_time: float = 5.3
@export var caliber: float = 0.127
## Half of War Thunder's CxK: with that, tail chases reach the ranges in War Thunder's own launch table.
@export var drag: float = 1.7
@export var max_mach: float = 2.5
@export var max_g: float = 30.0
## Indicated speed in m/s at which it can pull max_g. Reading baseIndSpeed this way is an estimate.
@export var full_g_speed: float = 500.0
## Angle its fins can hold it at, in degrees: what a hard turn costs in speed.
@export var max_alpha: float = 14.3
## How many times faster than the line of sight it turns: proportional navigation.
@export var navigation: float = 4.0
## Seconds after launch before it steers, and before the proximity fuse is live.
@export var guidance_delay: float = 0.4
@export var fuse_delay: float = 1.8
@export var life: float = 60.0

@export_group("Warhead")
## Metres from the target's skin that set off the fuse.
@export var fuse_radius: float = 5.0
## Damage touching the target and at fuse_radius. Estimates; an aircraft has 100 health.
@export var max_damage: float = 160.0
@export var min_damage: float = 40.0


## How strongly heat is seen: 1 at the edge of lock range (reach), growing with the square nearer in.
func strength(reach: float, gap: float) -> float:
	return (reach / maxf(gap, 1.0)) ** 2


## Drag area in square metres.
func drag_area() -> float:
	return drag * PI * 0.25 * caliber * caliber
