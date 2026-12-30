class_name FortunHud
extends Hud
## The HUD in the looping valley, where home is the highway strip: the copy of it that is nearest.

## Where the strip is now, given by FortunValley.
var strip := Vector3.ZERO


func _base() -> Vector3:
	return strip


func _base_name() -> String:
	return "Road strip"
