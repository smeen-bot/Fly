class_name FortunRows
extends Resource
## The four rows of FortunLand, made by tools/maps/fortun.py and tools/maps/build_fortun.gd. The first is the real valley from
## Skjolden to Fortun and up Fortunsdalen. Everything is measured from its row's corner.

## Heights, ground and woods have FortunLand.POINTS pixels, and repeat after them.
@export var rows: Array[RealLand] = []
## The road through each row as x and z, up the valley, from the start of the shared stretch to the end of the next one.
@export var roads: Array[PackedVector2Array] = []
## The rivers and streams of each row, one after the other and each down its course: x, height of the water, z, and metres from the
## middle to the banks. That is 0 where the road goes over the water, and at the last point of each river.
@export var rivers: Array[PackedVector4Array] = []
## The road strip in the first row: x, height and z of its middle, and degrees from the map's north.
@export var strip := Vector4.ZERO
