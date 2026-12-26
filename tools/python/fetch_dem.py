#!/usr/bin/env python3
"""Acquire real elevation DEM data for Darjeeling Town from AWS Open Data Terrain Tiles.

Uses Mapzen/Tilezen Terrarium RGB encoding:
    elevation_m = (R * 256 + G + B / 256) - 32768

Mosaics covering tiles and reprojects to EPSG:32645 (UTM Zone 45N) GeoTIFF.
"""
from __future__ import annotations

import datetime as dt
import io
import json
import math
import sys
from pathlib import Path

import numpy as np
import rasterio
import requests
from PIL import Image
from pyproj import Transformer
from rasterio.transform import from_bounds
from rasterio.warp import Resampling, calculate_default_transform, reproject

ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = ROOT / "data" / "configuration" / "darjeeling_config.json"
RAW_DIR = ROOT / "data" / "raw"
TILE_DIR = RAW_DIR / "tiles"

TILE_URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
HEADERS = {"User-Agent": "DARJEELING-3D-GIS-Pipeline/1.0"}


def deg2num(lat_deg: float, lon_deg: float, zoom: int) -> tuple[int, int]:
    lat_rad = math.radians(lat_deg)
    n = 1 << zoom
    xtile = int((lon_deg + 180.0) / 360.0 * n)
    ytile = int((1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n)
    return xtile, ytile


def num2deg(xtile: int, ytile: int, zoom: int) -> tuple[float, float]:
    n = 1 << zoom
    lon_deg = xtile / n * 360.0 - 180.0
    lat_rad = math.atan(math.sinh(math.pi * (1 - 2 * ytile / n)))
    lat_deg = math.degrees(lat_rad)
    return lat_deg, lon_deg


def decode_terrarium(img: Image.Image) -> np.ndarray:
    arr = np.asarray(img.convert("RGB"), dtype=np.float32)
    return (arr[:, :, 0] * 256.0 + arr[:, :, 1] + arr[:, :, 2] / 256.0) - 32768.0


def fetch_dem(force: bool = False) -> Path:
    cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    b = cfg["boundary"]
    zoom = int(cfg["world"].get("dem_zoom", 14))
    out_32645 = RAW_DIR / "darjeeling_dem_32645.tif"

    if out_32645.exists() and not force:
        print(f"[DEM] Already exists: {out_32645}")
        return out_32645

    # Small padding around boundary so edge chunks & interpolation have valid DEM values
    pad = 0.008
    south, north = b["south"] - pad, b["north"] + pad
    west, east = b["west"] - pad, b["east"] + pad

    x0, y0 = deg2num(north, west, zoom)
    x1, y1 = deg2num(south, east, zoom)
    nx = x1 - x0 + 1
    ny = y1 - y0 + 1
    print(f"[DEM] Fetching zoom {zoom} Terrarium tiles: x=[{x0}..{x1}], y=[{y0}..{y1}] ({nx * ny} tiles)")

    TILE_DIR.mkdir(parents=True, exist_ok=True)
    mosaic = np.zeros((ny * 256, nx * 256), dtype=np.float32)

    for j, ty in enumerate(range(y0, y1 + 1)):
        for i, tx in enumerate(range(x0, x1 + 1)):
            tile_file = TILE_DIR / f"{zoom}_{tx}_{ty}.png"
            if tile_file.exists() and not force:
                img = Image.open(tile_file)
            else:
                url = TILE_URL.format(z=zoom, x=tx, y=ty)
                resp = requests.get(url, headers=HEADERS, timeout=30)
                resp.raise_for_status()
                tile_file.write_bytes(resp.content)
                img = Image.open(io.BytesIO(resp.content))
            tile_data = decode_terrarium(img)
            bad = (tile_data < 100.0) | (~np.isfinite(tile_data))
            if np.any(bad):
                good = tile_data[~bad]
                fill_val = float(np.median(good)) if good.size > 0 else 1800.0
                tile_data[bad] = fill_val
            mosaic[j * 256 : (j + 1) * 256, i * 256 : (i + 1) * 256] = tile_data

    top_lat, left_lon = num2deg(x0, y0, zoom)
    bot_lat, right_lon = num2deg(x1 + 1, y1 + 1, zoom)

    # First write EPSG:3857 or approximate EPSG:4326 GeoTIFF (Terrarium tiles are Web Mercator!)
    tf_3857 = Transformer.from_crs("EPSG:4326", "EPSG:3857", always_xy=True)
    min_x, max_y = tf_3857.transform(left_lon, top_lat)
    max_x, min_y = tf_3857.transform(right_lon, bot_lat)

    src_transform = from_bounds(min_x, min_y, max_x, max_y, mosaic.shape[1], mosaic.shape[0])
    tmp_3857 = RAW_DIR / "darjeeling_dem_3857.tif"
    with rasterio.open(
        tmp_3857,
        "w",
        driver="GTiff",
        height=mosaic.shape[0],
        width=mosaic.shape[1],
        count=1,
        dtype=np.float32,
        crs="EPSG:3857",
        transform=src_transform,
    ) as dst:
        dst.write(mosaic, 1)

    # Reproject cleanly to EPSG:32645 (UTM Zone 45N) with bilinear resampling at 10 m resolution
    dst_crs = cfg["metric_crs"]
    with rasterio.open(tmp_3857) as src:
        transform, width, height = calculate_default_transform(
            src.crs, dst_crs, src.width, src.height, *src.bounds, resolution=(10.0, 10.0)
        )
        kwargs = src.meta.copy()
        kwargs.update({"crs": dst_crs, "transform": transform, "width": width, "height": height, "nodata": -9999.0})
        with rasterio.open(out_32645, "w", **kwargs) as dst:
            reproject(
                source=rasterio.band(src, 1),
                destination=rasterio.band(dst, 1),
                src_transform=src.transform,
                src_crs=src.crs,
                dst_transform=transform,
                dst_crs=dst_crs,
                dst_nodata=-9999.0,
                resampling=Resampling.bilinear,
            )

    valid = mosaic[np.isfinite(mosaic)]
    prov = {
        "source": "AWS Open Data / Mapzen Tilezen Terrain Tiles (Terrarium RGB)",
        "url_template": TILE_URL,
        "zoom": zoom,
        "tiles_downloaded": nx * ny,
        "fetched_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "crs": dst_crs,
        "elevation_min_m": float(np.min(valid)),
        "elevation_max_m": float(np.max(valid)),
        "elevation_mean_m": float(np.mean(valid)),
        "resolution_m": 10.0,
    }
    (RAW_DIR / "dem_fetch_provenance.json").write_text(json.dumps(prov, indent=2), encoding="utf-8")
    print(f"[DEM] Saved {out_32645} | min={prov['elevation_min_m']:.1f}m max={prov['elevation_max_m']:.1f}m mean={prov['elevation_mean_m']:.1f}m")
    return out_32645


if __name__ == "__main__":
    fetch_dem(force="--force" in sys.argv)
