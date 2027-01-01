extends Node3D
## Shows what the aircraft's DamageModel says: parts that come off fall away, and fire, fuel and oil trail behind.
## A child of the aircraft beside its Model.

## Seconds a piece falls before it is gone.
const FALL_TIME := 15.0
## The part of the DamageModel each moving part of the model belongs to, without its side.
const MOVING := {"Flaperon": "Flap", "Stabiliser": "Stabiliser"}
## The box around the fin in the airframe.
const FIN := AABB(Vector3(-0.15, 1.26, 3.7), Vector3(0.3, 2.3, 3.9))

## The surfaces of every whole mesh. Reading them back from the graphics card in flight would drop frames.
## shortcut: a second break of the same mesh does read it back, about 45 ms. Store the cut surfaces too if that shows.
static var _surfaces: Dictionary[Mesh, Array] = {}

## The model's meshes as they were, by the MeshInstance3D that lost a piece or was hidden.
var _whole: Dictionary[MeshInstance3D, Mesh] = {}

@onready var _aircraft: Aircraft = get_parent()
@onready var _model: Node3D = _aircraft.get_node("Model")


func _ready() -> void:
	_aircraft.damage_model.broke_off.connect(_on_broke_off)
	for instance: MeshInstance3D in _model.find_children("*", "MeshInstance3D"):
		if instance.mesh not in _surfaces:
			_surfaces[instance.mesh] = _read(instance.mesh)


func _process(_delta: float) -> void:
	var damage := _aircraft.damage_model
	if damage.condition() == 1.0 and not _whole.is_empty():
		_mend()
	_trail($Fire, damage.fires.keys())
	_trail($FireSmoke, damage.fires.keys())
	_trail($Fuel, damage.leaks.keys())
	_trail($Oil, ["Oil"] if damage.oil_leaking and damage.oil > 0.0 else [])


## Trails from the top of the first of these parts, or stops.
func _trail(particles: GPUParticles3D, from: Array) -> void:
	particles.emitting = not from.is_empty() and _aircraft.visible
	if particles.emitting:
		var box := _aircraft.damage_model.parts[from[0]].box
		particles.position = Vector3(box.get_center().x, box.end.y, box.get_center().z)


func _on_broke_off(title: String) -> void:
	if title.begins_with("Wing"):
		var side := "Left" if title.ends_with("Left") else "Right"
		var edge := _aircraft.damage_model.cut_at(side)
		var beyond := AABB(Vector3(edge if side == "Right" else -100.0, -100.0, -100.0), Vector3(100.0 - edge, 200.0, 200.0))
		for part: String in ["Airframe", "LeadingEdge" + side]:
			_cut(part, beyond)
	elif title == "Fin":
		_cut("Airframe", FIN)
	else:
		for part: String in MOVING:
			title = title.replace(part, MOVING[part])
		_cut(title, AABB(Vector3.ONE * -100.0, Vector3.ONE * 200.0))


## Takes everything inside a box, in the aircraft's axes, off one of the model's meshes and lets it fall.
func _cut(part: String, box: AABB) -> void:
	var instance: MeshInstance3D = _model.find_child(part)
	if instance.mesh == null:
		return
	if instance not in _whole:
		_whole[instance] = instance.mesh
	var place := _aircraft.global_transform.affine_inverse() * instance.global_transform
	var halves := split(instance.mesh, place, box)
	instance.mesh = halves[0]
	if halves[1] != null:
		drop(halves[1], place)


static func _read(mesh: Mesh) -> Array:
	return range(mesh.get_surface_count()).map(func(surface: int) -> Array: return mesh.surface_get_arrays(surface))


## The triangles of a mesh outside and inside a box, as two meshes, each null if there are none.
static func split(mesh: Mesh, place: Transform3D, box: AABB) -> Array[ArrayMesh]:
	var halves: Array[ArrayMesh] = [null, null]
	var surfaces: Array = _surfaces[mesh] if mesh in _surfaces else _read(mesh)
	for surface in mesh.get_surface_count():
		var arrays: Array = surfaces[surface].duplicate()
		var points: PackedVector3Array = place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var sides: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
		# By one corner of each triangle: with 38,000 of them the middle takes twice as long, and a break is ragged anyway.
		for i in range(0, indices.size(), 3):
			var first := indices[i]
			var half := sides[1] if box.has_point(points[first]) else sides[0]
			half.append(first)
			half.append(indices[i + 1])
			half.append(indices[i + 2])
		for half in 2:
			if sides[half].is_empty():
				continue
			if halves[half] == null:
				halves[half] = ArrayMesh.new()
			arrays[Mesh.ARRAY_INDEX] = sides[half]
			if half == 1: # leave the rest of the points behind, so that the piece knows its own middle
				var piece := SurfaceTool.new()
				piece.create_from_arrays(arrays)
				piece.deindex()
				piece.commit(halves[half])
			else:
				halves[half].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			halves[half].surface_set_material(halves[half].get_surface_count() - 1, mesh.surface_get_material(surface))
	return halves


## Lets a piece tumble down behind the aircraft, until it lies on the ground.
func drop(mesh: Mesh, place: Transform3D) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	# Turns about its own middle instead of the aircraft's.
	var middle := mesh.get_aabb().get_center()
	piece.position = -middle
	var pivot := Node3D.new()
	pivot.add_child(piece)
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_aircraft.add_sibling(pivot)
	pivot.global_transform = _aircraft.global_transform * place.translated_local(middle)
	var from := pivot.position
	var speed := _aircraft.model.velocity
	var turn := pivot.basis
	var axis := Vector3(1.0, 0.4, 0.7).normalized()
	var box := mesh.get_aabb()
	var terrain := _aircraft.terrain
	var lying := [false] # an array, as a lambda gets its own copy of anything simpler
	var fall := pivot.create_tween()
	fall.tween_method(func(time: float) -> void:
			if lying[0] or terrain == null: # gone with the sortie
				return
			# Air stops it within about 300 m, and it sinks at up to 40 m/s.
			pivot.position = from + speed * (1.0 - exp(-0.8 * time)) / 0.8 + Vector3.DOWN * 40.0 * (time - (1.0 - exp(-0.25 * time)) / 0.25)
			pivot.basis = turn.rotated(axis, 5.0 * time)
			var ground := terrain.ground_below(pivot.position)
			if ground.distance_to(pivot.position) > box.size.length():
				return
			var lowest := INF
			for i in 8:
				lowest = minf(lowest, ground.distance_to(pivot.position + pivot.basis * (box.get_endpoint(i) - middle)))
			if lowest < 0.0:
				pivot.position.y -= lowest / ground.normal.y
				lying[0] = true,
			0.0, FALL_TIME, FALL_TIME)
	fall.tween_callback(pivot.queue_free)


func _mend() -> void:
	for instance in _whole:
		instance.mesh = _whole[instance]
	_whole.clear()
