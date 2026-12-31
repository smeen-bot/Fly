class_name River
## Builds the moving water of rivers and streams, for river.gdshader.

const LOOK := preload("res://src/world/river.gdshader")
## Rows of corners along a river are this far apart, in metres, and so are the corners across at most.
const STEP := 4.0
## The same for streams, which follow every fold of the ground.
const STREAM_STEP := 1.5
## A mesh has at most this many points of the river, so that those out of sight need not be drawn.
const LONGEST := 160
## Rivers no wider than this from middle to bank lie on the ground, however steep and rough. Wider ones are level from bank to bank.
const STREAM := 6.0
## Where the ground is under the sea, the river dives to this height, below the seabed, so that it ends at the shore.
const DIVE := -60.0


## The material of all rivers, with ripples from a seamless texture.
static func look(ripples: Terrain3DTextureAsset) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LOOK
	material.set_shader_parameter("bumps", ripples.albedo_texture)
	material.set_shader_parameter("ripples", ripples.normal_texture)
	return material


## The water of rivers as FortunLand.rivers() gives them.
static func meshes(land: FortunLand, points: PackedVector4Array) -> Array[ArrayMesh]:
	var found: Array[ArrayMesh] = []
	var first := 0
	for i in points.size():
		if points[i].w > 0.0 and i - first < LONGEST:
			continue
		if i - first > 1 or points[i].w > 0.0:
			found.append(_mesh(land, points.slice(first, i + 1 if points[i].w > 0.0 else i), first * 12.0))
		first = i if points[i].w > 0.0 else i + 1
	return found


static func _mesh(land: FortunLand, points: PackedVector4Array, gone: float) -> ArrayMesh:
	var corners := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var places := PackedVector2Array() # metres across and along
	var kinds := PackedVector2Array() # how steep it is, and how wide in metres
	var indices := PackedInt32Array()
	var widest := 0.0
	for point in points:
		widest = maxf(widest, point.w)
	var fine := STREAM_STEP if widest <= STREAM else STEP
	var corners_across := ceili(widest * 2.0 / fine) + 1
	for i in points.size() - 1:
		var steps := maxi(1, roundi(_flat(points[i + 1] - points[i]).length() / fine))
		for step in steps + int(i == points.size() - 2):
			var share := float(step) / steps
			var at := points[i].lerp(points[i + 1], share)
			var ahead := _ahead(points, i).lerp(_ahead(points, i + 1), share).normalized()
			var right := Vector3(-ahead.z, 0.0, ahead.x)
			var steep := lerpf(_steep(points, i), _steep(points, i + 1), share)
			var up := right.cross(Vector3(ahead.x, -steep, ahead.z)).normalized()
			for j in corners_across:
				var aside := (j / (corners_across - 1.0) * 2.0 - 1.0) * at.w
				var corner := Vector3(at.x, at.y, at.z) + right * aside
				var ground := land.height_at(corner.x, corner.z)
				if ground <= 0.0:
					corner.y = DIVE
				elif widest <= STREAM:
					corner.y = maxf(corner.y, land.highest_drawn_at(corner.x, corner.z) + 0.3 + 0.5 * steep)
				corners.append(corner)
				normals.append(up)
				tangents.append_array([right.x, right.y, right.z, 1.0])
				places.append(Vector2(aside, gone))
				kinds.append(Vector2(steep, at.w))
			gone += _flat(points[i + 1] - points[i]).length() / steps
	for start in range(0, corners.size() - corners_across, corners_across):
		for j in corners_across - 1:
			var a := start + j
			indices.append_array([a, a + corners_across, a + 1, a + 1, a + corners_across, a + corners_across + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_TEX_UV2] = kinds
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _flat(way: Vector4) -> Vector2:
	return Vector2(way.x, way.z)


static func _ahead(points: PackedVector4Array, i: int) -> Vector3:
	var way := _flat(points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
	return Vector3(way.x, 0.0, way.y)


## Metres down for every metre along.
static func _steep(points: PackedVector4Array, i: int) -> float:
	var way := points[mini(i + 2, points.size() - 1)] - points[maxi(i - 2, 0)]
	return maxf(-way.y / maxf(_flat(way).length(), 1.0), 0.0)
