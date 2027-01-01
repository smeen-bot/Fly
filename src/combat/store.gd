class_name Store
extends Node3D
## Something under a wing with weight and drag of its own that is not a weapon: a fuel tank or a rocket pod. Its mesh is its child Model.

## Kilograms empty, square metres of drag, and kilograms of fuel it holds.
var mass := 0.0
var drag_area := 0.0
var fuel := 0.0
## Flares it adds to the jet's own.
var flares := 0
