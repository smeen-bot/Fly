# F-16AM #665: where everything comes from

This records what was used. It is not a legal opinion.

## Made for this project
- All geometry: `exterior.py` and `mesh.py`, run by `build.py`. No mesh, texture or drawing by anyone else is loaded.
- Where dirt gathers and edges wear: baked from the model by `bake.py`.
- All textures: `paint.py` draws them from nothing, including the lettering, whose shapes are our own. No photo or screenshot is used as a texture, and no font file.

## References looked at
- Side photo of the real jet (`design/examples/f16am_blender_example_1.jpg`, Ron Damstra, AirHistory.net): positions along the body and heights, scaled by the published wheelbase.
- Two more photos of the real jet (`_2.jpg`, `_3.jpg`): general shape, tail fairing, intake. Source still to be named.
- Nine game screenshots (`f16am_blender_example (1)` to `(9)`, apparently War Thunder): compared by eye only. Nothing is measured or copied from them.
- NASA Technical Paper 1538 (Nguyen and others, 1979), https://ntrs.nasa.gov/citations/19800005879, a work of the US government: figure 2, a sketch of the F-16 from three sides, measured with table I's 9.144 m span as the scale. From it come the width of the strake (1.34 m from the middle) and of the shelf beside the engine (1.04), the flaperon (1.04 to 3.54 m out, 0.80 to 0.41 deep) and the leading-edge flap (0.76 to 0.39 deep). Its table I gives the leading edge's 25 and the air brakes' 60 degrees.
- https://aerospaceweb.org/aircraft/fighter/f16/ : span, height, sweep, tail span, wheelbase, track.
- https://www.477fg.afrc.af.mil/About-Us/Fact-Sheets/Display/Article/2183022 : F-16A length.

The references are git-ignored and are not part of the game.

## Markings
- 665, 5000 FLIGHT HOURS, No. 1 EPAF, BODØ MAS JULY 2004, the red and white wedge, the roundels on the body, the rescue arrow and the orange marks: redrawn from the photos of the real jet, with places measured on `_1.jpg` and `_3.jpg`.
- The roundel on the left wing: placed by eye from the screenshots, since the photos do not show it. The crest they show beside 665 is left out.
- Left out because they cannot be read: the small red lines above 5000, the small stencils on the nose, and a pale emblem on the right wing.
- Panel lines, hatches, rivets, NO STEP marks, dirt, leaks and chips: invented in the style of the type.

## Cockpit
- Which instruments and panels there are, and roughly where: the published layout of the MLU cockpit (Lockheed's M1 pilot's guide, facts only, no drawing used) and the screenshots, compared by eye.
- Every shape, size, dial face, scale and exact place is our own, and simplified: some switches are left out or grouped differently, and readings on the fixed dials are invented.
- The dial angles are in `panels.py` and are our own.

## Pilot
- All shapes are our own (`pilot.py`, `pilot_body.py`, `pilot_shapes.py`); the folds come from Blender's cloth simulation (`pilot_cloth.py`). The textures are baked from made-up materials (`pilot_paint.py`): no photo is used as a texture.
- Helmet, visor and its raised cover, mask, fittings, harness and open collar: after `f16am_pilot_example.jpg`, `_3.png` and `_4.png`. Places on the helmet and the mask's size were measured on `_3.png` and `_4.png`, taking the helmet as 0.32 m long; the back of the shell was then shortened by eye. Source of the photos still to be named.
- Vest and g-suit: after the drawing `f16am_pilot_example_2.jpg`.
- Guessed: hose routing below the chest connector, everything the photos hide, and all inner measures of the body. No names, patches or labels were copied.

## Landing gear, pylons and tanks
- Looks and arrangement: photo `_3.jpg`. The parked jet stands level, measured on `_1.jpg`. Wheel sizes are from the published tyre sizes (18 x 5.7 and 25.5 x 8 inches), wheelbase 4.0 m and track 2.37 m.
- How the gear folds is worked out in `gear.py` from where each wheel fits. The bays, their pipes and the main doors' hinges (the photo does not show those clearly) are our own guess.
- The fuel tank's length, thickness and height were measured on `_1.jpg`. The pylons' shapes are by eye, and they stand where the game hangs its weapons.

## Estimates
- The greys were judged by eye. How much darker the grey is than the white markings agrees with photo `_3.jpg` (0.38 here, 0.44 there). `SHADE` in `mesh.py`, which darkens everything, was judged by eye in the game's sun.
- Widths and cross-sections of the body, the canopy's width, flap chords and the thickness of the tail surfaces.
- Wing chords follow from the published span, area and sweep.
- The ventral fins are 0.27 m and the arresting hook 0.04 m shorter than first drawn: cut by us, so that the nozzle touches the runway before them.
