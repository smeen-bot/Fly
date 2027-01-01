class_name DamageSpec
extends Resource
## How an aircraft comes apart: its parts and what happens to them when hit. DamageModel plays it out and knows the
## parts by title. Hit points, chances, wing strength, top speed and the fire's speeds are War Thunder's for the
## Norwegian F-16AM (f_16a_block_20_mlu, read from the community datamine on 2026-12-24). Everything marked as an
## estimate, and where each part sits, is ours. SI units.
## Chances are steps: x is the damage from which chance y applies.

@export var parts: Array[PartSpec]

@export_group("Hits")
## Hit points a round or warhead takes for each point of its damage. Estimate, tuned to how long the jet used to last.
@export var harm: float = 10.0
## Share of its force a round loses in each part it passes through. Estimate.
@export var absorbed: float = 0.25
## Fragments a warhead throws all round, metres they fly, and how many times its damage they hold together. Estimates.
@export var fragments: int = 80
@export var fragment_reach: float = 14.0
@export var fragment_harm: float = 1.75

@export_group("Wings")
## Newtons of lift both wings hold, up and down.
@export var wing_strength: float = 1480000.0
@export var wing_strength_down: float = 740000.0
## Share of that strength left with the spar shot through, and the chance that it breaks at once.
@export var cut_spar_strength: float = 0.2
@export var spar_break: float = 0.6
## Share of its lift a section keeps with its skin shot to pieces. Estimate.
@export var torn_lift: float = 0.4
## Indicated speed in m/s that starts to tear the wings off, and hit points a second the spars then lose. Second is an estimate.
@export var top_speed: float = 1555.0 / 3.6
@export var top_speed_harm: float = 10.0

@export_group("Fuel and fire")
@export var tank_leak: PackedVector2Array = [Vector2(0, 0.3), Vector2(3, 0.5), Vector2(20, 0.7), Vector2(80, 0.9)]
@export var tank_fire: PackedVector2Array = [Vector2(0, 0.0001), Vector2(3, 0.001), Vector2(20, 0.05)]
@export var engine_fire: PackedVector2Array = [Vector2(0, 0.001), Vector2(30, 0.005), Vector2(60, 0.25), Vector2(100, 0.5)]
## Chance that a tank or the engine catches fire when it is shot to pieces.
@export var last_hit_fire: float = 0.7
## Kilograms a second a holed tank loses, and seconds in which its lining closes most of the hole. Estimates.
@export var leak_rate: float = 6.0
@export var seal_time: float = 12.0
## A burning tank blows up when it gives way with this many kilograms in it. Estimate.
@export var explosive_fuel: float = 30.0
## Hit points a second a fire takes from the part it burns in and from the parts beside it. Estimates.
@export var fire_harm: float = 5.0
@export var fire_spread: float = 1.0
## Seconds before a fire can go out. The chance a second then grows between these indicated speeds in m/s.
@export var fire_time: float = 5.0
@export var blow_out_speed := Vector2(578.0 / 3.6, 622.0 / 3.6)
@export var blow_out_chance := Vector2(0.01, 0.1)

@export_group("Engine")
## Chance that a hit on the engine opens the oil lines.
@export var oil_leak: float = 0.8
## Seconds a leak takes to empty the oil, and the engine then lasts. Estimates.
@export var oil_time: float = 90.0
@export var dry_time: float = 20.0
## Share of its power left just before it dies. Estimate.
@export var worn_engine: float = 0.4

@export_group("Ground")
## Hit points a part loses for each (m/s) squared it hits the ground with, and a second when it carries the whole weight at 50 m/s.
## All estimates.
@export var strike_harm: float = 1.1
@export var scrape_harm: float = 3.0
## Slower blows than this in m/s do nothing.
@export var soft_strike: float = 0.5
## Share of what the nozzle and the belly suffer that the engine takes too, and the hit points it gathers before something may leak or burn.
@export var nozzle_engine: float = 0.5
@export var belly_engine: float = 0.25
@export var engine_jolt: float = 5.0
