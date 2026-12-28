class_name Radio
extends RefCounted
## Short calls shown as subtitles, one at a time. The most urgent goes first, and what has waited too long is dropped.

enum { ROUTINE, IMPORTANT, URGENT }

## Seconds a call is shown, and how long it may wait for its turn.
const SHOWN := 4.5
const STALE := 10.0

## What is on the air now, or "", and how urgent it is.
var text := ""
var urgency := ROUTINE

var _left := 0.0
## Calls waiting, each with its text, urgency and age.
var _waiting: Array[Dictionary] = []


## Puts a call on the air, or in line. An urgent one cuts off anything less urgent.
func say(line: String, how_urgent := ROUTINE) -> void:
	if line == text or _waiting.any(func(call: Dictionary) -> bool: return call.text == line):
		return
	var place := 0
	while place < _waiting.size() and _waiting[place].urgency >= how_urgent:
		place += 1
	_waiting.insert(place, {"text": line, "urgency": how_urgent, "age": 0.0})
	if text == "" or (how_urgent == URGENT and urgency < URGENT):
		_next()


func step(delta: float) -> void:
	for call in _waiting:
		call.age += delta
	_waiting = _waiting.filter(func(call: Dictionary) -> bool: return call.age < STALE)
	_left -= delta
	if text != "" and _left <= 0.0:
		_next()


func _next() -> void:
	var call: Dictionary = _waiting.pop_front() if not _waiting.is_empty() else {"text": "", "urgency": ROUTINE}
	text = call.text
	urgency = call.urgency
	_left = SHOWN
