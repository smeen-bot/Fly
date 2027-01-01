class_name Scramble
extends Node
## The first mission: bombers with fighter escort fly in over the North Sea to bomb Sola, and the player starts on
## its runway. Won when every bomber is down, lost when one reaches the base or the player goes down.
## Does nothing until begin().

## The result has been on screen long enough. Comes END_DELAY after it was decided.
signal ended(won: bool)

const BOMBER := preload("res://src/aircraft/tu95.tscn")
const FIGHTER := preload("res://src/aircraft/mig29.tscn")
## Seconds to watch the last explosion before the result.
const END_DELAY := 5.0
const BOMBS := 14
const BOMB_INTERVAL := 0.3

enum Outcome { NONE, WON, LOST }

@export var bomber_count := 3
@export var fighter_count := 2
## How far west of the base the bombers start, in metres, and their height and speed in m/s.
@export var distance := 50000.0
@export var height := 2500.0
@export var speed := 200.0
## Metres between bombers, side by side.
@export var spacing := 450.0
## They bomb this close to the base, seen from above.
@export var bomb_range := 600.0

var bombers: Array[Aircraft] = []
var fighters: Array[Aircraft] = []
var outcome := Outcome.NONE

var _sortie: Dogfight
var _reason := ""
var _time := 0.0
var _since_outcome := 0.0
var _bombed := false
var _bombs_dropped := 0


func _ready() -> void:
	set_physics_process(false)


## Puts the enemies in the air and starts watching for the result.
func begin(sortie: Dogfight) -> void:
	_sortie = sortie
	var east := Basis.looking_at(Vector3.RIGHT)
	for i in bomber_count:
		var over := Vector3(Airbase.middle().x, height, Airbase.middle().z + (i - (bomber_count - 1) * 0.5) * spacing)
		var bomber := sortie.spawn(BOMBER, 1, Transform3D(east, over + Vector3.LEFT * distance), speed)
		bomber.pilot = BomberPilot.new(bomber, over, speed)
		bombers.append(bomber)
	for i in fighter_count:
		var side := 1.0 if i % 2 == 0 else -1.0
		var bomber := bombers[-1 if side > 0.0 else 0]
		var place := Transform3D(east, bomber.model.position + east.x * side * AiPilot.ESCORT_GAP * (1 + i / 2))
		var fighter := sortie.spawn(FIGHTER, 1, place, speed)
		var pilot := AiPilot.new(fighter, sortie.player)
		pilot.escort(bomber, side * (1 + i / 2))
		fighter.pilot = pilot
		fighters.append(fighter)
	sortie.enemies.append_array(bombers + fighters)
	set_physics_process(true)


## What the player reads before taking off.
func briefing() -> String:
	return ("%d Tu-95 bombers are coming in from the west, over the North Sea, to bomb Sola, with %d MiG-29s beside them. " \
			+ "They arrive in about %d minutes.\n\nTake off and shoot down every bomber before one reaches the base. " \
			+ "The bombers' tail gunners fire at anything close behind them. The MiGs are optional. Their R-77s ignore flares: turn until the missile is at 90° and hold it there, dive or climb once the warning stops, and use chaff (X) if it comes from below. Or outrun them early. Land and stop on the runway if you need more missiles.") \
			% [bomber_count, fighter_count, roundi(distance / speed / 60.0)]


## What happened, for the end screen.
func report() -> String:
	var seconds := int(_time)
	return "%s\n\nBombers down  %d of %d\nMiGs down  %d of %d\nTime  %d:%02d" % [_reason,
			bombers.size() - bombers_left(), bombers.size(), fighters.size() - fighters_left(), fighters.size(),
			seconds / 60, seconds % 60]


func bombers_left() -> int:
	return bombers.filter(_flying).size()


func fighters_left() -> int:
	return fighters.filter(_flying).size()


## Metres from the base to the bomber nearest to dropping, or INF when all are down.
func closest() -> float:
	var nearest := INF
	for bomber in bombers.filter(_flying):
		nearest = minf(nearest, (bomber.pilot as BomberPilot).distance_left())
	return nearest


func _physics_process(delta: float) -> void:
	if outcome == Outcome.NONE:
		_time += delta
		_judge()
		return
	_since_outcome += delta
	if _bombed and _bombs_dropped < BOMBS and _since_outcome > _bombs_dropped * BOMB_INTERVAL:
		_drop_bomb()
	if _since_outcome > END_DELAY:
		set_physics_process(false)
		ended.emit(outcome == Outcome.WON)


func _judge() -> void:
	if bombers_left() == 0:
		_decide(Outcome.WON, "Every bomber is down. The base is safe.")
	elif closest() < bomb_range:
		_bombed = true
		_decide(Outcome.LOST, "A bomber got through and hit the base.")
	elif not _sortie.player.alive:
		_decide(Outcome.LOST, "You went down.")
	elif _sortie.player.is_stranded:
		_decide(Outcome.LOST, "You survived, but the jet cannot fly again.")


func _decide(result: Outcome, reason: String) -> void:
	outcome = result
	_reason = reason


## A stick of bombs across the runway, taxiway and apron, one after the other.
func _drop_bomb() -> void:
	var along := float(_bombs_dropped) / (BOMBS - 1)
	var at := Vector3(lerpf(-380.0, 60.0, along), 0.0, 220.0 * sin(_bombs_dropped * 2.4))
	_sortie.blow_up(Airbase.frame() * at)
	_bombs_dropped += 1


func _flying(aircraft: Aircraft) -> bool:
	return aircraft.alive
