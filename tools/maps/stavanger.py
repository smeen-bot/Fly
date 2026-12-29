"""Fetches and prepares the real land around Stavanger for tools/maps/build.gd.

Needs: pip install numpy scipy rasterio
Run each fetch once, in any order or side by side, then prepare:
    python tools/maps/stavanger.py FOLDER ground|cover|buildings|roads
    python tools/maps/stavanger.py FOLDER prepare
FOLDER keeps the downloads. Sources and licences: assets/maps/CREDITS.md.
"""
import json
import math
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.features import rasterize
from rasterio.transform import from_origin
from rasterio.warp import reproject, transform
from scipy import ndimage

# Middle of the game's map in UTM zone 32 (EPSG:25832). Puts the middle of runway 10/28 at x -15500, z 4000.
EAST, NORTH = 320981.0, 6535450.5
CRS = "EPSG:25832"
# The same numbers as in src/world/terrain.gd: SPACING, FINE_WIDTH and HALF_SIZE.
SPACING = 128.0 / 9
WIDTH = 321 * 9
HALF = 320 * 128.0 / 2
WEST = EAST - HALF - 4.5 * SPACING  # outer edges of the outermost points
TOP = NORTH + HALF + 4.5 * SPACING
SIZE = WIDTH * SPACING
SEA_FLOOR = -60.0
# The last metres before the edge of the map sink into the sea, as nothing is drawn beyond.
EDGE = 1500.0
TILES = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png"
ZOOM = 14  # 5 m to a pixel here
WORLDCOVER = "/vsicurl/https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_%s_Map.tif"
OVERPASS = "https://overpass-api.de/api/interpreter"

# ESA WorldCover classes
TREES, SHRUBS, GRASS, CROPS, BUILT, BARE, SNOW, WATER, WETLAND, MOSS = 10, 20, 30, 40, 50, 60, 70, 80, 90, 100
# The ground in a winter without snow, sRGB. The targeting pod takes red well above blue for fire, so none is a strong brown.
COLOURS = {TREES: (66, 66, 48), SHRUBS: (97, 88, 66), GRASS: (104, 108, 68), CROPS: (106, 112, 66), BUILT: (104, 105, 98),
           BARE: (118, 117, 112), SNOW: (118, 117, 112), WATER: (30, 42, 50), WETLAND: (100, 92, 66), MOSS: (100, 96, 74)}
HEATH = (99, 90, 68)  # open ground above the fields
ROCK = (134, 134, 132)
ROAD = (84, 84, 84)


def fetch(url, data=None):
    for wait in (5, 20, 60, None):
        try:
            request = urllib.request.Request(url, data, {"User-Agent": "map-build-script"})
            with urllib.request.urlopen(request, timeout=300) as answer:
                return answer.read()
        except OSError:
            if wait is None:
                raise
            time.sleep(wait)


def tile_of(lon, lat):
    scale = 2 ** ZOOM
    return int((lon + 180) / 360 * scale), int((1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * scale)


def fetch_ground(folder):
    """Kartverket's 10 m terrain model, as the picture tiles of Tilezen: height = red * 256 + green + blue / 256 - 32768."""
    west, south, east, north = rasterio.warp.transform_bounds(CRS, "EPSG:4326", WEST, TOP - SIZE, WEST + SIZE, TOP)
    (left, top), (right, bottom) = tile_of(west, north), tile_of(east, south)
    mosaic = np.zeros(((bottom - top + 1) * 256, (right - left + 1) * 256), np.float32)

    def tile(place):
        x, y = place
        with rasterio.MemoryFile(fetch(TILES % (ZOOM, x, y))) as file, file.open() as picture:
            red, green, blue = picture.read((1, 2, 3)).astype(np.float32)
        row, column = (y - top) * 256, (x - left) * 256
        mosaic[row:row + 256, column:column + 256] = red * 256 + green + blue / 256 - 32768

    with ThreadPoolExecutor(16) as pool:
        list(pool.map(tile, [(x, y) for x in range(left, right + 1) for y in range(top, bottom + 1)]))
    world = 2 * math.pi * 6378137
    step = world / 2 ** ZOOM / 256
    heights = np.zeros((WIDTH, WIDTH), np.float32)
    reproject(mosaic, heights, src_transform=from_origin(left * 256 * step - world / 2, world / 2 - top * 256 * step, step, step),
              src_crs="EPSG:3857", dst_transform=from_origin(WEST, TOP, SPACING, SPACING), dst_crs=CRS, resampling=Resampling.average)
    np.save(folder / "ground.npy", heights)


def fetch_cover(folder):
    cover = np.zeros((WIDTH, WIDTH), np.uint8)
    for tile in ("N57E003", "N57E006"):
        with rasterio.open(WORLDCOVER % tile) as source:
            box = rasterio.warp.transform_bounds(CRS, source.crs, WEST, TOP - SIZE, WEST + SIZE, TOP)
            window = source.window(*box).round_offsets().round_lengths()
            window = window.intersection(rasterio.windows.Window(0, 0, source.width, source.height))
            part = np.zeros_like(cover)
            reproject(source.read(1, window=window), part, src_transform=source.window_transform(window), src_crs=source.crs,
                      dst_transform=from_origin(WEST, TOP, SPACING, SPACING), dst_crs=CRS, resampling=Resampling.mode)
            cover = np.where(part > 0, part, cover)
    np.save(folder / "cover.npy", cover)


def fetch_buildings(folder):
    parts = 4

    def tile(place):
        path = folder / f"buildings_{place[0]}_{place[1]}.json"
        if path.exists():
            return
        step = SIZE / parts
        xs = [WEST + (place[0] + i) * step for i in (0, 1, 0, 1)]
        ys = [TOP - (place[1] + i) * step for i in (0, 0, 1, 1)]
        lon, lat = transform(CRS, "EPSG:4326", xs, ys)
        query = f'[out:json][timeout:250];way["building"]({min(lat)},{min(lon)},{max(lat)},{max(lon)});out tags geom;'
        path.write_bytes(fetch(OVERPASS, urllib.parse.urlencode({"data": query}).encode()))
        print(path.name, path.stat().st_size, flush=True)

    with ThreadPoolExecutor(2) as pool:  # Overpass allows two at a time
        list(pool.map(tile, [(x, y) for x in range(parts) for y in range(parts)]))


def fetch_roads(folder):
    west, south, east, north = rasterio.warp.transform_bounds(CRS, "EPSG:4326", WEST, TOP - SIZE, WEST + SIZE, TOP)
    query = (f'[out:json][timeout:60];way["highway"~"^(motorway|trunk|primary|secondary|tertiary)$"][!"tunnel"]'
             f'({south},{west},{north},{east});out tags geom;')
    (folder / "roads.json").write_bytes(fetch(OVERPASS, urllib.parse.urlencode({"data": query}).encode()))


def road_map(folder):
    """True where a main road crosses one of the map's points."""
    lines = []
    for way in json.loads((folder / "roads.json").read_text("utf-8"))["elements"]:
        easts, norths = transform("EPSG:4326", CRS, [p["lon"] for p in way["geometry"]], [p["lat"] for p in way["geometry"]])
        lines.append({"type": "LineString", "coordinates": list(zip(easts, norths))})
    return rasterize(lines, (WIDTH, WIDTH), transform=from_origin(WEST, TOP, SPACING, SPACING)).astype(bool)


def smallest_box(points):
    """Middle, half-axes along the longest side first, of the smallest box around a footprint."""
    best = None
    for i in range(len(points) - 1):
        along = points[i + 1] - points[i]
        length = np.hypot(*along)
        if length < 0.5:
            continue
        along = along / length
        across = np.array([-along[1], along[0]])
        a, b = points @ along, points @ across
        area = np.ptp(a) * np.ptp(b)
        if best is None or area < best[0]:
            best = (area, along * (a.min() + a.max()) / 2 + across * (b.min() + b.max()) / 2, along, np.ptp(a), np.ptp(b))
    if best is None:
        return None
    _, middle, along, length, width = best
    if width > length:
        along, length, width = np.array([-along[1], along[0]]), width, length
    return middle, along, length, width


def height_of(tags, area):
    """An estimate, from the number of floors where someone has mapped it."""
    try:
        return float(tags["building:levels"].split(";")[0]) * 3.0 + 2.0
    except (KeyError, ValueError):
        pass
    kind = tags["building"]
    if kind in ("garage", "garages", "shed", "boathouse", "carport", "greenhouse", "service", "roof", "hut"):
        return 3.5
    if kind == "apartments":
        return 13.0
    if kind in ("church", "cathedral"):
        return 16.0
    if kind == "cabin":
        return 4.5
    return 7.0 if area < 350 else 8.0 if area < 1500 else 10.0


def buildings(folder):
    """x, z, turn (radians about y), length, width and height of every building of 35 square metres or more."""
    ways = {}
    for path in folder.glob("buildings_*.json"):
        for way in json.loads(path.read_text("utf-8"))["elements"]:
            ways[way["id"]] = way
    found = []
    for way in ways.values():
        shape = way["geometry"]
        easts, norths = transform("EPSG:4326", CRS, [p["lon"] for p in shape], [p["lat"] for p in shape])
        box = smallest_box(np.column_stack([easts, norths]))
        if box is None:
            continue
        middle, along, length, width = box
        x, z = middle[0] - EAST, NORTH - middle[1]
        if length * width < 35.0 or way["tags"].get("location") == "underground" or max(abs(x), abs(z)) > HALF - EDGE:
            continue
        found.append((x, z, math.atan2(along[1], along[0]), length, width, min(height_of(way["tags"], length * width), 80.0)))
    return np.array(found, np.float32)


def prepare(folder):
    heights = np.load(folder / "ground.npy")
    cover = np.load(folder / "cover.npy")
    houses = buildings(folder)

    # The sea is the water at height 0 that is wide. It gets deeper away from the shore, and steeply so under high ground,
    # or the shoreline there would zigzag from afar, where the ground is drawn with fewer points.
    low = heights < 0.4
    bodies, count = ndimage.label(low)
    sizes = ndimage.sum_labels(low, bodies, np.arange(count + 1))
    sea = low & (sizes[bodies] > 400)
    away = ndimage.distance_transform_edt(sea) * SPACING
    land = np.maximum(heights, 0.8)
    cliff = np.clip((ndimage.maximum_filter(land, 11) - 20.0) / 60.0, 0.0, 1.0)
    cliff = ndimage.gaussian_filter(cliff, 2.0)
    heights = np.where(sea, np.maximum(-(0.12 + 2.5 * cliff) * away, SEA_FLOOR), land)
    line = (np.arange(WIDTH) - 4) * SPACING - HALF
    inside = HALF - np.maximum(np.abs(line)[None, :], np.abs(line)[:, None])
    fade = np.clip(inside / EDGE, 0.0, 1.0)
    fade = fade * fade * (3.0 - 2.0 * fade)
    heights = SEA_FLOOR + (heights - SEA_FLOOR) * fade

    down, right = np.gradient(ndimage.gaussian_filter(heights, 1.0), SPACING)
    steep = np.hypot(down, right)
    ground = np.zeros((WIDTH, WIDTH, 3))
    for kind, colour in COLOURS.items():
        ground[cover == kind] = colour
    ground[cover == 0] = HEATH
    high = np.clip((heights - 60.0) / 90.0, 0.0, 1.0)[..., None]
    open_ground = np.isin(cover, (GRASS, CROPS))[..., None]
    ground = np.where(open_ground, ground * (1 - high) + np.array(HEATH) * high, ground)
    # Knolls that stand out are scraped bare, more of them higher up.
    knoll = np.clip((heights - ndimage.gaussian_filter(heights, 8.0)) / 14.0, 0.0, 1.0) * np.clip((heights - 150.0) / 350.0, 0.15, 1.0)
    bare = np.maximum(np.clip((steep - 0.55) / 0.4, 0.0, 1.0), knoll)[..., None] * (cover != WATER)[..., None]
    ground = ground * (1 - bare) + np.array(ROCK) * bare
    shore = (~sea & (ndimage.distance_transform_edt(~sea) < 1.5))[..., None]
    beach = np.array((112, 109, 98)) * (1 - cliff[..., None]) + np.array(ROCK) * 0.85 * cliff[..., None]
    ground = np.where(shore | sea[..., None], beach, ground)
    ground = ndimage.gaussian_filter(ground, (0.6, 0.6, 0))
    roads = road_map(folder) & ~sea  # drawn as wide as a point, 14 m, so wider than they are
    ground[roads] = ground[roads] * 0.25 + np.array(ROAD) * 0.75
    lake = ndimage.gaussian_filter(((cover == WATER) & ~sea & ~shore[..., 0]).astype(np.float32), 0.6)
    ground = np.dstack([ground, 128 - 90 * lake])  # lakes shine
    woods = ndimage.gaussian_filter(((cover == TREES) & ~sea & ~roads).astype(np.float32), 0.6)

    # Sixteenths of a metre compress to a third of the size.
    (np.round(heights * 16) / 16).astype("<f4").tofile(folder / "heights.raw")
    np.clip(ground, 0, 255).astype(np.uint8).tofile(folder / "ground.raw")
    (np.clip(woods, 0, 1) * 255).astype(np.uint8).tofile(folder / "woods.raw")
    houses.astype("<f4").tofile(folder / "buildings.raw")
    print("highest", heights.max(), "sea", sea.mean(), "woods", woods.mean(), "buildings", len(houses), "tallest", np.sort(houses[:, 5])[-5:])


if __name__ == "__main__":
    downloads = Path(sys.argv[1])
    downloads.mkdir(parents=True, exist_ok=True)
    {"ground": fetch_ground, "cover": fetch_cover, "buildings": fetch_buildings, "roads": fetch_roads, "prepare": prepare}[sys.argv[2]](downloads)
