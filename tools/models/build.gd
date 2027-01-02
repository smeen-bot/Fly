extends SceneTree
## Builds the MiG-29, Tu-95MS, weapon, pod and ground target meshes in assets/models from the measurements below.
## Run: Godot --headless --path . -s res://tools/models/build.gd   (add "-- airbase" for only the airbase's buildings, "-- stores" for only _stores())
## Shapes were measured by eye from drawings and photos on Wikimedia Commons (the MiG-29, Tu-95MS and AA-11 line drawings,
## and a photo of an AIM-9M); no one else's model or texture is used. The newer vehicles (from the BMP-2MD
## to the NASAMS) were shaped from published sizes and memory of their looks, not from drawings. The nose points to -z. The MiG-29's paint
## is assets/models/mig29.svg, whose layout is in _mig_uv(), and the Tu-95MS's tu95.svg, laid out in _bear_uv().
## The weapons wear the F-16AM's repeating paint. After a change to STENCILS run paint_stencils.py beside this file and import first.
## "-- weapons" builds only them, with the pods, racks and tanks.

const OUT := "res://assets/models/"
## The MiG-29's tables are in drawing units; this makes the wingspan 11.36 m.
const MIG_SCALE := 0.9525
## The Tu-95MS's are pixels of its drawing, measured from the middle of the wing. This makes the wingspan 50 m.
const BEAR_SCALE := 0.0526
const BEAR_PALE := Color("#8c9196")
const BEAR_FRAME := Color("#4a5563")
const BEAR_DARK := Color("#3f464f")
const DARK := Color("#17191c")
## Colours and scans of the airbase's buildings.
const TEXTURES := "res://assets/textures/airbase/"
const PALE := Color("#7e8182")
const GREENISH := Color("#555c54")
const DOOR := Color("#59655c")
const DARK_STEEL := Color("#343a3f")

## What is written on the weapons, each on a row of its own in stencils.png. In words of our own where the real text is not known.
const STENCILS: PackedStringArray = [
	"GUIDED MISSILE, INTERCEPT-AERIAL, AIM-9M", "GUIDED MISSILE, INTERCEPT-AERIAL, AIM-120B", "GUIDED MISSILE, AIR TO SURFACE, AGM-65",
	"ROCKET MOTOR   WARNING   EXPLOSIVE", "WARHEAD, HIGH EXPLOSIVE", "BOMB, GENERAL PURPOSE, 500 LB, MK 82", "BOMB, GENERAL PURPOSE, 2000 LB, MK 84",
	"GUIDANCE KIT   NO PUSH   NO STEP", "DISPENSER AND BOMB, AIRCRAFT, CBU-87/B", "BOMB, CLUSTER, BL755", "BOMB, FIRE, BLU-27/B", "GBU-39/B",
	"PENGUIN   AGM-119", "ROCKET LAUNCHER, 19 TUBES, 2.75 IN", "FUEL TANK, EXTERNAL, 300 GAL", "P-73   04-28", "P-77   11-17", "LASER   DO NOT LOOK INTO WINDOW"]
## Rows on that sheet, which is square, and how wide a letter is for the height of a row. paint_stencils.py reads both.
const ROWS := 32
const LETTER := 0.5

## One entry for each surface: corner positions, normals, colours and UVs of its triangles.
var _surfaces := {}
## Finds a point's place on the paint of the aircraft being built.
var _uv := _mig_uv


func _init() -> void:
	if "weapons" in OS.get_cmdline_user_args():
		_weapons()
		quit()
		return
	if "stores" in OS.get_cmdline_user_args():
		_stores()
		quit()
		return
	_airbase()
	if "airbase" in OS.get_cmdline_user_args():
		quit()
		return
	_mig29()
	_tu95()
	_tu95_propeller()
	_tu95_tail_guns()
	_weapons()
	_tank()
	_ifv("ifv", Color("#666a50"))
	_ifv("bmp2md", Color("#4b5740"))
	_btr82a()
	_tunguska()
	_pantsir()
	_tor()
	_leopard("leopard2a4no", Color("#4d5743"), false)
	_leopard("strv122", Color("#475139"), true)
	_cv90("cv9030n", Color("#4d5743"), false)
	_cv90("cv9040", Color("#475139"), true)
	_nasams()
	_sam()
	_warehouse()
	_fuel_tank()
	_ammunition()
	quit()


## Everything the aircraft carry.
func _weapons() -> void:
	_aim9m()
	_r73()
	_aim120()
	_r77()
	_agm65d()
	_gbu62()
	_targeting_pod()
	_pylon()
	_triple_rack()
	_stores()


# --- MiG-29 ---

func _mig29() -> void:
	# Nose, cockpit and spine: z, half width, top, bottom, squareness.
	var fuselage := []
	for r: Array in [[-8.85, 0.05, -0.26, -0.36, 2.0], [-8.6, 0.15, -0.16, -0.42, 2.0], [-8.3, 0.26, -0.02, -0.48, 2.0],
			[-8.0, 0.335, 0.1, -0.53, 2.0], [-7.5, 0.415, 0.25, -0.565, 2.0], [-7.05, 0.45, 0.35, -0.565, 2.0],
			[-6.5, 0.465, 0.47, -0.55, 2.0], [-5.8, 0.49, 0.62, -0.51, 2.1], [-5.2, 0.5, 0.68, -0.49, 2.3],
			[-4.5, 0.5, 0.74, -0.46, 2.4], [-3.8, 0.49, 0.82, -0.44, 2.4], [-3.36, 0.47, 0.87, -0.43, 2.4],
			[-3.24, 0.46, 1.13, -0.43, 2.2], [-2.5, 0.43, 1.03, -0.43, 2.1], [-1.5, 0.39, 0.84, -0.4, 2.0],
			[-0.5, 0.36, 0.68, -0.38, 2.0], [0.0, 0.34, 0.61, -0.36, 2.0], [1.0, 0.31, 0.5, -0.35, 2.0],
			[2.0, 0.29, 0.42, -0.34, 2.0], [3.5, 0.27, 0.35, -0.33, 2.0], [5.0, 0.24, 0.22, -0.3, 2.0]]:
		fuselage.append(_ring(r[0], 0.0, r[1], r[2], r[3], r[4], 28))
	_add("paint", _loft(fuselage))
	# The flat body and leading edge extensions: z, half width, edge height, top, bottom.
	var body := []
	for r: Array in [[-5.7, 0.47, 0.0, 0.12, -0.12], [-5.0, 0.64, 0.02, 0.22, -0.16], [-4.0, 0.95, 0.04, 0.31, -0.24],
			[-3.0, 1.25, 0.05, 0.38, -0.3], [-2.0, 1.5, 0.05, 0.42, -0.34], [-1.3, 1.64, 0.04, 0.42, -0.36],
			[-0.7, 1.73, 0.02, 0.42, -0.38], [0.2, 1.74, 0.0, 0.4, -0.4], [1.5, 1.74, -0.02, 0.36, -0.4],
			[3.0, 1.72, -0.05, 0.3, -0.38], [4.3, 1.66, -0.06, 0.23, -0.34], [5.2, 1.52, -0.06, 0.13, -0.28]]:
		body.append(_lens(r))
	_add("paint", _loft(body))
	# The flat tail between the engines.
	var beaver := []
	for r: Array in [[3.0, 0.4, 0.2, -0.5], [5.2, 0.38, 0.14, -0.5], [6.0, 0.35, 0.02, -0.38], [6.15, 0.3, -0.05, -0.3]]:
		beaver.append(_ring(r[0], 0.0, r[1], r[2], r[3], 5.0, 20))
	_add("paint", _loft(beaver))
	_canopy()
	_pair(_nacelle)
	_pair(_wing)
	_pair(_tail)
	# Pitot, infrared ball beside it, and the aerial on the spine.
	_add("detail", _loft([_ring(-9.98, 0.0, 0.008, -0.434, -0.45, 2.0, 8), _ring(-9.35, 0.0, 0.02, -0.36, -0.4, 2.0, 8),
			_ring(-8.8, 0.0, 0.055, -0.255, -0.365, 2.0, 8)]), Color("#8c9196"))
	_add("detail", _turn(Vector3(0.17, 0.56, -5.98),
			[[-0.13, 0.0], [-0.11, 0.07], [-0.05, 0.12], [0.03, 0.13], [0.25, 0.1], [0.45, 0.0]], 14), Color("#1d2226"))
	_add("detail", _blade([[Vector3(0, 0.9, -2.4), Vector3(0, 0.9, -2.15), 0.02], [Vector3(0, 1.36, -2.03), Vector3(0, 1.36, -1.96), 0.01]],
			Vector3.RIGHT), DARK)

	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load(OUT + "mig29.svg")
	paint.metallic = 0.1
	paint.roughness = 0.55
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.09, 0.1, 0.1)
	glass.metallic = 0.7
	glass.roughness = 0.1
	_save("mig29", {"paint": paint, "detail": _vertex_paint(0.35, 0.45), "glass": glass}, MIG_SCALE)


func _canopy() -> void:
	var glass := []
	for r: Array in [[-5.86, 0.08, 0.61], [-5.72, 0.27, 0.71], [-5.4, 0.38, 0.88], [-4.92, 0.425, 1.14], [-4.5, 0.43, 1.245],
			[-4.1, 0.425, 1.265], [-3.7, 0.41, 1.225], [-3.24, 0.385, 1.14]]:
		glass.append(_ring(r[0], 0.0, r[1], r[2], 0.1, 2.3, 24))
	_add("glass", _loft(glass))
	for r: Array in [[-4.96, -4.86, 0.44, 1.135, 1.18], [-3.36, -3.22, 0.405, 1.18, 1.155]]:
		_add("detail", _loft([_ring(r[0], 0.0, r[2], r[3], 0.1, 2.3, 24), _ring(r[1], 0.0, r[2], r[4], 0.1, 2.3, 24)]), Color("#4a5563"))


## Right-hand engine: intake with its slanted mouth, duct, and nozzle.
func _nacelle() -> Array:
	var outer := []
	# z of the top edge, centre, half width, top, bottom, squareness, how far back it slants for each unit down.
	for r: Array in [[-2.97, 0.83, 0.38, -0.27, -1.03, 9.0, 1.74], [-2.0, 0.84, 0.4, -0.27, -1.2, 7.0, 0.95],
			[-0.9, 0.85, 0.44, -0.2, -1.21, 5.5, 0.2], [0.2, 0.86, 0.47, -0.05, -1.17, 4.2, 0.0], [1.4, 0.88, 0.51, 0.1, -1.12, 3.2, 0.0],
			[2.7, 0.9, 0.54, 0.24, -1.07, 2.6, 0.0], [3.8, 0.92, 0.55, 0.27, -1.03, 2.2, 0.0], [4.7, 0.93, 0.55, 0.2, -0.98, 2.0, 0.0],
			[5.3, 0.93, 0.53, 0.14, -0.91, 2.0, 0.0]]:
		outer.append(_ring(r[0], r[1], r[2], r[3], r[4], r[5], 28, r[6]))
	var lip := _ring(-2.97, 0.83, 0.35, -0.3, -1.0, 9.0, 28, 1.74)
	var pieces := [["paint", _loft(outer, false), Color.WHITE], ["detail", _loft([outer[0], lip], false, true), Color("#6b7684")],
			["detail", _loft([lip, _ring(-1.2, 0.85, 0.33, -0.33, -0.98, 5.0, 28), _ring(0.4, 0.87, 0.32, -0.3, -0.95, 2.0, 28)], true, true), DARK]]
	# Nozzle: a heat-stained ring, then dark petals round a black throat.
	var centre := Vector3(0.93, -0.385, 0.0)
	pieces.append(["detail", _turn(centre, [[5.2, 0.525], [5.5, 0.535], [5.76, 0.52]], 28), Color("#59585a")])
	var petals := _turn(centre, [[5.76, 0.52], [6.2, 0.51], [6.55, 0.47]], 28)
	pieces.append(["petals", petals, Color.WHITE])
	pieces.append(["detail", _turn(centre, [[6.55, 0.47], [6.55, 0.44], [6.1, 0.4], [5.6, 0.36], [5.6, 0.0]], 28), Color("#0c0d0f")])
	return pieces


## Right-hand wing, with its three pylons.
func _wing() -> Array:
	var stations := []
	for r: Array in [[1.5, -0.93, 3.65, 0.22], [3.3, 0.72, 3.99, 0.17], [5.13, 2.4, 4.31, 0.1], [5.45, 2.72, 4.37, 0.09],
			[5.7, 3.04, 4.41, 0.07], [5.85, 3.36, 4.43, 0.05], [5.94, 3.8, 4.38, 0.01]]:
		var y: float = -0.05 - (r[0] - 1.73) * 0.042
		stations.append([Vector3(r[0], y, r[1]), Vector3(r[0], y, r[2]), r[3]])
	var pieces := [["paint", _blade(stations, Vector3.UP), Color.WHITE]]
	# The outermost holds the R-73: the scene puts it 4.6 m out and 0.4 m down.
	for r: Array in [[4.83, 0.0, 0.0, 1.2], [3.72, -1.0, 0.045, 1.65], [2.62, -2.0, 0.09, 1.65]]:
		var rings := []
		for p: Array in [[r[3], 0.012, -0.2, -0.25], [r[3] + 0.4, 0.055, -0.17, -0.325], [3.3, 0.06, -0.17, -0.335], [3.75, 0.02, -0.2, -0.28]]:
			rings.append(_ring(p[0] + r[1], r[0], p[1], p[2] + r[2], p[3] + r[2], 6.0, 12))
		pieces.append(["paint", _loft(rings), Color.WHITE])
	return pieces


## Right-hand fin with its forward extension, tailplane, and the boom that carries both.
func _tail() -> Array:
	var fin := []
	for r: Array in [[-0.08, 1.9, -0.08, 6.45, 0.15], [0.32, 2.55, 0.32, 6.47, 0.13], [0.66, 3.75, 0.55, 6.6, 0.12],
			[1.7, 4.89, 1.7, 6.69, 0.09], [2.5, 5.77, 2.4, 6.65, 0.06], [2.79, 6.09, 2.56, 6.65, 0.03]]:
		fin.append([Vector3(1.7 + r[0] * 0.105, r[0], r[1]), Vector3(1.7 + r[2] * 0.105, r[2], r[3]), r[4]])
	var plane := []
	for r: Array in [[1.6, 4.36, 7.0, 0.13], [3.75, 6.87, 7.98, 0.06], [3.9, 7.08, 7.97, 0.045], [3.98, 7.38, 7.8, 0.01]]:
		var y: float = -0.12 - (r[0] - 1.6) * 0.06
		plane.append([Vector3(r[0], y, r[1]), Vector3(r[0], y, r[2]), r[3]])
	var boom := []
	for r: Array in [[2.4, 1.7, 0.04, 0.0, -0.1], [3.4, 1.7, 0.14, 0.08, -0.22], [4.8, 1.69, 0.2, 0.1, -0.28],
			[5.9, 1.7, 0.17, 0.06, -0.26], [6.5, 1.71, 0.1, 0.0, -0.2], [6.78, 1.71, 0.02, -0.07, -0.13]]:
		boom.append(_ring(r[0], r[1], r[2], r[3], r[4], 2.6, 14))
	var extension := []
	for r: Array in [[0.3, 0.02, 0.02], [0.7, 0.07, 0.26], [2.4, 0.08, 0.3], [3.4, 0.05, 0.25]]:
		extension.append(_ring(r[0], 1.62, r[1], r[2], -0.08, 4.0, 12))
	# Radar warning fairing at the back of the fin.
	var fairing := []
	for r: Array in [[5.95, 0.005], [6.15, 0.05], [6.6, 0.05], [6.92, 0.01]]:
		fairing.append(_ring(r[0], 1.92, r[1], 2.09 + r[1], 2.09 - r[1], 2.0, 8))
	return [["paint", _blade(fin, Vector3.RIGHT), Color.WHITE], ["paint", _blade(plane, Vector3.UP), Color.WHITE],
			["paint", _loft(boom), Color.WHITE], ["paint", _loft(extension), Color.WHITE], ["detail", _loft(fairing), Color("#8c9196")]]


# --- Tu-95MS ---

func _tu95() -> void:
	_uv = _bear_uv
	# z, half width, top, bottom. The nose is a deep radome under a blunt upper bulge.
	var fuselage := []
	for r: Array in [[-410, 1, -9, -13], [-408, 7, -4, -17], [-404, 12, 4, -19.5], [-396, 16.5, 9.5, -22], [-381, 20.5, 13.5, -24],
			[-363, 23.5, 17, -25.5], [-347, 25.3, 18.5, -26], [-336, 26, 25, -26], [-326, 26, 27, -26], [-200, 26, 27, -26], [90, 26, 27, -26],
			[146, 23, 27, -23], [210, 18, 27, -18], [325, 13, 24.5, -9], [400, 10.5, 23, -4.5], [428, 9.5, 22.5, -3], [442, 7.5, 19, -1], [446, 6, 16, 2]]:
		fuselage.append(_ring(r[0], 0.0, r[1], r[2], r[3], 2.1, 40))
	_add("paint", _loft(fuselage))
	_bear_cockpit()
	# Tail gunner: glass at the very end, twin guns and the radar above and below.
	_add("glass", _loft([_ring(436, 0.0, 8.9, 19.5, 5, 2.3, 20), _ring(447, 0.0, 6.6, 17, 5, 2.3, 20), _ring(452, 0.0, 3.0, 13, 7, 2.0, 20)]))
	for frame: Array in [[437.0, 9.1, 19.8], [446.2, 7.0, 17.3]]:
		_add("detail", _loft([_ring(frame[0], 0.0, frame[1], frame[2], 4.0, 2.3, 20), _ring(frame[0] + 1.2, 0.0, frame[1] - 0.2, frame[2] - 0.3, 4.2, 2.3, 20)]), BEAR_FRAME)
	_add("detail", _turn(Vector3(0, 5, 438), [[0.0, 0.0], [2.0, 4.5], [10.0, 4.5], [14.0, 0.0]], 14), DARK)
	_add("detail", _loft([_ring(424, 0.0, 1.0, -3.0, -5.0, 2.0, 14), _ring(428, 0.0, 5.0, -2.0, -8.0, 2.4, 14), _ring(438, 0.0, 5.0, -1.0, -8.0, 2.4, 14),
			_ring(441, 0.0, 3.0, -2.0, -6.0, 2.0, 14)]), BEAR_PALE)
	# Fin with its long forward fillet, the warning radar on its tip, and the mast.
	var fin := []
	for r: Array in [[22, 236, 440, 7], [27, 239, 441, 7], [38, 274, 442, 8], [44, 296, 443, 9], [49, 311, 444.5, 9], [105, 366, 460, 7],
			[158, 417, 474.5, 5], [165, 425, 474, 4], [168.5, 433, 470, 2]]:
		fin.append([Vector3(0, r[0], r[1]), Vector3(0, r[0], r[2]), r[3]])
	_add("paint_wing", _blade(fin, Vector3.RIGHT))
	_add("detail", _turn(Vector3(0, 167.5, 452), [[0.0, 0.0], [3.0, 3.2], [9.0, 5.0], [22.0, 5.0], [28.0, 3.2], [31.0, 0.0]], 16), BEAR_PALE)
	_add("detail", _blade([[Vector3(0, 160, 423), Vector3(0, 160, 425), 1.2], [Vector3(0, 178, 424), Vector3(0, 178, 425), 0.6]], Vector3.RIGHT), DARK)
	# Refuelling probe, off the top of the nose.
	_add("detail", _turn(Vector3(0, 14, -448), [[0.0, 0.0], [1.0, 0.7], [7.0, 0.8], [7.0, 1.5], [9.0, 1.5], [44.0, 1.8], [44.0, 2.5], [49.0, 2.5], [49.0, 2.0], [80.0, 2.2], [96.0, 0.5]], 10), BEAR_FRAME)
	# Along the back: two aerial fairings, the observation domes and a blade aerial.
	for r: Array in [[-10.0, -215.0, -142.0], [10.0, 35.0, 100.0]]:
		_add("paint", _loft([_ring(r[1], r[0], 1.0, 26.0, 20.0, 3.0, 12), _ring(r[1] + 3.0, r[0], 2.0, 30.5, 20.0, 4.0, 12),
				_ring(r[2] - 3.0, r[0], 2.0, 30.5, 20.0, 4.0, 12), _ring(r[2], r[0], 1.0, 26.0, 20.0, 3.0, 12)]))
	for r: Array in [[-248.0, 5.0], [147.0, 6.5], [122.5, 5.0], [110.5, 5.0]]:
		_add("glass", _dome(Vector3(0, 26.3, r[0]), Vector3(r[1], 5.0, r[1])))
		_add("detail", _dome(Vector3(0, 25.6, r[0]), Vector3(r[1] + 1.2, 2.0, r[1] + 1.2)), BEAR_FRAME)
	_add("detail", _blade([[Vector3(0, 26, -312), Vector3(0, 26, -307), 1.2], [Vector3(0, 35, -309), Vector3(0, 35, -306.5), 0.6]], Vector3.RIGHT), BEAR_PALE)
	# Under the belly: the big blister behind the nose, small aerials.
	_add("detail", _dome(Vector3(0, -25, -257), Vector3(13, -6.5, 23)), BEAR_PALE)
	_add("detail", _dome(Vector3(0, -24.5, -361), Vector3(3, -5.0, 4)), BEAR_PALE)
	for r: Array in [[-348.0, -24.0, -33.0], [347.0, -6.0, -16.0]]:
		_add("detail", _blade([[Vector3(0, r[1], r[0]), Vector3(0, r[1], r[0] + 6.0), 1.6], [Vector3(0, r[2], r[0] + 2.0), Vector3(0, r[2], r[0] + 5.0), 0.8]], Vector3.RIGHT), BEAR_FRAME)
	# The fuel pipe from the probe, on the right side only.
	_add("detail", _loft([_ring(-354, 25.3, 0.4, -8.0, -9.0, 2.0, 10), _ring(-349, 25.8, 1.9, -6.5, -10.5, 2.0, 10), _ring(-250, 25.8, 1.9, -7.0, -11.0, 2.0, 10),
			_ring(-245, 25.3, 0.4, -8.5, -9.5, 2.0, 10)]), BEAR_PALE)
	_pair(_bear_side)
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load(OUT + "tu95.svg")
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC # keeps the wing stars sharp from the side
	paint.metallic = 0.15
	paint.roughness = 0.5
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.09, 0.1, 0.1)
	glass.metallic = 0.7
	glass.roughness = 0.1
	_save("tu95", {"paint": paint, "detail": _vertex_paint(0.15, 0.5), "glass": glass}, BEAR_SCALE)


## The stepped cockpit: glass all round, framed, under a solid roof.
func _bear_cockpit() -> void:
	# z, half width, top, bottom.
	var shape := [[-363, 11, 17.3, 8], [-358, 17, 21, 8], [-351, 21, 25.2, 8], [-344, 23.4, 27.2, 8], [-333, 25, 27.8, 8], [-326, 25.3, 27.4, 8]]
	var glass := []
	for r: Array in shape:
		glass.append(_ring(r[0], 0.0, r[1], r[2], r[3], 2.3, 32))
	_add("glass", _loft(glass))
	for frame: Array in [[-362.6, -360.6, 11.8, 17.9, 14.9, 19.7], [-344.6, -343.0, 23.6, 27.4, 23.9, 27.7], [-334.4, -326.0, 25.3, 28.1, 25.7, 27.8]]:
		_add("detail", _loft([_ring(frame[0], 0.0, frame[2], frame[3], 7.6, 2.3, 32), _ring(frame[1], 0.0, frame[4], frame[5], 7.6, 2.3, 32)]), BEAR_FRAME)
	# Bars that run back over the glass, at these places round it.
	for part: float in [0.09, 0.2, 0.34, 0.5, 0.66, 0.8, 0.91]:
		var bars := []
		for r: Array in shape:
			var angle := PI * part
			var across: float = signf(cos(angle)) * pow(absf(cos(angle)), 2.0 / 2.3) * r[1]
			var up := lerpf(r[3], r[2], pow(sin(angle), 2.0 / 2.3) * 0.5 + 0.5)
			bars.append(_ring(r[0], across, 0.55, up + 0.5, up - 0.5, 3.0, 6))
		_add("detail", _loft(bars), BEAR_FRAME)
	_add("detail", _loft([_ring(-347, 0.0, 9.0, 27.0, 20.0, 3.0, 20), _ring(-343, 0.0, 12.0, 28.2, 20.0, 3.0, 20), _ring(-326, 0.0, 13.0, 28.3, 20.0, 3.0, 20)]), BEAR_FRAME)


## Right-hand wing with fences and flap tracks, tailplane, both engines, the wheel pod and the side blisters.
func _bear_side() -> Array:
	var wing := []
	for r: Array in [[0, 6, -218, -29, 25], [26, 5.5, -200, -41, 23], [60, 4.3, -177, -26, 20.5], [120, 2, -136, 1, 17], [210, -1.2, -70, 40, 12.5],
			[298, -4, -5, 80, 9], [400, -7, 63, 125, 6], [462, -8.8, 103, 152.5, 4.2], [471, -9, 112, 156, 3], [475, -9.1, 124, 154, 0.8]]:
		wing.append([Vector3(r[0], r[1], r[2]), Vector3(r[0], r[1], r[3]), r[4]])
	var plane := []
	for r: Array in [[0, 30, 303, 406, 9], [9, 30, 310, 410, 9], [70, 31, 367, 440, 6.5], [133, 32, 426, 475, 4], [139, 32, 434, 477, 2.5], [141, 32, 443, 474, 0.8]]:
		plane.append([Vector3(r[0], r[1], r[2]), Vector3(r[0], r[1], r[3]), r[4]])
	var pieces := [["paint_wing", _blade(wing, Vector3.UP), Color.WHITE], ["paint_wing", _blade(plane, Vector3.UP), Color.WHITE]]
	# Fences: distance out, wing height there, front, back.
	for r: Array in [[171.0, 0.2, -88.0, 18.0], [273.0, -3.2, -18.0, 66.0], [404.0, -7.1, 67.0, 124.0]]:
		var rise := lerpf(10.5, 6.0, (r[0] - 171.0) / 233.0)
		pieces.append(["detail", _blade([[Vector3(r[0], r[1], r[2] + 3.0), Vector3(r[0], r[1], r[3]), 0.8],
				[Vector3(r[0], r[1] + rise, r[2] + 8.0), Vector3(r[0], r[1] + rise * 0.7, r[3] - 2.0), 0.5]], Vector3.RIGHT), BEAR_FRAME])
	# Flap tracks under the rear edge.
	for r: Array in [[151.0, -21.0, 1.0], [207.0, 8.0, -1.2], [254.0, 30.0, -2.6], [305.0, 60.0, -4.2]]:
		pieces.append(["detail", _loft([_ring(r[1], r[0], 0.4, r[2] - 1.5, r[2] - 3.0, 2.0, 10), _ring(r[1] + 8.0, r[0], 1.8, r[2] + 0.5, r[2] - 5.0, 2.0, 10),
				_ring(r[1] + 18.0, r[0], 1.6, r[2] + 1.0, r[2] - 3.5, 2.0, 10), _ring(r[1] + 27.0, r[0], 0.3, r[2] + 0.5, r[2] - 0.5, 2.0, 10)]), BEAR_DARK])
	# The inner engine's fairing runs on behind the wing as the wheel pod.
	var pod := []
	for r: Array in [[-110, 9, -4, -16], [-90, 13, 0, -23], [-60, 15, 2, -28], [0, 15, 3, -28.5], [35, 13, 2, -25], [60, 9, -1.5, -19], [74, 4.5, -5, -13.5], [80, 0.8, -8.5, -10]]:
		pod.append(_ring(r[0], 120.0, r[1], r[2], r[3], 2.3, 24))
	pieces.append(["paint_engine", _loft(pod), Color.WHITE])
	_bear_engine(pieces, 120.0, -9.0, -250.0, 2.0)
	_bear_engine(pieces, 232.0, -6.0, -187.0, -2.0)
	for r: Array in [[-227.0, 25.0, 11.0, 7.0], [146.0, 22.5, -2.0, 10.0]]:
		pieces.append(["glass" if r[0] > 0.0 else "detail", _loft([_ring(r[0] - r[3], r[1], 0.4, r[2] + 0.5, r[2] - 0.5, 2.0, 12), _ring(r[0] - r[3] * 0.6, r[1], 3.5, r[2] + 3.0, r[2] - 3.0, 2.0, 12),
				_ring(r[0] + r[3] * 0.4, r[1], 4.5, r[2] + 3.5, r[2] - 3.5, 2.0, 12), _ring(r[0] + r[3], r[1], 0.4, r[2] + 0.5, r[2] - 0.5, 2.0, 12)]), BEAR_PALE])
	return pieces


## One engine at this place across and up, its spinner's tip at z = tip. The propellers are apart, in the scene.
func _bear_engine(pieces: Array, across: float, up: float, tip: float, wing_height: float) -> void:
	var at := Vector3(across, up, tip)
	pieces.append(["detail", _turn(at, [[0.0, 0.0], [1.5, 2.8], [5.0, 5.4], [11.0, 7.7], [20.0, 8.8], [22.0, 8.8], [22.0, 8.0], [26.0, 8.0], [26.0, 8.8], [38.0, 8.8], [44.0, 9.4]], 24), BEAR_PALE])
	# Ring-shaped intake: a bright lip, dark inside, the drive shaft's cover through the middle.
	pieces.append(["detail", _turn(at, [[43.0, 11.6], [41.2, 12.4], [41.2, 13.0], [43.0, 13.6]], 32), Color("#aab0b5")])
	pieces.append(["detail", _flipped(_turn(at, [[43.0, 11.6], [62.0, 12.0], [62.0, 8.0]], 32)), Color("#0c0d0f")])
	# z behind the tip, half width, top and bottom from the engine's middle. It climbs over the wing's front edge.
	var rise := wing_height - up
	var cowl := []
	for r: Array in [[43, 13.6, 13.6, -13.6], [52, 15.2, 15.0, -15.4], [66, 16.3, 16.2, -17.2], [100, 17.2, 17.0, -18.0], [125, 17.5, 18.0, -18.0],
			[150, 17.0, rise + 12.5, -17.0], [178, 14.5, rise + 12.0, -14.0], [205, 9.0, rise + 9.0, -9.0], [226, 1.0, rise + 3.0, -3.0]]:
		cowl.append(_ring(tip + r[0], across, r[1], up + r[2], up + r[3], 2.2, 32))
	pieces.append(["paint_engine", _loft(cowl, false), Color.WHITE])
	# Oil cooler below, and an exhaust on each side.
	pieces.append(["detail", _loft([_ring(tip + 68, across, 6.0, up - 13, up - 21.5, 3.0, 16), _ring(tip + 72, across, 7.5, up - 13, up - 22.5, 3.0, 16),
			_ring(tip + 90, across, 7.0, up - 13, up - 22.0, 2.6, 16), _ring(tip + 104, across, 3.0, up - 14, up - 18.0, 2.0, 16)]), BEAR_FRAME])
	pieces.append(["detail", _loft([_ring(tip + 67.8, across, 4.8, up - 17.5, up - 20.8, 3.0, 16), _ring(tip + 69, across, 4.8, up - 17.5, up - 20.8, 3.0, 16)]), DARK])
	for side: float in [-1.0, 1.0]:
		pieces.append(["detail", _loft([_ring(tip + 128, across + side * 15.5, 0.6, up - 5.0, up - 7.0, 2.0, 14), _ring(tip + 136, across + side * 16.0, 3.6, up - 2.0, up - 10.5, 2.0, 14),
				_ring(tip + 152, across + side * 16.5, 4.2, up - 2.5, up - 11.5, 2.0, 14)], false), Color("#59585a")])
		pieces.append(["detail", _loft([_ring(tip + 149, across + side * 16.5, 3.5, up - 3.2, up - 10.8, 2.0, 14), _ring(tip + 150, across + side * 16.5, 3.5, up - 3.2, up - 10.8, 2.0, 14)]), Color("#0c0d0f")])


## One propeller of four blades, turning about z towards +y at +x, and the blur its blades trail. The scene mirrors every other one.
func _tu95_propeller() -> void:
	var trail := StandardMaterial3D.new()
	for blade in 4:
		var turn := Basis(Vector3.BACK, TAU * blade / 4.0)
		# Distance out, width, thickness, degrees from the plane it turns in.
		var stations := []
		for r: Array in [[7.0, 3.0, 2.4, 68.0], [12.0, 4.2, 1.9, 62.0], [20.0, 7.0, 1.4, 55.0], [32.0, 7.6, 1.0, 46.0], [43.0, 6.8, 0.7, 40.0], [48.0, 6.0, 0.6, 38.0], [51.0, 4.2, 0.4, 37.0], [52.0, 1.6, 0.2, 37.0]]:
			var half: Vector3 = Vector3(0, cos(deg_to_rad(r[3])), -sin(deg_to_rad(r[3]))) * r[1] * 0.5
			stations.append([turn * (Vector3(r[0], 0, 0) + half), turn * (Vector3(r[0], 0, 0) - half), r[2]])
		var face := turn * Vector3(0, sin(deg_to_rad(50.0)), cos(deg_to_rad(50.0)))
		_add("detail", _blade(stations.slice(0, 6), face), DARK)
		_add("detail", _blade(stations.slice(5), face), Color("#b39433"))
		_add("detail", _blade([[turn * Vector3(5, 1.6, -1.6), turn * Vector3(5, -1.6, 1.6), 3.2], [turn * Vector3(11, 1.4, -1.4), turn * Vector3(11, -1.4, 1.4), 2.6]], face), BEAR_FRAME)
	_save("tu95_propeller", {"detail": _vertex_paint(0.2, 0.45)}, BEAR_SCALE)
	const STEPS := 16
	for blade in 4:
		for step in STEPS:
			var from := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (blade - float(step) / STEPS) / 4.0)
			var to := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (blade - float(step + 1) / STEPS) / 4.0)
			_add("blur", PackedVector3Array([from * 9.0, to * 52.0, to * 9.0, from * 9.0, from * 52.0, to * 52.0]),
					Color(0.09, 0.1, 0.11, lerpf(0.42, 0.06, sqrt(float(step) / STEPS))))
	trail.vertex_color_use_as_albedo = true
	trail.vertex_color_is_srgb = true
	trail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail.cull_mode = BaseMaterial3D.CULL_DISABLED
	_save("tu95_propeller_blur", {"blur": trail}, BEAR_SCALE)


## The tail gunner's twin barrels, pointing along -z from their hinge.
func _tu95_tail_guns() -> void:
	_add("detail", _turn(Vector3.ZERO, [[-5.0, 0.0], [-4.0, 2.6], [0.0, 4.0], [3.0, 2.6], [4.0, 0.0]], 14), BEAR_FRAME)
	for gun: float in [-1.6, 1.6]:
		_add("detail", _turn(Vector3(gun, 0, 0), [[-18.0, 0.0], [-18.0, 0.8], [-15.0, 0.8], [-15.0, 0.6], [-4.0, 0.8]], 10), DARK)
	_save("tu95_tail_guns", {"detail": _vertex_paint(0.3, 0.45)}, BEAR_SCALE)


# --- Missiles. Their tails sit where the scenes' flames start. ---

func _aim9m() -> void:
	const TAIL := 1.425
	const NOSE := TAIL - 2.87
	var at := Vector3(0, 0, NOSE)
	var grey := Color("#c3c8cb")
	var olive := Color("#77766e")
	_add("detail", _turn(at, [[0.0, 0.0], [0.006, 0.02], [0.025, 0.033], [0.05, 0.038]], 16), DARK)
	_add("detail", _turn(at, [[0.05, 0.039], [0.13, 0.05], [0.24, 0.0605], [0.33, 0.0635], [0.72, 0.0635]], 16), olive)
	_add("detail", _turn(at, [[0.72, 0.0635], [2.84, 0.0635]], 16), grey)
	# Live round: a yellow warhead band and a brown motor band, muted to suit the art guide.
	for band: Array in [[0.94, 1.0, Color("#a39c7e")], [1.2, 1.25, Color("#6e655a")], [0.7, 0.72, Color("#4b5056")], [2.2, 2.215, Color("#8e979d")]]:
		_add("detail", _turn(at, [[band[0], 0.0635], [band[0], 0.0645], [band[1], 0.0645], [band[1], 0.0635]], 16), band[2])
	_add("detail", _turn(at, [[2.84, 0.0635], [2.87, 0.058], [2.87, 0.04], [2.8, 0.03], [2.8, 0.0]], 16), DARK)
	for i in 4:
		# Double-delta canards, then wings with the spinning rolleron at each trailing tip.
		_chipped_fin(i, at, [[0.05, 0.24, 0.52, 0.016], [0.14, 0.4, 0.55, 0.012], [0.28, 0.575, 0.605, 0.004]], olive)
		_chipped_fin(i, at, [[0.05, 2.23, 2.83, 0.014], [0.315, 2.52, 2.87, 0.008]], grey)
		_chipped_fin(i, at, [[0.262, 2.8, 2.89, 0.026], [0.318, 2.8, 2.89, 0.026]], Color("#8e979d"))
	for hanger: float in [0.86, 1.3, 2.08]:
		_add("detail", _loft([_ring(NOSE + hanger, 0.0, 0.02, 0.072, 0.0, 6.0, 8), _ring(NOSE + hanger + 0.07, 0.0, 0.02, 0.072, 0.0, 6.0, 8)]), DARK)
	_screws(at, [0.34, 0.69, 0.75, 1.17, 2.78], 0.0635)
	_stencil(0, at, 1.32, 0.0635, 0.03)
	_stencil(3, at, 2.24, 0.0635, 0.022)
	_stencil(4, at, 1.01, 0.0635, 0.016)
	_save("aim9m", {"detail": _worn(0.5)})


func _r73() -> void:
	const TAIL := 1.45
	const NOSE := TAIL - 2.93
	var at := Vector3(0, 0, NOSE)
	var white := Color("#d8dcdd")
	_add("detail", _turn(at, [[0.0, 0.0], [0.01, 0.03], [0.04, 0.05], [0.085, 0.058]], 16), DARK)
	_add("detail", _turn(at, [[0.085, 0.06], [0.2, 0.0735], [0.34, 0.0815], [0.42, 0.0825], [2.76, 0.0825]], 16), white)
	for band: float in [1.62, 1.75, 1.88]:
		_add("detail", _turn(at, [[band, 0.0825], [band, 0.0835], [band + 0.07, 0.0835], [band + 0.07, 0.0825]], 16), DARK)
	for joint: float in [0.62, 1.13, 1.37]:
		_add("detail", _turn(at, [[joint, 0.0825], [joint, 0.0835], [joint + 0.012, 0.0835], [joint + 0.012, 0.0825]], 16), Color("#8c9196"))
	# The narrower thrust-vectoring section, open at the back.
	_add("detail", _turn(at, [[2.76, 0.0825], [2.78, 0.07], [2.93, 0.066], [2.93, 0.05], [2.84, 0.035], [2.84, 0.0]], 16), Color("#33383d"))
	for i in 4:
		_chipped_fin(i, at, [[0.05, 0.13, 0.33, 0.014], [0.125, 0.23, 0.32, 0.006]], white)
		_chipped_fin(i, at, [[0.06, 0.36, 0.52, 0.016], [0.195, 0.5, 0.6, 0.006]], white)
		_chipped_fin(i, at, [[0.07, 2.02, 2.7, 0.016], [0.255, 2.17, 2.7, 0.01]], white)
		_chipped_fin(i, at, [[0.09, 2.71, 2.82, 0.014], [0.255, 2.71, 2.79, 0.008]], Color("#a3a9b0"))
	_screws(at, [0.6, 0.66, 1.11, 1.36, 2.74], 0.0825)
	_stencil(15, at, 1.385, 0.0825, 0.036)
	_save("r73", {"detail": _worn(0.5)})


func _aim120() -> void:
	const TAIL := 1.83
	const NOSE := TAIL - 3.66
	const R := 0.0889
	var at := Vector3(0, 0, NOSE)
	var grey := Color("#c3c8cb")
	_add("detail", _turn(at, [[0.0, 0.0], [0.02, 0.012], [0.15, 0.042], [0.32, 0.068], [0.5, 0.084], [0.6, R]], 18), Color("#d8d6cc")) # radome
	_add("detail", _turn(at, [[0.6, R], [3.6, R]], 18), grey)
	for band: Array in [[1.2, 1.25, Color("#a39c7e")], [1.75, 1.8, Color("#6e655a")], [0.6, 0.615, Color("#4b5056")], [2.95, 2.965, Color("#8e979d")]]:
		_add("detail", _turn(at, [[band[0], R], [band[0], R + 0.001], [band[1], R + 0.001], [band[1], R]], 18), band[2])
	_add("detail", _turn(at, [[3.6, R], [3.66, 0.08], [3.66, 0.055], [3.56, 0.04], [3.56, 0.0]], 18), DARK)
	for i in 4:
		# Triangular wings in the middle, and the tail fins that steer it.
		_chipped_fin(i, at, [[0.075, 1.72, 2.2, 0.014], [0.265, 2.13, 2.2, 0.006]], grey)
		_chipped_fin(i, at, [[0.075, 3.12, 3.5, 0.014], [0.315, 3.36, 3.5, 0.006]], grey)
	_screws(at, [0.64, 1.17, 1.28, 2.93, 3.56], R)
	_stencil(1, at, 2.22, R, 0.034)
	_stencil(3, at, 3.0, R, 0.026)
	_save("aim120", {"detail": _worn(0.5)})


func _r77() -> void:
	const TAIL := 1.8
	const NOSE := TAIL - 3.6
	const R := 0.1
	var at := Vector3(0, 0, NOSE)
	var white := Color("#d8dcdd")
	_add("detail", _turn(at, [[0.0, 0.0], [0.02, 0.018], [0.15, 0.052], [0.35, 0.082], [0.55, R]], 18), Color("#b9bcb4")) # radome
	_add("detail", _turn(at, [[0.55, R], [3.55, R]], 18), white)
	for band: Array in [[0.55, 0.57, DARK], [1.15, 1.165, Color("#8c9196")], [1.6, 1.66, DARK], [2.6, 2.615, Color("#8c9196")]]:
		_add("detail", _turn(at, [[band[0], R], [band[0], R + 0.001], [band[1], R + 0.001], [band[1], R]], 18), band[2])
	_add("detail", _turn(at, [[3.55, R], [3.6, 0.09], [3.6, 0.06], [3.48, 0.04], [3.48, 0.0]], 18), DARK)
	for i in 4:
		# Long narrow wings, and the lattice fins as two thick plates across the airflow with ribs between.
		_chipped_fin(i, at, [[0.09, 1.75, 2.75, 0.014], [0.17, 1.95, 2.75, 0.008]], white)
		for z: float in [3.3, 3.36]:
			_add("detail", _fin(i, at, [[0.09, z, z + 0.012, 0.16], [0.35, z, z + 0.012, 0.16]]), Color("#6b7074"))
		for x: float in [0.14, 0.21, 0.28, 0.345]:
			_add("detail", _fin(i, at, [[x, 3.3, 3.372, 0.16], [x + 0.008, 3.3, 3.372, 0.16]]), Color("#a3a9b0"))
	_screws(at, [0.6, 1.14, 1.19, 2.58, 3.5], R)
	_stencil(16, at, 1.25, R, 0.045)
	_save("r77", {"detail": _worn(0.5)})


# --- Ground attack: weapons, pod and pylons. Lengths and calibres are War Thunder's, the rest is by eye. ---

func _agm65d() -> void:
	const TAIL := 1.24
	const NOSE := TAIL - 2.48
	const R := 0.152
	var at := Vector3(0, 0, NOSE)
	var olive := Color("#5f6148")
	_add("detail", _turn(at, [[0.0, 0.0], [0.015, 0.06], [0.05, 0.095], [0.09, 0.115]], 20), Color("#1c1a22")) # the infrared eye
	_add("detail", _turn(at, [[0.09, 0.118], [0.13, 0.135]], 20), Color("#7a4034"))
	_add("detail", _turn(at, [[0.13, 0.135], [0.24, R], [2.3, R], [2.42, 0.135]], 20), olive)
	for band: Array in [[0.62, 0.66, Color("#a08a3c")], [1.5, 1.54, Color("#6b4a34")], [1.02, 1.03, DARK]]:
		_add("detail", _turn(at, [[band[0], R], [band[0], R + 0.001], [band[1], R + 0.001], [band[1], R]], 20), band[2])
	_add("detail", _turn(at, [[2.42, 0.135], [2.48, 0.125], [2.48, 0.09], [2.36, 0.05], [2.36, 0.0]], 20), DARK)
	for i in 4:
		# Long delta wings, and the control fins close behind them.
		_chipped_fin(i, at, [[0.14, 1.15, 2.12, 0.022], [0.36, 1.9, 2.12, 0.01]], olive.darkened(0.12))
		_chipped_fin(i, at, [[0.13, 2.17, 2.4, 0.022], [0.35, 2.2, 2.4, 0.01]], olive.darkened(0.2))
	_screws(at, [0.3, 0.99, 1.06, 2.26], R, 16)
	_stencil(2, at, 1.56, R, 0.03, Color("#b8b49a"))
	_stencil(3, at, 1.06, R, 0.024, Color("#b8b49a"))
	_save("agm65d", {"detail": _worn(0.7)})


func _gbu62() -> void:
	const TAIL := 1.19
	const NOSE := TAIL - 2.38
	const R := 0.1365
	var at := Vector3(0, 0, NOSE)
	var olive := Color("#5b5f4a")
	var grey := Color("#8b9196")
	_add("detail", _turn(at, [[0.0, 0.0], [0.0, 0.025], [0.1, 0.035], [0.1, 0.055]], 20), DARK)
	_add("detail", _turn(at, [[0.1, 0.055], [0.3, 0.1], [0.55, 0.13], [0.75, R], [1.35, R], [1.7, 0.12]], 20), olive)
	_add("detail", _turn(at, [[0.34, 0.1075], [0.34, 0.1085], [0.4, 0.116], [0.4, 0.1145]], 20), Color("#b99a2e")) # live bomb
	_add("detail", _turn(at, [[1.7, 0.12], [2.36, 0.085], [2.38, 0.0]], 20), grey)
	# The wing kit's backbone, on top, with the wings folded back along it.
	_add("detail", _block(Vector3(-0.075, 0.11, NOSE + 0.6), Vector3(0.075, 0.175, NOSE + 1.75)), grey)
	for i in 4:
		_chipped_fin(i, at, [[0.07, 1.98, 2.32, 0.014], [0.25, 2.08, 2.32, 0.008]], grey)
	_screws(at, [0.78, 1.33], R)
	_stencil(5, at, 0.79, R, 0.028, Color("#b8b49a"))
	_save("gbu62", {"detail": _worn(0.65)})
	# The wings, once they have swung out.
	_pair(func() -> Array: return [["detail", _blade([
			[Vector3(0.05, 0.16, -0.12), Vector3(0.05, 0.16, 0.1), 0.02],
			[Vector3(0.85, 0.16, 0.12), Vector3(0.85, 0.16, 0.26), 0.01]], Vector3.UP), grey]])
	_save("gbu62_wings", {"detail": _worn(0.65)})


func _targeting_pod() -> void:
	var grey := Color("#7d848b")
	_add("detail", _turn(Vector3.ZERO, [[-0.95, 0.19], [-0.6, 0.195], [0.75, 0.195], [1.05, 0.15], [1.1, 0.0]], 24), grey)
	# The wedge-shaped window at the front.
	_add("detail", _loft([_ring(-1.24, 0.0, 0.03, 0.1, -0.1, 8.0, 24), _ring(-0.95, 0.0, 0.155, 0.16, -0.16, 5.0, 24)]), Color("#173a30"))
	_add("detail", _turn(Vector3.ZERO, [[-0.95, 0.0], [-0.95, 0.19]], 24), DARK)
	for joint: float in [-0.55, 0.2, 0.7]:
		_add("detail", _turn(Vector3.ZERO, [[joint, 0.195], [joint, 0.197], [joint + 0.012, 0.197], [joint + 0.012, 0.195]], 24), DARK)
	_add("detail", _block(Vector3(-0.05, 0.15, -0.5), Vector3(0.05, 0.42, 0.6)), grey.darkened(0.15))
	_screws(Vector3.ZERO, [-0.57, -0.52, 0.18, 0.23, 0.68, 0.73], 0.195, 20)
	_stencil(17, Vector3.ZERO, -0.45, 0.195, 0.032)
	_save("targeting_pod", {"detail": _worn(0.5)})


## The pylon added close to the body. Its foot is at the origin and it reaches up to the wing.
func _pylon() -> void:
	var grey := Color("#767d84")
	_add("detail", _blade([[Vector3(0, 0, -0.85), Vector3(0, 0, 0.8), 0.12],
			[Vector3(0, 0.45, -0.55), Vector3(0, 0.45, 1.0), 0.12]], Vector3.RIGHT), grey)
	_add("detail", _block(Vector3(-0.05, -0.05, -0.45), Vector3(0.05, 0.02, 0.45)), DARK)
	_save("pylon", {"detail": _worn(0.5)})


## Three rails, at the sides and below. The origin is at the foot of the pylon it hangs from.
func _triple_rack() -> void:
	var grey := Color("#868d94")
	_add("detail", _loft([_ring(-0.85, 0.0, 0.03, -0.12, -0.2, 3.0, 16), _ring(-0.6, 0.0, 0.085, -0.05, -0.27, 3.0, 16),
			_ring(0.7, 0.0, 0.085, -0.05, -0.27, 3.0, 16), _ring(0.9, 0.0, 0.03, -0.12, -0.2, 3.0, 16)]), grey)
	_add("detail", _block(Vector3(-0.05, -0.08, -0.5), Vector3(0.05, 0.03, 0.6)), DARK)
	for z: float in [-0.4, 0.45]: # arms out to the rails
		_add("detail", _block(Vector3(-0.3, -0.2, z - 0.05), Vector3(0.3, -0.13, z + 0.05)), grey.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		_add("detail", _block(Vector3(side * 0.3 - 0.03, -0.24, -0.9), Vector3(side * 0.3 + 0.03, -0.1, 0.9)), grey)
	_add("detail", _block(Vector3(-0.04, -0.56, -0.9), Vector3(0.04, -0.46, 0.9)), grey)
	_add("detail", _block(Vector3(-0.035, -0.47, -0.5), Vector3(0.035, -0.26, 0.5)), grey.darkened(0.2))
	_save("triple_rack", {"detail": _worn(0.5)})


# --- The other bombs, rockets, racks and tanks. Lengths and calibres are published ones, the rest is by eye. The origin is in the middle. ---

const OLIVE := Color("#5b5f4a")
const KIT := Color("#8b9196")

func _stores() -> void:
	_slick("mk82", 2.21, 0.1365)
	_slick("mk82_snakeye", 2.27, 0.1365, true)
	_slick("mk84", 3.28, 0.2285)
	_slick("mk84_air", 3.28, 0.2285, true)
	_jdam("gbu38", 2.35, 0.1365)
	_jdam("gbu31", 3.88, 0.2285)
	_jdam("gbu54", 2.45, 0.1365, true)
	_jdam("gbu62_laser", 2.48, 0.1365, true, true)
	_jdam("gbu64", 3.9, 0.2285, false, true)
	_paveway("gbu12", 3.33, 0.1365, 0.36)
	_paveway("gbu24", 4.32, 0.2285, 0.62)
	_dispenser("cbu87", 2.32, 0.199, Color("#6a6d58"))
	_dispenser("bl755", 2.45, 0.2095, Color("#4f5a45"))
	_blu27()
	_gbu39()
	_agm119()
	_rocket("hydra70", 1.57, Color("#6b6f5a"))
	_rocket("mighty_mouse", 1.22, Color("#8a8f94"))
	_rocket_pod("rocket_pod", 1.65, 1)
	_rocket_pod("rocket_pod_x3", 1.5, 3)
	_rack("twin_rack", 0.14)
	_rack("six_rack", 0.0)
	_flare_pylon()
	_centre_tank()
	_wings("gbu64_wings", 0.1, 0.26, 1.5, 0.3)
	_wings("gbu39_wings", 0.03, 0.1, 0.72, 0.1)


## The body of a general-purpose bomb, as [z behind the nose, radius], up to where the tail begins.
func _bomb_body(at: Vector3, length: float, r: float) -> void:
	_add("detail", _turn(at, [[0.0, 0.0], [0.0, r * 0.2], [length * 0.03, r * 0.26], [length * 0.13, r * 0.7], [length * 0.25, r * 0.95],
			[length * 0.34, r], [length * 0.55, r], [length * 0.72, r * 0.84]], 20), OLIVE)
	_add("detail", _turn(at, [[length * 0.13, r * 0.7], [length * 0.13, r * 0.72], [length * 0.155, r * 0.78], [length * 0.155, r * 0.76]], 20), Color("#b99a2e")) # live bomb


## An unguided bomb. braked has the longer, boxier tail that opens to slow it.
func _slick(file: String, length: float, r: float, braked := false) -> void:
	var at := Vector3(0, 0, length * -0.5)
	_bomb_body(at, length, r)
	_stencil(5 if r < 0.2 else 6, at, length * 0.35, r, r * 0.16, Color("#b8b49a"))
	_add("detail", _turn(at, [[length * 0.72, r * 0.84], [length * 0.97, r * (0.6 if braked else 0.35)], [length, 0.0]], 20), OLIVE.darkened(0.1))
	for i in 4:
		_chipped_fin(i, at, [[r * 0.4, length * 0.8, length * 0.98, 0.014], [r * 1.35, length * 0.87, length * 0.98, 0.008]], OLIVE.darkened(0.15))
		if braked: # the folded petals
			_add("detail", _fin(i, at, [[r * 0.6, length * 0.7, length * 0.96, r * 0.5], [r * 0.85, length * 0.74, length * 0.96, r * 0.4]]), KIT.darkened(0.3))
	_save(file, {"detail": _worn(0.7)})


## A satellite-guided bomb: strakes on the body and a steering tail. Some have a laser eye in the nose or a folded wing on the back.
func _jdam(file: String, length: float, r: float, laser := false, winged := false) -> void:
	var at := Vector3(0, 0, length * -0.5)
	_bomb_body(at, length, r)
	_screws(at, [length * 0.36, length * 0.54], r, 16)
	_stencil(5 if r < 0.2 else 6, at, length * 0.37, r, r * 0.15, Color("#b8b49a"))
	_add("detail", _turn(at, [[length * 0.72, r * 0.84], [length * 0.98, r * 0.62], [length, 0.0]], 20), KIT)
	if laser:
		_add("detail", _turn(at, [[-0.06, 0.0], [-0.04, r * 0.24], [0.0, r * 0.34], [length * 0.06, r * 0.46]], 16), Color("#1d2a2c"))
	if winged:
		_add("detail", _block(Vector3(r * -0.55, r * 0.8, length * -0.24), Vector3(r * 0.55, r * 1.28, length * 0.24)), KIT)
	for i in 4:
		_chipped_fin(i, at, [[r * 0.9, length * 0.28, length * 0.56, 0.012], [r * 1.2, length * 0.33, length * 0.56, 0.006]], KIT.darkened(0.15))
		_chipped_fin(i, at, [[r * 0.5, length * 0.83, length * 0.98, 0.014], [r * 1.8, length * 0.88, length * 0.98, 0.008]], KIT)
	_save(file, {"detail": _worn(0.65)})


## A laser-guided bomb: an eye on a long neck with small fins, and big wings at the back.
func _paveway(file: String, length: float, r: float, span: float) -> void:
	var at := Vector3(0, 0, length * -0.5)
	_add("detail", _turn(at, [[0.0, 0.0], [0.02, 0.035], [0.12, 0.05], [0.14, 0.085], [0.2, 0.085]], 16), Color("#1d2a2c"))
	_add("detail", _turn(at, [[0.2, 0.06], [0.3, r * 0.6], [length * 0.25, r * 0.62], [length * 0.27, r * 0.8]], 20), KIT.darkened(0.25))
	_add("detail", _turn(at, [[length * 0.27, r * 0.8], [length * 0.34, r], [length * 0.62, r], [length * 0.78, r * 0.85]], 20), OLIVE)
	_add("detail", _turn(at, [[length * 0.78, r * 0.85], [length * 0.99, r * 0.72], [length, 0.0]], 20), OLIVE.darkened(0.15))
	for i in 4:
		_chipped_fin(i, at, [[r * 0.5, length * 0.15, length * 0.24, 0.012], [r * 1.5, length * 0.18, length * 0.24, 0.006]], KIT.darkened(0.2))
		_chipped_fin(i, at, [[r * 0.6, length * 0.8, length * 0.98, 0.014], [span, length * 0.89, length * 0.98, 0.008]], OLIVE.darkened(0.2))
	_screws(at, [length * 0.36, length * 0.6], r, 16)
	_stencil(5 if r < 0.2 else 6, at, length * 0.38, r, r * 0.24, Color("#b8b49a"))
	_save(file, {"detail": _worn(0.7)})


## A bomb full of bomblets: a blunt cylinder with seams where it splits.
func _dispenser(file: String, length: float, r: float, colour: Color) -> void:
	var at := Vector3(0, 0, length * -0.5)
	_add("detail", _turn(at, [[0.0, 0.0], [0.02, r * 0.45], [length * 0.09, r * 0.85], [length * 0.16, r], [length * 0.76, r], [length * 0.97, r * 0.5], [length, 0.0]], 24), colour)
	for seam: float in [0.17, 0.46, 0.75]:
		_add("detail", _turn(at, [[length * seam, r], [length * seam, r + 0.002], [length * seam + 0.02, r + 0.002], [length * seam + 0.02, r]], 24), DARK)
	for i in 4:
		_chipped_fin(i, at, [[r * 0.5, length * 0.78, length * 0.98, 0.014], [r * 1.5, length * 0.86, length * 0.98, 0.008]], colour.darkened(0.2))
	_screws(at, [length * 0.2, length * 0.44, length * 0.49, length * 0.73], r, 20)
	_stencil(8 if file == "cbu87" else 9, at, length * 0.5, r, 0.028, Color("#b8b49a"))
	_save(file, {"detail": _worn(0.7)})


## The fire bomb: a thin-walled tank without fins.
func _blu27() -> void:
	_add("detail", _turn(Vector3(0, 0, -1.88), [[0.0, 0.0], [0.05, 0.05], [0.4, 0.14], [0.95, 0.215], [1.4, 0.235], [2.4, 0.235], [3.1, 0.17], [3.6, 0.07], [3.76, 0.0]], 24), Color("#a2a8ab"))
	for seam: float in [-0.5, 0.52]:
		_add("detail", _turn(Vector3(0, 0, seam), [[0.0, 0.235], [0.0, 0.238], [0.03, 0.238], [0.03, 0.235]], 24), Color("#7d3d31"))
	_screws(Vector3.ZERO, [-0.53, -0.44, 0.49, 0.58], 0.235, 20)
	_stencil(10, Vector3.ZERO, -0.25, 0.235, 0.05)
	_save("blu27", {"detail": _worn(0.5)})


func _gbu39() -> void:
	const R := 0.09
	var at := Vector3(0, 0, -0.9)
	_add("detail", _turn(at, [[0.0, 0.0], [0.18, 0.045], [0.4, 0.08], [0.55, R], [1.6, R], [1.78, 0.06], [1.8, 0.0]], 16), KIT)
	_add("detail", _block(Vector3(-0.07, 0.06, -0.45), Vector3(0.07, 0.12, 0.5)), KIT.darkened(0.15))
	for i in 4:
		_chipped_fin(i, at, [[0.05, 1.55, 1.78, 0.01], [0.17, 1.65, 1.78, 0.006]], KIT.darkened(0.2))
	_screws(at, [0.58, 1.55], R)
	_stencil(11, at, 0.7, R, 0.04)
	_save("gbu39", {"detail": _worn(0.6)})


## Norway's own anti-ship missile, which also hits vehicles here.
func _agm119() -> void:
	const R := 0.14
	var at := Vector3(0, 0, -1.6)
	_add("detail", _turn(at, [[0.0, 0.0], [0.03, 0.06], [0.1, 0.09]], 20), Color("#1c1a22"))
	_add("detail", _turn(at, [[0.1, 0.09], [0.28, 0.125], [0.5, R], [3.05, R], [3.2, 0.11], [3.2, 0.07], [3.1, 0.0]], 20), Color("#9aa1a5"))
	for i in 4:
		_chipped_fin(i, at, [[0.12, 0.72, 1.0, 0.016], [0.29, 0.88, 1.0, 0.008]], Color("#7c8388"))
		_chipped_fin(i, at, [[0.12, 2.0, 2.95, 0.022], [0.5, 2.55, 2.95, 0.01]], Color("#7c8388"))
	_screws(at, [0.54, 1.3, 2.0, 3.0], R, 16)
	_stencil(12, at, 1.35, R, 0.05)
	_save("agm119", {"detail": _worn(0.6)})


func _rocket(file: String, length: float, colour: Color) -> void:
	var at := Vector3(0, 0, length * -0.5)
	_add("detail", _turn(at, [[0.0, 0.0], [0.06, 0.02], [0.2, 0.035], [length, 0.035], [length, 0.0]], 10), colour)
	for i in 4:
		_add("detail", _fin(i, at, [[0.03, length - 0.14, length, 0.006], [0.1, length - 0.08, length, 0.004]]), DARK)
	_save(file, {"detail": _worn(0.6)})


## A tube for 19 rockets, hanging with its top at the origin, or three of them on a triple rack.
func _rocket_pod(file: String, length: float, tubes: int) -> void:
	const R := 0.2
	var pale := Color("#a9afb2")
	for middle: Vector3 in [Vector3(0, -R, 0)] if tubes == 1 else [Vector3(0, -0.72, 0), Vector3(-0.4, -0.2, 0), Vector3(0.4, -0.2, 0)]:
		var at := middle + Vector3(0, 0, length * -0.5)
		_add("detail", _turn(at, [[0.0, R * 0.9], [0.05, R], [length - 0.05, R], [length, R * 0.9]], 24), pale)
		for end: Array in [[0.02, 0.0], [length - 0.02, PI]]:
			var face := _turn(Vector3.ZERO, [[0.0, 0.0], [0.0, R * 0.93]], 24)
			_add("detail", Transform3D(Basis(Vector3.UP, end[1]), at + Vector3(0, 0, end[0])) * face, pale.darkened(0.45))
		for i in 19: # the mouths: one, six round it, twelve round those
			var ring := 0 if i == 0 else 1 if i < 7 else 2
			var round_it := 0.0 if ring == 0 else TAU * (i - 1) / 6.0 if ring == 1 else TAU * (i - 7) / 12.0
			var off := Vector3(cos(round_it), sin(round_it), 0.0) * ring * 0.078
			_add("detail", _turn(at + off, [[0.012, 0.0], [0.012, 0.032]], 10), DARK)
		_screws(at, [0.12, length * 0.5, length - 0.12], R, 20)
		_stencil(13, at, 0.2, R, 0.034)
	_save(file, {"detail": _worn(0.5)})


## A beam under the pylon's foot, at the origin: side by side for two or four bombs, or long for six.
func _rack(file: String, arm: float) -> void:
	var grey := Color("#868d94")
	var half := 0.75 if arm > 0.0 else 2.1
	_add("detail", _loft([_ring(-half, 0.0, 0.03, -0.07, -0.13, 3.0, 16), _ring(-half + 0.25, 0.0, 0.08, 0.02, -0.17, 3.0, 16),
			_ring(half - 0.2, 0.0, 0.08, 0.02, -0.17, 3.0, 16), _ring(half, 0.0, 0.03, -0.07, -0.13, 3.0, 16)]), grey)
	for z: float in [-0.35, 0.35] if arm > 0.0 else [-1.5, -0.8, 0.8, 1.5]:
		_add("detail", _block(Vector3(-0.28, -0.12, z - 0.05), Vector3(0.28, -0.05, z + 0.05)), grey.darkened(0.2))
		if arm == 0.0:
			_add("detail", _block(Vector3(-0.035, -0.32, z - 0.05), Vector3(0.035, -0.15, z + 0.05)), grey.darkened(0.2))
	_save(file, {"detail": _worn(0.5)})


## The boxes of flares on the tail of the middle pylon. The origin is the pylon's foot.
func _flare_pylon() -> void:
	var grey := Color("#767d84")
	_add("detail", _blade([[Vector3(0, -0.02, 0.1), Vector3(0, -0.02, 1.9), 0.2], [Vector3(0, 0.16, 0.2), Vector3(0, 0.16, 1.75), 0.2]], Vector3.RIGHT), grey)
	for side: float in [-1.0, 1.0]:
		for z: float in [0.75, 1.15]:
			_add("detail", _block(Vector3(side * 0.1 - 0.025, 0.0, z - 0.16), Vector3(side * 0.1 + 0.025, 0.14, z + 0.16)), DARK)
	_save("flare_pylon", {"detail": _worn(0.5)})


## The 300 gallon tank under the belly, with its pylon. The origin is where that meets the belly.
func _centre_tank() -> void:
	const R := 0.33
	var grey := Color("#8d949a")
	_add("detail", _turn(Vector3(0, -0.5, -2.35), [[0.0, 0.0], [0.05, 0.035], [0.3, 0.12], [0.7, 0.22], [1.2, 0.3], [1.7, R], [3.0, R], [3.6, 0.28], [4.2, 0.17], [4.6, 0.06], [4.7, 0.0]], 28), grey)
	for z: float in [-0.65, 0.65]:
		_add("detail", _turn(Vector3(0, -0.5, z), [[0.0, R], [0.0, R + 0.002], [0.015, R + 0.002], [0.015, R]], 28), grey.darkened(0.4))
	_add("detail", _blade([[Vector3(0, -0.2, -0.75), Vector3(0, -0.2, 0.95), 0.14], [Vector3(0, 0.06, -0.6), Vector3(0, 0.06, 1.05), 0.14]], Vector3.RIGHT), grey.darkened(0.1))
	for side: float in [-1.0, 1.0]: # the little fins that keep it clear when it is dropped
		_add("detail", _blade([[Vector3(side * 0.15, -0.5, 1.35), Vector3(side * 0.15, -0.5, 1.95), 0.02],
				[Vector3(side * 0.55, -0.62, 1.7), Vector3(side * 0.55, -0.62, 2.0), 0.012]], Vector3.UP), grey.darkened(0.15))
	_screws(Vector3(0, -0.5, 0), [-0.68, -0.6, 0.62, 0.7], R, 24)
	_stencil(14, Vector3(0, -0.5, 0), -0.5, R, 0.05)
	_save("centre_tank", {"detail": _worn(0.5)})


## Wings that have swung out: where the root is, this high, and how far out and how deep.
func _wings(file: String, root: float, up: float, out: float, chord: float) -> void:
	_pair(func() -> Array: return [["detail", _blade([
			[Vector3(root, up, -chord), Vector3(root, up, chord * 0.2), 0.03],
			[Vector3(out, up, chord * 0.6), Vector3(out, up, chord * 1.2), 0.012]], Vector3.UP), KIT]])
	_save(file, {"detail": _worn(0.65)})


# --- Ground targets, standing on the origin and facing -z ---

func _tank() -> void:
	var green := Color("#59604a")
	_running_gear(1.4, 0.58, 3.3, 6)
	_add("detail", _loft([_box_ring(-3.35, 1.7, 1.0, 0.75), _box_ring(-2.2, 1.7, 1.42, 0.45), _box_ring(2.9, 1.7, 1.42, 0.45),
			_box_ring(3.3, 1.6, 1.3, 0.8)]), green)
	_add("detail", _loft([_ring(-1.75, 0.0, 0.5, 1.95, 1.42, 2.6, 24), _ring(-1.1, 0.0, 1.25, 2.12, 1.42, 2.6, 24),
			_ring(0.2, 0.0, 1.3, 2.2, 1.42, 2.6, 24), _ring(1.1, 0.0, 0.95, 2.05, 1.42, 2.6, 24)]), green.lightened(0.05))
	_add("detail", _turn(Vector3(0, 1.75, 0), [[-6.0, 0.0], [-6.0, 0.075], [-4.2, 0.075], [-4.2, 0.12], [-3.7, 0.12], [-3.7, 0.085], [-1.5, 0.1]], 14), green.darkened(0.2))
	_add("detail", _dome(Vector3(0.55, 2.15, 0.1), Vector3(0.36, 0.28, 0.36)), green.darkened(0.15))
	_add("detail", _block(Vector3(-1.2, 1.5, 1.1), Vector3(1.2, 1.85, 1.7)), green.darkened(0.25)) # stowage behind the turret
	_save("tank", {"detail": _vertex_paint(0.0, 0.9)})


## The BMP-2, and Finland's BMP-2MD in its own green.
func _ifv(file: String, green: Color) -> void:
	_running_gear(1.27, 0.42, 3.2, 6)
	_add("detail", _loft([_box_ring(-3.35, 1.5, 1.05, 0.8), _box_ring(-1.3, 1.55, 1.65, 0.5), _box_ring(3.3, 1.55, 1.65, 0.5)]), green)
	_add("detail", _loft([_ring(-1.0, 0.0, 0.5, 2.0, 1.62, 3.0, 20), _ring(-0.4, 0.0, 0.95, 2.25, 1.62, 3.0, 20),
			_ring(0.7, 0.0, 0.9, 2.2, 1.62, 3.0, 20)]), green.lightened(0.06))
	_add("detail", _turn(Vector3(0, 1.95, 0), [[-3.0, 0.0], [-3.0, 0.045], [-0.8, 0.05]], 10), green.darkened(0.3))
	_add("detail", _block(Vector3(-0.05, 2.15, -0.15), Vector3(0.05, 2.35, 0.15)), DARK)
	_add("detail", _turn(Vector3(0, 2.4, 0), [[-0.6, 0.0], [-0.6, 0.08], [0.6, 0.08], [0.6, 0.0]], 12), green.darkened(0.2)) # its missile
	_add("detail", _block(Vector3(-1.2, 0.6, 3.3), Vector3(1.2, 1.55, 3.42)), green.darkened(0.2)) # rear doors
	_save(file, {"detail": _vertex_paint(0.0, 0.9)})


## A Leopard 2 as Norway's 2A4NO, with a flat turret front, or as Sweden's Strv 122, with wedges of armour on it.
func _leopard(file: String, green: Color, wedges: bool) -> void:
	_running_gear(1.5, 0.64, 3.75, 7)
	_add("detail", _loft([_box_ring(-3.85, 1.75, 1.15, 0.85), _box_ring(-2.3, 1.85, 1.68, 0.5), _box_ring(3.3, 1.85, 1.72, 0.5),
			_box_ring(3.84, 1.75, 1.6, 0.85)]), green)
	for side: float in [-1.0, 1.0]: # skirts
		_add("detail", _block(Vector3(side * 1.86 - 0.03, 0.7, -3.4), Vector3(side * 1.86 + 0.03, 1.45, 3.5)), green.darkened(0.12))
	_add("detail", _loft([_box_ring(-1.95, 1.2, 2.44, 1.72), _box_ring(-1.2, 1.4, 2.5, 1.72), _box_ring(1.7, 1.4, 2.5, 1.72),
			_box_ring(2.9, 1.25, 2.45, 1.85)]), green.lightened(0.05))
	if wedges:
		for side: float in [-1.0, 1.0]:
			_add("detail", _loft([_box_ring(-3.0, 0.42, 2.18, 2.1, side * 0.68), _box_ring(-1.75, 0.5, 2.6, 1.74, side * 0.76), _box_ring(-1.0, 0.55, 2.6, 1.74, side * 0.88)]), green.darkened(0.25))
		_add("detail", _block(Vector3(-1.1, 2.5, -0.9), Vector3(1.1, 2.62, 1.2)), green.darkened(0.25))
	else:
		_add("detail", _block(Vector3(-0.45, 1.85, -2.25), Vector3(0.45, 2.35, -1.9)), green.darkened(0.15))
	_barrel(Vector3(0, 2.05, 0), -5.95, -1.8, 0.08, green.darkened(0.2))
	_barrel(Vector3(0, 2.05, 0), -4.3, -3.7, 0.13, green.darkened(0.2))
	_add("detail", _dome(Vector3(0.6, 2.5, 0.2), Vector3(0.38, 0.2, 0.38)), green.darkened(0.15))
	_add("detail", _block(Vector3(0.3, 2.5, -0.75), Vector3(0.65, 2.85 if wedges else 2.72, -0.35)), DARK) # sight
	_add("detail", _block(Vector3(-1.2, 1.95, 2.9), Vector3(1.2, 2.35, 3.2)), green.darkened(0.3))
	_save(file, {"detail": _vertex_paint(0.0, 0.9)})


## A CV90 with Norway's 30 mm gun or Sweden's 40 mm one, which is longer and in a bigger turret.
func _cv90(file: String, green: Color, forty: bool) -> void:
	_running_gear(1.25, 0.53, 3.1, 7)
	_add("detail", _loft([_box_ring(-3.27, 1.5, 0.95, 0.7), _box_ring(-1.2, 1.55, 1.72, 0.45), _box_ring(3.28, 1.55, 1.8, 0.45)]), green)
	for side: float in [-1.0, 1.0]:
		_add("detail", _block(Vector3(side * 1.55 - 0.03, 0.75, -2.7), Vector3(side * 1.55 + 0.03, 1.3, 3.1)), green.darkened(0.15))
	var wide := 1.1 if forty else 0.95
	_add("detail", _loft([_box_ring(-1.5, wide * 0.55, 2.2, 1.78), _box_ring(-0.6, wide, 2.5, 1.75), _box_ring(1.3, wide, 2.5, 1.78),
			_box_ring(1.7, wide * 0.85, 2.4, 1.85)]), green.lightened(0.06))
	_barrel(Vector3(0, 2.12, 0), -4.1 if forty else -3.4, -1.3, 0.07 if forty else 0.045, green.darkened(0.3))
	_add("detail", _block(Vector3(0.35, 2.5, -0.5), Vector3(0.7, 2.75, -0.1)), DARK) # sight
	for side: float in [-1.0, 1.0]: # smoke launchers
		_add("detail", _block(Vector3(side * wide - 0.08, 2.05, -0.5), Vector3(side * wide + 0.08, 2.3, -0.1)), DARK)
	_add("detail", _block(Vector3(-0.7, 0.65, 3.28), Vector3(0.7, 1.7, 3.38)), green.darkened(0.2)) # rear door
	_save(file, {"detail": _vertex_paint(0.0, 0.9)})


func _btr82a() -> void:
	var green := Color("#5c6248")
	_add("detail", _loft([_box_ring(-3.82, 0.95, 1.2, 0.95), _box_ring(-2.7, 1.2, 1.6, 0.5), _box_ring(-1.9, 1.05, 1.95, 0.5),
			_box_ring(3.2, 1.05, 1.95, 0.5), _box_ring(3.82, 0.95, 1.5, 0.8)]), green)
	for side: float in [-1.0, 1.0]: # the hull bulges over the wheels
		_add("detail", _loft([_box_ring(-3.0, 0.2, 1.35, 1.05, side * 1.15), _box_ring(-2.4, 0.25, 1.5, 1.05, side * 1.2),
				_box_ring(3.4, 0.25, 1.5, 1.05, side * 1.2)]), green.darkened(0.08))
	_wheels(1.2, 0.56, 0.35, [-2.65, -1.25, 0.55, 1.95])
	_add("detail", _loft([_ring(-1.75, 0.0, 0.35, 2.3, 1.95, 3.0, 16), _ring(-1.3, 0.0, 0.7, 2.45, 1.95, 3.0, 16),
			_ring(-0.3, 0.0, 0.65, 2.4, 1.95, 3.0, 16)]), green.lightened(0.06))
	_barrel(Vector3(0, 2.55, 0), -3.7, -0.7, 0.045, green.darkened(0.35))
	_add("detail", _block(Vector3(-0.2, 2.42, -1.2), Vector3(0.2, 2.68, -0.4)), green.darkened(0.2))
	_add("detail", _block(Vector3(0.3, 2.4, -1.25), Vector3(0.55, 2.75, -0.95)), DARK) # sight
	_save("btr82a", {"detail": _vertex_paint(0.0, 0.9)})


# The turrets of anti-air vehicles are meshes of their own, turning round their origin, with guns and tubes tilted up.

func _tunguska() -> void:
	var green := Color("#5a6149")
	_running_gear(1.4, 0.45, 3.75, 6)
	_add("detail", _loft([_box_ring(-3.95, 1.5, 1.0, 0.75), _box_ring(-2.6, 1.62, 1.55, 0.5), _box_ring(3.7, 1.62, 1.6, 0.5),
			_box_ring(3.96, 1.55, 1.5, 0.8)]), green)
	_save("tunguska", {"detail": _vertex_paint(0.0, 0.9)})
	_add("detail", _loft([_box_ring(-1.5, 0.75, 1.0, 0.05), _box_ring(-0.7, 0.95, 1.55, 0.0), _box_ring(1.4, 0.95, 1.6, 0.0),
			_box_ring(1.9, 0.8, 1.3, 0.1)]), green.lightened(0.06))
	_add("detail", _tilted(Vector3(0, 0.85, -1.5), 0.0) * _turn(Vector3.ZERO, [[-0.45, 0.0], [-0.4, 0.3], [-0.15, 0.48], [0.1, 0.5]], 18), green.lightened(0.25)) # tracking radar
	_add("detail", _tilted(Vector3(0, 2.0, 1.5), 0.15) * _block(Vector3(-0.95, -0.35, -0.1), Vector3(0.95, 0.4, 0.1)), green.darkened(0.25)) # search radar
	_add("detail", _block(Vector3(-0.12, 1.4, 1.4), Vector3(0.12, 1.9, 1.65)), DARK)
	for side: float in [-1.0, 1.0]:
		var gun := _tilted(Vector3(side * 1.25, 0.95, 0.0), 0.2)
		_add("detail", gun * _block(Vector3(-0.22, -0.25, -0.9), Vector3(0.22, 0.25, 0.9)), green.darkened(0.12))
		for up: float in [-0.1, 0.1]:
			_add("detail", gun * _turn(Vector3(0, up, 0), [[-3.3, 0.0], [-3.3, 0.075], [-3.0, 0.075], [-3.0, 0.045], [-0.8, 0.055]], 10), DARK)
		for tube in 4:
			var at := Vector3(side * (0.4 + 0.2 * (tube % 2)), -0.35 - 0.2 * (tube / 2), 0.0)
			_add("detail", gun * _turn(at, [[-1.3, 0.0], [-1.3, 0.09], [1.2, 0.09], [1.2, 0.0]], 10), green.darkened(0.25))
	_save("tunguska_turret", {"detail": _vertex_paint(0.0, 0.9)})


func _pantsir() -> void:
	var green := Color("#59614a")
	_add("detail", _block(Vector3(-0.5, 0.75, -4.7), Vector3(0.5, 1.15, 5.2)), DARK) # frame
	_wheels(1.05, 0.62, 0.42, [-3.6, -1.7, 2.1, 3.6])
	_add("detail", _loft([_box_ring(-5.2, 1.2, 2.0, 0.75), _box_ring(-5.0, 1.25, 2.95, 0.7), _box_ring(-3.1, 1.25, 3.0, 0.9)]), green) # cab
	_add("detail", _block(Vector3(-1.1, 2.05, -5.18), Vector3(1.1, 2.7, -5.05)), DARK)
	for side: float in [-1.0, 1.0]:
		_add("detail", _block(Vector3(side * 1.25 - 0.02, 2.05, -4.6), Vector3(side * 1.25 + 0.02, 2.65, -3.7)), DARK)
	_add("detail", _block(Vector3(-1.25, 1.15, -2.95), Vector3(1.25, 2.55, 0.6)), green.darkened(0.06)) # crew cabin
	_add("detail", _block(Vector3(-1.25, 1.3, 0.6), Vector3(1.25, 1.75, 5.3)), green.darkened(0.12)) # platform
	_save("pantsir", {"detail": _vertex_paint(0.0, 0.9)})
	_add("detail", _turn_up(0.0, 0.35, 0.95), green.darkened(0.2))
	_add("detail", _loft([_box_ring(-1.1, 0.55, 1.4, 0.35), _box_ring(-0.6, 0.75, 1.9, 0.3), _box_ring(1.2, 0.75, 1.9, 0.3)]), green.lightened(0.05))
	_add("detail", _tilted(Vector3(0, 1.15, -1.1), 0.0) * _turn(Vector3.ZERO, [[-0.35, 0.0], [-0.3, 0.3], [0.0, 0.45]], 16), green.lightened(0.25))
	_add("detail", _tilted(Vector3(0, 2.4, 0.9), 0.2) * _block(Vector3(-0.8, -0.4, -0.12), Vector3(0.8, 0.45, 0.12)), green.darkened(0.25))
	for side: float in [-1.0, 1.0]:
		var arm := _tilted(Vector3(side * 1.05, 1.2, 0.0), 0.3)
		_add("detail", arm * _block(Vector3(-0.3, -0.2, -0.6), Vector3(0.3, 0.2, 0.7)), green.darkened(0.12))
		for up: float in [-0.08, 0.08]: # guns, inside of the tubes
			_add("detail", arm * _turn(Vector3(0, up - 0.1, 0), [[-2.9, 0.0], [-2.9, 0.06], [-0.6, 0.05]], 8), DARK)
		for tube in 6:
			var at := Vector3(side * (0.45 + 0.21 * (tube % 2)), -0.22 + 0.21 * (tube / 2), 0.0)
			_add("detail", arm * _turn(at, [[-1.7, 0.0], [-1.7, 0.1], [1.5, 0.1], [1.5, 0.0]], 10), green.darkened(0.2))
	_save("pantsir_turret", {"detail": _vertex_paint(0.0, 0.9)})


func _tor() -> void:
	var green := Color("#58604a")
	_running_gear(1.4, 0.45, 3.55, 6)
	_add("detail", _loft([_box_ring(-3.75, 1.5, 1.0, 0.75), _box_ring(-2.7, 1.65, 1.6, 0.5), _box_ring(3.5, 1.65, 1.65, 0.5),
			_box_ring(3.75, 1.55, 1.5, 0.8)]), green)
	_save("tor", {"detail": _vertex_paint(0.0, 0.9)})
	_add("detail", _loft([_box_ring(-1.6, 1.25, 1.5, 0.0), _box_ring(-1.2, 1.4, 1.85, 0.0), _box_ring(1.7, 1.4, 1.85, 0.0),
			_box_ring(2.0, 1.3, 1.6, 0.0)]), green.lightened(0.05))
	_add("detail", _block(Vector3(-0.6, 1.85, -0.7), Vector3(0.6, 1.95, 1.0)), green.darkened(0.25)) # lids over the missiles
	_add("detail", _tilted(Vector3(0, 0.95, -1.75), 0.1) * _block(Vector3(-0.8, -0.75, -0.15), Vector3(0.8, 0.85, 0.15)), green.lightened(0.22)) # tracking radar
	_add("detail", _block(Vector3(-0.15, 1.85, 1.3), Vector3(0.15, 2.8, 1.6)), DARK)
	_add("detail", _tilted(Vector3(0, 3.0, 1.45), 0.25) * _block(Vector3(-1.1, -0.4, -0.12), Vector3(1.1, 0.45, 0.12)), green.darkened(0.25)) # search radar
	_save("tor_turret", {"detail": _vertex_paint(0.0, 0.9)})


## A NASAMS II launcher set down on its legs: six canisters on a turning frame.
func _nasams() -> void:
	var green := Color("#4c5641")
	_add("detail", _block(Vector3(-1.15, 0.45, -3.0), Vector3(1.15, 0.75, 3.0)), green.darkened(0.15))
	for x: float in [-1.0, 1.0]:
		for z: float in [-2.7, 2.7]:
			_add("detail", _block(Vector3(x * 1.35 - 0.12, 0.0, z - 0.12), Vector3(x * 1.35 + 0.12, 0.85, z + 0.12)), DARK)
			_add("detail", _block(Vector3(x * 1.35 - 0.3, 0.0, z - 0.3), Vector3(x * 1.35 + 0.3, 0.08, z + 0.3)), DARK)
	_add("detail", _block(Vector3(-0.9, 0.75, 1.9), Vector3(0.9, 1.5, 2.9)), green) # generator
	_save("nasams", {"detail": _vertex_paint(0.0, 0.9)})
	_add("detail", _turn_up(0.0, 0.25, 0.8), DARK)
	for side: float in [-1.0, 1.0]:
		_add("detail", _block(Vector3(side * 0.7 - 0.08, 0.2, -0.3), Vector3(side * 0.7 + 0.08, 1.2, 0.5)), green.darkened(0.2))
	var rack := _tilted(Vector3(0, 1.45, 0.2), 0.52)
	for column in 3:
		for row in 2:
			var at := Vector3((column - 1) * 0.62, row * 0.62 - 0.1, 0.0)
			_add("detail", rack * _block(at + Vector3(-0.28, -0.28, -2.0), at + Vector3(0.28, 0.28, 1.9)), green.lightened(0.04))
			_add("detail", rack * _block(at + Vector3(-0.23, -0.23, -2.03), at + Vector3(0.23, 0.23, -1.98)), green.darkened(0.35))
	for z: float in [-1.2, 1.1]:
		_add("detail", rack * _block(Vector3(-0.97, -0.44, z - 0.06), Vector3(0.97, 0.86, z + 0.06)), green.darkened(0.25))
	_save("nasams_turret", {"detail": _vertex_paint(0.0, 0.9)})


## The missile that every anti-air vehicle fires. Its middle is the origin.
func _sam() -> void:
	_add("detail", _turn(Vector3.ZERO, [[-1.4, 0.0], [-1.2, 0.04], [-0.9, 0.06], [1.4, 0.06], [1.4, 0.0]], 14), Color("#c9ccc8"))
	for i in 4:
		_add("detail", _fin(i, Vector3.ZERO, [[0.05, 0.95, 1.35, 0.02], [0.26, 1.15, 1.35, 0.01]]), Color("#8d9296"))
		_add("detail", _fin(i, Vector3.ZERO, [[0.05, -0.8, -0.6, 0.015], [0.16, -0.7, -0.6, 0.01]]), Color("#8d9296"))
	_save("sam", {"detail": _vertex_paint(0.1, 0.5)})


## Raised at the front by this many radians and moved there.
func _tilted(at: Vector3, up: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, up), at)


## A round base standing between two heights.
func _turn_up(low: float, high: float, radius: float) -> PackedVector3Array:
	return Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO) \
			* _turn(Vector3.ZERO, [[-high, 0.0], [-high, radius], [-low, radius], [-low, 0.0]], 20)


func _barrel(at: Vector3, front: float, back: float, radius: float, colour: Color) -> void:
	_add("detail", _turn(at, [[front, 0.0], [front, radius], [back, radius], [back, 0.0]], 12), colour)


## Tyres on both sides, standing on the ground, at these places along the vehicle. x is the middle of a tyre.
func _wheels(x: float, radius: float, width: float, places: Array) -> void:
	_pair(func() -> Array:
		var pieces := []
		for z: float in places:
			var across := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, radius, z))
			var half := width * 0.5
			pieces.append(["detail", across * _turn(Vector3.ZERO, [[-half, 0.0], [-half, radius * 0.85], [-half * 0.6, radius],
					[half * 0.6, radius], [half, radius * 0.85], [half, 0.0]], 18), Color("#232322")])
			pieces.append(["detail", across * _turn(Vector3.ZERO, [[-half - 0.02, 0.0], [-half - 0.02, radius * 0.5], [half + 0.02, radius * 0.5],
					[half + 0.02, 0.0]], 12), Color("#4c4f41")])
		return pieces)


## Tracks and road wheels on both sides. x is the middle of a track, and long is half its length.
func _running_gear(x: float, width: float, long: float, wheels: int) -> void:
	_pair(func() -> Array:
		var pieces := [["detail", _loft([_box_ring(-long, width * 0.5, 0.9, 0.5, x), _box_ring(-long + 0.55, width * 0.5, 0.95, 0.0, x),
				_box_ring(long - 0.6, width * 0.5, 0.95, 0.0, x), _box_ring(long, width * 0.5, 0.9, 0.45, x)]), Color("#2b2a27")]]
		for i in wheels:
			var wheel := _turn(Vector3.ZERO, [[-0.04, 0.0], [-0.04, 0.33], [0.04, 0.33], [0.04, 0.0]], 14)
			var place := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + width * 0.5, 0.36, lerpf(-long + 0.85, long - 0.9, i / (wheels - 1.0))))
			pieces.append(["detail", place * wheel, Color("#4c4f41")])
		return pieces)


## Buildings reach 4 m into the ground, for sites that are not quite level.
func _warehouse() -> void:
	var rings := []
	for z: float in [-15.0, 15.0]:
		rings.append(PackedVector3Array([Vector3(8, -4, z), Vector3(8, 6, z), Vector3(0, 9, z), Vector3(-8, 6, z), Vector3(-8, -4, z)]))
	_add("detail", _loft(rings), Color("#6f7468"))
	var roof := []
	for z: float in [-15.6, 15.6]:
		roof.append(PackedVector3Array([Vector3(8.6, 5.8, z), Vector3(8.6, 6.05, z), Vector3(0, 9.3, z), Vector3(-8.6, 6.05, z), Vector3(-8.6, 5.8, z), Vector3(0, 9.0, z)]))
	_add("detail", _loft(roof, false), Color("#4a5257"))
	for z: float in [-15.0, 15.0]:
		_add("detail", _block(Vector3(-3, 0, z - 0.1), Vector3(3, 5, z + 0.1)), Color("#2e3336"))
	_save("warehouse", {"detail": _vertex_paint(0.0, 0.9)})


func _fuel_tank() -> void:
	var upright := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO) # -z becomes up
	var pale := Color("#9aa0a0")
	_add("detail", upright * _turn(Vector3.ZERO, [[-8.0, 0.0], [-7.2, 5.5], [-7.0, 5.5], [4.0, 5.5]], 32), pale)
	for height: float in [2.3, 4.7]:
		_add("detail", upright * _turn(Vector3.ZERO, [[-height - 0.15, 5.5], [-height - 0.15, 5.58], [-height, 5.58], [-height, 5.5]], 32), pale.darkened(0.35))
	_add("detail", _block(Vector3(-0.5, 0.0, 5.4), Vector3(0.5, 7.2, 5.7)), Color("#4a5257")) # ladder
	_save("fuel_tank", {"detail": _vertex_paint(0.1, 0.7)})


func _ammunition() -> void:
	_add("detail", _block(Vector3(-6, -4, -4), Vector3(6, 0.9, 4)), Color("#6b6c68"))
	for row in 2:
		for column in 4:
			for layer in 2 + (row + column) % 2:
				var corner := Vector3(-5.2 + column * 2.7, 0.9 + layer * 1.05, -2.9 + row * 3.2)
				_add("detail", _block(corner, corner + Vector3(2.3, 1.0, 2.6)), Color("#5c5b41") if (column + layer) % 2 == 0 else Color("#6d6547"))
	_save("ammunition", {"detail": _vertex_paint(0.0, 0.9)})


# --- Airbase. Every building's front faces -z, with the middle of its foot at the origin. ---

func _airbase() -> void:
	_shelter("shelter", false)
	_shelter("shelter_open", true)
	_maintenance_hangar()
	_control_tower()
	_squadron_building()
	_fire_station()
	_fuel_depot()
	_radar_dome()
	_floodlight_mast()
	_blast_wall()
	_windsock()


## A hardened aircraft shelter: a concrete arch behind a thicker front, with two steel doors on rails.
func _shelter(file: String, open: bool) -> void:
	var front := _arch(0.0, 13.4, 10.4)
	var mouth := _arch(0.0, 9.0, 7.4)
	_add("concrete", _loft([front, _arch(1.8, 13.4, 10.4)], false), PALE)
	_add("concrete", _loft([front, mouth], false, true), PALE)
	_add("concrete", _loft([_arch(1.8, 13.4, 10.4), _arch(1.8, 9.0, 7.4)], false), PALE)
	_add("concrete", _loft([_arch(1.8, 12.4, 9.4), _arch(36.0, 12.4, 9.4)]), GREENISH)
	_add("concrete", _loft([mouth, _arch(1.9, 9.0, 7.4)], false, true), PALE.darkened(0.3))
	for z: float in [9.0, 18.0, 27.0]: # joints between the castings
		_add("concrete", _loft([_arch(z - 0.25, 12.55, 9.55), _arch(z + 0.25, 12.55, 9.55)]), GREENISH.darkened(0.15))
	for side: float in [-1.0, 1.0]: # walls that take the open doors
		_add("concrete", _block(Vector3(side * 16.2 - 3.0, -0.6, 0.3), Vector3(side * 16.2 + 3.0, 4.2, 1.1)), PALE.darkened(0.08))
		var middle := side * (14.2 if open else 4.72)
		_add("metal", _block(Vector3(middle - 4.7, 0.05, -0.55), Vector3(middle + 4.7, 7.8, -0.2)), DOOR)
		for i in 5:
			var x := middle - 4.5 + i * 2.25
			_add("detail", _block(Vector3(x - 0.12, 0.05, -0.75), Vector3(x + 0.12, 7.8, -0.55)), DOOR.darkened(0.2))
		for y: float in [0.3, 3.9, 7.5]:
			_add("detail", _block(Vector3(middle - 4.7, y - 0.12, -0.7), Vector3(middle + 4.7, y + 0.12, -0.55)), DOOR.darkened(0.2))
	for x: float in [-19.0, 19.0]: # posts that carry the upper rail
		_add("detail", _block(Vector3(x - 0.2, -0.6, -0.1), Vector3(x + 0.2, 7.95, 0.3)), DARK_STEEL)
	for y: float in [0.0, 7.85]:
		_add("detail", _block(Vector3(-19.2, y - 0.1, -0.7), Vector3(19.2, y + 0.06 + y * 0.03, -0.15)), DARK_STEEL)
	_add("concrete", _block(Vector3(-3.5, -0.6, 35.5), Vector3(3.5, 5.0, 40.0)), PALE.darkened(0.1)) # where the exhaust leaves
	_add("detail", _block(Vector3(-2.4, 0.6, 39.9), Vector3(2.4, 4.2, 40.1)), DARK)
	if open:
		# The dark hall, drawn over the solid arch behind the mouth.
		_add("detail", _block(Vector3(-9.0, -0.6, 1.6), Vector3(9.0, 7.3, 1.78)), Color("#0b0c0e"))
		for x: float in [-4.5, 0.0, 4.5]:
			_add("lit", _block(Vector3(x - 0.9, 5.6, 1.5), Vector3(x + 0.9, 5.72, 1.6)))
	_save_building(file)


## An arch standing on the ground across the z axis, anticlockwise seen from behind.
func _arch(z: float, half: float, height: float) -> PackedVector3Array:
	var ring := PackedVector3Array([Vector3(half, -0.6, z)])
	for i in 25:
		var angle := PI * i / 24.0
		ring.append(Vector3(signf(cos(angle)) * pow(absf(cos(angle)), 0.8) * half, pow(sin(angle), 0.8) * height, z))
	ring.append(Vector3(-half, -0.6, z))
	return ring


## Windows in a row along a wall. The wall's origin is at its foot, and it faces its own -z.
func _windows(wall: Transform3D, from: float, to: float, count: int, low: float, size: Vector2, seed_number: int) -> void:
	for i in count:
		var x := lerpf(from, to, (i + 0.5) / count)
		var half := size.x * 0.5
		_add("detail", wall * _block(Vector3(x - half - 0.1, low - 0.1, -0.08), Vector3(x + half + 0.1, low + size.y + 0.1, 0.05)), Color("#d6d8d6"))
		var lit := (i * 7 + seed_number * 5) % 11 < 4
		for side: float in [-1.0, 1.0]: # two panes
			var pane := x + side * half * 0.5
			_add("lit" if lit else "glass", wall * _block(Vector3(pane - half * 0.46, low, -0.1), Vector3(pane + half * 0.46, low + size.y, 0.0)))
		_add("detail", wall * _block(Vector3(x - half - 0.15, low - 0.18, -0.2), Vector3(x + half + 0.15, low - 0.1, 0.05)), Color("#9a9d9e"))


## A door for people, with a lamp over it.
func _doorway(wall: Transform3D, x: float) -> void:
	_add("detail", wall * _block(Vector3(x - 0.65, 0.0, -0.08), Vector3(x + 0.65, 2.3, 0.05)), Color("#d6d8d6"))
	_add("detail", wall * _block(Vector3(x - 0.5, 0.0, -0.12), Vector3(x + 0.5, 2.15, 0.0)), DARK_STEEL)
	_add("detail", wall * _block(Vector3(x - 1.0, 2.6, -1.2), Vector3(x + 1.0, 2.72, 0.05)), DARK_STEEL)
	_add("lit", wall * _block(Vector3(x - 0.2, 2.4, -0.2), Vector3(x + 0.2, 2.55, 0.0)))


func _wall(at: Vector3, degrees: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), at)


## A round or many-sided post through pairs of height and radius, from the bottom up.
func _upright(at: Vector3, profile: Array, points: int) -> PackedVector3Array:
	var down := []
	for i in range(profile.size() - 1, -1, -1): # -z becomes up
		down.append([-profile[i][0], profile[i][1]])
	return Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at) * _turn(Vector3.ZERO, down, points)


func _rod(from: Vector3, to: Vector3, radius: float) -> PackedVector3Array:
	var way := (to - from).normalized()
	var place := Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.9 else Vector3.UP), from)
	return place * _loft([_ring(-from.distance_to(to), 0.0, radius, radius, -radius, 2.0, 6), _ring(0.0, 0.0, radius, radius, -radius, 2.0, 6)])


func _maintenance_hangar() -> void:
	var wall := Color("#6c7981")
	var gable := func(z: float, half: float, eaves: float, ridge: float, foot: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(half, foot, z), Vector3(half, eaves, z), Vector3(0, ridge, z),
				Vector3(-half, eaves, z), Vector3(-half, foot, z)])
	_add("metal", _loft([gable.call(0.6, 28.0, 13.0, 17.0, -0.6), gable.call(42.0, 28.0, 13.0, 17.0, -0.6)]), wall)
	_add("concrete", _block(Vector3(-28.15, -0.6, 0.45), Vector3(28.15, 1.3, 42.15)), PALE)
	var roof := func(z: float, reach: float, low: float, thick: float) -> PackedVector3Array:
		var drop := reach / 7.0
		return PackedVector3Array([Vector3(reach, 17.0 - drop + low, z), Vector3(reach, 17.0 - drop + low + thick, z), Vector3(0, 17.0 + low + thick, z),
				Vector3(-reach, 17.0 - drop + low + thick, z), Vector3(-reach, 17.0 - drop + low, z), Vector3(0, 17.0 + low, z)])
	_add("metal", _loft([roof.call(-0.2, 28.8, -0.05, 0.4), roof.call(42.8, 28.8, -0.05, 0.4)]), Color("#4d565c"))
	for z: float in [10.0, 21.0, 32.0]: # vents on the ridge
		_add("detail", _block(Vector3(-1.0, 16.8, z - 1.0), Vector3(1.0, 18.3, z + 1.0)), Color("#9aa3a8"))
	# Six sliding doors on two rails, each with a strip of windows.
	_add("detail", _block(Vector3(-23.6, 11.0, -0.3), Vector3(23.6, 12.2, 0.7)), DARK_STEEL)
	_add("detail", _block(Vector3(-23.6, -0.1, -0.3), Vector3(23.6, 0.06, 0.7)), DARK_STEEL)
	for i in 6:
		var x := -22.8 + i * 7.6
		var z := -0.15 if i % 2 == 0 else 0.2
		_add("metal", _block(Vector3(x, 0.06, z), Vector3(x + 7.7, 11.1, z + 0.3)), Color("#5d7383"))
		for edge: float in [x + 0.12, x + 7.58]:
			_add("detail", _block(Vector3(edge - 0.12, 0.06, z - 0.08), Vector3(edge + 0.12, 11.1, z)), Color("#46586a"))
		for pane in 4:
			_add("lit" if i in [1, 2, 4] else "glass", _block(Vector3(x + 0.6 + pane * 1.7, 7.0, z - 0.05), Vector3(x + 2.0 + pane * 1.7, 8.6, z)))
	# Offices and stores along one side.
	_add("concrete", _block(Vector3(28.0, -0.6, 6.0), Vector3(35.0, 4.6, 36.0)), PALE.lightened(0.1))
	_add("detail", _block(Vector3(27.9, 4.6, 5.7), Vector3(35.3, 4.9, 36.3)), DARK_STEEL)
	_windows(_wall(Vector3(28.0, 0.0, 6.0), 0.0), 2.6, 6.6, 2, 1.3, Vector2(1.4, 1.4), 2)
	_doorway(_wall(Vector3(28.0, 0.0, 6.0), 0.0), 1.4)
	_windows(_wall(Vector3(35.0, 0.0, 6.0), -90.0), 1.0, 29.0, 9, 1.3, Vector2(1.6, 1.4), 1)
	_save_building("maintenance_hangar")


## A flat-roofed block between its lowest and highest corners, with a plinth.
func _hall(low: Vector3, high: Vector3, surface: String, colour: Color) -> void:
	_add(surface, _block(Vector3(low.x, -0.6, low.z), high), colour)
	_add("concrete", _block(Vector3(low.x - 0.12, -0.6, low.z - 0.12), Vector3(high.x + 0.12, 0.6, high.z + 0.12)), PALE)
	_add("detail", _block(Vector3(low.x - 0.25, high.y, low.z - 0.25), Vector3(high.x + 0.25, high.y + 0.45, high.z + 0.25)), DARK_STEEL)


func _control_tower() -> void:
	_hall(Vector3(-16, 0, 0), Vector3(14, 7.4, 14), "concrete", PALE.lightened(0.12))
	for storey in 2:
		_windows(_wall(Vector3.ZERO, 0.0), -15.0, 1.0, 6, 1.3 + storey * 3.4, Vector2(1.7, 1.4), storey + 1)
		_windows(_wall(Vector3(-16, 0, 14), 90.0), 1.0, 13.0, 4, 1.3 + storey * 3.4, Vector2(1.7, 1.4), storey + 3)
		_windows(_wall(Vector3(14, 0, 0), -90.0), 1.0, 13.0, 4, 1.3 + storey * 3.4, Vector2(1.7, 1.4), storey)
		_windows(_wall(Vector3(14, 0, 14), 180.0), 1.0, 29.0, 9, 1.3 + storey * 3.4, Vector2(1.7, 1.4), storey + 5)
	_doorway(_wall(Vector3.ZERO, 0.0), 3.0)
	var at := Vector3(7.5, 0, 6)
	_add("concrete", _upright(at, [[-0.6, 4.1], [21.5, 4.1], [24.2, 6.2], [24.8, 6.2]], 8), PALE.lightened(0.16))
	for y: float in [11.0, 15.0, 19.0]: # one window for each landing of the stairs
		for turn: float in [0.0, 90.0, 180.0, 270.0]:
			var landing := Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), at)
			var face := 4.1 * cos(PI / 8.0)
			_add("glass", landing * _block(Vector3(-0.35, y, -face - 0.05), Vector3(0.35, y + 1.9, -face + 0.1)))
	# Gallery with a railing, then the cab, whose glass leans out so that it does not mirror the instruments.
	_add("detail", _upright(at, [[24.8, 0.0], [24.8, 7.6], [25.1, 7.6], [25.1, 0.0]], 8), Color("#777d80"))
	_add("concrete", _upright(at, [[25.1, 5.6], [26.2, 5.6]], 8), PALE.lightened(0.16))
	_add("glass", _upright(at, [[26.2, 5.5], [29.4, 6.4]], 8))
	_add("detail", _upright(at, [[29.4, 0.0], [29.4, 7.2], [30.0, 7.4], [30.3, 7.2], [30.3, 0.0]], 8), Color("#565e63"))
	for i in 8:
		var corner := Vector3(cos(TAU * (i + 0.5) / 8.0), 0.0, sin(TAU * (i + 0.5) / 8.0))
		var next := Vector3(cos(TAU * (i + 1.5) / 8.0), 0.0, sin(TAU * (i + 1.5) / 8.0))
		var low := at + Vector3.UP * 26.2
		_add("detail", _rod(low + corner * 5.52, low + corner * 6.42 + Vector3.UP * 3.2, 0.1), DARK_STEEL)
		_add("detail", _rod(low + (corner + next) * 2.76, low + (corner + next) * 3.21 + Vector3.UP * 3.2, 0.05), DARK_STEEL)
		var deck := at + Vector3.UP * 25.1
		_add("detail", _rod(deck + corner * 7.4, deck + corner * 7.4 + Vector3.UP * 1.1, 0.04), PALE)
		for y: float in [0.55, 1.1]:
			_add("detail", _rod(deck + corner * 7.4 + Vector3.UP * y, deck + next * 7.4 + Vector3.UP * y, 0.035), PALE)
	for mast: Array in [[Vector3(-2.5, 0, 1.0), 7.0], [Vector3(2.0, 0, -2.5), 4.5], [Vector3(2.8, 0, 2.2), 5.5]]:
		_add("detail", _rod(at + mast[0] + Vector3.UP * 30.3, at + mast[0] + Vector3.UP * (30.3 + mast[1]), 0.06), Color("#b9bec0"))
	_add("detail", _upright(at + Vector3(0, 30.5, 0), [[0.0, 0.0], [0.0, 0.5], [1.4, 0.5], [1.7, 0.3], [1.8, 0.0]], 12), Color("#d8dbdb"))
	_save_building("control_tower")


func _squadron_building() -> void:
	_hall(Vector3(-22, 0, 0), Vector3(22, 7.6, 14), "metal", Color("#6e4a44"))
	for storey in 2:
		var low := 1.4 + storey * 3.5
		_windows(_wall(Vector3.ZERO, 0.0), -21.0, -3.5, 6, low, Vector2(1.8, 1.5), storey)
		_windows(_wall(Vector3.ZERO, 0.0), 3.5, 21.0, 6, low, Vector2(1.8, 1.5), storey + 3)
		_windows(_wall(Vector3(22, 0, 14), 180.0), 1.0, 43.0, 14, low, Vector2(1.8, 1.5), storey + 1)
		_windows(_wall(Vector3(-22, 0, 14), 90.0), 2.0, 12.0, 3, low, Vector2(1.8, 1.5), storey + 2)
		_windows(_wall(Vector3(22, 0, 0), -90.0), 2.0, 12.0, 3, low, Vector2(1.8, 1.5), storey + 4)
	# The entrance: a glazed stairwell under a canopy.
	_add("concrete", _block(Vector3(-3.0, -0.6, -0.9), Vector3(3.0, 8.4, 1.0)), PALE.lightened(0.1))
	_add("lit", _block(Vector3(-1.9, 0.1, -0.95), Vector3(1.9, 2.5, -0.8)))
	_add("glass", _block(Vector3(-1.9, 3.6, -0.95), Vector3(1.9, 7.6, -0.8)))
	for x: float in [-1.9, -0.63, 0.63, 1.9]:
		_add("detail", _block(Vector3(x - 0.06, 0.1, -1.02), Vector3(x + 0.06, 7.6, -0.9)), DARK_STEEL)
	_add("detail", _block(Vector3(-3.4, 2.8, -3.2), Vector3(3.4, 3.1, -0.8)), DARK_STEEL)
	for x: float in [-3.1, 3.1]:
		_add("detail", _rod(Vector3(x, -0.3, -3.0), Vector3(x, 2.8, -3.0), 0.08), DARK_STEEL)
	for x: float in [-13.0, 9.0]: # air handling
		_add("detail", _block(Vector3(x, 8.0, 5.0), Vector3(x + 4.5, 9.9, 8.0)), Color("#a3aaad"))
		_add("detail", _block(Vector3(x + 0.4, 8.5, 4.93), Vector3(x + 4.1, 9.6, 5.0)), DARK)
	_save_building("squadron_building")


func _fire_station() -> void:
	_hall(Vector3(-15, 0, 0), Vector3(8, 6.6, 17), "metal", Color("#7f868a"))
	_hall(Vector3(8, 0, 1), Vector3(15, 4.0, 15), "concrete", PALE.lightened(0.1))
	for i in 3:
		var x := -11.3 + i * 7.4
		_add("detail", _block(Vector3(x - 2.8, 0.0, -0.1), Vector3(x + 2.8, 5.3, 0.1)), Color("#d6d8d6"))
		for panel in 5: # a folding door, glazed at head height
			_add("glass" if panel == 2 else "detail", _block(Vector3(x - 2.5, 0.05 + panel, -0.18), Vector3(x + 2.5, 1.0 + panel, 0.0)), Color("#7e3530"))
		_add("detail", _block(Vector3(x - 2.5, 5.55, -0.35), Vector3(x + 2.5, 5.75, 0.0)), DARK_STEEL)
	_windows(_wall(Vector3(8, 0, 1), 0.0), 2.6, 6.6, 2, 1.3, Vector2(1.5, 1.4), 1)
	_doorway(_wall(Vector3(8, 0, 1), 0.0), 1.4)
	_windows(_wall(Vector3(15, 0, 1), -90.0), 1.0, 13.0, 4, 1.3, Vector2(1.6, 1.4), 2)
	_hall(Vector3(9, 0, 9), Vector3(13, 14.5, 13), "concrete", PALE.lightened(0.05)) # where hoses hang to dry
	_add("glass", _block(Vector3(10.2, 11.5, 8.93), Vector3(11.8, 13.6, 9.1)))
	_save_building("fire_station")


## Three tanks inside a wall that holds a leak, and the pump house in front.
func _fuel_depot() -> void:
	for side: float in [-1.0, 1.0]:
		_add("concrete", _block(Vector3(side * 25.0 - 0.2, -0.6, 8.0), Vector3(side * 25.0 + 0.2, 1.5, 26.0)), PALE)
	for z: float in [8.0, 26.0]:
		_add("concrete", _block(Vector3(-25.2, -0.6, z - 0.2), Vector3(25.2, 1.5, z + 0.2)), PALE)
	for x: float in [-16.0, 0.0, 16.0]:
		var at := Vector3(x, 0, 17)
		_add("detail", _upright(at, [[-0.6, 6.0], [8.0, 6.0]], 32), Color("#c6cac8"))
		_add("detail", _upright(at, [[8.0, 6.0], [9.0, 0.0]], 32), Color("#8f9493"))
		for y: float in [2.6, 5.2, 7.9]:
			_add("detail", _upright(at, [[y, 6.0], [y, 6.08], [y + 0.18, 6.08], [y + 0.18, 6.0]], 32), Color("#9da3a2"))
		_add("detail", _upright(at, [[8.95, 0.0], [8.95, 0.35], [9.5, 0.35], [9.5, 0.0]], 12), DARK_STEEL)
		for rail: float in [-0.3, 0.3]: # ladder
			_add("detail", _rod(at + Vector3(rail, 0.0, -6.25), at + Vector3(rail, 9.0, -6.25), 0.04), DARK_STEEL)
		for rung in 18:
			_add("detail", _rod(at + Vector3(-0.3, 0.4 + rung * 0.47, -6.25), at + Vector3(0.3, 0.4 + rung * 0.47, -6.25), 0.025), DARK_STEEL)
		_add("detail", _rod(at + Vector3(2.0, 0.5, -5.5), Vector3(x + 2.0, 0.5, 6.0), 0.16), Color("#8d9499"))
	_add("detail", _rod(Vector3(-14.0, 0.5, 6.0), Vector3(18.0, 0.5, 6.0), 0.2), Color("#8d9499"))
	_hall(Vector3(-4, 0, 1), Vector3(4, 3.4, 5), "concrete", PALE.lightened(0.1))
	_doorway(_wall(Vector3(0, 0, 1), 0.0), -2.0)
	_windows(_wall(Vector3(0, 0, 1), 0.0), -0.5, 3.5, 2, 1.2, Vector2(1.3, 1.1), 1)
	_save_building("fuel_depot")


## A surveillance radar under a dome of flat panels.
func _radar_dome() -> void:
	_add("concrete", _upright(Vector3.ZERO, [[-0.6, 5.6], [9.0, 5.6], [9.0, 7.0], [9.6, 7.0], [9.6, 0.0]], 16), PALE)
	_hall(Vector3(-5, 0, -9), Vector3(5, 3.6, -3), "concrete", PALE.lightened(0.1))
	_doorway(_wall(Vector3(0, 0, -9), 0.0), 0.0)
	var ball := SphereMesh.new()
	ball.radius = 8.0
	ball.height = 16.0
	ball.radial_segments = 18
	ball.rings = 9
	var corners := ball.get_faces()
	for i in range(0, corners.size(), 3):
		var panel := PackedVector3Array([corners[i], corners[i + 2], corners[i + 1]]) # this mesh runs clockwise
		for k in 3:
			panel[k].y += 15.5
		if minf(panel[0].y, minf(panel[1].y, panel[2].y)) > 7.0:
			_add("detail", panel, Color("#dfe3e4").darkened(0.05 * ((i / 3) % 3))) # one at a time, so that they stay flat
	_save_building("radar_dome")


func _floodlight_mast() -> void:
	_add("concrete", _upright(Vector3.ZERO, [[-0.6, 0.9], [0.7, 0.9], [0.7, 0.0]], 12), PALE)
	_add("detail", _upright(Vector3.ZERO, [[0.7, 0.32], [23.0, 0.16], [23.0, 0.0]], 12), Color("#9ba2a5"))
	for y: float in [21.2, 22.6]:
		_add("detail", _block(Vector3(-2.4, y - 0.08, -0.25), Vector3(2.4, y + 0.08, 0.0)), DARK_STEEL)
		for i in 4:
			var lamp := _tilted(Vector3(-1.95 + i * 1.3, y, -0.45), -0.6)
			_add("detail", lamp * _block(Vector3(-0.48, -0.38, -0.15), Vector3(0.48, 0.38, 0.2)), DARK_STEEL)
			_add("lit", lamp * _block(Vector3(-0.4, -0.3, -0.18), Vector3(0.4, 0.3, -0.14)))
	_save_building("floodlight_mast")


## Concrete walls that stop splinters from one shelter reaching the next.
func _blast_wall() -> void:
	for i in 8:
		var x := -10.6 + i * 3.02
		_add("concrete", _loft([_box_ring(-1.1, 1.48, 0.25, -0.6, x), _box_ring(-0.35, 1.48, 0.7, -0.6, x), _box_ring(-0.18, 1.48, 4.2, -0.6, x),
				_box_ring(0.18, 1.48, 4.2, -0.6, x), _box_ring(0.35, 1.48, 0.7, -0.6, x), _box_ring(1.1, 1.48, 0.25, -0.6, x)]),
				PALE.darkened(0.06 * (i * 5 % 4)))
	_save_building("blast_wall")


func _windsock() -> void:
	_add("concrete", _upright(Vector3.ZERO, [[-0.6, 0.7], [0.4, 0.7], [0.4, 0.0]], 12), PALE)
	_add("detail", _upright(Vector3.ZERO, [[0.4, 0.09], [6.6, 0.06], [6.6, 0.0]], 10), Color("#d9dcdc"))
	var sock := _tilted(Vector3(0, 6.3, 0), -0.22)
	for i in 5:
		var ring := func(part: float) -> PackedVector3Array:
			var radius := lerpf(0.45, 0.2, part / 5.0)
			return _ring(-0.2 - part * 0.72, 0.0, radius, radius, -radius, 2.0, 14)
		for inside: bool in [false, true]:
			_add("detail", sock * _loft([ring.call(i + 1.0), ring.call(i * 1.0)], false, inside), Color("#c8501e") if i % 2 == 0 else Color("#e4e4e0"))
	_save_building("windsock")


## Saves everything added so far, each surface with its own material.
func _save_building(file: String) -> void:
	var materials := {}
	for surface: String in _surfaces:
		materials[surface] = _building_material(surface)
	_save(file, materials)


func _building_material(surface: String) -> StandardMaterial3D:
	var material := _vertex_paint(0.0, 0.85)
	match surface:
		"concrete":
			material.albedo_texture = load(TEXTURES + "concrete_color.jpg")
			material.albedo_color = Color(2.45, 2.5, 2.6) # the scan is dark, and this evens it out to the vertex colour
			material.normal_texture = load(TEXTURES + "concrete_normal.jpg")
			material.uv1_scale = Vector3.ONE / 6.0
		"metal":
			material.normal_texture = _corrugation()
			material.normal_scale = 0.7
			material.uv1_scale = Vector3.ONE / 0.4
			material.metallic = 0.15
			material.roughness = 0.5
		"glass":
			material.vertex_color_use_as_albedo = false
			material.albedo_color = Color("#141c22")
			material.metallic = 0.5
			material.roughness = 0.08
		"lit":
			material.vertex_color_use_as_albedo = false
			material.albedo_color = Color("#4a4034")
			material.emission_enabled = true
			material.emission = Color("#ffcf94")
			material.emission_energy_multiplier = 1.6
	if material.normal_texture != null: # these models have no UVs
		material.normal_enabled = true
		material.uv1_triplanar = true
	return material


## The normal map of one rib of steel cladding, upright on walls.
func _corrugation() -> ImageTexture:
	var picture := Image.create(32, 4, false, Image.FORMAT_RGB8)
	for x in 32:
		var slope := 0.0
		if x in range(6, 11):
			slope = -0.7
		elif x in range(21, 26):
			slope = 0.7
		var normal := Vector3(slope, 0.0, 1.0).normalized() * 0.5 + Vector3.ONE * 0.5
		for y in 4:
			picture.set_pixel(x, y, Color(normal.x, normal.y, normal.z))
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)


# --- Shapes. Each returns triangles as a flat list of corners, facing outwards. ---

## A rounded outline across the z axis. Squareness 2 is an ellipse, and higher is boxier.
func _ring(z: float, x: float, half_width: float, top: float, bottom: float, squareness: float, points: int, slant := 0.0) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in points:
		var angle := TAU * (i + 0.5) / points
		var across := signf(cos(angle)) * pow(absf(cos(angle)), 2.0 / squareness)
		var up := signf(sin(angle)) * pow(absf(sin(angle)), 2.0 / squareness)
		var y := lerpf(bottom, top, up * 0.5 + 0.5)
		ring.append(Vector3(x + across * half_width, y, z + (top - y) * slant))
	return ring


## A rectangle across the z axis, standing between two heights.
func _box_ring(z: float, half_width: float, top: float, bottom: float, x := 0.0) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x + half_width, bottom, z), Vector3(x + half_width, top, z),
			Vector3(x - half_width, top, z), Vector3(x - half_width, bottom, z)])


## A box between its lowest and highest corners.
func _block(low: Vector3, high: Vector3) -> PackedVector3Array:
	var rings := []
	for z: float in [low.z, high.z]:
		rings.append(_box_ring(z, (high.x - low.x) * 0.5, high.y, low.y, (high.x + low.x) * 0.5))
	return _loft(rings)


## The flat body's outline: bulging in the middle and sharp at the sides.
func _lens(r: Array) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for side in 2:
		for i in 16:
			var part := cos(PI * i / 16.0) * (1.0 if side == 0 else -1.0)
			var height: float = (r[3] if side == 0 else r[4]) - r[2]
			ring.append(Vector3(part * r[1], r[2] + height * (1.0 - pow(absf(part), 2.4)), r[0]))
	return ring


## Skin over rings with equal numbers of points.
func _loft(rings: Array, capped := true, inside_out := false) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for k in rings.size() - 1:
		var a: PackedVector3Array = rings[k]
		var b: PackedVector3Array = rings[k + 1]
		for i in a.size():
			var j := (i + 1) % a.size()
			faces.append_array([a[i], a[j], b[j], a[i], b[j], b[i]])
	if capped:
		for end in 2:
			var ring: PackedVector3Array = rings[0] if end == 0 else rings[-1]
			var middle := Vector3.ZERO
			for point in ring:
				middle += point / ring.size()
			for i in ring.size():
				var j := (i + 1) % ring.size()
				faces.append_array([middle, ring[j], ring[i]] if end == 0 else [middle, ring[i], ring[j]])
	# Rings run anticlockwise seen from behind, and must be given front to back.
	return _flipped(faces) if inside_out else faces


## Turned on a lathe round the z axis. The profile is pairs of z and radius.
func _turn(centre: Vector3, profile: Array, points: int) -> PackedVector3Array:
	var rings := []
	for p: Array in profile:
		rings.append(_ring(centre.z + p[0], centre.x, p[1], centre.y + p[1], centre.y - p[1], 2.0, points))
	return _loft(rings, false)


## Half a ball flattened to these half sizes, standing on its flat side. A negative height hangs down.
func _dome(at: Vector3, size: Vector3) -> PackedVector3Array:
	var rings := []
	for k in range(-6, 7):
		var part := sin(PI * k / 12.0) * 0.999
		var ring := PackedVector3Array()
		for i in 12:
			var angle := PI * i / 11.0
			ring.append(at + Vector3(cos(angle), sin(angle), 0.0) * sqrt(1.0 - part * part) * size + Vector3(0, 0, part * size.z))
		rings.append(ring)
	var faces := _loft(rings)
	return faces if size.y > 0.0 else _flipped(faces)


## A wing or fin through stations of leading edge, trailing edge and thickness, given from root to tip.
func _blade(stations: Array, thick_way: Vector3) -> PackedVector3Array:
	var rings := []
	for s: Array in stations:
		var ring := PackedVector3Array()
		for p: Array in [[0.0, 0.0], [0.05, 0.5], [0.2, 0.9], [0.4, 1.0], [0.7, 0.62], [1.0, 0.06],
				[1.0, -0.06], [0.7, -0.62], [0.4, -1.0], [0.2, -0.9], [0.05, -0.5]]:
			ring.append((s[0] as Vector3).lerp(s[1], p[0]) + thick_way * s[2] * 0.5 * p[1])
		rings.append(ring)
	var faces := _loft(rings)
	return faces if _volume(faces) > 0.0 else _flipped(faces)


## One of four missile fins in an X. Stations are distance from the axis, leading edge, trailing edge and thickness.
func _fin(number: int, at: Vector3, stations: Array) -> PackedVector3Array:
	var turn := Basis(Vector3.BACK, PI * 0.25 + PI * 0.5 * number)
	var blade := []
	for s: Array in stations:
		blade.append([at + turn * Vector3(s[0], 0, 0) + Vector3(0, 0, s[1]), at + turn * Vector3(s[0], 0, 0) + Vector3(0, 0, s[2]), s[3]])
	return _blade(blade, turn.y)


func _volume(faces: PackedVector3Array) -> float:
	var volume := 0.0
	for i in range(0, faces.size(), 3):
		volume += (faces[i] - faces[0]).dot((faces[i + 1] - faces[0]).cross(faces[i + 2] - faces[0]))
	return volume


func _flipped(faces: PackedVector3Array) -> PackedVector3Array:
	var flipped := faces.duplicate()
	flipped.reverse()
	return flipped


# --- Building the mesh ---

## Adds what a function makes for the right-hand side, and its mirror image.
func _pair(half: Callable) -> void:
	for piece: Array in half.call():
		_add(piece[0], piece[1], piece[2])
		var other := PackedVector3Array()
		for corner: Vector3 in piece[1]:
			other.append(corner * Vector3(-1, 1, 1))
		_add(piece[0], _flipped(other), piece[2])


## Adds triangles to a surface, smoothing edges of less than about 40 degrees. "paint_wing" and "paint_engine" are paint
## too, but _bear_uv() places them apart.
func _add(surface: String, faces: PackedVector3Array, colour := Color.WHITE) -> void:
	var petals := surface == "petals"
	if petals:
		surface = "detail"
	var part := surface
	if surface.begins_with("paint"):
		surface = "paint"
	var into: Dictionary = _surfaces.get_or_add(surface, {"points": PackedVector3Array(), "normals": PackedVector3Array(),
			"colours": PackedColorArray(), "uvs": PackedVector2Array()})
	var around := {}
	var flat := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
		flat.append(normal)
		for k in 3:
			around.get_or_add(faces[i + k].snappedf(0.0001), []).append(normal)
	for f in flat.size():
		if flat[f].length() < 1e-9:
			continue
		var facing := flat[f].normalized()
		var shade := colour
		if petals:
			shade = Color("#26282b") if (f / 2) % 2 == 0 else Color("#3a3c40")
		for k in [0, 2, 1]: # Godot's front faces run clockwise
			var corner := faces[f * 3 + k]
			var normal := Vector3.ZERO
			for other: Vector3 in around[corner.snappedf(0.0001)]:
				if other.normalized().dot(facing) > 0.76:
					normal += other
			into.points.append(corner)
			into.normals.append(normal.normalized())
			into.colours.append(shade)
			into.uvs.append(_uv.call(corner, facing, part))


## Where a point of the MiG-29 lies on its 2048 x 2048 paint, at 92 pixels for each drawing unit: seen from above at
## the top, half of it from below in the middle, and from the side at the bottom.
func _mig_uv(point: Vector3, facing: Vector3, _part: String) -> Vector2:
	var across := 1931.4 - point.y * 92.0
	if facing.y > 0.5:
		across = 550.0 + point.x * 92.0
	elif facing.y < -0.5:
		across = 1104.0 + absf(point.x) * 92.0
	return Vector2(920.0 + point.z * 92.0, across) / 2048.0


## Where a point of the Tu-95MS lies on its paint, which is 960 x 1280 drawing units: half of it from above at the top, half
## from below in the middle, then its side, and at the bottom the sides of the inner and the outer engines.
func _bear_uv(point: Vector3, facing: Vector3, part: String) -> Vector2:
	var across := 1150.0 - point.y
	var limit := 0.5
	if part == "paint_wing":
		limit = 0.0 if absf(facing.x) < 0.7 else 1.0 # wings have no side, and the fin has nothing else
	elif part == "paint_engine":
		across = (1206.0 if absf(point.x) < 176.0 else 1249.0) - point.y
	if facing.y > limit:
		across = absf(point.x)
	elif facing.y < -limit:
		across = 480.0 + absf(point.x)
	return Vector2((440.0 + point.z) / 960.0, across / 1280.0)


## Worn paint in the colours of the corners. The pattern is the F-16AM's and is laid on from all sides, drawn out along the body
## as if by the wind, which also keeps it from repeating within most weapons.
func _worn(roughness: float) -> StandardMaterial3D:
	var material := _sheets(_vertex_paint(1.0, 1.0), OUT + "f16am_665/f16am_665_worn")
	material.roughness = minf(roughness / 0.78, 1.0) # the pattern's own is about 0.78
	material.albedo_color = Color(0.86, 0.86, 0.86) # years of dirt, and dark enough not to glare in the sun
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(1.7, 1.7, 0.6)
	return material


## Colour, relief, and in one picture how much sky a place sees, how rough and how metallic it is.
func _sheets(material: StandardMaterial3D, path: String) -> StandardMaterial3D:
	material.albedo_texture = load(path + "_color.png")
	material.normal_enabled = true
	material.normal_texture = load(path + "_normal.png")
	material.ao_enabled = true
	material.ao_texture = load(path + "_orm.png")
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness_texture = material.ao_texture
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic = 1.0
	material.metallic_texture = material.ao_texture
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return material


## Screws flush in the skin of a round body, all the way round it at each of these places behind at.
func _screws(at: Vector3, places: Array, radius: float, count := 12) -> void:
	for z: float in places:
		for i in count:
			var out := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 0.25) / count)
			var middle := at + out * (radius + 0.0012) + Vector3(0, 0, z)
			var faces := PackedVector3Array()
			for k in 6:
				for angle: float in [NAN, TAU * k / 6.0, TAU * (k + 1) / 6.0]:
					faces.append(middle if is_nan(angle) else middle + (Vector3.BACK * cos(angle) + out.cross(Vector3.BACK) * sin(angle)) * 0.004)
			_add("detail", faces if (faces[1] - faces[0]).cross(faces[2] - faces[0]).dot(out) > 0.0 else _flipped(faces), Color("#4b5056"))


## A fin of a weapon, its leading edge knocked to bare metal here and there.
func _chipped_fin(number: int, at: Vector3, stations: Array, colour: Color) -> void:
	_add("detail", _fin(number, at, stations), colour)
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([number, stations])
	for s in stations.size() - 1:
		var from: Array = stations[s]
		var to: Array = stations[s + 1]
		var length := Vector2(to[0] - from[0], to[1] - from[1]).length()
		var along := luck.randf_range(0.0, 0.05)
		while along < length:
			var chip := []
			var long := luck.randf_range(0.008, 0.05)
			for part: Array in [[0.0, 0.001], [0.5, luck.randf_range(0.003, 0.008)], [1.0, 0.001]]:
				var t := minf((along + long * part[0]) / length, 1.0)
				var front := lerpf(from[1], to[1], t)
				var chord := lerpf(from[2], to[2], t) - front
				# As thick as the fin is that far behind its edge, see _blade().
				var thick := lerpf(from[3], to[3], t) * minf(part[1] / chord / 0.05, 1.0) * 0.5
				chip.append([lerpf(from[0], to[0], t), front - 0.0008, front + part[1], thick + 0.0014])
			_add("detail", _fin(number, at, chip), Color("#a9adaf"))
			along += long + luck.randf_range(0.01, 0.12)


## Writes one of the STENCILS along both sides of a round body: its front end this far behind at, and this high.
func _stencil(text: int, at: Vector3, z: float, radius: float, height: float, colour := DARK) -> void:
	var into: Dictionary = _surfaces.get_or_add("stencil", {"points": PackedVector3Array(), "normals": PackedVector3Array(),
			"colours": PackedColorArray(), "uvs": PackedVector2Array()})
	var length := STENCILS[text].length() * LETTER * height
	const STEPS := 4
	for side: float in [1.0, -1.0]:
		for step in STEPS:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var down := (step + corner.y) / STEPS
				var angle := (0.5 - down) * height / radius
				var out := Vector3(side * cos(angle), sin(angle), 0.0)
				into.points.append(at + out * (radius + 0.0015) + Vector3(0, 0, z + length * (1.0 - corner.x if side > 0.0 else corner.x)))
				into.normals.append(out)
				into.colours.append(colour)
				into.uvs.append(Vector2(corner.x * STENCILS[text].length() * LETTER / ROWS, (text + down) / ROWS))


## The letters' paint. They are gone before they could flicker on the skin behind them.
func _stencil_paint() -> StandardMaterial3D:
	var material := _vertex_paint(0.0, 0.7)
	material.albedo_texture = load(OUT + "stencils.png")
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 40.0
	material.distance_fade_max_distance = 25.0
	return material


func _vertex_paint(metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.metallic = metallic
	material.roughness = roughness
	return material


## Writes the surfaces added so far as one mesh, with simpler versions for when it is far away.
func _save(file: String, materials: Dictionary, size := 1.0) -> void:
	var importer := ImporterMesh.new()
	var triangles := 0
	if _surfaces.has("stencil"):
		materials["stencil"] = _stencil_paint()
	for surface: String in materials:
		var data: Dictionary = _surfaces[surface]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in data.points.size():
			tool.set_normal(data.normals[i])
			if surface in ["paint", "stencil"]:
				tool.set_uv(data.uvs[i])
			if surface in ["detail", "stencil", "blur", "concrete", "metal"]:
				tool.set_color(data.colours[i])
			tool.add_vertex(data.points[i] * size)
		tool.index()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays(), [], {}, materials[surface], surface)
		triangles += data.points.size() / 3
	importer.generate_lods(60.0, 25.0, [])
	_surfaces.clear()
	var mesh := importer.get_mesh()
	print(file, ": ", triangles, " triangles, ", mesh.get_aabb(), " saved: ", error_string(ResourceSaver.save(mesh, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)))
