"""Every instrument panel of the cockpit: its size, and where its controls and dials sit, in metres from its middle.

cockpit.py builds the controls from this and paint_cockpit.py paints the faces under them, so the two always agree.
Which instruments there are and roughly where follows the published layout of the F-16A MLU cockpit; the drawing, sizes and
exact places are our own.
"""
SHEET, SCALE, MARGIN = 4096, 3900, 10  # pixels, pixels per metre, pixels between faces

# Degrees that the dials turn to for a value. cockpit.gd needs the same numbers.
SPEED = [(0, 0), (100, 40), (200, 120), (400, 216), (600, 276), (850, 340)]
MACH = [(0, 0), (.5, 60), (1.0, 130), (1.5, 200), (2.0, 262), (2.5, 318)]


def between(curve, value):
    for (a, x), (b, y) in zip(curve, curve[1:]):
        if value <= b:
            return x + (y - x) * (value - a) / (b - a)
    return curve[-1][1]


# (width, height, controls). A control is (kind, x, y, label or data ...).
def toggles(y, *items):
    return [("toggle", x, y, name) for x, name in items]


def knobs(y, r, *items):
    return [("knob", x, y, name, r) for x, name in items]


def box(x0, y0, x1, y1, title):
    return ("box", (x0 + x1) / 2, (y0 + y1) / 2, title, x1 - x0, y1 - y0)


PANELS = {
    # Up front, below the head-up display.
    "keypad": (.168, .136, [("key", x, y, name) for y, names in ((.012, ("1 T-ILS", "2 ALOW", "3", "RCL")), (-.013, ("4 STPT", "5 CRUS", "6 TIME", "ENTR")),
                                                               (-.038, ("7 MARK", "8 FIX", "9 A-CAL", "0 M-SEL"))) for x, name in zip((-.045, -.020, .005, .032), names)]
               + [("round_key", x, .048, name) for x, name in ((-.058, "COM1"), (-.036, "COM2"), (-.014, "IFF"), (.008, "LIST"), (.036, "A-A"), (.060, "A-G"))]
               + [("wheel", -.074, .012, "SYM"), ("wheel", .074, .012, "BRT"), ("wheel", -.074, -.030, "RET"), ("wheel", .074, -.030, "CONT"),
                  ("rocker", .056, -.004, "FLIR"), ("toggle", .056, -.042, "GAIN"), ("rocker", -.045, -.058, ""), ("cross", -.010, -.058, "DCS"), ("toggle", .026, -.060, "DRIFT")]),
    "data_display": (.122, .044, [("text", 0, 0, ("UHF  305.00   STPT  5", "VHF  122.10   14:26:07", "M1 3C  6400   T 57X"))]),
    "threat": (.098, .098, [("scope", 0, 0, "", .040)]),
    "standby": (.150, .062, [("standby_horizon", -.040, 0, "", .025), ("counter", .034, 0, "FUEL FLOW", "05600")]),
    "display": (.158, .158, [("screen", 0, 0, "", .1016)] + [("side_key", s * .067, y, "") for s in (-1, 1) for y in (-.036, -.018, 0, .018, .036)]
                + [("side_key", x, s * .067, "") for s in (-1, 1) for x in (-.036, -.018, 0, .018, .036)] + [("rocker", s * .067, t * .062, "") for s in (-1, 1) for t in (-1, 1)]),
    # The pedestal between the pilot's knees.
    "pedestal": (.212, .372, [("speed", -.053, .132, "", .044), ("altitude", .053, .132, "", .044), ("tape", -.084, .038, "AOA", .024, .066), ("ball", -.006, .036, "", .046),
                              ("tape", .076, .038, "VVI", .024, .066), ("heading", -.006, -.074, "", .049), ("knob", -.083, -.046, "INSTR MODE", .009), ("knob", -.083, -.096, "CRS", .007),
                              ("knob", .077, -.046, "FUEL QTY SEL", .009), ("knob", .077, -.096, "HDG", .007), ("toggle", .077, -.140, "EXT FUEL"), ("plate", -.04, -.152, "PEDAL ADJ")]),
    "engine": (.066, .262, [("gauge", 0, .098, "OIL", .027, (0, 20, 40, 60, 80, 100), "PSI", .45), ("gauge", 0, .035, "NOZ POS", .027, (0, 20, 40, 60, 80, 100), "%", .15),
                            ("gauge", 0, -.028, "RPM", .027, (0, 20, 40, 60, 70, 80, 90, 100, 110), "%", .74), ("gauge", 0, -.091, "FTIT", .027, (2, 4, 6, 7, 8, 9, 10, 12), "C X100", .52)]),
    "arming": (.066, .230, toggles(.078, (0, "MASTER ARM")) + [("guard", 0, .032, "LASER ARM")] + [("push", 0, -.008, "ALT REL")] + toggles(-.050, (-.015, "PITCH"), (.015, "ROLL")) + toggles(-.092, (0, "AVTR"))),
    "gear": (.176, .196, [("gear_handle", .058, .010, "LG"), ("lights3", -.004, .058, "WHEELS DOWN"), ("jettison", -.058, .062, "EMER STORES JETT")]
             + toggles(.008, (-.066, "GND JETT"), (-.034, "HOOK"), (-.002, "BRAKES")) + toggles(-.044, (-.066, "STORES"), (-.034, "ANTI SKID"), (-.002, "LDG LT")) + [("push", .030, -.044, "HORN"), ("push", .060, -.050, "DN LOCK")]
             + [("indicator", -.050, -.082, "SPEED BRAKE"), ("push", .010, -.080, "")]),
    "right_aux": (.176, .196, [("gauge", -.050, .058, "FUEL QTY", .030, (0, 2, 4, 6, 8, 10), "LBS X1000", .55), ("compass", .034, .062, "", .024), ("gauge", -.056, -.012, "HYD A", .022, (0, 1, 2, 3, 4), "X1000", .75),
                               ("gauge", .000, -.012, "HYD B", .022, (0, 1, 2, 3, 4), "X1000", .75), ("gauge", .054, -.012, "OXY", .022, (0, 1, 2, 3, 4, 5), "LITERS", .8),
                               ("clock", .054, -.068, "", .024), ("lamps", -.030, -.066, "CAUTION", ("FLCS", "ELEC", "ENG", "FUEL", "AVION", "SEAT", "OXY", "HOOK", "SKID", "ANTI", "CADC", "EQUIP"))]),
    # Consoles beside the seat: x across, y forward.
    "left_console": (.186, .760, [box(-.088, .235, .088, .372, "THROTTLE"),
                                  box(-.088, .150, .0, .228, "FUEL"), *toggles(.196, (-.066, "MASTER"), (-.040, "TANK")), ("knob", -.016, .194, "FEED", .010),
                                  box(.006, .150, .088, .228, "MANUAL TRIM"), *knobs(.200, .009, (.026, "ROLL"), (.050, "PITCH"), (.074, "YAW")),
                                  box(-.088, .060, .0, .144, "ENG AND JET START"), ("guard", -.066, .104, "JFS"), *toggles(.104, (-.040, "AB RESET"), (-.014, "MAX PWR")),
                                  box(.006, .060, .088, .144, "AUDIO 1"), *knobs(.118, .008, (.022, "COMM1"), (.047, "COMM2"), (.072, "MSL")), *knobs(.084, .008, (.022, "SEC"), (.047, "TF"), (.072, "THREAT")),
                                  box(-.088, -.030, .0, .054, "EPU"), ("guard", -.058, .012, "NORM"), ("toggle", -.022, .012, "TEST"),
                                  box(.006, -.030, .088, .054, "AUDIO 2"), *knobs(.012, .009, (.026, "INTERCOM"), (.066, "TACAN")),
                                  box(-.088, -.125, .0, -.036, "ELEC"), ("toggle", -.062, -.080, "MAIN PWR"), ("push", -.026, -.080, "CAUTION RESET"),
                                  box(.006, -.125, .088, -.036, "ECM"), *[("push", x, y, "") for x in (.024, .040, .056, .072) for y in (-.068, -.090)], ("knob", .047, -.112, "", .006),
                                  box(-.088, -.215, .088, -.131, "EXT LIGHTING"), *toggles(-.172, (-.064, "ANTI COLL"), (-.036, "FLASH"), (-.008, "WING")), *knobs(-.172, .009, (.026, "FORM"), (.060, "MASTER")),
                                  box(-.088, -.290, .088, -.221, "UHF"), ("counter", -.040, -.252, "", "305.00"), *knobs(-.256, .008, (.020, "MODE"), (.044, "FUNC"), (.068, "VOL")),
                                  box(-.088, -.372, .088, -.296, "TEST"), *toggles(-.334, (-.060, "FIRE"), (-.030, "PROBE HEAT"), (.0, "OXY QTY"), (.030, "EPU")), ("push", .062, -.334, "MAL IND")]),
    "right_console": (.186, .760, [box(-.088, .215, .088, .372, ""), box(-.088, .118, .088, .209, "SENSOR PWR"), *toggles(.166, (-.066, "LEFT HDPT"), (-.036, "RIGHT HDPT"), (-.004, "FCR"), (.028, "RDR ALT"), (.062, "HMD")),
                                   box(-.088, .028, .088, .112, "HUD"), *toggles(.072, (-.070, "SCALES"), (-.042, "FPM"), (-.014, "DED"), (.014, "RETICLE"), (.042, "SPEED"), (.070, "ALT")),
                                   box(-.088, -.082, .040, .022, "INTERIOR LIGHTS"), *knobs(-.010, .010, (-.066, "CONSOLES"), (-.028, "INST PNL"), (.012, "DATA")), *knobs(-.056, .010, (-.066, "FLOOD CONS"), (-.028, "FLOOD PNL")), ("toggle", .014, -.056, "NVIS"),
                                   box(.046, -.082, .088, .022, "ZEROIZE"), ("guard", .067, -.026, "OFP"),
                                   box(-.088, -.160, .0, -.088, "AIR COND"), *knobs(-.126, .010, (-.062, "TEMP"), (-.024, "AIR SOURCE")), box(.006, -.160, .088, -.088, "ANTI ICE"), ("toggle", .030, -.126, "ENGINE"), ("toggle", .064, -.126, "ANT SEL"),
                                   box(-.088, -.262, .088, -.166, "AVIONICS POWER"), *toggles(-.204, (-.068, "MMC"), (-.044, "ST STA"), (-.020, "MFD"), (.004, "UFC"), (.028, "GPS"), (.052, "DL")), ("knob", .072, -.238, "INS", .010),
                                   box(-.088, -.372, .088, -.268, "OXYGEN"), ("gauge", -.052, -.322, "FLOW", .024, (0, 1, 2, 3, 4, 5), "PSI X100", .6), *toggles(-.322, (.004, "SUPPLY"), (.034, "DILUTER"), (.064, "EMER"))]),
    "warnings_left": (.120, .022, [("lamps", 0, 0, "", ("MASTER CAUTION", "TF FAIL", "OVRD", "TO/LDG"))]),
    "warnings_right": (.120, .022, [("lamps", 0, 0, "", ("ENG FIRE", "HYD/OIL", "FLCS", "CANOPY"))]),
    "speed_disc": (.054, .054, [("mach_disc", 0, 0, "", .026)]),
    "sphere": (.250, .125, [("sphere", 0, 0, "")]),
    "handle": (.070, .020, [("handle_text", 0, 0, "PULL TO EJECT")])}


def pack():
    """Lays the faces on the sheet in rows, tallest first: name to left, top, width and height in pixels."""
    place, x, y, row = {}, MARGIN, MARGIN, 0
    for name, (w, h, _) in sorted(PANELS.items(), key=lambda item: -item[1][1]):
        w, h = round(w * SCALE), round(h * SCALE)
        if x + w + MARGIN > SHEET:
            x, y, row = MARGIN, y + row + MARGIN, 0
        place[name] = (x, y, w, h)
        x, row = x + w + MARGIN, max(row, h)
    assert y + row + MARGIN <= SHEET, y + row
    return place


PLACE = pack()


def uv(name, x, y):
    """Where a point on a panel lies on the sheet, from 0 to 1 with v up."""
    left, top, w, h = PLACE[name]
    return ((left + w / 2 + x * SCALE) / SHEET, 1 - (top + h / 2 - y * SCALE) / SHEET)


if __name__ == "__main__":
    for name, (w, h, items) in PANELS.items():
        for item in items:
            assert abs(item[1]) < w / 2 and abs(item[2]) < h / 2, (name, item)
    assert abs(between(SPEED, 300) - 168) < 1e-6 and between(SPEED, 2000) == 340
