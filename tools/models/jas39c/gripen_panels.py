"""The JAS 39C's instrument panels, for the F-16AM's cockpit tools: import this before they use panels.PANELS.

The three screens, the up-front panel and the lower panels follow a photo of a Gripen C simulator (see SOURCES.md).
The consoles beside the seat are not in it: what stands on them is our own guess.
"""
import panels
from panels import box, knobs, toggles

SCREEN = .157, .211  # the published 6.2 x 8.3 inches
LIFT = .006  # the screen sits a little above the middle of its panel, since its lower keys have no upper ones to match


def screen():
    half, high = SCREEN[0] / 2, SCREEN[1] / 2
    return (.196, .238, [("display", 0, LIFT, "", *SCREEN)] + [("side_key", s * (half + .0105), LIFT + (i - 3.5) * .0235, "") for s in (-1, 1) for i in range(8)]
            + [("side_key", (i - 2.5) * .0225, LIFT - high - .0105, "") for i in range(6)])


FACES = {
    "display": screen(),
    "up_front": (.215, .115, [("key", -.0905 + i * .0265, .036 - j * .0215, name) for j, names in enumerate((("MEN", "RA1 1", "T 2", "LP 3", "DAT +/-"), ("HOME", "RA2 4", "W 5", "OF 6", "IFF 0"),
                                                                                                          ("ENT", "CP 7", "L 8", "D 9", "CLR"))) for i, name in enumerate(names)]
                 + [("menu", .0715, .014, ("MENU", ">COM", " MISSION", " WEAPONS", " EWS"), .052, .060), ("bar", -.037, -.034, "", .020, .007)]),
    "lower_left": (.176, .196, [("toggle", -.045, .070, "APU EMGY"), ("guard", -.064, .016, "ENG CTRL"), ("push", -.022, .018, "START"), ("gear_handle", .055, .030, "LG")]
                   + [("push", x, -.030, n) for x, n in zip((-.068, -.044, -.020, .004, .028), ("U03", "U02", "U01", "IFF", "COM"))]
                   + [("radio", -.020, -.072, ("COMMUNICATION", "COM1  305.00", "COM2  122.10"), .120, .036), ("knob", .066, -.060, "VOL", .009)]),
    "lower_right": (.176, .196, [("toggle", .050, .064, "SPD BRK"), ("toggle", .010, .064, "LDG LT"), ("knob", -.045, .060, "PANEL LIGHT", .010),
                                 ("warnings", 0, -.030, ("FCS", "FCS EMGY", "FCS REV", "AIR DATA", "MISSION", "COMPUTER", "HYD 1", "HYD 2", "OIL", "MX GEN", "DC", "FUEL SYS", "APU", "CANOPY", "OXYGEN"), .158, .088)]),
    "left_console": (.186, .760, [box(-.088, .235, .088, .372, "THROTTLE"),
                                  box(-.088, .130, .0, .228, "ENGINE"), ("guard", -.062, .178, "FUEL LP"), ("toggle", -.024, .176, "IGN"),
                                  box(.006, .130, .088, .228, "TRIM"), *knobs(.178, .010, (.028, "ROLL"), (.064, "YAW")),
                                  box(-.088, .020, .088, .124, "RADIO"), *knobs(.082, .010, (-.062, "COM1"), (-.026, "COM2"), (.010, "MSL"), (.046, "WARN")), *toggles(.044, (-.044, "GUARD"), (-.008, "SPLIT"), (.028, "LINK")),
                                  box(-.088, -.080, .0, .014, "FCS"), ("guard", -.062, -.034, "BACKUP"), ("push", -.024, -.034, "RESET"),
                                  box(.006, -.080, .088, .014, "FUEL"), *toggles(-.034, (.028, "TRANS"), (.064, "REFUEL")),
                                  box(-.088, -.190, .088, -.086, "EXTERIOR LIGHTS"), *toggles(-.136, (-.064, "NAV"), (-.034, "ANTI COLL"), (-.004, "FORM")), *knobs(-.138, .010, (.036, "STRIPS"), (.068, "DIM")),
                                  box(-.088, -.372, .088, -.196, "GROUND TEST"), *toggles(-.246, (-.060, "HYD"), (-.020, "ELEC"), (.020, "FIRE"), (.060, "LAMPS")), ("gauge", -.044, -.318, "BRAKE", .026, (0, 1, 2, 3), "MPA X10", .8),
                                  ("push", .040, -.310, "BIT")]),
    "right_console": (.186, .760, [box(-.088, .250, .088, .372, "MISSION DATA"), ("slot", 0, .306, "", .120, .036),
                                   box(-.088, .140, .088, .244, "SENSORS"), *toggles(.190, (-.064, "RADAR"), (-.032, "RALT"), (0, "HMD"), (.032, "EWS"), (.064, "DATALINK")),
                                   box(-.088, .040, .0, .134, "NAV"), ("knob", -.044, .084, "INS", .012), box(.006, .040, .088, .134, "ELECTRIC"), *toggles(.086, (.028, "MAIN"), (.064, "BATT")),
                                   box(-.088, -.070, .088, .034, "INTERIOR LIGHTS"), *knobs(-.024, .010, (-.062, "DISPLAY"), (-.020, "PANELS"), (.022, "FLOOD"), (.062, "HUD")),
                                   box(-.088, -.180, .088, -.076, "AIR"), *knobs(-.134, .011, (-.060, "TEMP"), (-.020, "FLOW")), *toggles(-.130, (.022, "DEFOG"), (.060, "ANTI ICE")),
                                   box(-.088, -.372, .088, -.186, "OXYGEN"), ("gauge", -.044, -.270, "OXY", .028, (0, 1, 2, 3, 4, 5), "BAR", .7), *toggles(-.262, (.020, "SUPPLY"), (.060, "100 PCT")), ("guard", .040, -.328, "EMGY")]),
    "handle": panels.PANELS["handle"]}
panels.PANELS = FACES
panels.PLACE = panels.pack()

for face, (w, h, items) in FACES.items():
    for item in items:
        assert abs(item[1]) < w / 2 and abs(item[2]) < h / 2, (face, item)
