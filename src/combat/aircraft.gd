class_name Aircraft
extends Node3D
## One aircraft in the air: flies its FlightModel, fires its guns and missiles, takes damage and goes down.
## A pilot (the player or an AiPilot) sets stick, throttle and firing just before each physics step.

## Went down: shot down (still falling) or hit the ground.
signal downed(aircraft: Aircraft)
## Reached the ground.
signal crashed(at: Vector3)
## Slid to a stop without wheels to stand on. The pilot is fine, but it will not fly again.
signal stranded(aircraft: Aircraft)
## Was just rearmed and repaired.
signal rearmed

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
## Seconds of scraping without wheels that stop the engine, and seconds lying still after which it is stranded.
const CHOKES := 1.0
const SETTLES := 1.0
## It is destroyed if the ground has to lift it farther than this many metres in one step.
const BURIED := 1.5
## The render layer, besides the world's, of what the rim light behind the picture shines on.
const RIM_LAYER := 2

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
var is_stranded := false
## Seconds until rearmed and repaired, counting down while stopped where that is done with something missing. Otherwise 0.
var rearming := 0.0
## Tells whether a point on the map is where aircraft are rearmed. Not set, that is anywhere on pavement.
var serviced_at: Callable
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
## The jet's laser, which guides bombs to what the pod looks at.
var laser_on := false
## Where the chosen weapon would hit if released now, when nothing steers it. Otherwise INF.
var impact := Vector3.INF
## Set each physics step by the pilot while the launch button is held, which fires rockets one after the other.
var launching := false
## The spot on the ground the pilot marked, which the pod looks at, or INF when there is none.
var interest := Vector3.INF
## Unit vector the pilot's helmet sight points along, or ZERO without one: only the player has one, in the cockpit view.
var helmet := Vector3.ZERO

## Where each missile hangs and the scene it is made from, for rearming.
var _rails: Array[Dictionary] = []
## The outermost points of each mesh that hangs under a wing, for every aircraft.
static var _outlines: Dictionary[Mesh, PackedVector3Array] = {}

## Seconds it has scraped without wheels, and has lain still.
var _scraped := 0.0
var _still := 0.0
var _next_round := 0.0
var _next_flare := 0.0
var _next_rocket := 0.0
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
		damage_model.broke_off.connect(func(_title: String) -> void: _find_contacts())
	if spec.radar != null:
		radar = Radar.new(spec.radar)
	transform = Transform3D(model.basis, model.position)


## Puts the aircraft on its wheels instead, engine idling. at is on the pavement. Call before adding it to the tree.
func park(at: Transform3D) -> void:
	launch(at, 0.0)
	stand(at)


## Moves the aircraft as it is to a place on the pavement, standing on its wheels and ready to take off.
func stand(at: Transform3D) -> void:
	model.position = at.origin + Vector3.DOWN * spec.main_wheels.y
	model.basis = at.basis.orthonormalized()
	model.velocity = Vector3.ZERO
	model.rates = Vector3.ZERO
	model.throttle = 0.0
	model.air_brakes_open = false
	model.air_brakes = 0.0
	model.gear_down = true
	model.gear = 1.0
	model.flap_setting = FlightModel.Flaps.TAKE_OFF
	model.flaps = model.chosen_flaps()
	stick = Vector3.ZERO
	transform = Transform3D(model.basis, model.position)
	reset_physics_interpolation()


## Swaps what hangs under the wings for other missiles, racks and pods, made by Loadout.build(). Call before adding it to the tree.
func fit(stores: Node3D) -> void:
	var old := $Pylons
	remove_child(old)
	old.free()
	stores.name = "Pylons"
	add_child(stores)


func _ready() -> void:
	for store in $Pylons.get_children():
		if store is Missile:
			_hang(store)
			_rails.append({"scene": store.scene_file_path, "spec": store.spec, "place": store.transform, "shown": store.visible})
		elif store is TargetingPod:
			pod = store
		elif store is Store and store.get_node("Model").mesh == null: # a wing tank, which is part of the jet's model
			var tank: MeshInstance3D = $Model.find_child("FuelTank" + ("Right" if store.position.x > 0.0 else "Left"))
			store.get_node("Model").mesh = tank.mesh
			store.get_node("Model").position = -store.position
	_catch_rim(self)
	flares = most_flares()
	model.external_fuel = tank_room()
	_weigh_missiles()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if alive and pilot != null:
		pilot.fly(delta)
	_look_down()
	var rolling := model.on_wheels()
	var before := model.velocity
	model.step(delta, stick)
	if alive and damage_model != null:
		damage_model.step(delta)
		_feel_damage()
	transform = Transform3D(model.basis, model.position)
	if not spec.contacts.is_empty() and _meets_its_end(before, rolling, delta):
		_crash()
		return
	_wait_for_rearming(delta)
	_fire(delta)
	_work_rockets(delta)
	if alive and heat != null:
		if radar != null:
			radar.step(delta, self, heat)
		if not missiles.is_empty():
			missiles[0].seeker.search(delta, heat, self)
		_release_countermeasures(delta)
		if pod != null:
			pod.track(delta)
	_find_impact()
	if spec.contacts.is_empty() and model.position.y - 1.0 < terrain.height_at(model.position.x, model.position.z):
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
		if (store.visible or store is Missile) and not store.is_queued_for_deletion() and absf(store.position.x) > damage_model.cut_at("Right" if store.position.x > 0.0 else "Left"):
			_lose_store(store)
	if damage_model.lost != "":
		health = 0.0
		$Smoke.emitting = true
		_go_down()


## Takes something off a pylon for good.
func _lose_store(store: Node3D) -> void:
	if store is Store and store.visible:
		if store.fuel > 0.0:
			model.external_fuel *= 1.0 - store.fuel / tank_room() # its share of what is left
		for other in $Pylons.get_children(): # and the rockets inside it
			if other is Missile and not other.visible and other.position == store.position and not other.is_queued_for_deletion():
				_lose_store(other)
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


## Kilograms of fuel that the tanks still hanging under the jet hold when full.
func tank_room() -> float:
	var room := 0.0
	for store in $Pylons.get_children():
		if store is Store and store.visible:
			room += store.fuel
	return room


## Drops the tanks under the jet with what is in them. A stop at the base hangs new ones.
func drop_tanks() -> void:
	if model.on_ground():
		return
	for store in $Pylons.get_children():
		if store is Store and store.visible and store.fuel > 0.0:
			_let_fall(store)


## Drops the ground weapons unarmed, with their racks and rocket pods. Air-to-air missiles, tanks, flare pylons and the targeting pod stay.
func drop_munitions() -> void:
	if model.on_ground():
		return
	for store in $Pylons.get_children():
		var mount: bool = store is Store and store.fuel == 0.0 and store.flares == 0
		if (mount or store is GroundWeapon) and store.visible and not store.is_queued_for_deletion(): # hidden rockets go with their pod
			_let_fall(store)


## Lets something come off and tumble to the ground.
func _let_fall(store: Node3D) -> void:
	var hung: MeshInstance3D = store if store is MeshInstance3D else store.get_node("Model")
	$Damage.drop(hung.mesh, global_transform.affine_inverse() * hung.global_transform)
	_lose_store(store)


## Flares it carries when full.
func most_flares() -> int:
	var most := spec.flares
	for store in $Pylons.get_children():
		if store is Store:
			most += store.flares
	return most


## Turns the laser on or off. Only the pod has one.
func toggle_laser() -> void:
	laser_on = not laser_on and pod != null and pod.camera
	if pod != null and not laser_on and not pod.locked and not pod.watched:
		pod.settle()


## The spot the laser lights up for bombs to follow, or INF while there is none: it must be on, and the pod must hold a place it can see.
func laser_spot() -> Vector3:
	if not laser_on or not alive or pod == null or not pod.held:
		return Vector3.INF
	var at := pod.aim_point()
	return at if at.is_finite() and terrain.clear_between(pod.eye(), at) else Vector3.INF


## Where the chosen ground weapon would go now, or INF.
func ground_aim() -> Vector3:
	if (chosen as GroundWeaponSpec).unguided:
		return impact
	return pod.aim_point() if pod != null else Vector3.INF


## The kind of weapon the launch button works: the next heat-seeking missile's unless another is chosen. With none left it is the last
## kind there was, and null without any.
func ready_spec() -> MissileSpec:
	if chosen != null:
		return chosen
	if not missiles.is_empty():
		return missiles[0].spec
	for rail in _rails:
		if rail.spec is not GroundWeaponSpec and rail.spec is not RadarMissileSpec:
			return rail.spec
	return null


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
			var ground := weapon.spec as GroundWeaponSpec
			_next_rocket = ground.ripple
			if ground.laser:
				pod.held = true # the laser has to stay on it
			elif not ground.unguided:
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
	if not _rails.is_empty() and ready_spec() == chosen and _rails.all(func(rail: Dictionary) -> bool: return rail.spec is GroundWeaponSpec or rail.spec is RadarMissileSpec):
		kinds.clear() # it took off without heat seekers
	for weapon: Missile in radar_missiles + ground_weapons:
		if weapon.spec not in kinds:
			kinds.append(weapon.spec)
	if kinds.is_empty():
		return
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
		return "ON THE GROUND" if model.on_ground() else ""
	var ground := chosen as GroundWeaponSpec
	if next_ground_weapon() == null:
		return "NONE LEFT"
	if ground.unguided:
		return "ON THE GROUND" if model.on_ground() else ""
	var at := pod.aim_point()
	if not at.is_finite():
		return "NO GROUND IN VIEW"
	if ground.needs_lock and not pod.locked:
		return "NO LOCK" if pod.target == null else "READY TO LOCK"
	var way := at - model.position
	if model.on_ground():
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


## Refills missiles, flares, chaff and fuel, packs the drag chute and repairs damage, torn-off gear too.
func rearm() -> void:
	_scraped = 0.0
	health = spec.max_health
	model.fuel = spec.start_fuel
	model.pack_chute()
	if damage_model != null:
		damage_model.repair()
	for store in $Pylons.get_children():
		store.show()
	flares = most_flares()
	model.external_fuel = tank_room()
	chaff = spec.chaff
	for missile in _carried():
		missile.queue_free()
	missiles.clear()
	radar_missiles.clear()
	ground_weapons.clear()
	for rail in _rails:
		var missile: Missile = load(rail.scene).instantiate()
		missile.spec = rail.spec
		missile.transform = rail.place
		missile.visible = rail.shown
		$Pylons.add_child(missile)
		_hang(missile)
	_catch_rim($Pylons)
	_weigh_missiles()


func _catch_rim(part: Node) -> void:
	for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		mesh.set_layer_mask_value(RIM_LAYER, true)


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


## Tells the model what ground is below: the pavement, or soft ground, which only an aircraft with contact points rolls on.
func _look_down() -> void:
	model.pavement = terrain.pavement_at(model.position)
	model.soft = model.pavement == -INF
	if spec.contacts.is_empty():
		return
	if not model.ground.is_valid():
		model.ground = terrain.ground_below
	if model.soft and model.position.y - terrain.height_at(model.position.x, model.position.z) < FlightModel.NEAR_GROUND:
		model.pavement = terrain.surface_at(model.position)


## Gathers every point that can touch the ground: what is left of the airframe, and what hangs under the wings.
func _find_contacts() -> void:
	if spec.contacts.is_empty():
		return
	model.contacts.clear()
	for contact in model.airframe_contacts():
		if contact.part != FlightModel.WHEEL and contact.part != "Engine":
			if not damage_model.parts.has(contact.part):
				contact.part += "Right" if contact.at.x > 0.0 else "Left"
			if damage_model.parts[contact.part].gone:
				continue
		model.contacts.append(contact)
	for store: Node3D in $Pylons.get_children():
		if not store.visible or store.is_queued_for_deletion() or store is TargetingPod and not store.camera:
			continue
		var hung: MeshInstance3D = store if store is MeshInstance3D else store.get_node("Model")
		var place := store.transform if hung == store else store.transform * hung.transform
		for point in _outline(hung.mesh):
			model.contacts.append(FlightModel.Contact.new(store.name, place * point))


## The points of a mesh that stick out farthest in some directions all round.
static func _outline(mesh: Mesh) -> PackedVector3Array:
	if mesh not in _outlines:
		var hull := (mesh.create_convex_shape() as ConvexPolygonShape3D).points
		var found := PackedVector3Array()
		for around in 16:
			for along: float in [-1.0, -0.3, -0.05, 0.05, 0.3, 1.0]:
				var way := Vector3(cos(TAU * around / 16.0), sin(TAU * around / 16.0), along)
				var farthest := hull[0]
				for point in hull:
					if point.dot(way) > farthest.dot(way):
						farthest = point
				if farthest not in found:
					found.append(farthest)
		_outlines[mesh] = found
	return _outlines[mesh]


## What the ground did to it in this step. before is its velocity ahead of the step, and rolling whether it was on its wheels.
## True if that destroyed it.
func _meets_its_end(before: Vector3, rolling: bool, delta: float) -> bool:
	if model.position.y - terrain.height_at(model.position.x, model.position.z) > FlightModel.NEAR_GROUND:
		return terrain.building_at(model.position)
	var sink := -before.dot(terrain.ground_below(model.position).normal)
	var touching := model.contacts.filter(func(contact: FlightModel.Contact) -> bool: return contact.touching)
	if model.on_wheels() or not touching.is_empty():
		if not alive or terrain.surface_at(model.position) <= 0.0 or model.lifted > BURIED or sink > spec.max_belly_sink and (model.soft or model.scraping()):
			return true
	for contact in model.contacts:
		if terrain.building_at(model.position + model.basis * contact.at):
			return true
	if model.on_wheels():
		if not rolling and sink > spec.max_sink: # the legs take what they can of it
			damage_model.lose_gear()
			model.velocity.y = -sqrt(sink * sink - spec.max_sink * spec.max_sink)
		elif model.soft and before.length() > spec.grass_speed:
			damage_model.lose_gear()
			model.velocity.y = minf(before.y, 0.0)
	elif model.gear > 0.0 and model.gear < 1.0:
		var wheels := Vector3(0.0, lerpf(-1.0, spec.main_wheels.y, model.gear), spec.main_wheels.z)
		if model.scraping() or model.ground_at(model.position).distance_to(model.position + model.basis * wheels) < 0.0:
			damage_model.lose_gear()
	var hurt: Dictionary[String, Vector2] = {} # the hardest blow to each part, and what all its points scrape together
	for contact: FlightModel.Contact in touching:
		if contact.part == FlightModel.WHEEL:
			continue
		if contact.part == "Engine" or damage_model.parts.has(contact.part):
			var so_far: Vector2 = hurt.get(contact.part, Vector2.ZERO)
			hurt[contact.part] = Vector2(maxf(so_far.x, contact.impact), so_far.y + contact.load * contact.slide * delta)
		elif contact.impact > spec.store_hold:
			var store: Node3D = $Pylons.get_node_or_null(contact.part)
			if store != null and store.visible and not store.is_queued_for_deletion():
				_let_fall(store)
	for part in hurt:
		damage_model.scrape(part, hurt[part].x, hurt[part].y)
	_feel_damage()
	_lie(delta)
	return false


## Without wheels under it, scraping soon stops the engine, and lying still is the end of the flight unless it is repaired there.
func _lie(delta: float) -> void:
	if model.on_wheels() or not model.scraping() or not alive:
		_still = 0.0
		return
	_scraped += delta
	if _scraped > CHOKES and model.running():
		damage_model.choke_engine()
	_still = _still + delta if model.velocity.length() < 0.5 else 0.0
	if _still > SETTLES and not is_stranded and not _is_serviced():
		is_stranded = true
		stranded.emit(self)


func _is_serviced() -> bool:
	return serviced_at.call(model.position) if serviced_at.is_valid() else terrain.pavement_at(model.position) != -INF


func _wait_for_rearming(delta: float) -> void:
	var complete := health == spec.max_health and model.fuel >= LOW_FUEL * spec.start_fuel and flares == most_flares() and model.external_fuel >= LOW_FUEL * tank_room() and _has_all_stores() and chaff == spec.chaff and _carried().size() == _rails.size() \
			and model.chute == FlightModel.Chute.PACKED and model.on_wheels()
	if not alive or complete or not model.on_ground() or model.velocity.length() > 0.5 or not _is_serviced():
		rearming = 0.0
		return
	if rearming == 0.0:
		rearming = spec.rearm_time
	if damage_model != null: # the crew puts out fires, which could blow it up before it is repaired
		damage_model.fires.clear()
	rearming = maxf(rearming - delta, 0.0)
	if rearming == 0.0:
		rearm()
		rearmed.emit()


func _has_all_stores() -> bool:
	return $Pylons.get_children().all(func(store: Node3D) -> bool: return store.visible or store is Missile)


func _go_down() -> void:
	alive = false
	firing = false
	launching = false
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
		if missile.visible: # its pod has the drag of a rocket
			model.load_drag_area += missile.spec.drag_area()
		model.load_moment += missile.spec.mass * missile.position.x
	for store in $Pylons.get_children(): # shortcut: the fuel in a tank left on one side pulls no way; add it if single tanks matter
		if store is Store and store.visible:
			model.load_mass += store.mass
			model.load_drag_area += store.drag_area
			model.load_moment += store.mass * store.position.x
	_find_contacts()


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


func _work_rockets(delta: float) -> void:
	_next_rocket = maxf(_next_rocket - delta, 0.0)
	var ground := chosen as GroundWeaponSpec
	if launching and ground != null and ground.ripple > 0.0 and _next_rocket == 0.0:
		press_launch()


func _find_impact() -> void:
	var ground := chosen as GroundWeaponSpec
	impact = Vector3.INF
	if alive and ground != null and ground.unguided and not model.on_ground() and next_ground_weapon() != null:
		impact = GroundWeapon.impact(ground, terrain, model.position, model.velocity)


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
