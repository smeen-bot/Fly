class_name TreePicture
extends Resource
## A tree seen from GRID x GRID sides, from a little below to straight above, for drawing it far away.
## Made by tools/models/trees.gd. From PelvisBass' Godot-Experiments, MIT, changed: see CREDITS.md.

## The shaders have the same number.
const GRID := 12

## The ball around the tree that the pictures were taken from.
@export var center := Vector3.ZERO
@export var radius := 1.0
## Colour, with what is empty transparent.
@export var albedo: Texture2D
## Which way the surface faces, and how deep it lies in the alpha.
@export var normal_depth: Texture2D
## Occlusion, roughness, and 1 for needles or twigs.
@export var surface: Texture2D
