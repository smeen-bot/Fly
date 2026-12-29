class_name CoastRoad
## Road 510 behind the beaches of Jæren, which the enemy takes towards Sola in Hold the Line (src/game/hold_the_line.gd).
## Apart from the mission, because the forest and the city keep off it and must not depend on aircraft.

## The way north as x and z on the map, ending at the friendly line: road 510 where it runs behind Bore beach.
## It cuts one bend, where the road lies on the shore of a pond.
const ROUTE: Array[Vector2] = [Vector2(-17569, 13782), Vector2(-17600, 13650), Vector2(-17595, 13512), Vector2(-17394, 12588),
		Vector2(-17675, 12358), Vector2(-18038, 11882), Vector2(-18105, 11760), Vector2(-18120, 11600), Vector2(-18059, 11255),
		Vector2(-17941, 10981)]
## Nothing stands or grows this close to the route, nor this close to the line at its end, in metres.
const CLEAR := 50.0
const LINE_CLEAR := 170.0


## True within margin metres of the ground that the column and the line need.
static func is_near(at: Vector2, margin := 0.0) -> bool:
	if at.distance_to(ROUTE[-1]) < LINE_CLEAR + margin:
		return true
	for i in ROUTE.size() - 1:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, ROUTE[i], ROUTE[i + 1])) < CLEAR + margin:
			return true
	return false


## The route from one distance along it to another, moved aside metres to the right.
static func lane(from: float, to: float, aside: float) -> Array[Vector2]:
	var way: Array[Vector2] = []
	var gone := 0.0
	for i in ROUTE.size() - 1:
		var ahead := ROUTE[i].direction_to(ROUTE[i + 1])
		var stretch := ROUTE[i].distance_to(ROUTE[i + 1])
		var right := ahead.orthogonal() * -aside
		if from >= gone and from < gone + stretch:
			way.append(ROUTE[i] + ahead * (from - gone) + right)
		if to <= gone + stretch:
			way.append(ROUTE[i] + ahead * (to - gone) + right)
			break
		gone += stretch
		if from < gone: # the corner where this lane's two sides meet
			var next := ROUTE[i + 1].direction_to(ROUTE[i + 2])
			var across := (ahead + next).normalized().orthogonal()
			way.append(ROUTE[i + 1] - across * aside / across.dot(ahead.orthogonal()))
	return way


## Metres from the start of the route to the line.
static func length() -> float:
	var total := 0.0
	for i in ROUTE.size() - 1:
		total += ROUTE[i].distance_to(ROUTE[i + 1])
	return total
