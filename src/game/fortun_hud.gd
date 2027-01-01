class_name FortunHud
extends Hud
## The HUD in the looping valley, where home is the highway strip. Only what is in the player's own row is marked.

## Where the nearest copy of the strip is now, given by FortunValley.
var strip := Vector3.ZERO


## Not on other copies of the row either, which lie over the mountains.
func _is_marked(there: Vector3) -> bool:
	return FortunLand.copy_at(there) == FortunLand.copy_at(player.aircraft.model.position)


## The strip in the player's own row, or the nearest copy from other rows.
func _base() -> Vector3:
	var here := player.aircraft.model.position
	if FortunLand.row_at(here) != FortunLand.row_at(strip):
		return strip
	var by := FortunLand.copy_at(here) - FortunLand.copy_at(strip)
	return strip + Vector3(by.x * FortunLand.PERIOD.x, 0.0, by.y * FortunLand.PERIOD.y)


func _base_name() -> String:
	return "Road strip"
