class_name Cockpit
extends CanvasLayer
## The F-16AM's cockpit as the pilot sees it, drawn over the world while the player sits in it. The model is assets/models/f16am_665/f16am_665_cockpit.gltf.
## It stands still in a small 3D world of its own, whose axes are the aircraft's, and only the pilot's head moves in it. In the game's world
## it would shimmer: near the airbase, 16 km from the origin, positions are only good to a millimetre or two, which is 1.5 pixels this close.

const GLASS := preload("res://src/game/hud_glass.gdshader")
## Speeds in knots and the degrees the dial turns to for them. The same as SPEED in tools/models/f16am_665/panels.py.
const SPEED_DIAL: PackedVector2Array = [Vector2(0, 0), Vector2(100, 40), Vector2(200, 120), Vector2(400, 216), Vector2(600, 276), Vector2(850, 340)]
## Mach numbers and the degrees their scale turns back under the airspeed needle, which then points at the right one. The same as MACH there.
const MACH_DIAL: PackedVector2Array = [Vector2(0, 0), Vector2(0.5, 60), Vector2(1.0, 130), Vector2(1.5, 200), Vector2(2.0, 262), Vector2(2.5, 318)]
## Degrees the altimeter's needle turns per foot: once round for a thousand.
const NEEDLE := 0.36
## The altimeter's drums: feet for each digit, and over how many feet before the next one it rolls on.
const DRUMS := {"Hundreds": Vector2(100, 10), "Thousands": Vector2(1000, 25), "TenThousands": Vector2(10000, 25)}

## How bright the screens and the light inside are.
@export var screen_brightness := 1.3
@export var sun_share := 0.6

var _pilot: PlayerPilot
var _sun: DirectionalLight3D
var _rest: Dictionary[String, Basis] = {}
var _drums: Dictionary[String, StandardMaterial3D] = {}

@onready var _view: SubViewport = $View
@onready var _light: Environment = $View/Environment.environment
@onready var _model: Node3D = $View/Model
@onready var _hud: CockpitHud = $HudPicture/Hud
@onready var _scope: RadarScope = $RadarPicture/Scope


## Shows the cockpit of the aircraft this pilot flies, lit by the world's sun and sky.
func begin(pilot: PlayerPilot, sun: DirectionalLight3D, sky: Sky) -> void:
	_pilot = pilot
	_sun = sun
	_light.sky = sky


func _ready() -> void:
	for part: String in ["Airspeed", "Mach", "Altitude", "Horizon", "Bank"]:
		_rest[part] = _part(part).basis
	for part: String in DRUMS:
		_drums[part] = _part(part).get_active_material(0).duplicate()
		_part(part).material_override = _drums[part]
	var glass := ShaderMaterial.new()
	glass.shader = GLASS
	glass.set_shader_parameter("picture", $HudPicture.get_texture())
	glass.set_shader_parameter("half_width", tan(deg_to_rad(_hud.field) * 0.5))
	glass.set_shader_parameter("middle", tan(deg_to_rad(_hud.middle)))
	_part("HudGlass").material_override = glass
	# Like two of War Thunder's four pages: the radar, and the HUD once more.
	_light_up("MfdLeft", $RadarPicture)
	_light_up("MfdRight", $HudPicture)
	$Picture.texture = _view.get_texture()
	_switch(false)


func _process(_delta: float) -> void:
	var on := _pilot != null and _pilot.inside()
	if on != visible:
		_switch(on)
	if not on:
		return
	_hud.aircraft = _pilot.aircraft
	_scope.aircraft = _pilot.aircraft
	_scope.queue_redraw()
	if _view.size != get_window().size:
		_view.size = get_window().size
	# As sharp as it is on the glass, so that thin lines do not break up.
	var across := _view.size.y * tan(deg_to_rad(_hud.field) * 0.5) / tan(deg_to_rad(_pilot.fov) * 0.5)
	var wanted := Vector2i.ONE * clampi(nearest_po2(ceili(across)), 256, 2048)
	if $HudPicture.size != wanted:
		$HudPicture.size = wanted
	_hud.on_screen = across / wanted.x
	$View/Eye.transform = _pilot.head
	$View/Eye.fov = _pilot.fov
	var here := _pilot.aircraft.get_global_transform_interpolated().basis.orthonormalized()
	$View/Sun.basis = here.inverse() * _sun.global_basis
	$View/Sun.light_color = _sun.light_color
	$View/Sun.light_energy = _sun.light_energy * sun_share
	_light.sky_rotation = here.inverse().get_euler()
	_set_gauges(_pilot.aircraft.model, here)


## A value read off a curve of points.
static func dial(curve: PackedVector2Array, value: float) -> float:
	for i in range(1, curve.size()):
		if value < curve[i].x:
			return remap(value, curve[i - 1].x, curve[i].x, curve[i - 1].y, curve[i].y)
	return curve[-1].y


## The digit a drum shows at a height in feet, with a fraction while it rolls on to the next.
static func drum(feet: float, digit: Vector2) -> float:
	var whole := floorf(feet / digit.x)
	return whole + maxf(feet - (whole + 1.0) * digit.x + digit.y, 0.0) / digit.y


func _part(title: String) -> MeshInstance3D:
	return _model.find_child(title)


func _switch(on: bool) -> void:
	visible = on
	for picture: SubViewport in [$HudPicture, $RadarPicture, _view]:
		picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _light_up(screen: String, picture: SubViewport) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = picture.get_texture()
	material.albedo_color = Color.WHITE * screen_brightness
	_part(screen).material_override = material


## Each part turns in axes of its own: x out of the panel, y right, z up.
func _set_gauges(model: FlightModel, axes: Basis) -> void:
	var feet := maxf(model.position.y, 0.0) * CockpitHud.FEET
	var needle := dial(SPEED_DIAL, model.indicated_speed() * CockpitHud.KNOTS)
	_turn("Airspeed", Basis(Vector3.LEFT, deg_to_rad(needle)))
	_turn("Mach", Basis(Vector3.LEFT, deg_to_rad(needle - dial(MACH_DIAL, model.velocity.length() / FlightModel.SPEED_OF_SOUND))))
	_turn("Altitude", Basis(Vector3.LEFT, deg_to_rad(fmod(feet, 1000.0) * NEEDLE)))
	var bank := Basis(Vector3.RIGHT, atan2(-axes.x.y, axes.y.y))
	_turn("Bank", bank)
	_turn("Horizon", bank * Basis(Vector3.UP, asin(clampf(-axes.z.y, -1.0, 1.0))))
	for part in _drums:
		_drums[part].uv1_offset.y = (drum(feet, DRUMS[part]) - 1.0) * 0.1 # the model shows ones
	_part("GearLights").visible = model.gear < 1.0 # dark glass over lights that are painted lit


func _turn(part: String, by: Basis) -> void:
	_part(part).basis = _rest[part] * by
