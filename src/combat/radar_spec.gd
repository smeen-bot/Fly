class_name RadarSpec
extends Resource
## Every number that makes one aircraft's radar different from another. The defaults are the F-16AM's AN/APG-66(V)3.
## Values are War Thunder's own (us_an_apg_66_v_3 and su_n_010m, read from the community datamine on 2026-12-25, and us_an_apg_66_v_2_hms for the helmet zone),
## except where a comment says estimate. SI units, angles in degrees.

@export var title := "AN/APG-66"
## Metres from which it sees an aircraft of reference_area square metres, and the furthest it can measure at all.
@export var reach: float = 55000.0
@export var reference_area: float = 3.0
@export var farthest: float = 74000.0
## Aircraft crossing its view hide in the ground's echo while they come or go slower than this, in m/s: the notch.
@export var search_notch: float = 30.0
@export var track_notch: float = 20.0
## Half the height of the beam, and the height from one bar of the scan to the next.
@export var beam: float = 4.8
@export var bar_height: float = 3.4
## How far off the nose the antenna turns: to each side, down and up.
@export var gimbal_side: float = 60.0
@export var gimbal_down: float = 60.0
@export var gimbal_up: float = 60.0
## The scan stays level however the aircraft banks, until the nose points this steeply up or down. From there it goes over to the aircraft's
## own axes, which it has at 90. War Thunder's pitchStabLimit; the going over is an estimate.
@export var level_until: float = 70.0
## Degrees per second at which the scan turns to another target in TWS, or back from a lost one. Estimate.
@export var slew: float = 90.0
## Seconds a TWS track lasts unseen: War Thunder's timeOut.
@export var tws_memory: float = 8.0
## The scan zones: degrees to each side, bars, and seconds for the whole of it.
@export var search_zones: PackedVector3Array = [Vector3(30, 4, 3.8), Vector3(10, 2, 0.65), Vector3(60, 2, 3.8)]
@export var tws_zones: PackedVector3Array = [Vector3(25, 2, 1.5), Vector3(10, 4, 1.2)]
## The close combat zones, boresight, vertical and HUD: half width, half height, degrees above the nose, and seconds to scan.
@export var acm_zones: PackedVector4Array = [Vector4(1.75, 1.75, -3, 0.3), Vector4(4.8, 20, 15, 1), Vector4(10, 9.6, 0, 1)]
## The same for the zone the helmet sight aims, around where it points. ZERO for a radar without that mode.
@export var helmet_zone := Vector4(0.75, 1.5, 0, 0.2)
@export var acm_reach: float = 18500.0
## Metres from the bottom to the top of the picture.
@export var scopes: PackedFloat32Array = [37000.0, 74000.0, 18500.0]
