class_name PartSpec
extends Resource
## One part of an aircraft that can be shot to pieces: a slab seen from above, between two heights.
## Metres in the aircraft's own axes: x right, y up, z aft.

@export var title: String
## War Thunder's hit points, and the share of a hit's damage the part takes.
@export var hit_points: float = 20.0
@export var toughness: float = 1.0
## Its corners from above (x, z). Must not cross the middle if mirrored.
@export var outline: PackedVector2Array
@export var low: float
@export var high: float
## Describes the right side; there is another on the left. Their titles end in Right and Left.
@export var mirrored := false
## Hidden under the skin.
@export var inside := false
