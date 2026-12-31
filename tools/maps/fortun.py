"""Fetches the real valley from Skjolden to Fortun and up Fortunsdalen, and prepares the four looping rows for tools/maps/build_fortun.gd.

Row 1 is the real valley between REAL. Rows 2 to 4 are valleys of our own, cut into real mountains near by with the real valley's walls.
Needs: pip install numpy scipy rasterio
Run each fetch once, in any order or side by side, then prepare:
    python tools/maps/fortun.py FOLDER ground|cover|osm
    python tools/maps/fortun.py FOLDER prepare
FOLDER keeps the downloads. Sources and licences: assets/maps/CREDITS.md.
"""
import json
import math
import sys
import urllib.parse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.features import rasterize
from rasterio.transform import Affine, from_origin
from rasterio.warp import reproject, transform
from scipy import ndimage
from scipy.spatial import cKDTree

import stavanger as real

CRS = real.CRS
# The same numbers as in src/world/fortun_land.gd: SPACING, POINTS, SHARED.
SPACING = 12.0
NX, NZ = 1664, 640
PERIOD_X, PERIOD_Z = NX * SPACING, NZ * SPACING
SHARED = 3072.0
# Row 1 in UTM zone 32: its first corner (x = 0, z = 0) and the direction of its x, up the valley. z is to the right of x.
CORNER = (418771.0, 6815827.0)
HEADING = math.radians(39.95)
# Where row 1 is the real place, as x, and how far it takes to fade into it.
REAL = (3900.0, 16900.0)
FADE = 800.0
# The mountains that the rows are made of are looked for within this many metres of the valley.
AROUND = 24000.0
MIDDLE = (426600.0, 6819400.0)
ZOOM = 13  # 9 m to a pixel here, as fine as the source
SEA_FLOOR = -40.0
SEEDS = (0, 2, 3, 4)  # row 1 has none

# The middle of the fjord through the shared stretch, with 900 m on either side that is the same in every row too. The same as
# LEAD_IN in src/world/fortun_land.gd: straight across the row in the middle, where the jump is. The outermost two points only bend
# the line towards the next ones alike.
LEAD_IN = [(-1300, 5250), (-900, 5250), (0, 5250), (1330, 5130), (1536, 3840), (1742, 2550), (3072, 2430), (3972, 2430), (4300, 2430)]
FJORD = 330.0  # metres from the middle of a made-up fjord to its shore
ROAD_ASIDE = 18.0  # and from its shore to the road
STRIP = (1500.0, 20.0)  # length and width of the highway strip in row 1, in metres
STRIP_BETWEEN = (11300.0, 15500.0)
# Woods end about here in Fortunsdalen.
TREELINE = 880.0
RIVER = (62, 80, 84)
CLIFF = (98, 97, 92)
STEEPEST_ROAD = 0.15
FIELD = (106, 114, 66)
GRAVEL = (112, 110, 102)
# Metres from the middle of a river to its banks: the main one of a row, the other real one that reaches the fjord, and streams.
MAIN, SECOND, STREAM = 30.0, 18.0, 5.0
BANK = 10.0  # the bed goes on this far under the banks, so that a river's edge is as smooth as its line and not as the grid


def affine(corner, heading, flip=1.0):
    """Pixel to UTM for a grid whose x runs along heading, anticlockwise from east, and whose z is to its right, or left if flipped."""
    along = np.array([math.cos(heading), math.sin(heading)]) * SPACING
    across = np.array([math.sin(heading), -math.cos(heading)]) * SPACING * flip
    start = np.array(corner) - (along + across) * 0.5  # the points are the middles of pixels
    return Affine(along[0], across[0], start[0], along[1], across[1], start[1])


ROW_1 = affine(CORNER, HEADING)


def corners():
    west, south, east, north = MIDDLE[0] - AROUND, MIDDLE[1] - AROUND, MIDDLE[0] + AROUND, MIDDLE[1] + AROUND
    return rasterio.warp.transform_bounds(CRS, "EPSG:4326", west, south, east, north)


def tile_of(lon, lat):
    scale = 2 ** ZOOM
    return int((lon + 180) / 360 * scale), int((1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * scale)


def fetch_ground(folder):
    """Kartverket's 10 m terrain model, as in stavanger.py. Keeps the tiles' own grid."""
    west, south, east, north = corners()
    (left, top), (right, bottom) = tile_of(west, north), tile_of(east, south)
    mosaic = np.zeros(((bottom - top + 1) * 256, (right - left + 1) * 256), np.float32)

    def tile(place):
        x, y = place
        with rasterio.MemoryFile(real.fetch(real.TILES % (ZOOM, x, y))) as file, file.open() as picture:
            red, green, blue = picture.read((1, 2, 3)).astype(np.float32)
        row, column = (y - top) * 256, (x - left) * 256
        mosaic[row:row + 256, column:column + 256] = red * 256 + green + blue / 256 - 32768

    with ThreadPoolExecutor(16) as pool:
        list(pool.map(tile, [(x, y) for x in range(left, right + 1) for y in range(top, bottom + 1)]))
    np.savez(folder / "mosaic.npz", heights=mosaic, left=left, top=top)
    print("tiles", mosaic.shape, "highest", mosaic.max())


def fetch_cover(folder):
    cover = np.zeros((NZ, NX), np.uint8)
    lon, lat = transform(CRS, "EPSG:4326", *zip(*[ROW_1 * (x, z) for x in (0, NX) for z in (0, NZ)]))
    with rasterio.open(real.WORLDCOVER % "N60E006") as source:
        window = source.window(min(lon), min(lat), max(lon), max(lat)).round_offsets().round_lengths()
        reproject(source.read(1, window=window), cover, src_transform=source.window_transform(window), src_crs=source.crs,
                  dst_transform=ROW_1, dst_crs=CRS, resampling=Resampling.mode)
    np.save(folder / "cover.npy", cover)
    print("classes", dict(zip(*np.unique(cover, return_counts=True))))


def fetch_osm(folder):
    lon, lat = transform(CRS, "EPSG:4326", *zip(*[ROW_1 * (x, z) for x in (0, NX) for z in (0, NZ)]))
    box = f"({min(lat)},{min(lon)},{max(lat)},{max(lon)})"
    query = (f'[out:json][timeout:200];(way["highway"~"^(primary|secondary|tertiary|unclassified)$"][!"tunnel"]{box};'
             f'way["waterway"="river"]{box};way["building"]{box};);out tags geom;')
    (folder / "osm.json").write_bytes(real.fetch(real.OVERPASS, urllib.parse.urlencode({"data": query}).encode()))


def smooth(low, high, x):
    t = np.clip((np.asarray(x, float) - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# Metres from the row's corner to each of its points.
XS, ZS = np.meshgrid(np.arange(NX) * SPACING, np.arange(NZ) * SPACING)
def noise(seed, widest, fall=1.6):
    """Bumps up to so many metres wide, between about -1 and 1, that repeat with the row."""
    random = np.random.default_rng(seed)
    kx, kz = np.meshgrid(np.fft.rfftfreq(NX, SPACING), np.fft.fftfreq(NZ, SPACING))
    k = np.hypot(kx, kz)
    k[0, 0] = 1.0
    size = np.where(k < 1.0 / widest, 0.0, k ** -fall)
    waves = np.fft.irfft2(np.fft.rfft2(random.standard_normal((NZ, NX))) * size, (NZ, NX))
    return waves / waves.std() * 0.5


def wide_noise(seed, widest):
    """Without the smallest bumps."""
    waves = ndimage.gaussian_filter(noise(seed, widest), 7, mode="wrap")
    return waves / waves.std() * 0.5


def at(field, x, z):
    """The field between its points, repeating with the row."""
    return ndimage.map_coordinates(field, [np.asarray(z) / SPACING, np.asarray(x) / SPACING], order=1, mode="grid-wrap")


def edges():
    """0 where all rows are the same: in the shared stretch and along the sides. The way from there to 1 wanders, or it would show."""
    wander = 700 * ndimage.gaussian_filter(noise(21, 2500, 1.8), 14, mode="wrap")
    sides = np.minimum(ZS, PERIOD_Z - ZS)
    ends = np.minimum(XS - 3084, PERIOD_X - 40 - XS)
    return smooth(0, 1400, sides + wander) * smooth(48, 400, sides) * smooth(0, 800, ends + wander * smooth(100, 500, ends)) * smooth(0, 300, ends)


def erode(heights, share, seed, rounds=5, drops=40000, life=70):
    """Lets drops of water run down the slopes of land that repeats, taking ground along where they are fast. share says how much counts where."""
    random = np.random.default_rng(seed)
    for coarse in (2, 1):
        # First with twice as wide gullies.
        rough = heights[::coarse, ::coarse] / (SPACING * coarse)
        land = rough.copy()
        rows, columns = land.shape
        for _ in range(rounds):
            x, z = random.uniform(0, columns, drops), random.uniform(0, rows, drops)
            way = np.zeros((2, drops))
            speed, water, load = np.ones(drops), np.ones(drops), np.zeros(drops)
            for _ in range(life):
                i, j = np.floor(x).astype(int) % columns, np.floor(z).astype(int) % rows
                u, v = x - np.floor(x), z - np.floor(z)
                right, below = (i + 1) % columns, (j + 1) % rows
                a, b, c, d = land[j, i], land[j, right], land[below, i], land[below, right]
                here = a * (1 - u) * (1 - v) + b * u * (1 - v) + c * (1 - u) * v + d * u * v
                slope = np.array([(b - a) * (1 - v) + (d - c) * v, (c - a) * (1 - u) + (d - b) * u])
                way = way * 0.1 - slope * 0.9
                way /= np.maximum(np.hypot(*way), 1e-9)
                x, z = x + way[0], z + way[1]
                there = ndimage.map_coordinates(land, [z, x], order=1, mode="grid-wrap")
                drop = here - there
                can = np.maximum(drop, 0.005) * speed * water * 0.9
                settle = np.where(drop < 0, np.minimum(-drop, load), np.maximum(load - can, 0) * 0.3)
                take = np.where((drop > 0) & (load < can) & (here > 0.4), np.minimum((can - load) * 0.2, drop * 0.25), 0.0)
                load += take - settle
                change = settle - take
                spots = np.concatenate([j * columns + i, j * columns + right, below * columns + i, below * columns + right])
                parts = np.concatenate([change * (1 - u) * (1 - v), change * u * (1 - v), change * (1 - u) * v, change * u * v])
                land += np.bincount(spots, parts, rows * columns).reshape(rows, columns)
                speed = np.sqrt(np.clip(speed ** 2 + drop * 2.0, 0, 9))
                water *= 0.985
        change = ndimage.gaussian_filter(np.clip((land - rough) * SPACING * coarse, -50, 8), 1.7 / coarse, mode="wrap")
        heights = heights + at(change, XS / coarse, ZS / coarse) * share
    return heights


def walls_only(beyond):
    """Where water cuts: from the foot of a valley's walls to a bit beyond their top, and little further away."""
    return smooth(0, 90, beyond) * (1 - 0.85 * smooth(1000, 1700, beyond))


class Land:
    def __init__(self, folder):
        saved = np.load(folder / "mosaic.npz")
        self.tiles = saved["heights"]
        step = 2 * math.pi * 6378137 / 2 ** ZOOM / 256
        half = math.pi * 6378137
        self.grid = from_origin(int(saved["left"]) * 256 * step - half, half - int(saved["top"]) * 256 * step, step, step)

    def cut(self, where, shape=(NZ, NX)):
        heights = np.full(shape, np.nan, np.float32)
        reproject(self.tiles, heights, src_transform=self.grid, src_crs="EPSG:3857", dst_transform=where, dst_crs=CRS,
                  resampling=Resampling.bilinear, dst_nodata=np.nan)
        return heights

    def mountains(self, seed):
        """A real piece of the highland near by, turned and perhaps mirrored, with its own valleys mostly filled in."""
        random = np.random.default_rng(seed)
        while True:
            heading, flip = random.uniform(0, 2 * math.pi), random.choice((-1.0, 1.0))
            middle = np.array(MIDDLE) + random.uniform(-0.6, 0.6, 2) * AROUND
            corner = middle - np.array(affine((0, 0), heading, flip) * (NX / 2, NZ / 2))
            piece = self.cut(affine(corner, heading, flip))
            if not np.isnan(piece).any() and np.median(piece) > 1000:
                break
        piece = np.where(piece < 900, 900 - (900 - piece) * 0.25, piece)
        return np.where(piece > 1450, 1450 + (piece - 1450) * 0.35, piece)


def repeating(field, over=2400.0):
    """Faded into itself at two edges, so that it repeats without a seam."""
    n = int(over / SPACING)
    for axis in (0, 1):
        field = np.moveaxis(field, axis, 0)
        fade = smooth(0, 1, np.arange(n) / n)[:, None]
        # The first points become what would come after the last ones.
        tail = field[-n:].copy()
        field = field.copy()
        field[-n:] = tail * (1 - fade) + field[:n][::-1] * fade
        field = np.moveaxis(field, 0, axis)
    return field


def curve(points, step=12.0):
    """Even steps along a smooth line through these points."""
    points = np.array(points, float)
    around = np.vstack([points[0], points, points[-1]])
    bend = (around[2:] - around[:-2]) / 2
    line = []
    for a, b, p, q in zip(points, points[1:], bend, bend[1:]):
        t = np.linspace(0, 1, 60, endpoint=False)[:, None]
        line.append((2 * t ** 3 - 3 * t ** 2 + 1) * a + (t ** 3 - 2 * t ** 2 + t) * p + (3 * t ** 2 - 2 * t ** 3) * b + (t ** 3 - t ** 2) * q)
    return even(np.vstack(line + [points[-1:]]), step)


def even(line, step):
    gone = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    keep = np.concatenate([[True], np.diff(gone) > 1e-6])
    marks = np.arange(0, gone[-1], step)
    return np.column_stack([np.interp(marks, gone[keep], line[keep, i]) for i in (0, 1)])


class Valley:
    """A valley or fjord to cut: its middle, and at each point the height of its floor (below 0 for water) and metres from there to its walls."""

    def __init__(self, line, floor, half, wander):
        self.line, self.floor, self.half = line, np.broadcast_to(floor, len(line)).astype(float), np.broadcast_to(half, len(line)).astype(float)
        self.tree, self.wander = cKDTree(line), wander

    def beyond(self, x, z):
        """Metres past the foot of the walls, less than 0 on the floor, and the nearest point of the middle."""
        away, near = self.tree.query(np.column_stack([np.ravel(x), np.ravel(z)]))
        beyond = away - self.half[near] * (1 + 0.3 * at(self.wander, np.ravel(x), np.ravel(z)))
        return beyond.reshape(np.shape(x)), near.reshape(np.shape(x))

    def cut(self, land, wall, bends):
        beyond, near = self.beyond(XS, ZS)
        # The shores at the ends of the water bulge out, as deltas do.
        floor = self.floor[np.clip(near + (22 * self.wander + 10 * (1 - np.abs(beyond / 150))).astype(int), 0, len(self.floor) - 1)]
        floor = ndimage.gaussian_filter(floor, 1.0, mode="wrap")
        low = np.maximum(floor, 2.0)
        # Steep walls here, less steep ones there, that also bend in and out more the higher up they are.
        steep = 0.72 + 0.35 * bends
        # Gentler around the jump, where all is made up: as green as the real valley, and still hiding enemies past the bends.
        steep *= 1.4 - 0.4 * smooth(3000, 6000, XS) * (1 - smooth(PERIOD_X - 3000, PERIOD_X, XS))
        rise = np.interp((beyond + 260 * bends * smooth(0, 700, beyond)) / steep, *wall)
        cut = low + np.maximum(land - low, 30.0) * rise
        # The shore falls away under water. It is steep, or it would zigzag from afar.
        return np.where(beyond < 0, np.maximum(floor, 2.0 + beyond * 0.6), cut)


def river_floor(heights, river):
    """How the real valley's walls rise: metres beyond the edge of its floor, and the share of the way up to 1150 m."""
    tree = cKDTree(river)
    away, near = tree.query(np.column_stack([XS.ravel(), ZS.ravel()]))
    floor = ndimage.minimum_filter1d(at(heights, river[:, 0], river[:, 1]), 15)[near].reshape(XS.shape)
    away = away.reshape(XS.shape)
    ground = (heights < floor + 15) & (away < 700)
    beyond = ndimage.distance_transform_edt(~ground) * SPACING
    here = (away < 2200) & (XS > 8500) & (XS < 16000) & (ZS > 600) & (ZS < PERIOD_Z - 600)
    marks = np.arange(0, 1500, 60.0)
    share = np.array([np.median(((heights - floor) / (1150 - floor))[here & (np.abs(beyond - m) < 40)]) for m in marks])
    share = np.maximum.accumulate(np.clip(share, 0, None))
    share[0] = 0
    return marks, share / share[-1]


class Osm:
    def __init__(self, folder):
        self.ways = json.loads((folder / "osm.json").read_text("utf-8"))["elements"]
        self.inverse = ~ROW_1

    def line(self, way):
        easts, norths = transform("EPSG:4326", CRS, [p["lon"] for p in way["geometry"]], [p["lat"] for p in way["geometry"]])
        x, z = self.inverse * (np.array(easts), np.array(norths))
        return np.column_stack([x - 0.5, z - 0.5]) * SPACING

    def rivers(self):
        return {way["id"]: (way["tags"].get("name"), self.line(way)) for way in self.ways if way["tags"].get("waterway")}

    def road(self, start, end):
        """The way along the main roads from the point nearest to start to the one nearest to end."""
        from scipy.sparse import coo_matrix
        from scipy.sparse.csgraph import dijkstra
        places, links = {}, []
        for way in self.ways:
            if "highway" not in way["tags"]:
                continue
            ids = [places.setdefault((round(x, 1), round(z, 1)), len(places)) for x, z in self.line(way)]
            links += zip(ids, ids[1:])
        points = np.array(list(places))
        a, b = np.array(links).T
        lengths = np.maximum(np.hypot(*(points[a] - points[b]).T), 0.01)
        tree = cKDTree(points)
        first, last = tree.query(start)[1], tree.query(end)[1]
        _, before = dijkstra(coo_matrix((lengths, (a, b)), (len(points),) * 2).tocsr(), directed=False, indices=first, return_predecessors=True)
        path = [last]
        while path[-1] != first:
            path.append(before[path[-1]])
        return points[path[::-1]]

    def buildings(self):
        found = []
        for way in self.ways:
            if "building" not in way["tags"] or way["tags"].get("location") == "underground":
                continue
            box = real.smallest_box(self.line(way) * (1, -1))  # as east and north
            if box is None:
                continue
            middle, along, length, width = box
            if length * width >= 35:
                found.append((middle[0], -middle[1], math.atan2(along[1], along[0]), length, width, min(real.height_of(way["tags"], length * width), 25.0)))
        return np.array(found)


def shore_road(valley, side=-1.0):
    """Along one side of a valley: by the shore of its fjords, and just inside the edge of a dry floor. -1 is the left, going up it."""
    ahead = np.gradient(ndimage.gaussian_filter1d(valley.line, 4, axis=0, mode="nearest"), axis=0)
    right = np.column_stack([-ahead[:, 1], ahead[:, 0]]) / np.hypot(*ahead.T)[:, None] * side
    aside = ndimage.gaussian_filter1d(np.where(valley.floor < 0, ROAD_ASIDE, -30.0), 12, mode="nearest")
    reach = np.arange(0, 700, 6.0)
    spots = valley.line[:, None] + right[:, None] * reach[None, :, None]
    beyond, _ = valley.beyond(spots[..., 0], spots[..., 1])
    there = np.argmax(beyond >= aside[:, None], axis=1)
    line = spots[np.arange(len(spots)), there]
    # Leaves out the loops inside tight bends: what does not go on.
    line = line[(np.gradient(line, axis=0) * ahead).sum(axis=1) > 0]
    return even(ndimage.gaussian_filter1d(unlooped(even(line, 12.0)), 7, axis=0, mode="nearest"), 12.0)


def unlooped(line):
    """Goes straight on where a line comes back to within 15 m of where it was."""
    keep, i = [], 0
    while i < len(line):
        keep.append(line[i])
        back = np.flatnonzero(np.hypot(*(line[i + 3:i + 200] - line[i]).T) < 15)
        i = i + 3 + back[-1] if len(back) else i + 1
    return even(np.array(keep), 12.0)


def straighten(road):
    """Replaces the straightest piece in STRIP_BETWEEN by a straight line as long as the strip. Also returns its two ends."""
    n = int(STRIP[0] / 12)
    best = None
    for i in range(len(road) - n - 60):
        if not STRIP_BETWEEN[0] < road[i, 0] < road[i + n, 0] < STRIP_BETWEEN[1]:
            continue
        chord = road[i + n] - road[i]
        ahead = chord / np.hypot(*chord)
        off = (road[i:i + n] - road[i]) @ np.array([-ahead[1], ahead[0]])
        if best is None or np.ptp(off) < best[0]:
            best = (np.ptp(off), i, ahead, np.array([-ahead[1], ahead[0]]) * (off.max() + off.min()) / 2)
    spread, i, ahead, shift = best
    middle = (road[i] + road[i + n]) / 2 + shift
    ends = middle - ahead * STRIP[0] / 2, middle + ahead * STRIP[0] / 2
    print("strip within %.0f m of the real road, ends" % (spread / 2), ends)
    into, out = road[max(i - 25, 0)], road[i + n + 25]
    before = curve([road[i - 35], into, ends[0] - ahead * 40, ends[0]])
    after = curve([ends[1], ends[1] + ahead * 40, out, road[i + n + 35]])
    return np.vstack([road[:i - 35], before, ends[0] + np.arange(0, STRIP[0], 12.0)[:, None] * ahead, after, road[i + n + 36:]]), ends


def level_road(heights, road):
    """Cuts and fills the ground so that the road runs evenly, 3 m above the water at least."""
    low = np.maximum(ndimage.minimum_filter1d(at(heights, *road.T), 7, mode="nearest"), 3.0)
    rise = np.arange(len(road)) * 12.0 * STEEPEST_ROAD # no steeper than this: it cuts through what stands higher
    low = np.minimum(np.minimum.accumulate(low - rise) + rise, (np.minimum.accumulate((low + rise)[::-1]) - rise[::-1])[::-1])
    low = ndimage.gaussian_filter1d(low, 8, mode="nearest", truncate=3.0)
    tree = cKDTree(road)
    away, near = tree.query(np.column_stack([XS.ravel(), ZS.ravel()]), distance_upper_bound=60.0)
    reached = np.isfinite(away).reshape(XS.shape)
    result = heights.copy()
    share = smooth(14, 55, away.reshape(XS.shape)[reached])
    result[reached] = low[near.reshape(XS.shape)[reached]] * (1 - share) + heights[reached] * share
    return result


def room(road, strip):
    """Metres from each point to where a river may not come: the road, and the ground levelled around the strip."""
    away = cKDTree(road).query(np.column_stack([XS.ravel(), ZS.ravel()]))[0].reshape(XS.shape) - 18
    if strip is not None:
        middle, ahead = (strip[0] + strip[1]) / 2, (strip[1] - strip[0]) / STRIP[0]
        along, aside = (XS - middle[0]) * ahead[0] + (ZS - middle[1]) * ahead[1], (ZS - middle[1]) * ahead[0] - (XS - middle[0]) * ahead[1]
        away = np.minimum(away, np.hypot(np.maximum(np.abs(along) - STRIP[0] / 2 - 30, 0), np.maximum(np.abs(aside) - 55, 0)) - 5)
    return away


def past_strip(line, strip):
    """Moves a river that runs under the strip to the side of it where most of it is."""
    middle, ahead = (strip[0] + strip[1]) / 2, (strip[1] - strip[0]) / STRIP[0]
    right = np.array([-ahead[1], ahead[0]])
    along, aside = (line - middle) @ ahead, (line - middle) @ right
    beside = np.abs(along) < STRIP[0] / 2 + 60
    side = np.sign(np.median(aside[beside]))
    return line + right * (np.maximum(62 + MAIN - aside * side, 0) * beside * side)[:, None]


def make_way(line, free, half):
    """Bends a river away from the road where it is closer than its width. Where they cross, they still do."""
    down, right = np.gradient(ndimage.gaussian_filter(free, 1.5, mode="nearest"), SPACING)
    for _ in range(12):
        push = np.clip(half + 4 - at(free, *line.T), 0, 8)[:, None]
        line = line + push * np.column_stack([at(right, *line.T), at(down, *line.T)])
        line = np.vstack([line[:1], ndimage.gaussian_filter1d(line, 2, axis=0, mode="nearest")[1:-1], line[-1:]])
    return even(line, 12.0)


def courses(line, heights, allowed, half):
    """The dry pieces of a river, each from its top down to where it ends, some way into the water if there is any."""
    dry = (at(heights, *line.T) > 0.5) & (at(allowed.astype(float), *line.T) > 0.99)
    dry &= (line > 24).all(axis=1) & (line < (PERIOD_X - 24, PERIOD_Z - 24)).all(axis=1)  # what lies outside the row is not in it
    marks = np.flatnonzero(np.diff(np.concatenate([[0], dry.astype(int), [0]])))
    for a, b in zip(marks[::2], marks[1::2]):
        if b - a < 6:
            continue
        ground = ndimage.gaussian_filter1d(at(heights, *line[a:b].T), 30, mode="nearest")
        top = int(np.argmax(ground))
        # Down both ways from a top in between.
        pieces = [(a, a + top + 1, -1), (a + top, b, 1)] if 100 < top < b - a - 100 and half > STREAM else [(a, b, 1 if ground[0] > ground[-1] - 1.5 else -1)]
        if half == STREAM and top < (b - a) / 2 and ground[0] > ground[-1]:
            pieces = [(a + top, b, 1)]  # from the top of the hill, and not through it from behind
        for first, last, way in pieces:
            into = [at(heights, *line[[i]].T)[0] <= 0.5 for i in (max(first - 1, 0), min(last, len(line) - 1))]
            first, last = max(first - 4 * into[0], 0), min(last + 4 * into[1], len(line))
            yield line[first:last][::way], into[::way]


def flow(line, into, heights, road, free, half):
    """Points of a river as x, height of its water, z and metres to its banks, which are 0 where the road goes over it."""
    gone = np.arange(len(line)) * 12.0
    wide = np.full(len(line), half)
    if half > STREAM and not into[0]:
        wide *= 0.2 + 0.8 * smooth(0, 1200, gone)
    wide = ndimage.gaussian_filter1d(np.clip(at(free, *line.T), min(5.0, half), wide), 2, mode="nearest")
    ahead = np.gradient(line, axis=0)
    right = np.column_stack([-ahead[:, 1], ahead[:, 0]]) / np.hypot(*ahead.T)[:, None]
    across = np.array([at(heights, *(line + right * (wide * share)[:, None]).T) for share in np.linspace(-1, 1, 7)])
    ground = across.min(axis=0)
    away, near = cKDTree(road).query(line)
    ground = np.where(away < 45, np.minimum(ground, at(heights, *road[near].T) - 1.0), ground)
    water = ndimage.gaussian_filter1d(np.minimum.accumulate(ground), 3, mode="nearest") - 0.6
    water = np.maximum(water, 1.1)
    # Almost down to the sea or a lake at the ends. The game lets it dive under where the ground does.
    if into[0]:
        water[:] = 0.6
    elif into[1]:
        water[-6:] = 0.9, 0.7, 0.6, 0.6, 0.6, 0.6
    return np.column_stack([line[:, 0], water, line[:, 1], np.where(away < 9, 0, wide)]), wide


def carve(heights, rivers, share):
    """Digs the beds. Also returns the metres from each point to the nearest bank, less than 0 in the water."""
    shore = np.full(XS.shape, 1e3)
    # The wide ones last, over the ends of the streams that join them.
    for big in (False, True):
        some = [(points, wide) for points, wide in rivers if (wide.max() > STREAM) == big]
        if not some:
            continue
        points, wide = np.vstack([p for p, _ in some]), np.concatenate([w for _, w in some])
        away, near = cKDTree(points[:, (0, 2)]).query(np.column_stack([XS.ravel(), ZS.ravel()]))
        beyond = (away - wide[near]).reshape(XS.shape)
        bed = np.maximum(points[near, 1] - 0.7, 0.4).reshape(XS.shape)
        dug = (1 - smooth(BANK, BANK + np.clip(wide[near] * 1.5, 20, 45).reshape(XS.shape), beyond)) * share * (heights > 0.5)
        heights = heights + (bed - heights) * dug
        shore = np.minimum(shore, beyond)
    return heights, shore


def draw(line, wide=False):
    mask = rasterize([{"type": "LineString", "coordinates": (line / SPACING + 0.5).tolist()}], (NZ, NX), all_touched=wide).astype(bool)
    return mask


def wild_cover(heights, steep, patches, floor):
    """What would grow on made-up land, after the real valley: fields on the floor, woods up the walls, heath and rock on top."""
    line = TREELINE + 110 * patches
    cover = np.where(heights > line + 260, real.MOSS, real.GRASS)
    cover[(heights < line) & (steep < 1.7) & (patches > -0.8)] = real.TREES
    cover[floor & (patches < 0.45)] = real.CROPS
    cover[(heights > 1350) & (patches > 0.2)] = real.BARE
    return cover


def paint(heights, cover, road, shore_of_rivers, lakes):
    down, right = np.gradient(ndimage.gaussian_filter(heights, 1.0, mode="wrap"), SPACING)
    steep = np.hypot(down, right)
    ground = np.zeros((NZ, NX, 3))
    ground[:] = real.HEATH
    for kind, colour in real.COLOURS.items():
        ground[cover == kind] = colour
    ground[cover == real.CROPS] = FIELD
    ground[cover == real.WATER] = np.where(lakes[cover == real.WATER][:, None], RIVER, real.COLOURS[real.GRASS])
    high = smooth(150, 600, heights)[..., None] * np.isin(cover, (real.GRASS, real.CROPS))[..., None]
    ground = ground * (1 - high) + np.array(real.HEATH) * high
    knoll = np.clip((heights - ndimage.gaussian_filter(heights, 8.0, mode="wrap")) / 14, 0, 1) * smooth(500, 1200, heights)
    bare = np.maximum(smooth(1.0, 1.7, steep) * np.where(cover == real.TREES, 0.55, 0.95), knoll * 0.8)[..., None] * ~lakes[..., None]
    ground = ground * (1 - bare) + np.array(CLIFF) * bare
    sea = heights < 0
    shore = (~sea & (ndimage.distance_transform_edt(~sea) < 1.5)) | sea
    ground[shore] = np.array(real.ROCK) * 0.85
    ground = ndimage.gaussian_filter(ground, (0.6, 0.6, 0), mode="wrap")
    gravel = (shore_of_rivers < 8) & ~shore
    ground[gravel] = GRAVEL
    wet = ((shore_of_rivers < 0) | lakes) & ~shore
    shine = ndimage.gaussian_filter(wet.astype(np.float32), 0.5, mode="wrap")
    ground = ground * (1 - shine[..., None]) + np.array(RIVER) * shine[..., None]
    paved = draw(road) & ~sea
    ground[paved] = ground[paved] * 0.15 + np.array(real.ROAD) * 0.85
    shine[paved] = 0
    clear = ndimage.binary_dilation(draw(road, True), iterations=1) | wet | shore | (shore_of_rivers < 20)  # the game takes a point's trees as far as the next points, 17 m away
    woods = ndimage.gaussian_filter(((cover == real.TREES) & ~clear).astype(np.float32), 0.6, mode="wrap")
    woods[clear] = 0
    return np.dstack([np.clip(ground, 0, 255), 128 - 90 * shine]).astype(np.uint8), (np.clip(woods, 0, 1) * 255).astype(np.uint8)


def farms(random, heights, road, valley):
    """A house, a barn and perhaps a shed, now and then along the road where the floor is dry and flat."""
    found = []
    i = 300
    while i < len(road) - 60:
        i += int(random.uniform(35, 75))
        if i >= len(road) - 60 or not 4600 < road[i, 0] < PERIOD_X - 1800:
            continue
        ahead = road[i + 2] - road[i - 2]
        ahead /= np.hypot(*ahead)
        right = np.array([-ahead[1], ahead[0]])
        side = random.choice((-1, 1))
        turn = math.atan2(-ahead[1], ahead[0])
        for along, aside, size in ((0, 42, (12, 9, 7)), (26, 62, (24, 11, 8)), (-20, 66, (8, 6, 3.5)))[:random.integers(2, 4)]:
            x, z = road[i] + ahead * along + right * side * aside
            around = at(heights, [x - 12, x + 12, x, x], [z, z, z - 12, z + 12])
            if around.min() > 3.0 and np.ptp(around) < 5.0:
                found.append((x, z, turn + random.choice((0, math.pi / 2)), *(np.array(size) * random.uniform(0.85, 1.15))))
    return np.array(found).reshape(-1, 6)


def prepare(folder):
    land, osm = Land(folder), Osm(folder)
    place = land.cut(ROW_1)
    cover = np.load(folder / "cover.npy")
    rivers = osm.rivers()
    fortunselvi = next(even(line, 12.0) for name, line in rivers.values() if name == "Fortunselvi")
    inside = (fortunselvi[:, 0] > 0) & (fortunselvi[:, 0] < 17500) & (fortunselvi[:, 1] > 0)
    wall = river_floor(place, fortunselvi[inside])
    print("walls rise", dict(zip(wall[0][::3].astype(int), np.round(wall[1][::3], 2))))

    # Real water: the fjord, and Eidsvatnet lowered to be part of the sea.
    sea = place < 0.4
    bodies, _ = ndimage.label(sea)
    sea = bodies == bodies[int(2760 / SPACING), int(5400 / SPACING)]
    lakes = cover == real.WATER
    bodies, _ = ndimage.label(lakes & (XS > 6900) & (XS < 7900) & (ZS > 2660) & (ZS < 4500) & (place < 9))
    lake = bodies == bodies[int(3500 / SPACING), int(7350 / SPACING)]
    lake = ndimage.binary_fill_holes(lake)
    # Without the end of the river that flows into it, which is less than 150 m wide: that would become an arm of the sea in the river's bed.
    lake = ndimage.binary_opening(lake, np.hypot(*np.mgrid[-6:7, -6:7]) < 6.1)
    level = float(np.median(place[lake]))
    print("Eidsvatnet at %.1f m, %.2f km2" % (level, lake.sum() * SPACING ** 2 / 1e6))
    place = np.where(sea, 0.0, np.maximum(place - level * (1 - smooth(0, 250, ndimage.distance_transform_edt(~lake) * SPACING)), 1.6))
    depth = ndimage.distance_transform_edt(sea | lake) * SPACING
    place = np.where(sea | lake, np.maximum(-0.6 * depth, SEA_FLOOR), place)
    place = place.astype(float)

    shared = repeating(land.mountains(1))
    bends, wander = wide_noise(11, 1600), wide_noise(12, 900)
    own_share = edges()
    common_bends, common_wander = bends, wander
    lead_in = curve(LEAD_IN)
    lead_out = lead_in + (PERIOD_X, 0)

    # The shared stretch, as a row of its own.
    fjord = Valley(np.vstack([lead_in, lead_out]), SEA_FLOOR, FJORD, wander)
    common = erode(fjord.cut(shared, wall, bends), walls_only(fjord.beyond(XS, ZS)[0]), 1)
    common = np.where(fjord.beyond(XS, ZS)[0] < 0, np.minimum(common, fjord.cut(shared, wall, bends)), np.maximum(common, 2.0))
    shared_road = shore_road(Valley(lead_in, SEA_FLOOR, FJORD, wander))
    first = shared_road[(shared_road[:, 0] > 0)]
    first = first[:np.argmax(first[:, 0] > 3400)]
    last = shared_road[shared_road[:, 0] > -850]
    last = last[:np.argmax(last[:, 0] > 3400)] + (PERIOD_X, 0)
    bare = common
    common = level_road(common, np.vstack([shared_road, shared_road + (PERIOD_X, 0)]))

    for number, seed in enumerate(SEEDS):
        random = np.random.default_rng(seed)
        streams, strip = [], None
        if number == 0:
            blend = 300 * bends
            truth = smooth(REAL[0], REAL[0] + FADE, XS + blend) * (1 - smooth(REAL[1] - FADE, REAL[1], XS + blend)) * own_share
            heights = shared * (1 - truth) + place * truth
            into = Valley(curve(LEAD_IN[:-1] + [(4300, 2430), (5000, 2650), (5700, 2700)]), SEA_FLOOR, FJORD, wander)
            share = smooth(4900, 5400, XS)
            heights = np.where(XS < 9000, into.cut(heights, wall, bends) * (1 - share) + heights * share, heights)
            line = curve([(15300, 2790), (15950, 2740), (16700, 2850), (17300, 3700), (17950, 4950)] + [(x + PERIOD_X, z) for x, z in LEAD_IN])
            floor = np.interp(line[:, 0], [15300, 16300, 17900, 18000], [62, 70, 4, SEA_FLOOR])
            out = Valley(line, floor, np.interp(line[:, 0], [16000, 17300, 18300], [130, 200, FJORD]), wander)
            share = smooth(15700, 16500, XS)
            heights = np.where(XS > 15000, heights * (1 - share) + out.cut(heights, wall, bends) * share, heights)
            way = osm.road((4760, 2060), (15929, 2787))
            rest = shore_road(out)
            rest = rest[(rest[:, 0] > 16400) & (rest[:, 0] < PERIOD_X - 900)]
            middle = even(ndimage.gaussian_filter1d(even(np.vstack([way, rest]), 12.0), 1.5, axis=0, mode="nearest"), 12.0)
            middle, strip = straighten(middle)
            # On the map they end just short of our shores.
            further = lambda line: np.vstack([line, line[-1] + (line[-1] - line[-4]) / np.hypot(*(line[-1] - line[-4])) * 150])
            onward = lambda line: even(further(further(even(line, 12.0))[::-1])[::-1], 12.0)
            main_rivers = [(past_strip(onward(line), strip) if name == "Fortunselvi" else onward(line), SECOND if name == "Mørkriselvi" else MAIN)
                           for name, line in rivers.values() if name in ("Fortunselvi", "Eidselvi", "Mørkriselvi")]
            streams = [even(line, 12.0) for name, line in rivers.values() if name not in ("Fortunselvi", "Eidselvi", "Mørkriselvi") and len(line) > 2]
            houses = osm.buildings()
        else:
            truth = np.zeros_like(XS)
            bends, wander = common_bends + (wide_noise(30 + number, 1600) - common_bends) * own_share, common_wander + (wide_noise(40 + number, 900) - common_wander) * own_share
            own = land.mountains(seed)
            heights = shared + (own - shared) * own_share
            head = random.uniform(5200, 7600)  # where the fjord ends
            ways, x, side = LEAD_IN + [], 4300 + random.uniform(1300, 2200), random.choice((-1, 1))
            while x < 16300:
                ways.append((x, PERIOD_Z / 2 + side * random.uniform(200, 1450)))
                x += random.uniform(2000, 3300)
                side = -side if random.random() < 0.7 else side
            ways += [(17750, 5050)] + [(x + PERIOD_X, z) for x, z in LEAD_IN]
            line = curve(ways)
            top = random.uniform(55, 90)
            floor = np.interp(line[:, 0], [head, head + 60, head + 520, head + 580, head + 1900, head + 1960, 15800, 17900, 18000],
                              [SEA_FLOOR, 4, 4, -12, -12, 5, top, 4, SEA_FLOOR])
            width = np.interp(line[:, 0], np.linspace(3972, 18600, 9), [FJORD, *random.uniform(150, 340, 7), FJORD])
            out = Valley(line, floor, width, wander)
            for i in range(4):  # side valleys that hang above the main one
                start = random.integers(int(len(line) * (0.24 + i * 0.13)), int(len(line) * (0.34 + i * 0.13)))
                ahead = line[start + 5] - line[start - 5]
                right = np.array([-ahead[1], ahead[0]]) / np.hypot(*ahead)
                right *= -1 if line[start, 1] > PERIOD_Z / 2 else 1  # to where there is room
                turn = random.uniform(-0.5, 0.5)
                right = np.array([right[0] * math.cos(turn) - right[1] * math.sin(turn), right[0] * math.sin(turn) + right[1] * math.cos(turn)])
                reach = random.uniform(2200, 3300)
                bend = np.array([-right[1], right[0]]) * random.uniform(-500, 500)
                side_line = curve([line[start], line[start] + right * reach * 0.5 + bend, line[start] + right * reach])
                far = np.linspace(0, 1, len(side_line))
                side_valley = Valley(side_line, max(floor[start], 0) + random.uniform(120, 330) + 520 * far ** 1.3, 90 - 40 * far, wander)
                heights = heights + (np.minimum(side_valley.cut(heights, wall, bends), heights) - heights) * own_share
                streams.append(side_line[::-1])
            heights = out.cut(heights, wall, bends)
            middle = shore_road(out)
            middle = middle[(middle[:, 0] > 4300) & (middle[:, 0] < PERIOD_X - 900)]
            wander = 0.45 * width[:, None] * np.sin(np.arange(len(line)) / random.uniform(28, 45))[:, None]
            ahead = np.gradient(line, axis=0)
            river = line + np.column_stack([-ahead[:, 1], ahead[:, 0]]) / np.hypot(*ahead.T)[:, None] * wander
            main_rivers = [(even(river, 12.0)[::-1], MAIN)]

        beyond = out.beyond(XS, ZS)[0]
        near_floor = (beyond < -15) & (XS > (15800 if number == 0 else 0))
        uncut = heights
        heights = erode(heights, (1 - truth) * walls_only(np.minimum(beyond, into.beyond(XS, ZS)[0]) if number == 0 else beyond), seed + 10)
        heights = np.where(uncut < 0, uncut, np.maximum(heights, 1.8))
        heights = bare + (heights - bare) * own_share
        road = np.vstack([first, unlooped(even(np.vstack([first[-1:], middle, last[:1]]), 12.0))[1:], last])
        heights = level_road(heights, np.vstack([shared_road[shared_road[:, 0] <= 0], road]))
        if strip is not None:
            a, b = strip
            ahead = (b - a) / np.hypot(*(b - a))
            centre = (a + b) / 2
            along = (XS - centre[0]) * ahead[0] + (ZS - centre[1]) * ahead[1]
            aside = -(XS - centre[0]) * ahead[1] + (ZS - centre[1]) * ahead[0]
            height = float(np.mean(at(heights, *(a + (b - a) * np.linspace(0, 1, 50)[:, None]).T)))
            print("strip height %.1f, ground there before" % height, np.round(at(heights, *(a + (b - a) * np.linspace(0, 1, 7)[:, None]).T), 1))
            # Level where the jet rolls and the trucks stand, sloping back to the old ground.
            gap = np.hypot(np.maximum(np.abs(along) - STRIP[0] / 2 - 30, 0), np.maximum(np.abs(aside) - 55, 0))
            share = smooth(0, 130, gap)
            heights = (height - 0.15) * (1 - share) + heights * share
            around = (np.abs(along) < STRIP[0] / 2 + 60) & (np.abs(aside) < 60)
            cover[around] = np.where(cover[around] == real.TREES, real.GRASS, cover[around])
            np.array([centre[0], height, centre[1], math.degrees(math.atan2(ahead[0], -ahead[1]))], "<f4").tofile(folder / "strip.raw")

        unriven = heights
        free = room(road, strip)
        # Real rivers only where the land is real, and none into the shared stretch.
        allowed = (truth > 0.95) if number == 0 else own_share > 0.3
        found = []
        for line, half in main_rivers:
            for piece, into in courses(make_way(line, free, half), heights, allowed, half):
                found.append(flow(piece, into, heights, road, free, half))
        if number == 0:
            # The real river ends where the made-up pass begins. Another one goes down from there to the fjord.
            beyond_pass = out.line[(out.line[:, 0] > 16500) & (out.line[:, 0] < 18400)]
            # Aside at the end, to meet the shore head-on instead of running along it.
            beyond_pass = beyond_pass - np.outer(150 * smooth(3900, 4700, beyond_pass[:, 1]), (1, 0))
            for piece, into in courses(make_way(beyond_pass, free, MAIN), heights, own_share > 0.3, MAIN):
                found.append(flow(piece, into, heights, road, free, MAIN))
        middles, widths = np.vstack([points[:, (0, 2)] for points, _ in found]), np.concatenate([wide for _, wide in found])
        for line in streams:
            away, near = cKDTree(middles).query(line)
            inside = np.flatnonzero(away < widths[near] - 4)
            if len(inside):
                line = line[:inside[0] + 1]
            elif 12 < away[-1] < 350 and at(heights, *line[-1:].T)[0] > 0.5:
                line = even(np.vstack([line, middles[near[-1]]]), 12.0)  # on to the main river
                line = line[:np.argmax(cKDTree(middles).query(line)[0] < widths[near[-1]] - 4) + 1]
            if len(line) < 35:  # arms of the real river, cut off by the wider one
                continue
            for piece, into in courses(line, heights, allowed, STREAM):
                found.append(flow(piece, into, heights, road, np.full(XS.shape, 1e3), STREAM))
        heights, river_shore = carve(heights, found, smooth(0, 0.3, own_share) * smooth(-4, 14, free))

        # The same to the last bit in every row: nothing but rounding should be left to copy over.
        same = own_share == 0
        print("row", number + 1, "differs from the shared land by up to %.2f m before copying" % np.abs(heights - common)[same].max())
        heights = np.where(same, common, heights)
        heights = np.round(heights * 16) / 16
        down, right = np.gradient(ndimage.gaussian_filter(heights, 1.0, mode="wrap"), SPACING)
        grown = wild_cover(heights, np.hypot(down, right), noise(20, 700, 1.3) * (1 - own_share) + noise(50 + number, 700, 1.3) * own_share, near_floor & (heights > 2.5))
        if number == 0:
            # Where the fjord or the lake was filled in, and where rivers would run up made-up walls, there is no water.
            was_water = ndimage.binary_dilation(sea | lake, iterations=2) & (cover == real.WATER)
            grown = np.where((truth > 0.5) & ~was_water, cover, grown)
            grown = np.where((truth < 0.95) & (grown == real.WATER), real.GRASS, grown)
            grown = np.where((np.hypot(down, right) > 0.25) & (grown == real.WATER), real.TREES, grown) # cliffs in shadow, taken for water
            # What satellites saw of the rivers and puddles in the valley: the rivers have water of their own now, elsewhere.
            grown = np.where((heights < 170) & (grown == real.WATER) & (heights > 0), real.GRASS, grown)
        lake_mask = (grown == real.WATER) & (heights > 0)
        ground, woods = paint(heights, grown, road, river_shore, lake_mask)
        if number == 0:
            houses = houses[(houses[:, 0] > 4900) & (houses[:, 0] < 15900) & (houses[:, 1] > 1000) & (houses[:, 1] < PERIOD_Z - 1000)]
            dx, dz = houses[:, 0] - centre[0], houses[:, 1] - centre[1]
            houses = houses[~((np.abs(dx * ahead[0] + dz * ahead[1]) < STRIP[0] / 2 + 150) & (np.abs(-dx * ahead[1] + dz * ahead[0]) < 62))]
            houses = houses[(at(heights, houses[:, 0], houses[:, 1]) > 1) & (cKDTree(road).query(houses[:, :2])[0] > 9)]
        else:
            houses = farms(random, unriven, road, out)
        houses = houses[at(river_shore, houses[:, 0], houses[:, 1]) > np.maximum(houses[:, 3], houses[:, 4]) / 2]
        if number > 0:
            for field, first_field in ((ground, saved_ground), (woods, saved_woods)):
                field[same] = first_field[same]
        else:
            saved_ground, saved_woods = ground, woods
        heights.astype("<f4").tofile(folder / f"heights_{number + 1}.raw")
        ground.tofile(folder / f"ground_{number + 1}.raw")
        woods.tofile(folder / f"woods_{number + 1}.raw")
        houses.astype("<f4").tofile(folder / f"buildings_{number + 1}.raw")
        road.astype("<f4").tofile(folder / f"road_{number + 1}.raw")
        # A last point without width between two rivers.
        np.vstack([np.vstack([points, points[-1:] * (1, 1, 1, 0)]) for points, _ in found]).astype("<f4").tofile(folder / f"rivers_{number + 1}.raw")
        print("   rivers", [(len(points) * 12, round(float(wide.max()))) for points, wide in found])
        steps = np.hypot(*np.diff(road, axis=0).T)
        print("   highest %.0f, woods %.2f, water %.3f, buildings %d, road %.1f km, longest step %.0f m" % (heights.max(), (woods > 127).mean(),
              (heights < 0).mean(), len(houses), steps.sum() / 1000, steps.max()), "road lowest %.1f" % at(heights, *road.T).min())


if __name__ == "__main__":
    downloads = Path(sys.argv[1])
    downloads.mkdir(parents=True, exist_ok=True)
    {"ground": fetch_ground, "cover": fetch_cover, "osm": fetch_osm, "prepare": prepare}[sys.argv[2]](downloads)
