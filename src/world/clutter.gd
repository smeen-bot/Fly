class_name Clutter
## Small things that people leave around buildings and roads, each kind drawn many at a time, and marks projected on what is there.
## The models are in assets/models/clutter, built by tools/models/build_airbase.gd.
## shortcut: nothing collides with them, add them to building_at() if taxiing through a container starts to matter.

const MODELS := "res://assets/models/clutter/"
const DECALS := "res://assets/textures/decals/"
## Drawn in squares this wide, in metres.
const CHUNK := 400.0
## Paint for the models that are built white.
const PAINTS: Dictionary[String, Array] = {
	"container": [Color("#7a3527"), Color("#3c5a72"), Color("#4d5b45"), Color("#8b8d88"), Color("#a06a25")],
	"car": [Color("#2a2c2f"), Color("#8f9394"), Color("#b5b6b2"), Color("#3a4a5e"), Color("#6b2623"), Color("#55595b")],
	"van": [Color("#b5b6b2"), Color("#4d5b45"), Color("#b5b6b2")],
	"skip": [Color("#3d5a46"), Color("#97661f")],
	"barrier": [Color("#8f8e86"), Color("#7e7d76")],
}


## Puts a kind of thing at all of these places, seen from this many metres away.
static func scatter(to: Node3D, kind: String, places: Array[Transform3D], seen: float) -> Array[MultiMeshInstance3D]:
	var chunks: Dictionary[Vector2i, Array] = {}
	for place in places:
		chunks.get_or_add(Vector2i((Vector2(place.origin.x, place.origin.z) / CHUNK).floor()), []).append(place)
	var nodes: Array[MultiMeshInstance3D] = []
	for key in chunks:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = PAINTS.has(kind)
		many.mesh = load(MODELS + kind + ".res")
		many.instance_count = chunks[key].size()
		for i in many.instance_count:
			var place: Transform3D = chunks[key][i]
			many.set_instance_transform(i, place)
			if many.use_colors:
				many.set_instance_color(i, PAINTS[kind][hash(Vector2i(roundi(place.origin.x), roundi(place.origin.z))) % PAINTS[kind].size()])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.visibility_range_end = seen + CHUNK * 0.5
		to.add_child(node)
		nodes.append(node)
	return nodes


## Projects a picture down its frame's own -Y, this wide and high in metres. The picture's top is towards the frame's -Z.
static func mark(to: Node3D, picture: String, at: Transform3D, size: Vector2, seen := 220.0, reach := 0.5) -> void:
	var decal := Decal.new()
	decal.texture_albedo = load(DECALS + picture + ".png")
	decal.size = Vector3(size.x, reach, size.y)
	decal.transform = at
	decal.upper_fade = 0.0 # the same strength through the whole box
	decal.lower_fade = 0.0
	decal.normal_fade = 0.6
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = seen * 0.75
	decal.distance_fade_length = seen * 0.25
	to.add_child(decal)


## The frame of a mark on a wall, for a wall's frame that faces its own -z.
static func on_wall(wall: Transform3D, at: Vector3) -> Transform3D:
	return wall * Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), at)
