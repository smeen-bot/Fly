# Maps

`stavanger.res` was made on 2026-12-28 by `tools/maps/stavanger.py` and `tools/maps/build.gd` from:

- Heights: Kartverket's 10 m terrain model, © Kartverket, CC BY 4.0, through the Terrain Tiles on AWS
  (https://registry.opendata.aws/terrain-tiles/). Changed: resampled to 14 m, a made-up sea floor, and edges that sink into the sea.
- Ground colours and woods: ESA WorldCover 10 m 2021 v200, © ESA WorldCover project, contains modified Copernicus Sentinel data (2021)
  processed by the ESA WorldCover consortium, CC BY 4.0. Changed: turned into colours of our own.
- Roads: © OpenStreetMap contributors, ODbL 1.0. Changed: the main ones, drawn into the ground colours.
- Buildings: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Changed: each outline became the smallest
  rectangle around it, with an estimated height. The list of buildings in `stavanger.res` is a derived database under the ODbL too.

The runways of Sola in `src/world/airbase.gd` and the road in `src/world/coast_road.gd` were also measured on OpenStreetMap.

`fortun.res` was made on 2026-12-30 by `tools/maps/fortun.py` and `tools/maps/build_fortun.gd` from the same four sources, under the same licences:
Kartverket's heights (resampled to 12 m, the lake lowered, the road levelled, and made-up land where the rows join and in rows 2 to 4, whose walls and
mountain tops come from the same data), ESA WorldCover, and OpenStreetMap's roads, rivers, lakes and buildings.
Its lists of buildings and roads are derived databases under the ODbL too.

A game that is given to others has to show these credits.
