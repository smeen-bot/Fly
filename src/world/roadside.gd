class_name Roadside
## What stands beside a Norwegian valley road: snow poles, guard rails over drops and water, a power line, hay bales on the fields,
## mailboxes and signs. What goes where follows from the metres along the road alone and from the ground there.

## Metres from which each kind is seen.
const SEEN: Dictionary[String, float] = {"snow_pole": 350.0, "guard_rail": 900.0, "power_pole": 1800.0, "wires": 900.0, "bale": 1500.0, "mailboxes": 400.0, "road_sign": 700.0}
## Metres between the poles of the power line, and from the middle of the road to them.
const POLES := 60.0
const LINE_ASIDE := 12.0
## The ground this far from the middle counts as a drop when it lies this much lower, in metres.
const DROP_ASIDE := 22.0
const DROP := 3.0
## Fields are flatter than this, in metres up per metre along.
const FLAT := 0.09


## The places of each kind along a road's points, as from Road.along().
static func along(land: FortunLand, points: PackedVector3Array) -> Dictionary[String, Array]:
	var found: Dictionary[String, Array] = {}
	for kind in SEEN:
		found[kind] = [] as Array[Transform3D]
	var last_pole := Vector3.INF
	var next := {"snow_pole": 10.0, "guard_rail": 2.0, "power_pole": 20.0, "other": 30.0}
	for i in range(1, points.size() - 1):
		var gone := points[i].z
		var at := Vector3(points[i].x, 0.0, points[i].y)
		var ahead := Vector3(points[i + 1].x - points[i - 1].x, 0.0, points[i + 1].y - points[i - 1].y).normalized()
		var right := Vector3(-ahead.z, 0.0, ahead.x)
		var open := land.strip().levelled.grow(15.0).has_point(land.strip().to_local(at.x, at.z))
		var stand := func(aside: float, facing: Vector3) -> Transform3D:
			var foot := at + right * aside
			foot.y = land.height_at(foot.x, foot.z)
			return Transform3D(Basis.looking_at(facing), foot)
		if gone >= next.guard_rail:
			next.guard_rail += 4.0
			for side: float in [-1.0, 1.0]:
				if not open and _drops(land, at, right * side):
					var foot := at + right * side * 4.1
					var rise := land.height_at(foot.x + ahead.x * 2.0, foot.z + ahead.z * 2.0) - land.height_at(foot.x - ahead.x * 2.0, foot.z - ahead.z * 2.0)
					var rail: Transform3D = stand.call(side * 4.1, (ahead + Vector3.UP * rise / 4.0) * side) # its road is towards -x
					found.guard_rail.append(rail)
		if gone >= next.snow_pole:
			next.snow_pole += 30.0
			for side: float in [-1.0, 1.0]:
				if not open and not _drops(land, at, right * side):
					found.snow_pole.append(stand.call(side * 4.3, ahead))
		if gone >= next.power_pole:
			next.power_pole += POLES
			var pole: Transform3D = stand.call(LINE_ASIDE, ahead)
			if open or pole.origin.y < 0.5:
				last_pole = Vector3.INF
			else:
				found.power_pole.append(pole)
				if last_pole != Vector3.INF: # the wires are 1 m long along z
					var way := pole.origin - last_pole
					var across := Vector3.UP.cross(way).normalized()
					found.wires.append(Transform3D(Basis(across, Vector3.UP, way), last_pole))
				last_pole = pole.origin
		if gone >= next.other:
			next.other += 110.0
			var luck := RandomNumberGenerator.new()
			luck.seed = roundi(gone)
			if open:
				continue
			var side := 1.0 if luck.randf() < 0.5 else -1.0
			var chance := luck.randf()
			if chance < 0.3:
				found.bale.append_array(_bales(land, at, right * side, ahead, luck))
			elif chance < 0.45:
				found.mailboxes.append(stand.call(side * 4.9, -right * side))
			elif chance < 0.53:
				found.road_sign.append(stand.call(5.4, -ahead)) # read by those who drive up the valley
	return found


static func _drops(land: FortunLand, at: Vector3, out: Vector3) -> bool:
	var beyond := at + out * DROP_ASIDE
	var low := land.height_at(beyond.x, beyond.z)
	return low <= 0.3 or low < land.height_at(at.x, at.z) - DROP


## Some bales in a row on a field that is flat and open, else none.
static func _bales(land: FortunLand, at: Vector3, out: Vector3, ahead: Vector3, luck: RandomNumberGenerator) -> Array[Transform3D]:
	var bales: Array[Transform3D] = []
	var first := at + out * luck.randf_range(28.0, 60.0)
	for i in luck.randi_range(4, 9):
		var spot := first + ahead * (i * luck.randf_range(6.0, 9.0)) + out * luck.randf_range(-2.0, 2.0)
		spot.y = land.height_at(spot.x, spot.z)
		var slope := Vector2(land.height_at(spot.x + 4.0, spot.z) - spot.y, land.height_at(spot.x, spot.z + 4.0) - spot.y).length() / 4.0
		if spot.y > 1.0 and slope < FLAT and land.wood_at(spot.x, spot.z) < 0.1 and not land.building_at(spot + Vector3.UP):
			bales.append(Transform3D(Basis(Vector3.UP, luck.randf() * TAU), spot))
	return bales
