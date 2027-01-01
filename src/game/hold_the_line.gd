class_name HoldTheLine
extends Node
## The ground attack mission: the enemy has landed on the beaches of Jæren to take Sola from the south. Big columns of tanks,
## IFVs and anti-air vehicles drive up the coast road towards a few dug-in Nordic vehicles, with MiGs above the later ones, and the player starts on the runway. Won when every enemy vehicle is destroyed,
## lost when every friendly one is or the player goes down. Does nothing until begin().
## Every figure is an estimate.

## The result has been on screen long enough. Comes END_DELAY after it was decided.
signal ended(won: bool)

const TANK := preload("res://src/combat/targets/tank.tscn")
## Every other IFV in a wave is a BTR-82A.
const IFVS: Array[PackedScene] = [preload("res://src/combat/targets/ifv.tscn"), preload("res://src/combat/targets/btr82a.tscn")]
## A wave's anti-air vehicles, in this order.
const ANTI_AIR: Array[PackedScene] = [preload("res://src/combat/targets/tunguska.tscn"), preload("res://src/combat/targets/tor.tscn"),
		preload("res://src/combat/targets/pantsir.tscn")]
const LEOPARD := preload("res://src/combat/targets/leopard2a4no.tscn")
const CV9030N := preload("res://src/combat/targets/cv9030n.tscn")
## The friendly line from north to south. Most of it is Norwegian, with a Swedish tank and IFV and a Finnish IFV.
const LINE: Array[PackedScene] = [CV9030N, LEOPARD, preload("res://src/combat/targets/cv9040.tscn"), preload("res://src/combat/targets/strv122.tscn"),
		CV9030N, LEOPARD, preload("res://src/combat/targets/bmp2md.tscn"), CV9030N]
const NASAMS := preload("res://src/combat/targets/nasams.tscn")
## Where the NASAMS stands at the airbase, between the runway and the taxiway: x and z as the airbase measures them.
const NASAMS_PLACE := Vector2(-80.0, 1250.0)
const FIGHTER := preload("res://src/aircraft/mig29.tscn")
## Seconds to watch the last explosion before the result.
const END_DELAY := 5.0
## Metres along the route at which the first two vehicles of a wave start, so that the last ones are on the road too.
const HEAD_START := 325.0

enum Outcome { NONE, WON, LOST }

## How many of each come in each wave. The four lists are equally long.
@export var tanks: Array[int] = [4, 4, 4]
@export var ifvs: Array[int] = [6, 8, 10]
@export var anti_air: Array[int] = [2, 3, 4]
@export var migs: Array[int] = [0, 1, 1]
## Seconds from one wave to the next.
@export var wave_gap := 300.0
@export_group("Vehicles")
## m/s along the road.
@export var drive_speed := 6.0
## Metres before the line at which the first two vehicles stop, and between one row of two and the next.
@export var stop_short := 600.0
@export var spacing := 35.0
## Metres between the two files of a column.
@export var file_gap := 40.0
## Metres between the lanes of two waves, so that one does not drive through the wrecks of the last.
@export var lane := 13.0
## Metres between friendly vehicles, side by side.
@export var friendly_spacing := 35.0
## How far they shoot, how many seconds apart, and what a shot does. The friendly line cannot hold on its own.
@export var gun_range := 1000.0
@export var reload := 10.0
@export var tank_damage := 3.0
@export var ifv_damage := 1.5
@export var friendly_damage := 1.0
@export_group("Radio")
## Warns of a wave's anti-air vehicles once the player is this close to one, in metres.
@export var spotted_range := 7000.0
@export_group("Fighters")
## How far out over the sea, west of the start of the route, they start, in metres, and their height and speed in m/s.
@export var mig_distance := 12000.0
@export var mig_height := 2500.0
@export var mig_speed := 240.0

var hostiles: Array[GroundTarget] = []
var friendlies: Array[GroundTarget] = []
var fighters: Array[Aircraft] = []
var outcome := Outcome.NONE
## Waves sent so far.
var wave := 0
var radio := Radio.new()

var _sortie: Dogfight
var _reason := ""
var _time := 0.0
var _since_outcome := 0.0
## The vehicles of each wave sent, and the calls that are made once for a wave and were.
var _columns: Array[Array] = []
var _called := {}


func _ready() -> void:
	set_physics_process(false)


## Digs in the friendly line, sends the first wave and starts watching for the result.
func begin(sortie: Dogfight) -> void:
	_sortie = sortie
	for i in LINE.size():
		var facing := CoastRoad.ROUTE[-1].direction_to(CoastRoad.ROUTE[-2])
		var place := CoastRoad.ROUTE[-1] + facing.orthogonal() * (i - (LINE.size() - 1) * 0.5) * friendly_spacing
		var friend := _add_vehicle(LINE[i], 0, place, facing)
		friend.fight(hostiles, gun_range, friendly_damage, reload, float(i) / LINE.size())
		friend.destroyed.connect(_on_friend_lost)
		friendlies.append(friend)
	var stand := Airbase.frame() * Vector3(NASAMS_PLACE.x, 0.0, NASAMS_PLACE.y)
	_add_vehicle(NASAMS, 0, Vector2(stand.x, stand.z), Vector2.LEFT)
	_send_wave()
	set_physics_process(true)


## What the player reads before taking off.
func briefing() -> String:
	return ("The enemy has landed on the beaches of Jæren to take Sola. T-80s, IFVs and anti-air vehicles drive north on the coast road in %d waves, %d minutes apart: " \
			+ "%d vehicles in all. %d Norwegian, Swedish and Finnish vehicles hold the road 7 km south of the base, and cannot hold it alone. " \
			+ "MiG-29s come from the sea with later waves. Flares do not stop their R-77s: turn until the missile is at 90° and hold it there. A NASAMS II guards the airfield.\n\n" \
			+ "Red triangles are anti-air. The Tunguska's guns reach 1.5 km. The Tor fires heat-seekers to 4.5 km, at anything below 3000 m: " \
			+ "use flares (X), or stay higher. The Pantsir does both.\n\n" \
			+ "Save the AGM-65Ds and GBU-62s for the tanks and the anti-air, and strafe the IFVs. Your gun does nothing to a T-80. " \
			+ "Land and stop on the runway for more weapons. Our vehicles have green circles, and your bombs hurt them too.") \
			% [tanks.size(), roundi(wave_gap / 60.0), hostiles_expected(), LINE.size()]


## What happened, for the end screen.
func report() -> String:
	var seconds := int(_time)
	return "%s\n\nEnemy vehicles destroyed  %d of %d\nOur vehicles left  %d of %d\nMiGs down  %d of %d\nTime  %d:%02d" % [_reason,
			hostiles.size() - hostiles_left(), hostiles_expected(), friendlies_left(), friendlies.size(),
			fighters.size() - fighters_left(), fighters.size(), seconds / 60, seconds % 60]


## Enemy vehicles in all the waves together.
func hostiles_expected() -> int:
	return _sum(tanks) + _sum(ifvs) + _sum(anti_air)


## Enemy vehicles on the road now.
func hostiles_left() -> int:
	return hostiles.filter(_standing).size()


## Enemy anti-air vehicles on the road now.
func anti_air_left() -> int:
	return hostiles.filter(func(vehicle: GroundTarget) -> bool: return vehicle.alive and vehicle.anti_air() != null).size()


func friendlies_left() -> int:
	return friendlies.filter(_standing).size()


func fighters_left() -> int:
	return fighters.filter(func(fighter: Aircraft) -> bool: return fighter.alive).size()


## Seconds until the next wave, or 0 when all have been sent.
func next_wave_in() -> float:
	return maxf(wave * wave_gap - _time, 0.0) if wave < tanks.size() else 0.0


## Metres from the friendly line to the nearest enemy vehicle, or INF when there is none.
func closest() -> float:
	var nearest := INF
	for hostile in hostiles.filter(_standing):
		nearest = minf(nearest, Vector2(hostile.position.x, hostile.position.z).distance_to(CoastRoad.ROUTE[-1]))
	return nearest


func _physics_process(delta: float) -> void:
	radio.step(delta)
	if outcome == Outcome.NONE:
		_time += delta
		if wave < tanks.size() and next_wave_in() == 0.0:
			_send_wave()
		_report_waves()
		_judge()
		return
	_since_outcome += delta
	if _since_outcome > END_DELAY:
		set_physics_process(false)
		ended.emit(outcome == Outcome.WON)


func _judge() -> void:
	if wave == tanks.size() and hostiles_left() == 0:
		_decide(Outcome.WON, "Every enemy vehicle is destroyed. The line held.")
	elif friendlies_left() == 0:
		_decide(Outcome.LOST, "All our vehicles are lost. The road to Sola is open.")
	elif not _sortie.player.alive:
		_decide(Outcome.LOST, "You went down.")
	elif _sortie.player.is_stranded:
		_decide(Outcome.LOST, "You survived, but the jet cannot fly again.")


func _decide(result: Outcome, reason: String) -> void:
	outcome = result
	_reason = reason


## A column of two files along the road, in lanes of their own, tanks first, and the fighters above it.
func _send_wave() -> void:
	var column: Array[PackedScene] = []
	for i in tanks[wave]:
		column.append(TANK)
	for i in ifvs[wave]:
		column.append(IFVS[i % IFVS.size()])
	for i in anti_air[wave]: # spread out behind the tanks
		column.insert(tanks[wave] + (i + 1) * ifvs[wave] / (anti_air[wave] + 1) + i, ANTI_AIR[i % ANTI_AIR.size()])
	var vehicles: Array[GroundTarget] = []
	for i in column.size():
		var behind := i / 2 * spacing
		var stops := CoastRoad.lane(HEAD_START - behind, CoastRoad.length() - stop_short - behind, (i % 2 - 0.5) * file_gap + (wave - 1) * lane)
		var hostile := _add_vehicle(column[i], 1, stops[0], stops[0].direction_to(stops[1]))
		hostile.drive(stops, drive_speed)
		if hostile.anti_air() == null:
			hostile.fight(friendlies, gun_range, tank_damage if column[i] == TANK else ifv_damage, reload, float(i) / column.size())
		else:
			hostile.anti_air().launched.connect(_on_missile_launched)
		hostiles.append(hostile)
		vehicles.append(hostile)
	_columns.append(vehicles)
	radio.say("Viking, wave %d on the coast road: %d T-80s, %d IFVs, %d anti-air." % [wave + 1, tanks[wave], ifvs[wave], anti_air[wave]], Radio.IMPORTANT)
	for i in migs[wave]:
		var place := Vector3(CoastRoad.ROUTE[0].x - mig_distance, mig_height, CoastRoad.ROUTE[0].y + i * 400.0)
		var fighter := _sortie.spawn(FIGHTER, 1, Transform3D(Basis.looking_at(Vector3.RIGHT), place), mig_speed)
		fighter.pilot = AiPilot.new(fighter, _sortie.player)
		fighters.append(fighter)
		_sortie.enemies.append(fighter)
	wave += 1


## What the line tells the player once about each wave.
func _report_waves() -> void:
	var line := CoastRoad.ROUTE[-1]
	for i in _columns.size():
		var left := _columns[i].filter(_standing)
		if left.is_empty():
			_call_once("destroyed %d" % i, "Viking, wave %d is destroyed. Good work!" % (i + 1), Radio.IMPORTANT)
			continue
		for vehicle: GroundTarget in left:
			if vehicle.anti_air() != null and _sortie.player.model.position.distance_to(vehicle.position) < spotted_range:
				_call_once("spotted %d" % i, "Viking, anti-air ahead of you: %s!" % vehicle.title, Radio.IMPORTANT)
			if Vector2(vehicle.position.x, vehicle.position.z).distance_to(line) < stop_short + spacing:
				_call_once("reached %d" % i, "Viking, wave %d has reached us, we are under fire!" % (i + 1), Radio.IMPORTANT)


func _call_once(what: String, text: String, urgency: int) -> void:
	if what not in _called:
		_called[what] = true
		radio.say(text, urgency)


func _on_missile_launched(at: Aircraft) -> void:
	if at == _sortie.player:
		radio.say("Missile launch! Flares, Viking!", Radio.URGENT)


func _on_friend_lost(friend: GroundTarget) -> void:
	var left := friendlies_left()
	if left == 1:
		radio.say("Viking, we are the last ones left. Help us now!", Radio.URGENT)
	elif left > 1:
		radio.say("We lost a %s. %d of us left." % [friend.title, left], Radio.IMPORTANT)


func _add_vehicle(scene: PackedScene, team: int, at: Vector2, way: Vector2) -> GroundTarget:
	var vehicle: GroundTarget = scene.instantiate()
	vehicle.team = team
	vehicle.transform = Transform3D(Basis.looking_at(Vector3(way.x, 0.0, way.y)), Vector3(at.x, 0.0, at.y))
	add_child(vehicle)
	_sortie.add_ground_target(vehicle)
	vehicle.fired.connect(_sortie.shell)
	return vehicle


func _standing(vehicle: GroundTarget) -> bool:
	return vehicle.alive


func _sum(counts: Array[int]) -> int:
	return counts.reduce(func(total: int, count: int) -> int: return total + count, 0)
