class_name RadarMissileSpec
extends MissileSpec
## Every number that makes one active radar missile different from another. The heat seeker's figures are not used, but for
## gimbal. War Thunder's own (us_aim_120a and su_r_77, read from the community datamine on 2026-12-25),
## except where a comment says estimate.

@export_group("Radar")
## Metres from the target at which its own radar comes on, and from which that sees an aircraft of seeker_area square metres.
@export var seeker_reach: float = 16000.0
@export var seeker_area: float = 2.0
## Its radar loses targets that come or go slower than this against the ground, in m/s: the notch. Estimate: wider than
## the 20 of the jets' radars, because its beam is wider. Less makes it harder to escape.
@export var seeker_notch: float = 30.0
## Degrees to each side of where it expects the target that its radar's beam shows it.
@export var seeker_beam: float = 15.0
## Newtons, and for how many seconds, that a first stage pushes before the motor proper.
@export var boost_thrust: float = 0.0
@export var boost_time: float = 0.0
## Climbs this steeply after launch, until the target is loft_end degrees below it or moves across its view faster than loft_turn, in degrees per second.
@export var loft: float = 22.0
@export var loft_end: float = 3.5
@export var loft_turn: float = 0.95
## How far it flies, shown on the HUD: x the height in metres, y behind a target that flies away, z towards one that comes.
## Measured in this game with tests/unit/combat/radar_missile_test.gd, both jets at Mach 0.9.
@export var launch_zone: PackedVector3Array = []


## Metres from which it reaches a target. coming is 1 for one that flies straight here, -1 straight away.
func reach(height: float, coming: float) -> float:
	var low := launch_zone[0]
	for high in launch_zone:
		if height <= high.x:
			var between := low.lerp(high, clampf(inverse_lerp(low.x, high.x, height), 0.0, 1.0)) if high != low else low
			return lerpf(between.y, between.z, coming * 0.5 + 0.5)
		low = high
	return lerpf(low.y, low.z, coming * 0.5 + 0.5)
