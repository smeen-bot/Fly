class_name Aircraft
extends Node3D
## One aircraft in the air: flies its FlightModel, fires its guns and missiles, takes damage and goes down.
## A pilot (the player or an AiPilot) sets stick, throttle and firing just before each physics step.

## Went down: shot down (still falling) or hit the ground.
signal downed(aircraft: Aircraft)
## Reached the ground.
signal crashed(at: Vector3)

## The gun, beside the cockpit, is angled to cross the line of the nose at this distance in metres.
const CONVERGENCE := 500.0
## Standard deviations of a two-axis normal spread that hold 80% of the rounds.
const SPREAD_80 := 1.794
## Seconds between flares, and between chaff, while the release is held.
const FLARE_INTERVAL := 0.25
## Rounds that pass further than this many metres from an aircraft with parts cannot touch it.
const REACH := 10.0
## Share of its starting fuel below which it is worth stopping at the airbase to refuel.
const LOW_FUEL := 0.95

@export var spec: AircraftSpec
@export var team := 0
## Where the gun fires from.
@export var muzzle := Vector3(-0.9, 0.4, -3.0)

var model: FlightModel
var stick := Vector3.ZERO
var firing := false
## With a damage_model this only sums up its parts, and says nothing about whether the aircraft can fly.
var health := 0.0
## The state of each part, or null for an aircraft with nothing but health.
var damage_model: DamageModel
var alive := true
## Seconds until rearmed, counting down while stopped at the airbase with something missing. Otherwise 0.
var rearming := 0.0
## Rearms by itself while stopped on pavement. Off where a crew does it step by step with refill().
var rearms_itself := true
## Object with a fly(delta) method, called before every physics step while alive.
## Not a Callable, because a Callable would not keep an AiPilot from being freed.
var pilot: Object
var bullets: Bullets
var terrain: Terrain
var heat: HeatField
## Set each physics step by the pilot to release flares and chaff together.
var flaring := false
var flares := 0
var chaff := 0
## Heat-seeking missiles still on the rails, in the order they are fired, and radar missiles.
var missiles: Array[Missile] = []
var radar_missiles: Array[RadarMissile] = []
## Ground weapons still on the pylons, in the order they are dropped.
var ground_weapons: Array[GroundWeapon] = []
## The kind of radar missile or ground weapon the launch button works, or null for the heat-seeking missiles.
var chosen: MissileSpec
## The radar in the nose, or null without one.
var radar: Radar
## The camera that aims the ground weapons, or null without one.
var pod: TargetingPod
## The spot on the ground the pilot marked, which the pod looks at, or INF when there is none.
var interest := Vector3.INF
## Unit vector the pilot's helmet sight points along, or ZERO without one: only the player has one, in the cockpit view.
var helmet := Vector3.ZERO

## Where each missile hangs and the scene it is made from, for rearming.
var _rails: Array[Dictionary] = []
var _next_round := 0.0
var _next_flare := 0.0
var _rng := RandomNumberGenerator.new()


## Puts the aircraft in the air, flying the way it faces. Call before adding it to the tree.
func launch(at: Transform3D, speed: float) -> void:
	health = spec.max_health
	flares = spec.flares
	chaff = spec.chaff
	model = FlightModel.new(spec)
	model.position = at.origin
	model.basis = at.basis.orthonormalized()
	model.velocity = -model.basis.z * speed
	if spec.damage != null:
		damage_model = DamageModel.new(spec.damage, model)
	if spec.radar != null:
		radar = Radar.new(spec.radar)
	transform = Transform3D(model.basis, model.position)


## Puts the aircraft on its wheels instead, engine idling. at is on the pavement. Call before adding it to the tree.
func park(at: Transform3D) -> void:
	launch(at, 0.0)
	model.position.y -= spec.main_wheels.y
	model.throttle = 0.0
	model.gear_down = true
	model.gear = 1.0
	model.flap_setting = FlightModel.Flaps.TAKE_OFF
	model.flaps = model.chosen_flaps()
	transform.origin = model.position


## Swaps what hangs under the wings for another scene of missiles, racks and pods. Call before adding it to the tree.
func fit(stores: PackedScene) -> void:
	var old := $Pylons
	remove_child(old)
	old.free()
	var new := stores.instantiate()
	new.name = "Pylons"
	add_child(new)


func _ready() -> void:
	for store in $Pylons.get_children():
		if store is Missile:
			_hang(store)
			_rails.append({"scene": store.scene_file_path, "spec": store.spec, "place": store.transform})
		elif store is TargetingPod:
			pod = store
	_weigh_missiles()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if alive and pilot != null:
		pilot.fly(delta)
	model.pavement = terrain.pavement_at(model.position)
	var rolling := model.on_wheels()
	var sink := -model.velocity.y
	model.step(delta, stick)
	if alive and damage_model != null:
		damage_model.step(delta)
		_feel_damage()
	transform = Transform3D(model.basis, model.position)
	if model.on_wheels() and not rolling and _too_hard(sink):
		_crash()
		return
	_wait_for_rearming(delta)
	_fire(delta)
	if alive and heat != null:
		if radar != null:
			radar.step(delta, self, heat)
		if not missiles.is_empty():
			missiles[0].seeker.search(delta, heat, self)
		_release_countermeasures(delta)
		if pod != null:
			pod.track(delta)
	if model.position.y - 1.0 < terrain.height_at(model.position.x, model.position.z):
		_crash()


## A round of this much damage flies between two points in the world during a step of delta seconds. True if it hit.
func shot_through(from: Vector3, to: Vector3, damage: float, delta: float) -> bool:
	var nearest := Geometry3D.get_closest_point_to_segment(model.position, from, to)
	if damage_model == null:
		if nearest.distance_to(model.position) >= spec.hit_radius:
			return false
		hit(damage)
		return true
	if nearest.distance_to(model.position) > REACH:
		return false
	# The aircraft moves on during the step too, by several metres.
	if not damage_model.pierce((from - model.position) * model.basis,
			(to - model.velocity * delta - model.position) * model.basis, damage):
		return false
	_feel_damage()
	return true


## Takes the damage of a warhead that goes off at a point in the world, or without one in its middle.
## At zero health, or once damage_model.lost, the engine dies and the aircraft falls, trailing smoke.
func hit(damage: float, at := model.position) -> void:
	if not alive:
		return
	if damage_model != null:
		damage_model.burst((at - model.position) * model.basis, damage)
		_feel_damage()
		return
	health = maxf(health - damage, 0.0)
	if health == 0.0:
		$Smoke.emitting = true
		_go_down()


## Brings the rest of the aircraft in line with its damage_model.
func _feel_damage() -> void:
	if not alive:
		return
	health = spec.max_health * damage_model.condition()
	for store in $Pylons.get_children(): # what hung under a lost wing went with it
		if store.visible and absf(store.position.x) > damage_model.cut_at("Right" if store.position.x > 0.0 else "Left"):
			store.hide()
			if store is Missile:
				if store is GroundWeapon:
					ground_weapons.erase(store)
				elif store is RadarMissile:
					radar_missiles.erase(store)
				else:
					missiles.erase(store)
				store.queue_free()
				_weigh_missiles()
	if damage_model.lost != "":
		health = 0.0
		$Smoke.emitting = true
		_go_down()


## Marks a spot on the ground as the point of interest and turns the pod to it, if there is one. INF clears it.
func set_interest(at: Vector3) -> void:
	interest = at
	if pod != null:
		pod.settle()


## The seeker of the next missile to fire, or null when all are gone.
func seeker() -> Seeker:
	return missiles[0].seeker if not missiles.is_empty() else null


## Turns the next missile's seeker on or off.
func toggle_seeker() -> void:
	if missiles.is_empty():
		return
	if seeker().state == Seeker.State.OFF:
		seeker().switch_on()
	else:
		seeker().switch_off()


## The launch button: starts the seeker if it is off, fires once it has a lock, and does nothing in between.
## With a ground weapon chosen it locks the target if that is needed, and otherwise drops the weapon if it can.
## Radar missiles go to the target the radar has locked, or that is chosen on it in TWS.
func press_launch() -> void:
	if chosen is RadarMissileSpec:
		if hold_fire() == "":
			radar_missiles.pop_front().launch_at(self, heat, radar.target())
			_weigh_missiles()
		return
	if chosen != null:
		if (chosen as GroundWeaponSpec).needs_lock and not pod.locked and pod.target != null:
			pod.toggle_lock()
		elif hold_fire() == "":
			var weapon := next_ground_weapon()
			ground_weapons.erase(weapon)
			weapon.launch_at(self, heat)
			pod.unlock() # so that pressing twice too often does not waste one
			_weigh_missiles()
		return
	if missiles.is_empty():
		return
	if seeker().state == Seeker.State.OFF:
		seeker().switch_on()
	elif seeker().state == Seeker.State.LOCKED:
		missiles.pop_front().launch(self, heat)
		_weigh_missiles()


## Moves the launch button on to the next kind of weapon still carried, the heat-seeking missiles first.
func choose_next() -> void:
	var kinds: Array[MissileSpec] = [null]
	for weapon: Missile in radar_missiles + ground_weapons:
		if weapon.spec not in kinds:
			kinds.append(weapon.spec)
	chosen = kinds[(kinds.find(chosen) + 1) % kinds.size()]
	if chosen != null and seeker() != null:
		seeker().switch_off()


## How many are left of each kind of missile and ground weapon it took off with, in the order choose_next() goes round.
func munitions() -> Dictionary[MissileSpec, int]:
	var left: Dictionary[MissileSpec, int] = {}
	for rail in _rails:
		left[rail.spec] = 0
	for store in _carried():
		left[store.spec] += 1
	return left


## The next of the chosen kind to drop, or null.
func next_ground_weapon() -> GroundWeapon:
	for weapon in ground_weapons:
		if weapon.spec == chosen:
			return weapon
	return null


## Why the chosen radar missile or ground weapon cannot be launched now, or "" if it can.
func hold_fire() -> String:
	if chosen is RadarMissileSpec:
		if radar_missiles.is_empty():
			return "NONE LEFT"
		if radar.target() == null:
			return "NO RADAR TARGET"
		return "ON THE GROUND" if model.on_wheels() else ""
	var ground := chosen as GroundWeaponSpec
	var at := pod.aim_point()
	if next_ground_weapon() == null:
		return "NONE LEFT"
	if not at.is_finite():
		return "NO GROUND IN VIEW"
	if ground.needs_lock and not pod.locked:
		return "NO LOCK" if pod.target == null else "READY TO LOCK"
	var way := at - model.position
	if model.on_wheels():
		return "ON THE GROUND"
	if way.length() > ground.reach(-way.y, model.velocity.length()):
		return "OUT OF RANGE"
	if way.angle_to(-model.basis.z) > deg_to_rad(ground.launch_angle):
		return "TURN TOWARDS IT"
	if not terrain.clear_between(model.position, at):
		return "MOUNTAIN IN THE WAY"
	return ""


## Where to point the guns, as a world position, to hit a target that keeps its course.
func lead_point(target: Aircraft) -> Vector3:
	var time := model.position.distance_to(target.model.position) / spec.muzzle_speed
	return target.model.position + (target.model.velocity - model.velocity) * time \
			+ Vector3.UP * 0.5 * FlightModel.GRAVITY * time * time


## Fires one round from a world position along a direction, straying as the spec's gun does.
func shoot(from: Vector3, way: Vector3) -> void:
	var sigma := spec.dispersion * 0.001 / SPREAD_80
	var stray := Vector3(_rng.randfn(0.0, sigma), _rng.randfn(0.0, sigma), -1.0).normalized()
	bullets.fire(self, from, model.velocity + Basis.looking_at(way, model.basis.y) * stray * spec.muzzle_speed, spec.round_damage)


## Refills missiles, flares, chaff and fuel, packs the drag chute and repairs damage.
func rearm() -> void:
	health = spec.max_health
	model.fuel = spec.start_fuel
	model.pack_chute()
	if damage_model != null:
		damage_model.repair()
	for store in $Pylons.get_children():
		store.show()
	flares = spec.flares
	chaff = spec.chaff
	for missile in _carried():
		missile.queue_free()
	missiles.clear()
	radar_missiles.clear()
	ground_weapons.clear()
	for rail in _rails:
		var missile: Missile = load(rail.scene).instantiate()
		missile.transform = rail.place
		$Pylons.add_child(missile)
		_hang(missile)
	_weigh_missiles()


## Pumps in this much fuel in kg, up to what it starts with. True once it has that.
func refuel(kilos: float) -> bool:
	model.fuel = minf(model.fuel + kilos, spec.start_fuel) if model.fuel < spec.start_fuel else model.fuel
	return model.fuel >= spec.start_fuel


## Does one more job of rearming: packs the chute, repairs, brings flares and chaff, or hangs one weapon. Says which, or "" when
## nothing is missing.
func refill() -> String:
	if model.chute != FlightModel.Chute.PACKED:
		model.pack_chute()
		return "Drag chute packed"
	if health < spec.max_health:
		health = spec.max_health
		if damage_model != null:
			damage_model.repair()
		for store in $Pylons.get_children():
			store.show()
		return "Repaired"
	if flares < spec.flares or chaff < spec.chaff:
		flares = spec.flares
		chaff = spec.chaff
		return "Flares and chaff loaded"
	for rail in _rails:
		if _carried().any(func(missile: Missile) -> bool: return missile.transform.origin.is_equal_approx(rail.place.origin)):
			continue
		var missile: Missile = load(rail.scene).instantiate()
		missile.transform = rail.place
		$Pylons.add_child(missile)
		_hang(missile)
		_weigh_missiles()
		return "%s loaded" % missile.spec.title
	return ""


func _hang(missile: Missile) -> void:
	if missile is GroundWeapon:
		ground_weapons.append(missile)
	elif missile is RadarMissile:
		radar_missiles.append(missile)
	else:
		missiles.append(missile)


## Everything that can still be launched.
func _carried() -> Array[Missile]:
	var all := missiles.duplicate()
	all.append_array(radar_missiles)
	all.append_array(ground_weapons)
	return all


## True if the gear cannot take a touchdown sinking this fast, in m/s, at the current bank.
func _too_hard(sink: float) -> bool:
	return sink > spec.max_sink or model.basis.y.y < 0.0 \
			or absf(model.basis.x.y) > sin(deg_to_rad(spec.max_landing_bank))


func _wait_for_rearming(delta: float) -> void:
	var complete := health == spec.max_health and model.fuel >= LOW_FUEL * spec.start_fuel and flares == spec.flares and chaff == spec.chaff and _carried().size() == _rails.size() \
			and model.chute == FlightModel.Chute.PACKED
	if not rearms_itself or not alive or complete or not model.on_wheels() or model.velocity.length() > 0.5:
		rearming = 0.0
		return
	if rearming == 0.0:
		rearming = spec.rearm_time
	rearming = maxf(rearming - delta, 0.0)
	if rearming == 0.0:
		rearm()


func _go_down() -> void:
	alive = false
	firing = false
	if seeker() != null:
		seeker().switch_off()
	if radar != null:
		radar.switch_off()
	model.throttle = 0.0
	stick = Vector3(-0.1, 0.3, 0.4)
	downed.emit(self)


func _crash() -> void:
	set_physics_process(false)
	if alive:
		health = 0.0
		_go_down()
	hide()
	crashed.emit(model.position)


func _weigh_missiles() -> void:
	model.load_mass = 0.0
	model.load_drag_area = 0.0
	model.load_moment = 0.0
	for missile in _carried():
		model.load_mass += missile.spec.mass
		model.load_drag_area += missile.spec.drag_area()
		model.load_moment += missile.spec.mass * missile.position.x


func _release_countermeasures(delta: float) -> void:
	_next_flare = maxf(_next_flare - delta, 0.0)
	if not flaring or _next_flare > 0.0:
		return
	_next_flare = FLARE_INTERVAL
	if flares > 0:
		flares -= 1
		heat.drop_flare(self, 1.0 if flares % 2 == 0 else -1.0)
	if chaff > 0:
		chaff -= 1
		heat.drop_chaff(self)


func _fire(delta: float) -> void:
	_next_round = maxf(_next_round - delta, 0.0)
	if firing and damage_model != null and not damage_model.works("Cannon"):
		firing = false
	if not firing:
		return
	while _next_round < delta:
		_next_round += 1.0 / spec.rounds_per_second
		var from := model.position + model.basis * muzzle
		shoot(from, model.position - model.basis.z * CONVERGENCE - from)
