#!/usr/bin/env python3
"""Acquire OpenStreetMap vector data for Darjeeling Town via Overpass API.

Saves raw JSON responses under data/raw/ with source date and mirror metadata.
Strictly complies with ODbL 1.0 attribution requirements.
"""
from __future__ import annotations

import datetime as dt
import json
import sys
import time
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = ROOT / "data" / "configuration" / "darjeeling_config.json"
RAW_DIR = ROOT / "data" / "raw"

HEADERS = {"User-Agent": "DARJEELING-3D-GIS-Pipeline/1.0 (OpenStreetMap ODbL)"}


def query_overpass(query: str, mirrors: list[str], label: str, timeout: int = 90) -> dict:
    last_err = None
    for url in mirrors:
        print(f"[{label}] Querying {url} ...")
        try:
            resp = requests.post(url, data={"data": query}, headers=HEADERS, timeout=timeout)
            if resp.status_code == 200 and resp.content:
                data = resp.json()
                elems = data.get("elements", [])
                print(f"[{label}] OK: {len(elems)} elements from {url}")
                data["_meta"] = {
                    "source": "OpenStreetMap contributors (ODbL 1.0)",
                    "mirror": url,
                    "label": label,
                    "fetched_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
                }
                return data
            last_err = f"HTTP {resp.status_code} ({len(resp.content)} bytes)"
            print(f"[{label}] Mirror failed: {last_err}")
        except Exception as exc:
            last_err = str(exc)
            print(f"[{label}] Mirror error: {last_err}")
        time.sleep(2)
    raise RuntimeError(f"All Overpass mirrors failed for {label}: {last_err}")


def fetch_all(force: bool = False) -> None:
    cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    b = cfg["boundary"]
    bbox = f"{b['south']},{b['west']},{b['north']},{b['east']}"
    mirrors = cfg["overpass_mirrors"]
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    queries = {
        "osm_roads.json": f"""
[out:json][timeout:60];
(
  way["highway"]({bbox});
);
out body;
>;
out skel qt;
""",
        "osm_buildings.json": f"""
[out:json][timeout:60];
(
  way["building"]({bbox});
);
out body;
>;
out skel qt;
""",
        "osm_landmarks_and_features.json": f"""
[out:json][timeout:60];
(
  nwr["tourism"]({bbox});
  nwr["historic"]({bbox});
  nwr["amenity"~"place_of_worship|school|college|university|hospital|townhall|bus_station|parking|marketplace|restaurant|cafe|police|fuel"]({bbox});
  nwr["railway"~"station|halt|narrow_gauge|rail"]({bbox});
  nwr["natural"~"wood|forest|peak|water|scrub|cliff"]({bbox});
  nwr["landuse"~"forest|grass|recreation_ground|meadow|commercial|residential"]({bbox});
  nwr["leisure"~"park|garden|playground|stadium"]({bbox});
  nwr["waterway"]({bbox});
  nwr["barrier"~"retaining_wall|wall|fence"]({bbox});
  relation["boundary"="administrative"]["name"~"Darjeeling"]({bbox});
);
out body;
>;
out skel qt;
""",
    }

    for filename, q in queries.items():
        out_path = RAW_DIR / filename
        if out_path.exists() and not force and out_path.stat().st_size > 1000:
            print(f"[{filename}] Already exists ({out_path.stat().st_size} bytes), skipping.")
            continue
        data = query_overpass(q.strip(), mirrors, filename)
        out_path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        time.sleep(1.5)

    # Also write a compact provenance log
    prov = {
        "fetched_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "bbox": b,
        "license": "ODbL 1.0",
        "attribution": "© OpenStreetMap contributors",
        "files": {
            fn: (RAW_DIR / fn).stat().st_size if (RAW_DIR / fn).exists() else 0
            for fn in queries
        },
    }
    (RAW_DIR / "osm_fetch_provenance.json").write_text(json.dumps(prov, indent=2), encoding="utf-8")
    print("[OSM] Fetch complete.")


if __name__ == "__main__":
    fetch_all(force="--force" in sys.argv)
