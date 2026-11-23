#!/usr/bin/env python3
"""Données d'altitude pour RustTrip, à partir du modèle Copernicus GLO-30 (30 m).

  dem.py fetch    <cells.txt> <dossier>          télécharge les tuiles 1°×1° (→ .raw pour rusttrip-tool)
  dem.py relief   <dossier> <sortie.pmtiles>     tuiles « terrarium » pour l'ombrage du relief (MapLibre raster-dem)
  dem.py contours <dossier> <sortie.pmtiles>     courbes de niveau en tuiles vectorielles

Format .raw (lu par rusttrip-tool) : "RTDM", u32 largeur, u32 hauteur, f64 ouest, f64 nord,
f64 pas_lon, f64 pas_lat (centres des pixels), puis i16 little-endian ligne par ligne du nord au sud.
Valeur -32768 = pas de donnée (mer).

Données : Copernicus DEM GLO-30 © DLR e.V. 2010-2014 et © Airbus Defence and Space GmbH 2014-2018,
fourni dans le cadre du programme Copernicus.
"""
import io
import math
import os
import struct
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import numpy as np

NODATA = -32768
URL = "https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_{c}_00_{l}_00_DEM/Copernicus_DSM_COG_10_{c}_00_{l}_00_DEM.tif"


def cell_parts(cell):
    """« N09W084 » → (« N09 », « W084 », lat_sud=9, lon_ouest=-84)."""
    lat = int(cell[1:3]) * (1 if cell[0] == "N" else -1)
    lon = int(cell[4:7]) * (1 if cell[3] == "E" else -1)
    return cell[:3], cell[3:], lat, lon


# ---------- Téléchargement ----------

def fetch_one(cell, folder):
    import rasterio

    out = os.path.join(folder, cell + ".raw")
    if os.path.exists(out):
        return cell, "déjà là"
    c, l, _, _ = cell_parts(cell)
    url = URL.format(c=c, l=l)
    try:
        data = urllib.request.urlopen(url, timeout=120).read()
    except urllib.error.HTTPError as e:
        if e.code in (403, 404):
            return cell, "pas de tuile (mer)"
        raise
    with rasterio.MemoryFile(data) as mem, mem.open() as ds:
        a = ds.read(1)
        t = ds.transform
        # Mer et lacs : Copernicus met 0 (ou rien) ; on garde 0, la mer est hors tuile.
        a = np.where(np.isfinite(a), np.round(a), NODATA).clip(-500, 9000).astype("<i2")
        west, north = t.c + t.a / 2, t.f + t.e / 2
        with open(out + ".tmp", "wb") as f:
            f.write(b"RTDM" + struct.pack("<II4d", ds.width, ds.height, west, north, t.a, -t.e))
            f.write(a.tobytes())
    os.replace(out + ".tmp", out)
    return cell, f"{len(data) / 1e6:.0f} Mo"


def fetch(cells_file, folder):
    os.makedirs(folder, exist_ok=True)
    cells = [l.strip() for l in open(cells_file) if l.strip()]
    with ThreadPoolExecutor(6) as ex:
        for cell, status in ex.map(lambda c: fetch_one(c, folder), cells):
            print(f"{cell} : {status}", file=sys.stderr)


# ---------- Lecture ----------

class Dem:
    """Mosaïque des tuiles .raw d'un dossier, échantillonnée à la demande."""

    def __init__(self, folder):
        self.cells = {}
        for name in os.listdir(folder):
            if not name.endswith(".raw"):
                continue
            with open(os.path.join(folder, name), "rb") as f:
                head = f.read(4 + 8 + 32)
            w, h, west, north, dx, dy = struct.unpack_from("<II4d", head, 4)
            arr = np.memmap(os.path.join(folder, name), dtype="<i2", mode="r", offset=44, shape=(h, w))
            _, _, lat, lon = cell_parts(name[:-4])
            self.cells[(lat, lon)] = (arr, west, north, dx, dy)
        if not self.cells:
            sys.exit(f"Aucune tuile d'altitude dans {folder}")

    def bounds(self):
        lats = [k[0] for k in self.cells]
        lons = [k[1] for k in self.cells]
        return min(lons), min(lats), max(lons) + 1, max(lats) + 1

    def has_cell(self, lat, lon):
        return (math.floor(lat), math.floor(lon)) in self.cells

    def sample(self, lat, lon):
        """Altitude bilinéaire (tableaux numpy). NaN hors données."""
        out = np.full(lat.shape, np.nan, dtype=np.float32)
        clat, clon = np.floor(lat).astype(int), np.floor(lon).astype(int)
        for key in set(zip(clat.ravel().tolist(), clon.ravel().tolist())):
            cell = self.cells.get(key)
            if cell is None:
                continue
            arr, west, north, dx, dy = cell
            m = (clat == key[0]) & (clon == key[1])
            x = (lon[m] - west) / dx
            y = (north - lat[m]) / dy
            h, w = arr.shape
            x0 = np.clip(np.floor(x).astype(int), 0, w - 2)
            y0 = np.clip(np.floor(y).astype(int), 0, h - 2)
            fx = np.clip(x - x0, 0, 1)
            fy = np.clip(y - y0, 0, 1)
            a = arr[y0, x0].astype(np.float32)
            b = arr[y0, x0 + 1].astype(np.float32)
            c = arr[y0 + 1, x0].astype(np.float32)
            d = arr[y0 + 1, x0 + 1].astype(np.float32)
            v = a * (1 - fx) * (1 - fy) + b * fx * (1 - fy) + c * (1 - fx) * fy + d * fx * fy
            bad = (a == NODATA) | (b == NODATA) | (c == NODATA) | (d == NODATA)
            v[bad] = np.nan
            out[m] = v
        return out


# ---------- Tuiles ----------

def tile_range(z, west, south, east, north):
    n = 2 ** z
    x0 = int((west + 180) / 360 * n)
    x1 = int((east + 180) / 360 * n - 1e-9)
    def ty(lat):
        r = math.radians(lat)
        return int((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n)
    return range(x0, x1 + 1), range(ty(north), ty(south) + 1)


def pixel_grid(z, x, y, size, buffer=0):
    """Latitudes / longitudes des centres de pixels d'une tuile (avec marge)."""
    n = 2 ** z
    idx = (np.arange(-buffer, size + buffer) + 0.5) / size
    lon = (x + idx) / n * 360 - 180
    merc = math.pi * (1 - 2 * (y + idx) / n)
    lat = np.degrees(np.arctan(np.sinh(merc)))
    return np.meshgrid(lat, lon, indexing="ij")


def tile_bbox(z, x, y):
    n = 2 ** z
    def lat(t):
        return math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * t / n))))
    return x / n * 360 - 180, lat(y + 1), (x + 1) / n * 360 - 180, lat(y)


def tile_touches_data(dem, z, x, y):
    w, s, e, n = tile_bbox(z, x, y)
    for la in range(math.floor(s), math.floor(n) + 1):
        for lo in range(math.floor(w), math.floor(e) + 1):
            if (la, lo) in dem.cells:
                return True
    return False


def write_pmtiles(path, tiles, tile_type, minzoom, maxzoom, bounds, meta):
    from pmtiles.tile import Compression, TileType, zxy_to_tileid
    from pmtiles.writer import Writer

    tiles = sorted(tiles, key=lambda t: zxy_to_tileid(*t[0]))
    with open(path, "wb") as f:
        w = Writer(f)
        for (z, x, y), data in tiles:
            w.write_tile(zxy_to_tileid(z, x, y), data)
        west, south, east, north = bounds
        w.finalize(
            {
                "tile_type": tile_type,
                "tile_compression": Compression.GZIP if tile_type == TileType.MVT else Compression.NONE,
                "min_zoom": minzoom,
                "max_zoom": maxzoom,
                "min_lon_e7": int(west * 1e7),
                "min_lat_e7": int(south * 1e7),
                "max_lon_e7": int(east * 1e7),
                "max_lat_e7": int(north * 1e7),
                "center_zoom": minzoom,
                "center_lon_e7": int((west + east) / 2 * 1e7),
                "center_lat_e7": int((south + north) / 2 * 1e7),
            },
            meta,
        )


# ---------- Relief (terrarium) ----------

def relief_tile(dem, z, x, y, size=256):
    from PIL import Image

    lat, lon = pixel_grid(z, x, y, size)
    h = dem.sample(lat, lon)
    if np.all(np.isnan(h)):
        return None
    h = np.nan_to_num(h, nan=0.0)
    # Altitude au mètre près (bleu = 0) : bien plus compressible, largement assez pour l'ombrage.
    v = np.round(h) + 32768
    r = (v // 256).astype(np.uint8)
    g = (v % 256).astype(np.uint8)
    b = np.zeros_like(r)
    img = Image.fromarray(np.dstack([r, g, b]), "RGB")
    buf = io.BytesIO()
    img.save(buf, "WEBP", lossless=True, method=6)
    return buf.getvalue()


def relief(folder, out, minzoom=6, maxzoom=12):
    from pmtiles.tile import TileType

    dem = Dem(folder)
    bounds = dem.bounds()
    jobs = []
    for z in range(minzoom, maxzoom + 1):
        xs, ys = tile_range(z, *bounds)
        jobs += [(z, x, y) for x in xs for y in ys if tile_touches_data(dem, z, x, y)]
    tiles = []
    with ThreadPoolExecutor(os.cpu_count() or 2) as ex:
        for (z, x, y), data in zip(jobs, ex.map(lambda t: relief_tile(dem, *t), jobs)):
            if data:
                tiles.append(((z, x, y), data))
    write_pmtiles(out, tiles, TileType.WEBP, minzoom, maxzoom, bounds,
                  {"name": "RustTrip relief", "encoding": "terrarium",
                   "attribution": "Copernicus DEM GLO-30 © DLR, Airbus"})
    size = sum(len(d) for _, d in tiles)
    print(f"Relief : {len(tiles)} tuiles, {size / 1e6:.1f} Mo", file=sys.stderr)


# ---------- Courbes de niveau ----------

# Zoom de la tuile → équidistance (m). Les courbes maîtresses (tous les 100 m / 500 m)
# sont marquées pour un trait plus épais et les étiquettes.
CONTOUR_STEPS = {9: 200, 10: 100, 11: 50, 12: 20}
EXTENT = 4096


def contour_tile(dem, z, x, y, size=256, buffer=8):
    import contourpy
    import mapbox_vector_tile
    from scipy.ndimage import gaussian_filter
    from shapely.geometry import LineString, MultiLineString

    lat, lon = pixel_grid(z, x, y, size, buffer)
    h = dem.sample(lat, lon)
    if np.all(np.isnan(h)):
        return None
    land = ~np.isnan(h)
    h = np.nan_to_num(h, nan=-10.0)
    # Lissage : atténue le bruit de la canopée (le modèle Copernicus est une surface, arbres compris).
    h = gaussian_filter(h, sigma=1.5 if z >= 12 else 1.0)
    step = CONTOUR_STEPS[z]
    lo = math.ceil(max(np.nanmin(h), 1) / step) * step
    hi = math.floor(np.nanmax(h) / step) * step
    if hi < lo:
        return None
    gen = contourpy.contour_generator(z=h, line_type=contourpy.LineType.Separate)
    scale = EXTENT / size
    features = []
    for level in range(int(lo), int(hi) + 1, step):
        lines = []
        for seg in gen.lines(level):
            if len(seg) < 3:
                continue
            # Indices de pixels (colonne, ligne) → coordonnées de tuile (origine en haut à gauche).
            pts = (seg - buffer + 0.5) * scale
            ls = LineString(pts).simplify(scale * 0.5)
            if ls.length >= scale * 4:
                lines.append(ls)
        if not lines:
            continue
        idx = 2 if level % 500 == 0 else 1 if level % 100 == 0 else 0
        geom = lines[0] if len(lines) == 1 else MultiLineString(lines)
        features.append({"geometry": geom.wkt, "properties": {"ele": level, "idx": idx}})
    if not features:
        return None
    import gzip
    data = mapbox_vector_tile.encode(
        [{"name": "contours", "features": features}],
        default_options={"extents": EXTENT, "y_coord_down": True, "quantize_bounds": None},
    )
    return gzip.compress(data)


def contours(folder, out, minzoom=9, maxzoom=12):
    from pmtiles.tile import TileType

    dem = Dem(folder)
    bounds = dem.bounds()
    jobs = []
    for z in range(minzoom, maxzoom + 1):
        xs, ys = tile_range(z, *bounds)
        jobs += [(z, x, y) for x in xs for y in ys if tile_touches_data(dem, z, x, y)]
    tiles = []
    with ThreadPoolExecutor(os.cpu_count() or 2) as ex:
        for (z, x, y), data in zip(jobs, ex.map(lambda t: contour_tile(dem, *t), jobs)):
            if data:
                tiles.append(((z, x, y), data))
    write_pmtiles(out, tiles, TileType.MVT, minzoom, maxzoom, bounds,
                  {"name": "RustTrip courbes de niveau",
                   "vector_layers": [{"id": "contours", "fields": {"ele": "Number", "idx": "Number"},
                                      "minzoom": minzoom, "maxzoom": maxzoom}],
                   "attribution": "Copernicus DEM GLO-30 © DLR, Airbus"})
    size = sum(len(d) for _, d in tiles)
    print(f"Courbes : {len(tiles)} tuiles, {size / 1e6:.1f} Mo", file=sys.stderr)


if __name__ == "__main__":
    cmd, *args = sys.argv[1:] or [""]
    {"fetch": fetch, "relief": relief, "contours": contours}.get(cmd, lambda *a: sys.exit(__doc__))(*args)
