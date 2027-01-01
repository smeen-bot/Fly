class_name AircraftSpec
extends Resource
## Every number that makes one aircraft fly and fight differently from another.
## The defaults are the F-16AM; make a .tres from this script for another type.
## Its mass, lift, drag, thrust, g limit and roll rate are fitted to War Thunder's Norwegian F-16AM, from flights
## recorded on 2026-12-22 with tools/flight_recorder.
## SI units. Angles in degrees. Control and stability figures are angular accelerations (rad/s^2)
## at REFERENCE_SPEED at sea level; damping figures are per second at the same condition.

## Speed in m/s (720 km/h) the control, stability and damping figures are given at.
const REFERENCE_SPEED := 200.0
## How far out the gear has to be for the air to tear it off. Estimate: leaves 2.5 s to change your mind.
const GEAR_CATCHES := 0.5

@export_group("Airframe")
@export var mass: float = 9750.0
@export var wing_area: float = 27.87
## Lift coefficient gained per radian of angle of attack.
@export var lift_slope: float = 3.8
@export var zero_lift_alpha: float = -1.8
## The wing starts to stall at this angle of attack and is fully stalled STALL_WIDTH later.
@export var stall_alpha: float = 29.0
@export var stall_width: float = 10.0
## Drag with no lift, and the extra drag per lift coefficient squared (energy lost in turns).
@export var parasite_drag: float = 0.0188
@export var induced_drag: float = 0.16
## Extra drag that builds up over DRAG_RISE_WIDTH of Mach number: the sound barrier.
@export var drag_rise_mach: float = 0.87
@export var drag_rise: float = 0.031
@export var side_slope: float = 0.8

@export_group("Flaps and gear")
## From War Thunder's data file for the Norwegian F-16AM, except where marked as an estimate.
## Lift coefficient the landing flaps add, and their drag.
@export var flap_lift: float = 0.25
@export var flap_drag: float = 0.026
## How far take-off flaps go, as a share of landing flaps. On this jet they are nearly the same.
@export var takeoff_flaps: float = 0.99
## Indicated airspeed in m/s from which air pressure pushes the flaps back up, and at which they are fully up.
@export var flap_speed: float = 445.0 / 3.6
@export var flaps_up_speed: float = 685.0 / 3.6
## Share of the full travel per second.
@export var flap_lower_rate: float = 0.12
@export var flap_raise_rate: float = 0.25
@export var gear_rate: float = 0.2
@export var gear_drag: float = 0.015
## Indicated airspeed in m/s above which the gear is torn off, once it is more than GEAR_CATCHES out.
@export var gear_speed: float = 482.0 / 3.6

@export_group("Wheels")
## Lowest point of the main wheels with the gear down, measured on the model, and how many degrees up the nose points when parked:
## none on photos of the real jet.
@export var main_wheels := Vector3(0.0, -1.8, 1.16)
@export var parked_pitch: float = 0.0
## All the rest here are estimates. Metres the legs sink under the parked weight, and how fast they stop bouncing, per second.
@export var leg_travel: float = 0.15
@export var leg_damping: float = 12.0
## Hardest landing the gear survives, sinking in m/s.
@export var max_sink: float = 6.0
## Grip as a share of the weight on the wheels: rolling freely, braking, and sideways.
@export var rolling_friction: float = 0.035
@export var brake_grip: float = 0.4
@export var side_grip: float = 0.5
## Degrees the nose wheel turns, and metres from it to the main wheels. The second is the published figure.
@export var steering_angle: float = 30.0
@export var wheelbase: float = 4.0
## How strongly the nose falls when the wheels carry the full weight, in rad/s^2. The tail lifts it from about 200 km/h.
@export var nose_weight: float = 0.35
## Seconds stopped at the base, on the wheels or the belly, until the aircraft is rearmed and repaired.
@export var rearm_time: float = 20.0

@export_group("Ground contact")
## Outermost points of the airframe by the damage part they belong to, measured on the model: the centre and the right side, which
## is mirrored. "Engine" is the nozzle. Empty = it crashes as soon as its middle is within a metre of the ground.
@export var contacts: Dictionary[String, PackedVector3Array] = {}
## Kilogram square metres against pitching. Estimate, near published F-16 simulation models.
@export var pitch_inertia: float = 75700.0
## Metres the legs can give before they hit their stop, and metres between the main wheels. The second is the published figure.
@export var leg_stop: float = 0.2
@export var wheel_track: float = 2.36
## Everything below is an estimate. Friction of metal sliding on pavement and on grass, and of wheels rolling on grass.
@export var belly_friction: float = 0.35
@export var grass_friction: float = 0.5
@export var grass_rolling: float = 0.25
## Faster than this in m/s, the gear breaks off on grass.
@export var grass_speed: float = 30.0 / 3.6
## Sinking into the ground faster than this in m/s without wheels destroys the aircraft.
@export var max_belly_sink: float = 6.0
## What hangs under the wings comes off when it hits the ground faster than this in m/s.
@export var store_hold: float = 2.5

@export_group("Drag chute")
## Square metres of drag with the canopy full, or 0 for an aircraft without a chute.
@export var chute_drag_area: float = 0.0
## Seconds it takes to fill, and the indicated airspeed in m/s above which it tears off. Estimates.
@export var chute_open_time: float = 1.0
@export var chute_speed: float = 340.0 / 3.6

@export_group("Air brakes")
## Drag coefficient with the panels fully open, or 0 for an aircraft without air brakes.
@export var air_brake_drag: float = 0.0
## Share of the full travel per second.
@export var air_brake_rate: float = 0.5

@export_group("Engine")
## Newtons at sea level, standing still: idling, at full throttle without the afterburner, and with it.
@export var idle_thrust: float = 2900.0
@export var dry_thrust: float = 59400.0
@export var afterburner_thrust: float = 95500.0
## Share of thrust gained per Mach number squared, from air rammed into the intake.
@export var dry_ram: float = 0.11
@export var afterburner_ram: float = 0.55
## Seconds the engine takes to make most of a change in thrust.
@export var spool_time: float = 1.2

@export_group("Fuel")
## Kilograms on board at the start, which mass above already includes. 0 = this aircraft never runs dry.
@export var start_fuel: float = 0.0
## Kilograms burnt a second at sea level: idling, at full dry thrust and with the afterburner.
@export var idle_burn: float = 0.0
@export var dry_burn: float = 0.0
@export var afterburner_burn: float = 0.0

@export_group("Controls")
@export var elevator: float = 5.0
@export var rudder: float = 2.5
@export var aileron: float = 14.0
## Speed in m/s at which air pressure has halved what the pilot can move the controls.
@export var stiff_speed: float = 400.0
## The same for rolling. Fitted to War Thunder's rolls at 850 to 1130 km/h indicated, recorded on 2026-12-30.
@export var roll_stiff_speed: float = 333.0
@export var pitch_stability: float = 6.0
@export var yaw_stability: float = 6.0
@export var pitch_damping: float = 3.0
@export var yaw_damping: float = 2.0
@export var roll_damping: float = 3.5

@export_group("Wing sections")
## One wing cut into sections, root to tip: x metres from the middle of the aircraft, y share of the whole wing area.
## Each has its own angle of attack, stall and damage. Empty = the wing is one piece.
@export var wing_sections: PackedVector2Array = []
## Moments of inertia in kg m^2. Only used with wing sections.
@export var roll_inertia: float = 17000.0
@export var yaw_inertia: float = 72000.0
## Drag coefficient a section gains as its lift is shot away. Estimate.
@export var torn_drag: float = 0.06

@export_group("Instructor limits")
## At the mass above. Heavier, it pulls less, so that the wing carries no more: War Thunder's does the same.
@export var max_g: float = 11.5
@export var min_g: float = -3.0
## Kept below stall_alpha. Running out of speed in a climb can still stall the aircraft.
@export var max_alpha: float = 25.0

@export_group("Combat")
@export var max_health: float = 100.0
## Its parts and how they break, or null for an aircraft with nothing but max_health.
@export var damage: DamageSpec
## A round this close in metres to the aircraft's centre counts as a hit.
## With damage parts, rounds must touch a part, and this only sets off missiles.
## shortcut: one sphere, so rounds through a bomber's wingtips miss. Give it several when that bothers anyone.
@export var hit_radius: float = 4.5
@export var rounds_per_second: float = 100.0
@export var muzzle_speed: float = 1030.0
@export var round_damage: float = 3.0
## Gun spread: 80% of rounds land within this many milliradians of the aim. The M61's is 4 (8 across).
@export var dispersion: float = 4.0
@export var flares: int = 90
@export var chaff: int = 60
## Its radar, or null without one, and how big it looks to another's in square metres. The areas are estimates.
@export var radar: RadarSpec
@export var radar_area: float = 3.0
