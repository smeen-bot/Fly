class_name Loadout
extends RefCounted
## What the F-16AM can carry where, and the loadouts the player has saved. A loadout is a Dictionary from slot to store.
## Which store goes on which slot, what needs or excludes what, and the weight limits are those of War Thunder's Norwegian F-16AM
## (community datamine, read on 2026-12-31). Places, racks and drag are by eye.

## Every slot from the left wingtip to the right, and where things hang from it: the foot of its pylon.
const SLOTS: Dictionary[String, Vector3] = {
	"TipLeft": Vector3(-4.89, 0.0, 1.9), "OuterLeft": Vector3(-3.9, -0.3, 1.5), "MiddleLeft": Vector3(-2.9, -0.3, 1.0),
	"InnerLeft": Vector3(-1.8, -0.4185, 1.0), "Centre": Vector3(0.0, -0.72, 0.4), "Pod": Vector3(0.62, -1.02, -1.2),
	"InnerRight": Vector3(1.8, -0.4185, 1.0), "MiddleRight": Vector3(2.9, -0.3, 1.0), "OuterRight": Vector3(3.9, -0.3, 1.5),
	"TipRight": Vector3(4.89, 0.0, 1.9),
}
## The order weapons are hung in, and so fired: from the outside in, right before left.
const ORDER: Array[String] = ["TipRight", "TipLeft", "OuterRight", "OuterLeft", "MiddleRight", "MiddleLeft", "InnerRight", "InnerLeft", "Centre", "Pod"]
## Added to the name of a bomb on a middle pylon, or alone there, for a pylon with flares in it.
const FLARES := "+flares"
const FLARES_ADDED := 90
## Kilograms in all, under one wing, and between the two.
const MOST := 5420.0
const MOST_ASIDE := 3000.0
const MOST_UNEVEN := 2000.0
## Where several hang on one rack, from the foot of the pylon.
const THREE: Array[Vector3] = [Vector3(0.0, -0.56, 0.0), Vector3(0.4, -0.13, 0.0), Vector3(-0.4, -0.13, 0.0)]
const TWO: Array[Vector3] = [Vector3(0.28, -0.1, 0.0), Vector3(-0.28, -0.1, 0.0)]
const MAVERICKS: Array[Vector3] = [Vector3(0.0, -0.712, 0.0), Vector3(0.482, -0.17, 0.0), Vector3(-0.482, -0.17, 0.0)]
const FOUR: Array[Vector3] = [Vector3(0.17, -0.3, 0.0), Vector3(-0.17, -0.3, 0.0), Vector3(0.17, -0.08, 0.0), Vector3(-0.17, -0.08, 0.0)]
const SIX: Array[Vector3] = [Vector3(0.0, -0.32, -1.15), Vector3(0.0, -0.32, 1.15), Vector3(0.36, -0.05, -1.15), Vector3(-0.36, -0.05, -1.15),
		Vector3(0.36, -0.05, 1.15), Vector3(-0.36, -0.05, 1.15)]
const MISSILES := ["Tip", "Outer", "Middle"]
## Every store. on: the slots it fits, without their side. spec: the weapon, in munitions/ unless it says otherwise. at: where each hangs
## from the slot, for one a single place. bomb: hangs its own radius lower, and may have the pylon with flares. pod: needs the targeting pod.
const STORES: Dictionary[String, Dictionary] = {
	"aim9l": {"title": "AIM-9L", "on": MISSILES, "spec": "munitions/aim9l", "scene": "aim9m"},
	"aim9m": {"title": "AIM-9M", "on": MISSILES, "spec": "aim9m", "scene": "aim9m"},
	"aim120": {"title": "AIM-120B", "on": MISSILES, "spec": "aim120", "scene": "aim120"},
	"agm65d": {"title": "AGM-65D", "on": ["Middle", "Inner"], "spec": "munitions/agm65d", "at": [Vector3(0.0, -0.19, 0.0)]},
	"agm65d_x3": {"title": "3 x AGM-65D", "on": ["Middle"], "spec": "munitions/agm65d", "at": MAVERICKS, "rack": "triple_rack"},
	"agm65g": {"title": "AGM-65G", "on": ["Middle", "Inner"], "spec": "munitions/agm65g", "at": [Vector3(0.0, -0.19, 0.0)]},
	"agm119": {"title": "AGM-119 Penguin", "on": ["Middle", "Inner"], "spec": "munitions/agm119", "at": [Vector3(0.0, -0.18, 0.0)]},
	"hydra70": {"title": "19 x Hydra 70", "on": ["Middle"], "spec": "munitions/hydra70", "tubes": 19, "rack": "rocket_pod", "empty": 63.1, "drag": 0.02},
	"mighty_mouse": {"title": "57 x Mighty Mouse", "on": ["Middle"], "spec": "munitions/mighty_mouse", "tubes": 57, "rack": "rocket_pod_x3", "empty": 177.0, "drag": 0.06},
	"mk82_x3": {"title": "3 x Mk 82", "on": ["Middle", "Inner"], "spec": "munitions/mk82", "at": THREE, "rack": "triple_rack", "bomb": true},
	"mk82_x6": {"title": "6 x Mk 82", "on": ["Inner"], "spec": "munitions/mk82", "at": SIX, "rack": "six_rack", "bomb": true},
	"snakeye_x3": {"title": "3 x Mk 82 Snakeye", "on": ["Middle", "Inner"], "spec": "munitions/mk82_snakeye", "at": THREE, "rack": "triple_rack", "bomb": true},
	"snakeye_x6": {"title": "6 x Mk 82 Snakeye", "on": ["Inner"], "spec": "munitions/mk82_snakeye", "at": SIX, "rack": "six_rack", "bomb": true},
	"mk84": {"title": "Mk 84", "on": ["Middle", "Inner"], "spec": "munitions/mk84", "bomb": true},
	"mk84_air": {"title": "Mk 84 AIR", "on": ["Middle", "Inner"], "spec": "munitions/mk84_air", "bomb": true},
	"bl755": {"title": "BL755", "on": ["Inner"], "spec": "munitions/bl755", "bomb": true},
	"bl755_x3": {"title": "3 x BL755", "on": ["Middle"], "spec": "munitions/bl755", "at": THREE, "rack": "triple_rack", "bomb": true},
	"cbu87_x2": {"title": "2 x CBU-87/B", "on": ["Middle", "Inner"], "spec": "munitions/cbu87", "at": TWO, "rack": "twin_rack", "bomb": true},
	"blu27_x2": {"title": "2 x BLU-27/B", "on": ["Middle", "Inner"], "spec": "munitions/blu27", "at": TWO, "rack": "twin_rack", "bomb": true},
	"gbu12": {"title": "GBU-12", "on": ["Inner"], "spec": "munitions/gbu12", "bomb": true, "pod": true},
	"gbu12_x2": {"title": "2 x GBU-12", "on": ["Middle"], "spec": "munitions/gbu12", "at": TWO, "rack": "twin_rack", "bomb": true, "pod": true},
	"gbu24": {"title": "GBU-24", "on": ["Middle", "Inner"], "spec": "munitions/gbu24", "bomb": true, "pod": true},
	"gbu54": {"title": "GBU-54", "on": ["Inner"], "spec": "munitions/gbu54", "bomb": true, "pod": true},
	"gbu54_x2": {"title": "2 x GBU-54", "on": ["Middle"], "spec": "munitions/gbu54", "at": TWO, "rack": "twin_rack", "bomb": true, "pod": true},
	"gbu62_laser": {"title": "GBU-62 laser", "on": ["Inner"], "spec": "munitions/gbu62_laser", "bomb": true, "pod": true},
	"gbu62_laser_x2": {"title": "2 x GBU-62 laser", "on": ["Middle"], "spec": "munitions/gbu62_laser", "at": TWO, "rack": "twin_rack", "bomb": true, "pod": true},
	"gbu31": {"title": "GBU-31", "on": ["Middle", "Inner"], "spec": "munitions/gbu31", "bomb": true},
	"gbu38": {"title": "GBU-38", "on": ["Inner"], "spec": "munitions/gbu38", "bomb": true},
	"gbu38_x2": {"title": "2 x GBU-38", "on": ["Middle"], "spec": "munitions/gbu38", "at": TWO, "rack": "twin_rack", "bomb": true},
	"gbu39_x4": {"title": "4 x GBU-39", "on": ["Middle"], "spec": "munitions/gbu39", "at": FOUR, "rack": "twin_rack", "bomb": true},
	"gbu62": {"title": "GBU-62", "on": ["Inner"], "spec": "munitions/gbu62", "bomb": true},
	"gbu62_x2": {"title": "2 x GBU-62", "on": ["Middle"], "spec": "munitions/gbu62", "at": TWO, "rack": "twin_rack", "bomb": true},
	"gbu64": {"title": "GBU-64", "on": ["Middle", "Inner"], "spec": "munitions/gbu64", "bomb": true},
	"tank370": {"title": "370 gal fuel tank", "on": ["Inner"], "fuel": 1126.0, "empty": 100.0, "drag": 0.06},
	"tank300": {"title": "300 gal fuel tank", "on": ["Centre"], "fuel": 913.0, "empty": 100.0, "drag": 0.05, "rack": "centre_tank"},
	"sniper": {"title": "Targeting pod", "on": ["Pod"], "empty": 202.0},
}
const AIR_TO_AIR: Dictionary[String, String] = {"TipLeft": "aim9m", "TipRight": "aim9m", "OuterLeft": "aim120", "OuterRight": "aim120",
		"MiddleLeft": "aim120", "MiddleRight": "aim120"}
const GROUND_ATTACK: Dictionary[String, String] = {"TipLeft": "aim9m", "TipRight": "aim9m", "OuterLeft": "aim120", "OuterRight": "aim120",
		"MiddleLeft": "agm65d_x3", "MiddleRight": "agm65d_x3", "InnerLeft": "gbu62", "InnerRight": "gbu62", "Pod": "sniper"}
## The ones that come with the game, which cannot be written over.
const BUILT_IN: Dictionary[String, Dictionary] = {"Air to air": AIR_TO_AIR, "Ground attack": GROUND_ATTACK}

## What the jet carries in every mode.
static var current: Dictionary[String, String] = AIR_TO_AIR.duplicate()
## The player's own, by name.
static var saved: Dictionary[String, Dictionary] = {}
static var file := "user://loadouts.json"


## The name of a slot's kind, without its side.
static func kind(slot: String) -> String:
	return slot.trim_suffix("Left").trim_suffix("Right")


static func other_side(slot: String) -> String:
	return kind(slot) + ("Right" if slot.ends_with("Left") else "Left")


## The store on a slot without the flares in its pylon, or "".
static func store_on(choice: Dictionary, slot: String) -> String:
	return String(choice.get(slot, "")).trim_suffix(FLARES)


static func has_flares(choice: Dictionary, slot: String) -> bool:
	return String(choice.get(slot, "")).ends_with(FLARES)


## Everything that fits a slot, whatever else is carried.
static func fitting(slot: String) -> Array[String]:
	var found: Array[String] = []
	for store in STORES:
		if kind(slot) in STORES[store].on:
			found.append(store)
	return found


static func can_have_flares(slot: String, store: String) -> bool:
	return kind(slot) == "Middle" and (store == "" or STORES[store].get("bomb", false))


## The loadout with one slot changed, "" for empty, and with it what has to change along: wing tanks go in pairs, and
## what the pod must aim brings the pod.
static func changed(choice: Dictionary, slot: String, store: String) -> Dictionary[String, String]:
	var new: Dictionary[String, String] = {}
	new.assign(choice)
	if kind(slot) == "Inner":
		if store == "tank370":
			new[other_side(slot)] = store
		elif new.get(slot) == "tank370":
			new.erase(other_side(slot))
	new[slot] = store
	if store == "":
		new.erase(slot)
	elif STORES.get(store.trim_suffix(FLARES), {}).get("pod", false):
		new.Pod = "sniper"
	return new


## Why a loadout cannot be flown, or "" if it can.
static func problem(choice: Dictionary) -> String:
	for slot: String in choice:
		var store := store_on(choice, slot)
		if slot not in SLOTS or store != "" and (store not in STORES or kind(slot) not in STORES[store].on) \
				or store == "" and not has_flares(choice, slot) or has_flares(choice, slot) and not can_have_flares(slot, store):
			return "Something does not fit its pylon"
		if store != "" and STORES[store].get("pod", false) and choice.get("Pod") != "sniper":
			return "%s needs the targeting pod" % STORES[store].title
	for side: String in ["Left", "Right"]:
		if choice.get("Middle" + side) == "agm65d_x3" and choice.get("Inner" + side) in ["agm65d", "agm65g"]:
			return "Three AGM-65D block the one beside them"
	if (choice.get("InnerLeft") == "tank370") != (choice.get("InnerRight") == "tank370"):
		return "Wing tanks go in pairs"
	var heavy := weights(choice)
	if heavy.x + heavy.y + heavy.z > MOST:
		return "Heavier than %d kg" % MOST
	if maxf(heavy.x, heavy.z) > MOST_ASIDE:
		return "More than %d kg under one wing" % MOST_ASIDE
	if absf(heavy.x - heavy.z) > MOST_UNEVEN:
		return "More than %d kg heavier on one side" % MOST_UNEVEN
	return ""


## Kilograms under the left wing (x), the body (y) and the right wing (z), tanks full.
static func weights(choice: Dictionary) -> Vector3:
	var sum := Vector3.ZERO
	for slot: String in choice:
		var side := 0 if slot.ends_with("Left") else 2 if slot.ends_with("Right") else 1
		sum[side] += weight(store_on(choice, slot))
	return sum


static func weight(store: String) -> float:
	if store == "":
		return 0.0
	var it := STORES[store]
	return it.get("empty", 0.0) + it.get("fuel", 0.0) + (weapon(store).mass * count(store) if it.has("spec") else 0.0)


static func count(store: String) -> int:
	return STORES[store].get("tubes", STORES[store].get("at", [0]).size())


static func weapon(store: String) -> MissileSpec:
	return load("res://src/combat/%s.tres" % STORES[store].spec)


static func title(choice: Dictionary, slot: String) -> String:
	var store := store_on(choice, slot)
	var text: String = STORES[store].title if store != "" else ""
	if has_flares(choice, slot):
		text += " + flares" if text != "" else "Flare pylon"
	return text


## Builds what hangs under the jet, for Aircraft.fit().
static func build(choice: Dictionary) -> Node3D:
	var all := Node3D.new()
	var lots := {}
	for slot in ORDER:
		if slot in choice:
			_add_mounts(all, slot, choice)
			var store := store_on(choice, slot)
			if store != "" and STORES[store].has("spec"):
				lots[slot] = _weapons(slot, store)
	# One from each pylon in turn, so that launching them keeps the jet in balance.
	var round_number := 0
	while lots.values().any(func(lot: Array) -> bool: return lot.size() > round_number):
		for slot: String in lots:
			if lots[slot].size() > round_number:
				all.add_child(lots[slot][round_number])
		round_number += 1
	var pod := TargetingPod.new()
	pod.name = "Pod"
	pod.position = SLOTS.Pod
	if choice.get("Pod") == "sniper":
		_look_like(pod, "targeting_pod")
	else: # the jet's own sight, which helps to aim what needs no pod
		pod.camera = false
		pod.position = Vector3(0.0, 0.3, -4.0)
		pod.gimbal = 40.0
		pod.reach = 15000.0
	all.add_child(pod)
	return all


## The tank, rack, rocket pod or flare pylon on a slot.
static func _add_mounts(all: Node3D, slot: String, choice: Dictionary) -> void:
	var store := store_on(choice, slot)
	if has_flares(choice, slot):
		var pylon := Store.new()
		pylon.name = slot + "Flares"
		pylon.position = SLOTS[slot]
		pylon.flares = FLARES_ADDED
		_look_like(pylon, "flare_pylon")
		all.add_child(pylon)
	if store == "" or store == "sniper" or not (STORES[store].has("rack") or STORES[store].has("fuel")):
		return
	var it := STORES[store]
	var mount := Store.new()
	mount.name = slot + "Mount"
	mount.position = SLOTS[slot]
	mount.mass = it.get("empty", 0.0)
	mount.drag_area = it.get("drag", 0.0)
	mount.fuel = it.get("fuel", 0.0)
	_look_like(mount, it.get("rack", "")) # the jet's own model has the wing tanks
	all.add_child(mount)


static func _look_like(node: Node3D, model: String) -> void:
	var shape := MeshInstance3D.new()
	shape.name = "Model"
	if model != "":
		shape.mesh = load("res://assets/models/%s.res" % model)
	node.add_child(shape)


static func _weapons(slot: String, store: String) -> Array[Missile]:
	var it := STORES[store]
	var spec := weapon(store)
	var scene: PackedScene = load("res://src/combat/%s.tscn" % it.get("scene", "ground_missile" if spec.burn_time > 0.0 else "bomb"))
	var hung: Array[Missile] = []
	for i in count(store):
		var one: Missile = scene.instantiate()
		one.spec = spec
		one.name = slot if count(store) == 1 else "%s%d" % [slot, i + 1]
		one.position = SLOTS[slot]
		if it.has("tubes"):
			one.visible = false # in its pod
		elif it.has("at"):
			one.position += it.at[i]
		elif kind(slot) in ["Outer", "Middle"] and not it.has("bomb"):
			one.position.y -= 0.105
		if it.get("bomb", false):
			one.position.y -= spec.caliber * 0.5
		hung.append(one)
	return hung


## Reads the player's loadouts. What is not a loadout, or can no longer be flown, is left out.
static func read() -> void:
	saved.clear()
	if not FileAccess.file_exists(file):
		return
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if found is not Dictionary:
		DirAccess.copy_absolute(file, file + ".damaged") # saving would write over what may still be rescued by hand
		push_warning("Could not read %s, a copy is in %s.damaged" % [file, file])
		return
	var all: Variant = found.get("saved")
	if all is Dictionary:
		for name: String in all:
			if _is_good(all[name]) and name not in BUILT_IN:
				saved[name] = _typed(all[name])
	if _is_good(found.get("current")):
		current = _typed(found.current)


static func _is_good(choice: Variant) -> bool:
	return choice is Dictionary and choice.values().all(func(store: Variant) -> bool: return store is String) and problem(choice) == ""


static func _typed(choice: Dictionary) -> Dictionary[String, String]:
	var typed: Dictionary[String, String] = {}
	typed.assign(choice)
	return typed


## Writes the player's loadouts and the current one. False if that failed.
static func write() -> bool:
	# Into a new file first, so that a failure halfway cannot lose the old one.
	var out := FileAccess.open(file + ".new", FileAccess.WRITE)
	if out == null:
		return false
	var written := out.store_string(JSON.stringify({"current": current, "saved": saved}, "\t"))
	out.close()
	return written and DirAccess.rename_absolute(file + ".new", file) == OK


## The name of the loadout that is the same as the current one, or "Custom".
static func current_name() -> String:
	for all: Dictionary in [saved, BUILT_IN]:
		for name: String in all:
			if all[name] == current:
				return name
	return "Custom"
