# Nordisk luftmakt: game concept

A 3D jet combat game in Godot 4.8 with a Norwegian theme, like Fjord Defenders: War Thunder-like flying,
with Ace Combat-like missions later. Colours follow the Fjord Defenders art bible.

## Now

- The game opens on a main menu (`src/game/menu.tscn`): the sandbox, the missions Scramble and Hold the Line, the Fortun valley, or quit. Esc pauses, and the
  pause panel leads back to the menu.
- Look ("Cockpit screens", Andrew's pick of ten on 2027-01-01): the menus are the green screen in an F-16AM's dark front panel (`gauge_panel.gd`, `crt.gdshader`).
  The panel is a picture of a 3D model; its needles and caution light move. In the chase view two small cockpit screens show the munitions and the radar,
  and scales show speed and altitude. All of it stays near-black, with the green screen as the brightest thing.
- Settings (`src/game/settings.gd`, `settings_screen.gd`): volumes, radio text, full screen, clouds, field of view, mouse speed and direction, enemies in the Fortun valley,
  and the list of keys. Kept in `user://settings.cfg`, except the enemies.
- Mission "Scramble" (`src/game/scramble.gd`): a briefing, then the player starts on the runway while three Tu-95 bombers
  come in from 50 km west, over the North Sea, with two MiG-29s beside them. About 4 minutes until they arrive.
  - Won when every bomber is down. Lost when one comes within 600 m of the base, which is then bombed, or when the player
    goes down. The end screen shows why, the aircraft shot down and the time.
  - The bombers (`src/combat/bomber_pilot.gd`) fly straight and never evade. A MiG leaves them for a player within 9 km.
  - Each bomber has a tail gunner (`src/combat/tail_gunner.gd`) with a twin-barrel GSh-23: 55 rounds a second at 715 m/s. It
    follows the nearest enemy within 60 degrees of straight back and fires one-second bursts inside 1000 m. In simulation,
    sitting still behind a bomber brings the F-16 down in about 8 s at 300 m and 27 s at 500 m, but it can be 2 s if a round
    finds the pilot. Attacks from the front, the side or beyond 1000 m are safe. All but the gun's rate and
    muzzle speed are estimates.
  - A bomber has 240 health, so it takes two missiles or about a second of gunfire. Estimate.
- Mission "Hold the Line" (`src/game/hold_the_line.gd`): the enemy has landed on the beaches of Jæren to take Sola from the south. Eight Nordic
  vehicles hold the coast road 7.4 km south of the base, and 45 enemy vehicles drive up it in three waves, 5 minutes apart. The player starts on the runway with the chosen loadout.
  - Waves: 4 T-80s each time, then 6, 8 and 10 IFVs (every other one a BTR-82A, the rest BMP-2s) and 2, 3 and 4 anti-air vehicles.
    A MiG-29 comes with each of the last two and hunts only the player.
  - The line: two Leopard 2A4NO and three CV9030N from Norway, a Strv 122 and a CV9040 from Sweden, a BMP-2MD from Finland.
    Most Nordic units should stay Norwegian (Andrew, 2026-12-24).
  - Won when every enemy vehicle is destroyed; the MiGs are optional. Lost when every friendly one is, or when the player goes down.
  - Vehicles drive in two files at 6 m/s and stop 600 m short of the line, about 6 minutes after setting out. Then both sides shoot.
    Left alone, the line falls 5.4 minutes after the first wave has stopped (simulated).
  - The player has 8 ground weapons for 12 to 18 vehicles a wave: they are for tanks and anti-air, and the gun for IFVs.
  - Anti-air (`src/combat/anti_air.gd`), shown as red triangles, shoots on the move too. Mountains would hide the player from it, but Jæren is flat.
    The 2K22 Tunguska has guns to 1.5 km. The Tor-M1 has missiles to 4.5 km at anything below 3000 m. The Pantsir-S1 has both.
    In simulation the Tunguska needs about 13 s of fire at 1 km to bring the F-16 down. Strafing and weaving have not been simulated again since
    the jet got its parts. One missile that touches it brings it down about one time in five and usually damages something. Flares beat it; a hard turn alone does not.
  - Made simpler than the real ones: their missiles are heat-seekers so that flares work, their ranges are several times shorter, and the
    Tunguska fires no missiles. For missiles that ignore flares, set `flare_range` to 0 in `src/combat/sam.tres`.
  - A NASAMS II at the airfield fires at MiGs within 6 km. Its missiles ignore flares. It is only in this mission, so that Scramble plays as it did.
  - Radio calls (`src/game/radio.gd`) are subtitles: new waves, anti-air ahead, missile launches, waves reaching the line, losses, waves destroyed.
  - AGM-65Ds follow a moving vehicle. A GBU-62 goes to the spot it was aimed at. The player's blasts hurt friendly vehicles, which have
    green circles on the HUD and which the pod does not pick up. The player's gun does not hurt them.
  - The route (`src/world/coast_road.gd`) follows road 510 where it runs behind Bore beach, 3.1 km of it, except at one bend by a pond. It
    was picked from the real main roads for few houses, gentle slopes and leading to Sola. No trees or houses stand within 50 m of it.
  - Not in: voices for the radio, difficulty settings, anti-air in the sandbox.
- Sandbox: the player flies a Royal Norwegian Air Force F-16AM. One sortie: three Russian MiG-29s over Stavanger.
  It starts on runway 10 at Sola, facing east, or with 9 in the air over Sola flying east.
  0 starts parked on the runway with the MiGs 25 km away, 9 starts in the air 3 km behind them, and Restart mission in the pause menu, which every mode has, repeats the last start.
  The number pad does nothing. The sandbox opens on the runway.
- The map, the only one: the real land around Stavanger, in a winter without snow.
  - The map is 41 km across, from the sea west of Sola to Preikestolen, 33 km east. Its edges sink into the sea, so the rest of Lysefjord is missing.
  - `assets/maps/stavanger.res` holds the heights, ground colours with the main roads, woods and 124,634 building outlines. `tools/maps/stavanger.py` fetches and
    prepares them and `tools/maps/build.gd` packs them. Sources and licences: `assets/maps/CREDITS.md`.
  - Sola (`Airbase.strips()`): runways 10/28 (2448 x 45 m) and 18/36 (2704 x 60 m) where they really are, all at one height. The taxiway, apron
    and buildings are made up, not Sola's own.
  - Buildings (`src/world/city.gd`) are houses with tiled roofs, eaves and chimneys, barns, blocks with parapets, and steel halls. Their outlines are real, the rest made up,
    and their heights estimated from the number of floors or the kind of building. `city.gdshader` draws windows with depth, doors, boards and weather. Nothing collides with them.
  - The targets (`src/game/ground_targets.tscn`) stand on open fields east of the city.
- Mouse aim: the mouse moves an aim circle, and the Instructor (`src/flight/instructor.gd`) flies the nose to it.
  It works like the F-16's flight computer: it holds 11.5 g and 25 degrees angle of attack, for the keyboard too.
  Heavier than the recorded jet it pulls less, so that the wing carries no more: about 9.2 g with the full ground attack load, as in War Thunder.
  A held pitch key builds the pull up over 0.5 to 1 s, slower at higher speed, as recorded in War Thunder. The mouse does not wait.
  While a key pitches, the rudder only keeps sideslip away instead of following the aim circle.
- Flight model (`src/flight/flight_model.gd`): lift, induced drag, a transonic drag rise, stall with wing drop,
  dry and afterburner thrust, thinner air with height, controls that stiffen at high speed.
- F-16AM damage, modelled on War Thunder's (`src/combat/damage_model.gd`, `damage_spec.gd`; the parts are in `src/aircraft/f16am_damage.tres`).
  Only this jet has it. The MiG-29 and Tu-95 keep one health number and a hit sphere.
  - 40 parts, each a slab measured on the model. A round goes right through and hurts everything on its way. A warhead throws 80 fragments.
  - It goes down when the pilot is hit, the fuselage or tail gives way, a wing breaks off further in than the tip, or a burning tank explodes.
    A dead engine does not count: it can glide to the runway and is repaired there.
  - Wing sections lose lift and gain drag, so the jet rolls to the hurt side. A cut spar holds a fifth of its strength, so pulling hard breaks
    the wing. A sound wing holds 740 kN, more than the flight computer asks for, but breaks beyond 1555 km/h indicated.
    Rolling adds nothing to that load, since the ailerons cancel it. Full pull and hard rolls on the keys do not break a sound wing at 900 to
    1500 km/h, with or without the full ground attack load.
  - Tanks leak, seal themselves and burn. After 5 s a fire may go out, ten times as easily above 622 km/h indicated as below 578.
  - The engine loses power and oil, and seizes about 2 minutes after an oil leak starts. Below 60% power it cannot light the afterburner.
  - Dead controls leave the stick dead. A dead gun does not fire, a dead radar shows nothing and hides ranges and lead marks, a dead warning system hides missiles.
  - The HUD draws the parts at the bottom left, with what no longer works beside them.
  - From War Thunder: hit points, toughness of most parts, chances of leaks and fires, wing strength, top speed, inertia, wing section areas.
    Estimates: where the parts sit, the fuselage's toughness, how much a round hurts (`harm`), and all the times and rates.
    `harm` was tuned so that guns bring the jet down in roughly the time they did when it had 100 health.
  - Not in: ricochets, G-loc, ejecting.
- F-16AM fuel: starts with 1850 kg, which the recorded weight already includes. That is about 10 minutes of afterburner or 23 at full dry
  thrust at sea level, and longer higher up. The jet gets lighter as it burns, and refuels when it stops at the airbase. The others never run dry.
- Missiles under one wing only pull the jet to that side.
- Right mouse button switches a 25 degree zoom on and off. The mouse slows down to match.
- Gun spread like the real M61 Vulcan: 80% of rounds within 8 milliradians across (`dispersion` in the aircraft spec).
  It is constant, and the MiG-29 uses the same figure for now.
- Guns have unlimited rounds.
- Radar like War Thunder's (`src/combat/radar.gd`): the AN/APG-66(V)3 on the F-16AM, and on the MiG-29s the N010M, which in War Thunder
  is on the MiG-29SMT that carries the R-77. The picture is at the bottom right: distance upwards, side to side across.
  - Search sweeps a zone bar by bar, centred on the nose, and shows what the beam passes. The zone stays level however the aircraft banks, and within 20 degrees
    of straight up or down goes over to the aircraft's own axes. The zone, its height, its side and the range scale can be changed.
    It turns at 30 degrees per second, chosen for feel, and sideways only as far as the whole zone stays within the antenna's limit.
    TWS sweeps a smaller zone faster and guides missiles to several targets without warning them. The zone follows the chosen target, which is not locked, as far as the
    antenna turns, and turns back to where the pilot had it once the target is lost, 8 s unseen, or let go of with up and down arrow together. War Thunder leaves
    the zone where the target was lost. The arrow keys do nothing meanwhile. A lock follows one target and warns it.
    Close combat mode (ACM), whose zones bank with the aircraft, locks the nearest enemy within 18.5 km in a boresight, vertical or HUD zone by itself.
  - Two lines on the picture mark the target chosen in search or TWS. Only in TWS, and when locked, it is marked in the sky too: a broken green box, red corners for a lock.
  - Like in War Thunder two faint green lines in the sky show where the beam is: one as high as the zone that moves from side to side, one as wide as
    the zone that moves from bar to bar. They are gone in the pod's view and once a target is locked. The close combat zone has flashing corners.
    Colour, width, opacity and corners are from War Thunder's HUD scripts; that the lines span the whole zone is an estimate.
  - It sees an F-16 at 55 km, bigger aircraft further. It does not see through mountains, past the antenna's limits, or an aircraft that crosses
    its view at under 30 m/s towards or away from it (20 once locked), unless that is more than 3.5 degrees above it.
  - A lock also points the AIM-9M's seeker at the target. The HUD says RADAR LOCK when an enemy locks the player.
  - Estimates: how big each aircraft looks (`radar_area` in the aircraft spec: F-16 3, MiG-29 5, Tu-95 100 square metres, the same from every side), and how long a target is remembered.
  - Keys, chosen by Andrew: Z lock, 2 next target, 1 search or TWS, 3 close combat, 4 zone, arrow keys turn the scan, up and down arrow together centre it, Left Alt + 4 range scale, Left Alt + R on and off.
  - Not in: ground and sea modes, the MiG's infrared tracker and helmet sight (the F-16AM's is under cockpit view), jamming, the enemy's search beam on the warning system.
- Radar missiles (`src/combat/radar_missile.gd`): up to six AIM-120B on the F-16AM, as the loadout says, and four R-77 on each MiG-29. Space launches at the locked target, or the one chosen in TWS.
  - They climb first, guided by the launching jet's radar. From 16 km their own radar takes over, and the jet may turn away. The HUD shows GUIDED, ACTIVE or
    ALONE, which is flying to where the target should be. The link to the jet ends for good when the jet's radar loses the target or the missile's own takes over. They can take another aircraft near the target for it, a friendly one too.
  - Notching, as War Thunder players and a developer describe it on the forum: a jet that comes at the missile or goes from it slower than 30 m/s (`seeker_notch`), about 5 degrees
    to each side of straight across at 300 m/s, hides in the ground's echo. The missile goes blind and flies on to where the jet would be, and sees it again when it leaves
    the notch, if that is within 15 degrees of where it expects it (`seeker_beam`, War Thunder's). So hold the notch until it has passed, and dive or climb meanwhile.
    The warning shows the angle between the way the jet flies and the missile, 90 in the notch. It stops when a missile further than 5 km away goes blind.
  - Against the sky, more than 3.5 degrees above the missile, the notch alone does nothing. There chaff in the notch draws the missile off. Against the ground chaff does nothing.
  - Flares do nothing. A mountain between, less than 60 m above the ground or sea, or turning straight away early with afterburner also beat it.
  - Simulated, one R-77 fired from 12 km: straight on it hit; held within 4 degrees of the notch it missed 9 of 9; 6 to 12 degrees off it hit 9 of 9.
  - Chaff (`src/combat/chaff.gd`): X releases it together with flares, 60 clouds on the F-16AM and the MiG-29. A cloud works for 4 s, within 300 m of the jet. Estimates.
  - A MiG notches a radar missile as soon as it hears its radar, up to 12 degrees off at random, and dives or climbs once it is blind. It drops chaff within 8 km when that can work.
    It notices heat seekers within 2 km. Simulated head on, an AIM-120A hit 33 of 72 times fired from 5 to 12 km, 4 of 12 from 15 and 0 of 12 from 20.
    `DODGE_ERROR` in `ai_pilot.gd` sets how well they dodge.
  - The warning system hears an active one at any distance, any other missile within 5 km.
  - A MiG locks within 16 km and fires between 3 and 12 km, 20 s apart, and only while no other R-77 is on its way to the player (`src/combat/ai_pilot.gd`). Nearer it uses the R-73.
- Heat-seeking missiles that work like War Thunder's: two AIM-9M on the wingtips of the F-16AM, two R-73 on each MiG-29. Space starts the
  seeker, and fires once it has a lock. Left Alt + Q turns the seeker on and off. X releases flares and chaff. Stopping at the airbase rearms.
  - Seeker (`src/combat/seeker.gd`): cools for 1 s, searches along the nose, locks the hottest thing in view and
    follows it to 40 degrees off the nose. It sees a jet from much further behind than in front.
  - The AIM-9M shuts its eye when it sees a flare and coasts for up to 3 s. The R-73 narrows its view instead.
  - Missiles add weight and drag until fired. The jet without them flies as it was tuned.
  - In the cockpit view the helmet points the seeker, up to the same 40 degrees off the nose. A radar lock goes before it. In the chase view it looks along the nose, as before.
- Loadout (`src/combat/loadout.gd`, screen `src/game/loadout_screen.gd`): the Loadout button in the main menu opens a screen with the jet from above, its ten
  places and what fits on the chosen one. The choice counts in every mode. Loadouts are saved by name in `user://loadouts.json`; "Air to air" and "Ground attack" are built in.
  - What fits where is from War Thunder's file of the Norwegian F-16AM. So are the limits: 5,420 kg in all, 3,000 kg a side, 2,000 kg difference.
    Laser bombs that cannot do without it need the targeting pod, wing tanks come in pairs, and three AGM-65D leave no room for another Maverick on the inner pylon beside them.
    Nothing has to be unlocked.
  - Air to air: AIM-9L, AIM-9M, AIM-120B (instead of the AIM-120A). Missiles and guided bombs: AGM-65D and G, AGM-119, GBU-12, 24, 31, 38, 39, 54, 62 (also with laser) and 64.
    Unguided: Mk 82, Snakeye, Mk 84 and its braked version, BL755, CBU-87/B, BLU-27/B, Hydra 70, Mighty Mouse. A flare pylon adds 90 flares. Blast and damage are estimates.
  - Unguided bombs and rockets fall on the green ring on the HUD, worked out from the jet's height and speed (`GroundWeapon.impact()`). Holding Space goes on firing rockets.
  - R turns the pod's laser on and off. Laser bombs follow the spot, also on a moving vehicle; the GBU-12 and 24 fall freely without it.
  - A cluster bomb scatters blasts over an area: one kills light vehicles and hurts tanks.
  - Fuel tanks, 300 gal under the belly and 370 gal under the wings, add fuel, weight and drag. They are emptied first. Caps Lock drops them, and the stop at the base brings them back.
  - Left Alt + Caps Lock drops all ground weapons unarmed, with their racks and rocket pods. Air-to-air missiles, tanks, flare pylons and the targeting pod stay.
  - V looks through the pod (`src/combat/targeting_pod.gd`) and back. The mouse turns it, the right button zooms, and it stays on the
    spot it was turned to. The jet flies on where the player last aimed; the direct control keys still steer it.
  - Point of interest, like War Thunder's, with any loadout: the middle mouse button puts a red square on the ground under the aim circle, or in the pod's
    cross when looking through it, and a pod keeps looking there. Left Alt + middle button removes it, and the pod then looks along the nose.
    With the pod view, the mouse can still turn the pod away, to place a new point. It goes back when the view is left or a lock let go.
    Beyond the pod's reach behind the jet it looks along the nose until the point can be seen again.
    A map to place it on comes later: `set_interest()` in `src/combat/aircraft.gd` takes any spot.
  - Left Alt + 2 goes round the weapons carried. Left Alt + E locks the target in the pod's cross and lets go of it again.
    With the AGM-65D, which needs a lock, Space locks too and launches on the next press. The GBU-62 needs none: Space drops it on the
    target in the cross, or on the ground there. Each launch lets go of the lock. The HUD says why a launch is refused.
  - The sandbox has five tanks, four IFVs and a supply depot of seven buildings (`src/game/ground_targets.tscn`). They do not move or
    shoot. The gun destroys IFVs and other light vehicles
    with about a second of good hits, but does nothing to tanks and buildings.
  - Not in: Mavericks' own seeker picture, damage to the player's own base, unlocking weapons.
- The left cockpit screen in the chase view lists the munitions and flares left, with the one Space launches lit.
  The pause menu lists the controls (`CONTROLS` in `src/game/sortie.gd`). They cannot be changed there.
- Left Alt is the combo key: with it held, other keys get a second job (`_unhandled_input` in
  `src/game/player_pilot.gd`). Q and E do not yaw while it is held.
- Flaps (F: raised, take-off, landing) and landing gear (G), from War Thunder's data for the Norwegian F-16AM
  (`fm/f_16a_block_20_mlu`), in the aircraft spec. With everything stowed the jet flies as it was tuned.
  - Flaps add lift and drag. From 445 km/h indicated the air pushes them back up, fully by 685, so they never tear off.
    War Thunder makes take-off 99% of landing on this jet, so the two feel the same.
  - Gear takes 5 s and adds drag. More than half out above 482 km/h indicated it tears off until the next sortie.
  - Air brakes (Left Alt + F: open, close) add drag: 0.078, over 2 s, also from that file. They have no speed limit.
    Only the F-16AM has them.
  - Estimates: reading the 445 to 685 figures as the air pushing the flaps up, the half-out point, no damage from
    lost gear, no change in trim. The MiG-29s never use either.
- Airbase (`src/world/airbase.gd`): Sola's two runways, with a taxiway and an apron beside 10/28. The terrain is levelled around them. Flying into a building destroys the jet, except the open shelters, which can be taxied into.
  - Around the apron: four hardened shelters, a maintenance hangar, a fire station, a squadron building, the control tower, a fuel
    depot, a radar dome, blast walls and floodlight masts. Two windsocks by the runway. Built by `tools/models/build_airbase.gd`.
  - All of them, and the clutter, wear one material (`src/world/building.tres`): eight painted surfaces (`tools/textures/paint_buildings.py`) with relief that
    has real depth near the eye (parallax occlusion mapping), dirt that runs down and splashes up, and paint worn off at the edges.
  - Clutter (`src/world/clutter.gd`, `Airbase.CLUTTER`): containers, carts, drums, cars, a fence and so on, clear of the lines jets taxi along. Nothing collides with it.
    Numbers, signs, oil and tyre marks are decals painted by `tools/textures/paint_decals.py`.
  - The pavement (`src/world/pavement.gdshader`) wears photo scans of asphalt and concrete (`assets/textures/airbase`, CC0), with
    rubber where jets touch down, worn paint, cracks, oil and damp, and stones and joints with real depth near the eye. They are looks only: grip is the same everywhere.
  - The wheels carry the jet with the gear fully down, and on grass only below 30 km/h: faster, the gear breaks off. The mouse or Q and E steer. Ctrl brakes once
    the throttle is at zero. The gear cannot be raised while standing on it.
  - The whole F-16AM can touch the ground (`_touch_ground()` in `src/flight/flight_model.gd`): about 50 points on its outline, with what hangs
    under the wings, push and rub where they are. A wingtip swings it round, the nozzle pushes the nose down, and nothing sinks in.
  - The nozzle touches at 12.9 degrees nose up with the legs free and 11.4 with the full weight on them. The real limit is 15 (T.O. 1F-16A-1);
    ours comes from the model's shape, whose ventral fins and hook are shortened a little so that the nozzle is first.
  - Touching down faster than 6 m/s breaks the gear off, and hitting the ground without wheels that fast destroys the jet. So do water,
    steep ground, and any contact after being shot down.
  - Damage goes to the part that touches: the square of the blow's speed, plus the load it carries times the metres it slides. A hard blow breaks
    the wingtip. The nozzle and the belly pass some on to the engine. What hangs under the wings comes off without exploding.
  - Belly landing: a second of scraping stops the engine, and the jet slides 570 m on grass or 800 m on pavement from 270 km/h. Stopped
    on Sola's pavement or in the zone of Fortun valley's strip it is repaired and rearmed like any other jet. Anywhere else the flight is over: a
    message in the sandbox, a new try in Fortun valley, and a lost mission, though the pilot lives.
  - Sparks, dust and a grinding sound where it scrapes hardest (`src/aircraft/scrape.gd`). The MiG-29 and Tu-95 have no contact points and crash as before.
  - Stopping for 20 s (`rearm_time`, Andrew, 2026-12-31) refills missiles, flares and fuel and repairs damage, torn-off gear too. The jet is then moved
    to the end of the runway, ready to take off. In Fortun valley that is the end of the strip. Moving before then starts the wait over.
    Fires are put out as soon as the jet stops there.
  - Estimates: every figure under Ground contact in the aircraft spec except the points and the wheel track, all under Ground in the damage spec, and every figure under Wheels in the aircraft spec except the wheels' lowest point (the model), the level stand (photos) and the wheelbase (published).
- Explosions: an air burst when an aircraft is shot down, burning wreckage where it hits (`src/combat/`), drawn by the
  Pyrolux Lite add-on (`addons/pyrolux_fx`, MIT, github.com/kai777123/godot-4-free-fire-vfx, commit 2576f34).
- Destroyed vehicles smoke for 20 seconds (`SMOKE_TIME` in `src/combat/ground_target.gd`), buildings for good.
- Sounds: engine, afterburner, both guns and explosions in `assets/sounds`, synthesised by `tools/sounds/design.py`.
- Models: the weapons, pod and racks (`assets/models`) are built by `tools/models/build.gd`, from sizes measured on
  drawings and photos on Wikimedia Commons.
- Vehicles, the MiG-29 and the Tu-95MS are made with Blender scripts in `tools/models/units` (`make.py` does it all): bevelled shapes, painted
  textures of colour, relief, roughness, metal and shade (`assets/models/units`), and four levels of detail. What they are based on is in
  `SOURCES.md` there. The MiG-29's paint starts from `mig29.svg` and the Tu-95MS's from `tu95.svg`.
  The weapons wear the F-16AM's repeating worn paint. Their stencils (`stencils.png`, by `tools/models/paint_stencils.py`) are in words of our own.
  Their edges are bevelled, and seams, hatches, screws and lugs are shapes of their own. The F-16AM's outer edges have a 3 mm bevel. Parallax mapping
  is left out: on seams this thin it changed nothing that could be seen.
  - The Tu-95MS's eight propellers turn in pairs against each other (`src/aircraft/propellers.gd`), at 3.5 turns a second
    instead of the real 12.5, which would seem to turn backwards at 60 frames a second. Shot down, they run to a stop.
- F-16AM model (`assets/models/f16am_665`): the Norwegian jet 665 in its 5000 flight hours paint, made for this game with Blender scripts in
  `tools/models/f16am_665`. How to build it is in `build.py`, and what it is based on and what is guessed in `SOURCES.md`.
  The pilot seen from outside is built separately by `pilot.py` there.
  - `src/aircraft/moving_parts.gd` moves the flaps, tail, air brakes and gear. On the ground the nose wheel steers, the wheels roll and the legs
    give under the weight. Looks only: flight, hits and missiles do not depend on it. Bullets start at the model's gun port.
  - Its two fuel tanks stay hidden; the loadout hangs its own with the same mesh.
  - The engine nozzle and the canopy do not move.
- Ground (`src/world/terrain.gd`): the map's heights, a point every 14 m, drawn by the Terrain3D add-on (`addons/terrain_3d`, MIT, v1.1.0).
  Only its Windows and Linux libraries are included. Crashes use the same heights.
  - Our own shader (`ground.gdshader`, 2027-01-02) lays rock, turf, heath or stones by the map's colour and the slope. Rock is laid from three sides,
    so cliffs are not smeared. Within 70 m the relief has depth (parallax). Ridges are worn pale, water streaks the cliffs, and stone by the sea
    is wet and covered in weed. The textures are our own, painted by `tools/textures/paint_ground.py`. All patterns fit into Fortun's jumps.
  - Grass, heather and boulders (`ground_cover.gd`) stand around the camera, seen from 60, 240 and 448 m. Looks only: nothing hits them.
    They stay off runways, buildings, lakes and main roads.
- Forest (`src/world/trees/forest.gd`): spruce, pine and birch where satellites saw woods, up to 600 m. None on
  the air base or on the enemy's way in Hold the Line. Trees are scenery: nothing hits them. All of
  them are flat pictures that face the camera, at every distance, made by `tools/models/trees.gd`. One closer than its own size is not drawn.
- Water and sky: wind-driven waves in the fjords and a daylight sky with clouds, painted on it, that lights the scene (`Terrain/Sea` and `Sky` in
  `src/game/dogfight.tscn`), drawn by the Tidewater add-on (`addons/tidewater`, MIT, commit fde756a). The cloud shape in
  `shaders/compute/clouds.glsl` is our own: wide banks with cauliflower tops. Updating the add-on would overwrite it.
- Light and lens (2027-01-01): all light in the shade comes from the drawn sky, in the cockpit too, where the sky turns against the jet. SSIL bounces light
  off what is near, contact shadows join things to the ground, and a weak light from beyond the picture (`PlayerPilot/Rim`) draws the edges of aircraft
  and their weapons, which are on render layer 2 for it. Zoomed in from the chase camera, the jet itself is out of focus; the cockpit and the pod stay sharp.
  The sun's shadows reach 1,500 m at Stavanger, which pays for most of this, and 2,500 m in Fortun valley, where mountains throw them.
- Picture (`Environment` in `src/game/dogfight.tscn`): ACES tonemapping, soft shadows in corners (SSAO), and a glow that only things brighter
  than 1.1 get: flames, tracers, flares, the sun and its glitter on the water, not paint or snow. So the colours of flames are above 1.
  Godot's own screen-space reflections are off: the water traces its own, and Godot's do not reach it.
- Flight effects on the F-16AM and MiG-29 (`src/aircraft/flight_effects.gd` and `.tscn`). Looks only, all figures are estimates:
  - Exhaust plume (`plume.tscn`, `plume.gdshader`): shows from 85% throttle, faint at full dry thrust and full with the afterburner, with shock
    diamonds and a flickering light. In the targeting pod's view it paints the purple that `thermal.gdshader` turns white-hot, told by the
    global shader parameter `thermal_view`. Adding light to bright snow looked cold there before.
  - Vapour off the wingtips and leading-edge root extensions, from 4 g (thickest at 7) or 12 degrees angle of attack (thickest at 20).
  - Red light on the left wingtip, green on the right, and a white strobe on the back every 1.2 seconds. The pod does not see them.
    A lost wingtip takes its light and trail along.
- Cockpit view (Left Alt + V, and back): the second of the two normal views, from the pilot's eyes in a 3D F-16AM MLU cockpit (`src/game/cockpit.gd`, model in
  `assets/models/f16am_665/f16am_665_cockpit.gltf`). War Thunder's figures are from its files for the Norwegian F-16AM (community datamine 2.63.0.47, read on 2026-12-27).
  - The view is fixed to the jet and banks with it. The mouse still moves the aim circle, which the Instructor flies to, and the head turns to the circle. That the head
    does so is an estimate. C turns the head alone, and it returns when let go. Limits from War Thunder: 160 degrees to each side, 85 up, 55 down; so are the smoothing, the
    0.12 m lean to look back, and the field of view of 90 degrees, 30 zoomed in, taken as the width of the picture (a guess). The head sinks up to 3 cm under g (estimate).
  - The cockpit is drawn in a 3D world of its own: near the airbase, 16 km from the origin, it would shimmer by 1.5 pixels in the game's.
  - HUD (`src/game/cockpit_hud.gd`) on the glass, focused far away so that its symbols stay over their place in the sky. Layout and texts from War Thunder's HUD for this jet
    (Elbit 967), 17 degrees across to fit the glass of this model, with larger type. It can only be read well zoomed in.
  - Helmet display (`src/game/helmet_display.gd`): War Thunder's TARGO display, which is what it gives the Norwegian F-16AM. It is off within 5.7 degrees of the HUD and
    29.2 degrees of the instruments. How War Thunder tests that is a guess. It shows no missile warnings and does not mark enemies by itself.
    Its launch zone is only for the AIM-120A, and only the longest range, because the game has no figures for the rest.
  - Helmet lock: 3 goes on from close combat to a zone the helmet aims, 1.5 by 3 degrees, within 60 degrees of the nose and 18.5 km. Z looks there for 0.2 s and locks what it finds.
    War Thunder's figures. The MiG-29 has no such mode here.
  - The left screen has the radar's picture, the right one the HUD again. Live gauges: airspeed and Mach, altimeter, horizon, gear lights. All others are painted on.
  - The game's own marks stay: aim circle, enemy boxes, warnings, damage, and lines for what has no live gauge, such as fuel. The rest of the chase view's HUD is left out.
  - Not checked against a real Norwegian jet: the panels follow the published layout of the MLU cockpit, simplified.
- Chase camera (`src/game/player_pilot.gd`): the view widens from 70 to 85 degrees between 240 and 400 m/s, and the camera hangs back up to 1.5 m
  against the pull. It is never turned by either, and the zoom and the targeting pod keep their own view. All estimates.

- Looping valley (`src/game/fortun_valley.tscn`, "Fortun valley" in the main menu): ground attack through four rows of 20 km that lead into each other
  for ever, 1, 2, 3, 4, 1. Row 1 is the real valley from Skjolden past Fortun, rows 2 to 4 are made-up valleys of the same kind.
  - All rows begin and end with the same 3 km of bending fjord. In the middle of it the jet and everything around it jump to the next row, unseen.
  - 12 enemies a row: two columns of BMP-2s and BTR-82As with a Tunguska each, driving at 6 m/s, and 4 parked. No tanks (Andrew, 2026-12-29). None near a jump.
    The first column of row 1 has no Tunguska: it shot the player down right after the start.
    Those destroyed are replaced when the row is entered again, once mountains hide the place from the jet.
  - Highway strip in row 1 (`src/world/road_strip.gd`), 1,500 by 20 m: stop on wheels or belly in the zone round the trucks, 600 by 44 m
    between the yellow lines, grass included, and after 20 s everything is refilled and repaired at once. Enemies stay 3 km away.
    Land coming down the valley: from the other end a hill stands in a normal glide path. In simulation the F-16 stops after 480 m with chute and brakes, and
    lifts off after 510 m with everything loaded.
  - The road through each row (`src/world/road.gd`) has snow poles, guard rails by drops and water, a power line, hay bales, mailboxes and signs beside it
    (`src/world/roadside.gd`). On the Stavanger map only road 510, where Hold the Line is fought, is a real road surface. The others are colour on the ground.
  - Only enemies and the strip in the row the jet is in get an icon or an arrow (Andrew, 2026-12-31). What the pod looks at keeps its brackets in any row.
  - Esc opens the pause menu that every mode has (`src/game/sortie.gd`). The jet has the chosen loadout.
  - Without enemies: a switch in the settings, and in the pause menu, where it starts the flight again. Kept until the game is closed.
  - Later, once the landing feels good: a column that attacks the strip.

## Tuning

- Aircraft: `src/aircraft/f16am.tres` and `mig29.tres`. Defaults in `src/flight/aircraft_spec.gd` are the F-16AM.
  Mass, lift, drag, thrust, g limit and roll rate are fitted to War Thunder's F-16AM, from flights Andrew recorded
  with `Record War Thunder flight.bat`: clean on 2026-12-22, and with the full ground attack load at 900 to 1150 km/h indicated on 2026-12-30. So it pulls 11.5 g, not the real jet's 9. The unit tests hold it to those flights.
  Level top speed with afterburner was not recorded. The MiG-29 is estimated.
- Missiles: `src/combat/aim9m.tres` and `r73.tres`. The defaults in `missile_spec.gd` are the AIM-9M, from War Thunder's
  own figures; its comments mark the estimates. The number carried is the number of missiles under `Pylons` in the
  aircraft's scene. Flares are in the aircraft spec.
- Radars: `src/aircraft/f16am_radar.tres` and `mig29_radar.tres`, with the F-16AM's figures as defaults in `radar_spec.gd`. War Thunder's own
  (us_an_apg_66_v_3 and su_n_010m, read from the community datamine on 2026-12-25), but for the estimates marked there.
- Radar missiles: `src/combat/aim120.tres` and `r77.tres`, from us_aim_120a and su_r_77. As with the AIM-9M the drag is half War Thunder's CxK. Tail chases
  then reach 7.8, 12.0 and 20.9 km at 1, 5 and 10 km height with the AIM-120A (War Thunder's table: 8.4, 13.3, 24.5) and 6.5, 10.2 and 17.1 with
  the R-77 (7.2, 11.6, 23.4). Damage and the notch of their own radar are estimates.
- Ground weapons: `src/combat/agm65d.tres` and `gbu62.tres`. Mass, thrust, burn time, calibre, g limit, launch angle and guidance delay
  are War Thunder's (us_agm_65d and us_500lb_gbu_62_jdam_er, read from the community datamine on 2026-12-23). Drag, top speed,
  the launch range shown on the HUD, blast and damage are estimates, as is the health of each target (`src/combat/targets/`).
- How tough the F-16AM is: `harm` and `fragment_harm` in `src/combat/damage_spec.gd`. Higher is more fragile.
- Enemy difficulty: `mig29.tres` (g limit, damage), and the constants in `src/combat/ai_pilot.gd`.
- Bomber: `src/aircraft/tu95.tres`. Nearly everything in it is an estimate, tuned to cruise at 720 km/h. Its gunner's skill
  (aim error, reaction, bursts, range) is on the `TailGunner` node in `tu95.tscn`.
- Missions: exported values on the `Scramble` and `HoldTheLine` nodes in `src/game/dogfight.tscn`: numbers, distances, speeds, and for
  Hold the Line the time between waves and the vehicles' guns.
  Anti-air weapons are on the `AntiAir` node of each vehicle in `src/combat/targets/`, with defaults in `anti_air.gd`, and their missile in `sam.tres`. All of Hold the Line's are estimates.
- Looping valley: exported values on `src/game/fortun_valley.tscn`: enemy speed, spacing and distances, and how fast the crew works.
- Sandbox: exported values on `src/game/dogfight.tscn`. Mouse sensitivity and camera, with its widening and g lag: its `PlayerPilot` node. Eye, head limits and fields of view of the cockpit are there too.

## Assumed, to be confirmed by Andrew

- The feel to match is War Thunder's Realistic mode with mouse aim.
- The enemy is the MiG-29.

## Later

- Randomized mission loop. Its design is not decided. Scramble's numbers, direction, height and escort could be drawn at random.
- More Nordic units, mostly Norwegian: the Swedish JAS 39C and Finnish F/A-18C were named by Andrew.
- Mission ideas: escort a damaged transport home; stop cruise missiles in the fjords; waves of MiGs with landings to
  rearm; a low run under radar; identify an unknown aircraft; bring a damaged jet home.
