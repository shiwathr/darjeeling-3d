#!/usr/bin/env python3
"""Extract all verified real-world OpenStreetMap place names for DARJEELING 3D.

Combines:
- game/data/landmarks.json (Tier 1: iconic Darjeeling landmarks & stations)
- data/raw/osm_landmarks_and_features.json (Tier 2/3: viewpoints, schools, temples, parks, hotels, cafes, etc.)
- data/raw/osm_buildings.json (Tier 2/3: named civic, heritage, and commercial buildings)

Projects WGS84 coordinates into the exact local Godot metric space defined by
game/data/world_manifest.json (EPSG:32645 relative to central Darjeeling origin).
100% real OpenStreetMap data (ODbL 1.0) — zero invented place names.
"""
from __future__ import annotations

import json
from pathlib import Path
from pyproj import Transformer

ROOT = Path(__file__).resolve().parents[2]
MANIFEST_PATH = ROOT / "game" / "data" / "world_manifest.json"
LANDMARKS_PATH = ROOT / "game" / "data" / "landmarks.json"
OSM_FEAT_PATH = ROOT / "data" / "raw" / "osm_landmarks_and_features.json"
OSM_BLDG_PATH = ROOT / "data" / "raw" / "osm_buildings.json"
OUT_PATH = ROOT / "game" / "data" / "darjeeling_places.json"

TIER2_TAGS = {
    "station", "halt", "viewpoint", "museum", "memorial", "monument",
    "attraction", "park", "garden", "place_of_worship", "school", "college",
    "university", "hospital", "clinic", "police", "fire_station", "townhall",
    "courthouse", "post_office", "library", "theatre", "community_centre",
    "peak", "zoo", "artwork", "clock",
}


def element_latlon(el: dict, node_map: dict[int, tuple[float, float]]) -> tuple[float, float] | None:
    if "lat" in el and "lon" in el:
        return float(el["lat"]), float(el["lon"])
    if "center" in el and "lat" in el["center"] and "lon" in el["center"]:
        return float(el["center"]["lat"]), float(el["center"]["lon"])
    nds = el.get("nodes", [])
    pts = [node_map[n] for n in nds if n in node_map]
    if pts:
        return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    return None


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    origin = manifest["origin"]
    orig_e = float(origin["utm_easting"])
    orig_n = float(origin["utm_northing"])

    tf = Transformer.from_crs("EPSG:4326", "EPSG:32645", always_xy=True)

    # Deduplicated map: lower_name -> place record
    places: dict[str, dict] = {}

    def register(name: str, x: float, z: float, cat: str, tier: int, elev: float | None = None, source: str = "osm") -> None:
        clean = " ".join(name.strip().split())
        if len(clean) < 2 or len(clean) > 64:
            return
        if abs(x) > 4500.0 or abs(z) > 4500.0:
            return
        key = clean.lower()
        existing = places.get(key)
        if existing is not None and existing["tier"] <= tier:
            return
        rec = {
            "name": clean,
            "x": round(x, 1),
            "z": round(z, 1),
            "cat": cat,
            "tier": tier,
            "source": source,
        }
        if elev is not None:
            rec["elev_m"] = round(elev, 1)
        places[key] = rec

    # 1. Verified landmarks (Tier 1)
    if LANDMARKS_PATH.exists():
        lm_data = json.loads(LANDMARKS_PATH.read_text(encoding="utf-8"))
        for lm in lm_data.get("landmarks", []):
            lp = lm.get("local_pos", [0.0, 0.0, 0.0])
            register(
                str(lm.get("name", "")),
                float(lp[0]),
                float(lp[2]),
                str(lm.get("category", "landmark")),
                1,
                float(lm["elevation_m"]) if "elevation_m" in lm else None,
                "osm_landmark",
            )

    # 2. OSM landmarks & features
    if OSM_FEAT_PATH.exists():
        raw = json.loads(OSM_FEAT_PATH.read_text(encoding="utf-8"))
        els = raw.get("elements", [])
        node_map = {e["id"]: (float(e["lat"]), float(e["lon"])) for e in els if e.get("type") == "node" and "lat" in e}
        for e in els:
            tags = e.get("tags", {})
            nm = str(tags.get("name", "")).strip()
            if not nm:
                continue
            ll = element_latlon(e, node_map)
            if ll is None:
                continue
            easting, northing = tf.transform(ll[1], ll[0])
            lx = easting - orig_e
            lz = -(northing - orig_n)
            cat = (
                tags.get("tourism")
                or tags.get("amenity")
                or tags.get("historic")
                or tags.get("leisure")
                or tags.get("railway")
                or tags.get("natural")
                or "feature"
            )
            tier = 2 if cat in TIER2_TAGS else 3
            register(nm, lx, lz, str(cat), tier, None, "osm_feature")

    # 3. Named OSM buildings
    if OSM_BLDG_PATH.exists():
        raw_b = json.loads(OSM_BLDG_PATH.read_text(encoding="utf-8"))
        els_b = raw_b.get("elements", [])
        node_map_b = {e["id"]: (float(e["lat"]), float(e["lon"])) for e in els_b if e.get("type") == "node" and "lat" in e}
        for e in els_b:
            tags = e.get("tags", {})
            nm = str(tags.get("name", "")).strip()
            if not nm:
                continue
            ll = element_latlon(e, node_map_b)
            if ll is None:
                continue
            easting, northing = tf.transform(ll[1], ll[0])
            lx = easting - orig_e
            lz = -(northing - orig_n)
            bcat = tags.get("amenity") or tags.get("tourism") or tags.get("building") or "building"
            tier = 2 if (bcat in TIER2_TAGS or tags.get("building") in {"civic", "public", "school", "college", "hospital", "temple", "church", "government"}) else 3
            register(nm, lx, lz, str(bcat), tier, None, "osm_building")

    out_list = sorted(places.values(), key=lambda r: (r["tier"], r["name"].lower()))
    payload = {
        "attribution": "© OpenStreetMap contributors (ODbL 1.0)",
        "count": len(out_list),
        "tiers": {
            "1": sum(1 for r in out_list if r["tier"] == 1),
            "2": sum(1 for r in out_list if r["tier"] == 2),
            "3": sum(1 for r in out_list if r["tier"] == 3),
        },
        "places": out_list,
    }
    OUT_PATH.write_text(json.dumps(payload, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    print(f"Wrote {len(out_list)} real OSM Darjeeling places -> {OUT_PATH} ({OUT_PATH.stat().st_size / 1024:.1f} KB)")
    print("Tier breakdown:", payload["tiers"])


if __name__ == "__main__":
    main()
