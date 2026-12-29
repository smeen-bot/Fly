class_name RealLand
extends Resource
## A real place for Terrain to show, made by tools/maps/build.gd. The pictures have a pixel for each of the terrain's finer
## points, Terrain.FINE_WIDTH along each side.

## Metres above the sea, below 0 on its floor.
@export var heights: Image
## Colour of the ground. The alpha is Terrain3D's: 0.5 is as rough as the texture, less is shinier.
@export var ground: Image
## Share of the ground that woods cover.
@export var woods: Image
## Six numbers for each building: x, z, turn in radians, length, width and height.
@export var buildings: PackedFloat32Array
