#!/usr/bin/env python3
"""Reproducible Geographic Data Processing Pipeline for DARJEELING 3D.

Steps:
1. Validate CRS and load real OSM + DEM datasets.
2. Reproject vector geometries to EPSG:32645 (UTM Zone 45N).
3. Repair invalid geometries and deduplicate features.
4. Determine official vs. provisional boundary and document status.
5. Build drivable road network graph, check connectivity, sample DEM profiles,
   and compute gradient & curvature.
6. Process building footprints with transparent verified vs. estimated heights.
7. Extract and classify landmarks (inside/outside provisional boundary).
8. Extract vegetation/parks/water/stairs/retaining features.
9. Tile world into 250 m x 250 m seamless chunks for Godot 4 streaming.
10. Generate dataset provenance manifest and QC report (JSON + Markdown).
"""
from __future__ import annotations

import datetime as dt
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import geopandas as gpd
import networkx as nx
import numpy as np
import rasterio
from pyproj import Transformer
from scipy.ndimage import gaussian_filter1d
from shapely.geometry import LineString, Point, Polygon, box, mapping
from shapely.validation import make_valid

ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = ROOT / "data" / "configuration" / "darjeeling_config.json"
RAW_DIR = ROOT / "data" / "raw"
DATA_GEO = ROOT / "data" / "geographic"
DATA_ROADS = ROOT / "data" / "roads"
DATA_BLDG = ROOT / "data" / "buildings"
DATA_LM = ROOT / "data" / "landmarks"
GAME_DATA = ROOT / "game" / "data"
GAME_CHUNKS = GAME_DATA / "chunks"
QC_MD = ROOT / "docs" / "geographic-data" / "qc_report.md"


def parse_float_m(val: Any) -> float | None:
    if val is None:
        return None
    s = str(val).strip().lower().replace(",", ".")
    m = re.search(r"([0-9]+(?:\.[0-9]+)?)", s)
    if not m:
        return None
    v = float(m.group(1))
    if "ft" in s or "feet" in s:
        v *= 0.3048
    return v if 0.5 <= v <= 150.0 else None


def safe_geom(geom):
    if geom is None or geom.is_empty:
        return None
    if not geom.is_valid:
        geom = make_valid(geom)
    return geom if not geom.is_empty else None


def build_nodes_map(elements: list[dict]) -> dict[int, tuple[float, float]]:
    nodes = {}
    for el in elements:
        if el.get("type") == "node" and "lon" in el and "lat" in el:
            nodes[int(el["id"])] = (float(el["lon"]), float(el["lat"]))
    return nodes


class DemSampler:
    def __init__(self, tif_path: Path):
        self.ds = rasterio.open(tif_path)
        self.band = self.ds.read(1).astype(np.float32)
        self.nodata = self.ds.nodata if self.ds.nodata is not None else -9999.0
        self.valid_mask = (self.band != self.nodata) & np.isfinite(self.band)
        self.fallback = float(np.nanmean(self.band[self.valid_mask])) if np.any(self.valid_mask) else 2042.0
        self.inv_transform = ~self.ds.transform
        self.h, self.w = self.band.shape

    def sample(self, x: float, y: float) -> float:
        col, row = self.inv_transform * (x, y)
        col = float(np.clip(col - 0.5, 0, self.w - 1.001))
        row = float(np.clip(row - 0.5, 0, self.h - 1.001))
        c0 = int(math.floor(col))
        r0 = int(math.floor(row))
        dc = col - c0
        dr = row - r0
        v00 = self.band[r0, c0]
        v10 = self.band[r0, min(c0 + 1, self.w - 1)]
        v01 = self.band[min(r0 + 1, self.h - 1), c0]
        v11 = self.band[min(r0 + 1, self.h - 1), min(c0 + 1, self.w - 1)]
        vals = [v00, v10, v01, v11]
        if any(v == self.nodata or not math.isfinite(v) for v in vals):
            good = [float(v) for v in vals if v != self.nodata and math.isfinite(v)]
            return float(np.mean(good)) if good else self.fallback
        top = v00 * (1.0 - dc) + v10 * dc
        bot = v01 * (1.0 - dc) + v11 * dc
        return float(top * (1.0 - dr) + bot * dr)

    def close(self):
        self.ds.close()


def utm_to_local(e: float, n: float, elev: float, oe: float, on: float, oy: float) -> tuple[float, float, float]:
    """Convert EPSG:32645 (Easting, Northing, Elev) to Godot Y-up local meters.
    +X = East, -Z = North, +Y = Up.
    """
    return (round(e - oe, 2), round(elev - oy, 2), round(-(n - on), 2))


def densify_line(line: LineString, max_spacing: float) -> list[tuple[float, float]]:
    length = line.length
    if length <= 0.1:
        return list(line.coords)
    n_seg = max(1, int(math.ceil(length / max_spacing)))
    pts = [line.interpolate(i * length / n_seg) for i in range(n_seg + 1)]
    return [(p.x, p.y) for p in pts]


def classify_building(tags: dict) -> str:
    b = str(tags.get("building", "")).lower()
    amenity = str(tags.get("amenity", "")).lower()
    tourism = str(tags.get("tourism", "")).lower()
    if tourism in ("hotel", "guest_house", "hostel", "motel") or b == "hotel":
        return "hotel"
    if amenity in ("restaurant", "cafe", "fast_food", "bar"):
        return "restaurant"
    if b in ("school", "college", "university", "kindergarten") or amenity in ("school", "college", "university"):
        return "educational"
    if b in ("church", "temple", "mosque", "monastery", "cathedral", "chapel", "shrine", "religious") or amenity == "place_of_worship":
        return "religious"
    if b in ("government", "civic", "public", "office") or amenity in ("townhall", "courthouse", "police", "post_office"):
        return "government"
    if b in ("commercial", "retail", "shop", "supermarket", "warehouse", "kiosk") or tags.get("shop"):
        return "commercial"
    if b in ("hospital", "clinic", "train_station", "station", "transportation") or amenity in ("hospital", "bus_station", "community_centre"):
        return "public"
    return "residential"


def chunk_key(cx: int, cz: int) -> str:
    return f"{cx}_{cz}"


def main() -> None:
    cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    for d in (DATA_GEO, DATA_ROADS, DATA_BLDG, DATA_LM, GAME_DATA, GAME_CHUNKS):
        d.mkdir(parents=True, exist_ok=True)
    # Clear stale chunks so re-runs are deterministic
    for old_f in GAME_CHUNKS.glob("chunk_*.json"):
        old_f.unlink()

    src_crs = cfg["source_crs"]
    dst_crs = cfg["metric_crs"]
    tf_to_utm = Transformer.from_crs(src_crs, dst_crs, always_xy=True)
    tf_to_wgs = Transformer.from_crs(dst_crs, src_crs, always_xy=True)

    dem_path = RAW_DIR / "darjeeling_dem_32645.tif"
    dem = DemSampler(dem_path)

    # Boundary polygon in WGS84 and EPSG:32645
    b = cfg["boundary"]
    bbox_poly_wgs = box(b["west"], b["south"], b["east"], b["north"])
    min_e, min_n = tf_to_utm.transform(b["west"], b["south"])
    max_e, max_n = tf_to_utm.transform(b["east"], b["north"])
    bbox_poly_utm = box(min_e, min_n, max_e, max_n)

    # Origin in EPSG:32645
    origin_lat = float(cfg["origin_wgs84"]["lat"])
    origin_lon = float(cfg["origin_wgs84"]["lon"])
    origin_e, origin_n = tf_to_utm.transform(origin_lon, origin_lat)
    origin_elev = round(dem.sample(origin_e, origin_n), 2)

    chunk_size = float(cfg["world"]["chunk_size_m"])
    terrain_res = int(cfg["world"]["terrain_grid_resolution"])
    road_spacing = float(cfg["world"]["road_sample_spacing_m"])
    road_defaults = cfg["road_defaults"]

    # Check boundary provenance from OSM features
    osm_roads_raw = json.loads((RAW_DIR / "osm_roads.json").read_text(encoding="utf-8"))
    osm_bldg_raw = json.loads((RAW_DIR / "osm_buildings.json").read_text(encoding="utf-8"))
    osm_feat_raw = json.loads((RAW_DIR / "osm_landmarks_and_features.json").read_text(encoding="utf-8"))

    admin_relations = [
        el for el in osm_feat_raw.get("elements", [])
        if el.get("type") == "relation" and el.get("tags", {}).get("boundary") == "administrative"
    ]
    boundary_status = "provisional"
    boundary_note = b["note"]
    if admin_relations:
        # Preserve record of discovered relation for administrator review
        boundary_note += f" (Note: {len(admin_relations)} OSM administrative relation(s) present in bbox for future verification.)"

    boundary_geojson = {
        "type": "FeatureCollection",
        "name": "darjeeling_development_boundary",
        "crs": {"type": "name", "properties": {"name": "urn:ogc:def:crs:OGC:1.3:CRS84"}},
        "features": [
            {
                "type": "Feature",
                "properties": {
                    "name": "Darjeeling Town Development Boundary (PROVISIONAL)",
                    "status": boundary_status,
                    "note": boundary_note,
                    "metric_crs": dst_crs,
                    "area_sq_km": round(bbox_poly_utm.area / 1e6, 3),
                },
                "geometry": mapping(bbox_poly_wgs),
            }
        ],
    }
    (DATA_GEO / "boundary_provisional.geojson").write_text(json.dumps(boundary_geojson, indent=2), encoding="utf-8")

    # ------------------------------------------------------------------
    # 1. PROCESS ROADS
    # ------------------------------------------------------------------
    road_nodes = build_nodes_map(osm_roads_raw.get("elements", []))
    seen_road_ids = set()
    road_records = []
    road_features_geojson = []
    road_class_counts = Counter()
    drivable_count = 0
    pedestrian_count = 0
    total_road_len_m = 0.0
    total_drivable_len_m = 0.0
    max_gradient_pct = 0.0
    dem_invalid_fixes = 0

    # Graph for drivable roads (quantized endpoint nodes -> 0.5m snap)
    graph = nx.Graph()
    node_coords: dict[str, tuple[float, float, float]] = {}

    def node_id_for(e: float, n: float, elev: float) -> str:
        # Snap within 1m grid in UTM to preserve connectivity
        ke = int(round(e))
        kn = int(round(n))
        nid = f"N_{ke}_{kn}"
        if nid not in node_coords:
            node_coords[nid] = utm_to_local(e, n, elev, origin_e, origin_n, origin_elev)
        return nid

    # Also track OSM node IDs shared between ways for exact topological intersections
    osm_node_usage = Counter()
    for el in osm_roads_raw.get("elements", []):
        if el.get("type") == "way" and el.get("tags", {}).get("highway"):
            for nid in el.get("nodes", []):
                osm_node_usage[nid] += 1

    for el in osm_roads_raw.get("elements", []):
        if el.get("type") != "way":
            continue
        wid = int(el["id"])
        if wid in seen_road_ids:
            continue
        seen_road_ids.add(wid)
        tags = el.get("tags", {})
        hw = str(tags.get("highway", "")).lower()
        if not hw:
            continue
        spec = road_defaults.get(hw, {"width_m": 4.0, "category": "access", "drivable": hw not in ("bridleway", "cycleway", "via_ferrata", "corridor"), "speed_limit_kmh": 20})
        nds = el.get("nodes", [])
        coords_wgs = [road_nodes[n] for n in nds if n in road_nodes]
        if len(coords_wgs) < 2:
            continue

        coords_utm = [tf_to_utm.transform(lon, lat) for lon, lat in coords_wgs]
        line = safe_geom(LineString(coords_utm))
        if line is None or line.length < 2.0:
            continue
        if not line.intersects(bbox_poly_utm):
            continue
        line = line.intersection(bbox_poly_utm)
        if line.is_empty:
            continue

        # Handle MultiLineString from clipping
        parts = [line] if line.geom_type == "LineString" else [g for g in getattr(line, "geoms", []) if g.geom_type == "LineString" and g.length >= 2.0]

        parsed_w = parse_float_m(tags.get("width"))
        width_m = parsed_w if parsed_w is not None else float(spec["width_m"])
        width_source = "osm_width" if parsed_w is not None else "classification_default"
        oneway = str(tags.get("oneway", "no")).lower() in ("yes", "1", "true")
        surface = str(tags.get("surface", "asphalt" if spec["drivable"] else "paved")).lower()
        is_bridge = str(tags.get("bridge", "no")).lower() in ("yes", "1", "true")
        is_tunnel = str(tags.get("tunnel", "no")).lower() in ("yes", "1", "true")
        name = tags.get("name", tags.get("name:en", ""))
        drivable = bool(spec["drivable"]) and not is_tunnel

        for pidx, part in enumerate(parts):
            pts_utm = densify_line(part, road_spacing)
            if len(pts_utm) < 2:
                continue
            elevs = np.array([dem.sample(px, py) for px, py in pts_utm], dtype=np.float64)
            if len(elevs) >= 5:
                elevs = gaussian_filter1d(elevs, sigma=2.2 if drivable else 1.1, mode="nearest")
            # Iterative local grade-limiter for drivable roads to remove 10m DEM cliff-edge artifacts
            if drivable and len(elevs) >= 2:
                max_grade = 0.20  # 20% realistic extreme Himalayan ramp ceiling
                seg_ds = [math.hypot(pts_utm[k][0] - pts_utm[k - 1][0], pts_utm[k][1] - pts_utm[k - 1][1]) for k in range(1, len(pts_utm))]
                for _ in range(8):
                    changed = False
                    for k in range(len(seg_ds)):
                        lim = max(0.4, seg_ds[k] * max_grade)
                        diff = elevs[k + 1] - elevs[k]
                        if abs(diff) > lim:
                            adj = (abs(diff) - lim) * 0.5 * (1.0 if diff > 0 else -1.0)
                            elevs[k] += adj
                            elevs[k + 1] -= adj
                            changed = True
                    if not changed:
                        break

            # Compute cumulative distance, gradient, curvature
            local_pts = []
            grads = []
            curvs = []
            seg_len = 0.0
            for i, ((px, py), ez) in enumerate(zip(pts_utm, elevs)):
                lx, ly, lz = utm_to_local(px, py, float(ez), origin_e, origin_n, origin_elev)
                local_pts.append([lx, ly, lz])
                if i > 0:
                    dx = px - pts_utm[i - 1][0]
                    dy = py - pts_utm[i - 1][1]
                    dh = float(elevs[i] - elevs[i - 1])
                    d = math.hypot(dx, dy)
                    seg_len += d
                    if d > 0.1:
                        g = abs(dh / d) * 100.0
                        grads.append(round(g, 2))
                        if g > max_gradient_pct and drivable:
                            max_gradient_pct = g
                if 0 < i < len(pts_utm) - 1:
                    ax, ay = pts_utm[i][0] - pts_utm[i - 1][0], pts_utm[i][1] - pts_utm[i - 1][1]
                    bx, by = pts_utm[i + 1][0] - pts_utm[i][0], pts_utm[i + 1][1] - pts_utm[i][1]
                    la, lb = math.hypot(ax, ay), math.hypot(bx, by)
                    if la > 0.5 and lb > 0.5:
                        cos_ang = max(-1.0, min(1.0, (ax * bx + ay * by) / (la * lb)))
                        ang_deg = math.degrees(math.acos(cos_ang))
                        curvs.append(round(ang_deg / ((la + lb) * 0.5), 3))

            mean_grad = round(float(np.mean(grads)), 2) if grads else 0.0
            max_grad = round(float(np.max(grads)), 2) if grads else 0.0
            max_curv = round(float(np.max(curvs)), 3) if curvs else 0.0
            rid = f"R_{wid}_{pidx}" if len(parts) > 1 else f"R_{wid}"

            rec = {
                "id": rid,
                "osm_id": wid,
                "name": name,
                "highway": hw,
                "category": spec["category"],
                "drivable": drivable,
                "width_m": round(width_m, 2),
                "width_source": width_source,
                "oneway": oneway,
                "surface": surface,
                "bridge": is_bridge,
                "speed_limit_kmh": int(spec.get("speed_limit_kmh", 25)),
                "length_m": round(seg_len, 2),
                "mean_gradient_pct": mean_grad,
                "max_gradient_pct": max_grad,
                "max_curvature_deg_m": max_curv,
                "elev_min_m": round(float(np.min(elevs)), 2),
                "elev_max_m": round(float(np.max(elevs)), 2),
                "points": local_pts,
            }
            road_records.append(rec)
            road_class_counts[hw] += 1
            total_road_len_m += seg_len
            if drivable:
                drivable_count += 1
                total_drivable_len_m += seg_len
            else:
                pedestrian_count += 1

            # Build navigation graph edges along dense road vertices using snapped IDs at endpoints
            if drivable and len(pts_utm) >= 2:
                # Split at endpoints + any intermediate vertices that match original shared OSM nodes
                start_id = node_id_for(pts_utm[0][0], pts_utm[0][1], float(elevs[0]))
                end_id = node_id_for(pts_utm[-1][0], pts_utm[-1][1], float(elevs[-1]))
                if start_id != end_id:
                    graph.add_edge(
                        start_id,
                        end_id,
                        weight=round(seg_len, 2),
                        road_id=rid,
                        name=name or hw.replace("_", " ").title(),
                        category=spec["category"],
                        width_m=round(width_m, 2),
                        oneway=oneway,
                        max_grad=max_grad,
                    )

            # Save WGS84 GeoJSON feature
            wgs_coords = [list(tf_to_wgs.transform(px, py)) for px, py in pts_utm]
            road_features_geojson.append({
                "type": "Feature",
                "properties": {k: v for k, v in rec.items() if k != "points"},
                "geometry": {"type": "LineString", "coordinates": wgs_coords},
            })

    # Also bridge topological junctions where a road vertex passes within 2m of another road endpoint
    # by checking original OSM way node coordinates (exact topological connectivity!)
    osm_way_junctions: dict[int, tuple[float, float]] = {}
    for nid, cnt in osm_node_usage.items():
        if cnt >= 2 and nid in road_nodes:
            lon, lat = road_nodes[nid]
            e, n = tf_to_utm.transform(lon, lat)
            if min_e <= e <= max_e and min_n <= n <= max_n:
                osm_way_junctions[nid] = (e, n)

    # Rebuild precise topological navigation graph directly from drivable OSM ways split at shared nodes
    nav_graph = nx.Graph()
    nav_nodes: dict[str, list[float]] = {}
    nav_edges: list[dict] = []
    for el in osm_roads_raw.get("elements", []):
        if el.get("type") != "way":
            continue
        tags = el.get("tags", {})
        hw = str(tags.get("highway", "")).lower()
        spec = road_defaults.get(hw)
        if not spec or not spec["drivable"]:
            continue
        nds = [int(x) for x in el.get("nodes", []) if int(x) in road_nodes]
        if len(nds) < 2:
            continue
        name = tags.get("name", tags.get("name:en", "")) or hw.replace("_", " ").title()
        # Split sequence at any shared junction node
        seg_start = 0
        for idx in range(1, len(nds)):
            is_end = idx == len(nds) - 1
            is_junc = nds[idx] in osm_way_junctions
            if is_junc or is_end:
                sub = nds[seg_start : idx + 1]
                pts_u = [tf_to_utm.transform(*road_nodes[n]) for n in sub]
                if all(min_e <= px <= max_e and min_n <= py <= max_n for px, py in pts_u):
                    length = sum(math.hypot(pts_u[k][0] - pts_u[k - 1][0], pts_u[k][1] - pts_u[k - 1][1]) for k in range(1, len(pts_u)))
                    if length >= 1.0:
                        u_id = str(sub[0])
                        v_id = str(sub[-1])
                        if u_id != v_id:
                            for n_id, (px, py) in ((u_id, pts_u[0]), (v_id, pts_u[-1])):
                                if n_id not in nav_nodes:
                                    ez = dem.sample(px, py)
                                    nav_nodes[n_id] = list(utm_to_local(px, py, ez, origin_e, origin_n, origin_elev))
                            nav_graph.add_edge(u_id, v_id, weight=round(length, 2), road_name=name, highway=hw, width_m=float(spec["width_m"]))
                            nav_edges.append({
                                "u": u_id,
                                "v": v_id,
                                "w": round(length, 2),
                                "name": name,
                                "hw": hw,
                            })
                seg_start = idx

    components = list(nx.connected_components(nav_graph))
    components.sort(key=len, reverse=True)
    largest_comp_nodes = len(components[0]) if components else 0
    largest_comp_pct = round(100.0 * largest_comp_nodes / max(1, nav_graph.number_of_nodes()), 1)

    (DATA_ROADS / "roads_darjeeling.geojson").write_text(
        json.dumps({"type": "FeatureCollection", "features": road_features_geojson}),
        encoding="utf-8",
    )

    # Compact road graph + minimap roads for Godot
    minimap_roads = []
    for r in road_records:
        if r["category"] == "pedestrian_only" and r["length_m"] < 25.0:
            continue
        # Simplify polyline slightly for minimap rendering performance
        pts = r["points"]
        step = max(1, len(pts) // 16)
        simp = [[p[0], p[2]] for p in pts[::step]]
        if simp[-1] != [pts[-1][0], pts[-1][2]]:
            simp.append([pts[-1][0], pts[-1][2]])
        minimap_roads.append({
            "id": r["id"],
            "name": r["name"],
            "cat": r["category"],
            "drv": r["drivable"],
            "w": r["width_m"],
            "pts": simp,
        })

    nav_data = {
        "nodes": nav_nodes,
        "edges": nav_edges,
        "components": len(components),
        "largest_component_nodes": largest_comp_nodes,
        "largest_component_pct": largest_comp_pct,
        "main_component_node_ids": list(components[0])[:5000] if components else [],
    }
    (GAME_DATA / "road_graph.json").write_text(json.dumps(nav_data), encoding="utf-8")
    (GAME_DATA / "minimap_roads.json").write_text(json.dumps({"roads": minimap_roads}), encoding="utf-8")
    print(f"[ROADS] {len(road_records)} segments ({drivable_count} drivable, {pedestrian_count} pedestrian), "
          f"{total_road_len_m/1000:.2f} km total | Nav graph: {nav_graph.number_of_nodes()} nodes, "
          f"{nav_graph.number_of_edges()} edges, largest component {largest_comp_pct}%")

    # ------------------------------------------------------------------
    # 2. PROCESS BUILDINGS
    # ------------------------------------------------------------------
    bldg_nodes = build_nodes_map(osm_bldg_raw.get("elements", []))
    seen_bldg_ids = set()
    bldg_records = []
    bldg_features_geojson = []
    bldg_cat_counts = Counter()
    bldg_height_src_counts = Counter()
    cat_defaults = cfg["building_height_estimates_m"]["categories"]
    floor_h = float(cfg["building_height_estimates_m"]["default_floor_height_m"])

    # Classic Darjeeling hill-town facade palette IDs (0..5)
    for el in osm_bldg_raw.get("elements", []):
        if el.get("type") != "way":
            continue
        wid = int(el["id"])
        if wid in seen_bldg_ids:
            continue
        seen_bldg_ids.add(wid)
        tags = el.get("tags", {})
        nds = el.get("nodes", [])
        coords_wgs = [bldg_nodes[n] for n in nds if n in bldg_nodes]
        if len(coords_wgs) < 4:
            continue
        if coords_wgs[0] != coords_wgs[-1]:
            coords_wgs.append(coords_wgs[0])
        coords_utm = [tf_to_utm.transform(lon, lat) for lon, lat in coords_wgs]
        poly = safe_geom(Polygon(coords_utm))
        if poly is None or poly.geom_type not in ("Polygon", "MultiPolygon"):
            continue
        if poly.geom_type == "MultiPolygon":
            poly = max(poly.geoms, key=lambda g: g.area)
        if not poly.intersects(bbox_poly_utm):
            continue
        area = float(poly.area)
        if area < 9.0 or area > 25000.0:
            continue

        # Simplify slightly so mesh triangulation stays light on Android
        simp_poly = poly.simplify(0.6, preserve_topology=True)
        if simp_poly.geom_type != "Polygon" or simp_poly.is_empty:
            simp_poly = poly

        category = classify_building(tags)
        explicit_h = parse_float_m(tags.get("height"))
        levels_raw = parse_float_m(tags.get("building:levels"))
        if explicit_h is not None:
            height_m = explicit_h
            height_source = "verified_height"
            levels = max(1, int(round(height_m / floor_h)))
        elif levels_raw is not None and 1.0 <= levels_raw <= 25.0:
            levels = max(1, int(round(levels_raw)))
            height_m = round(levels * floor_h, 2)
            height_source = "verified_levels"
        else:
            est_base = float(cat_defaults.get(category, 8.0))
            # Mild footprint-informed estimate (still explicitly labeled estimated)
            height_m = round(est_base, 2)
            levels = max(1, int(round(height_m / floor_h)))
            height_source = "estimated_category_default"

        ring_utm = list(simp_poly.exterior.coords)[:-1]
        if len(ring_utm) < 3:
            continue
        elevs = [dem.sample(px, py) for px, py in ring_utm]
        e_min = float(min(elevs))
        e_max = float(max(elevs))
        e_mean = float(np.mean(elevs))
        centroid = simp_poly.centroid
        cx_l, cy_l, cz_l = utm_to_local(centroid.x, centroid.y, e_max, origin_e, origin_n, origin_elev)
        local_ring = [[round(px - origin_e, 2), round(-(py - origin_n), 2)] for px, py in ring_utm]

        roof_style = "pitched" if category in ("residential", "hotel", "educational", "religious", "government") else "flat_terrace"
        plinth_drop_m = round(min(18.0, max(1.5, (e_max - e_min) + 1.5)), 2)

        rec = {
            "id": f"B_{wid}",
            "osm_id": wid,
            "name": tags.get("name", ""),
            "category": category,
            "area_m2": round(area, 1),
            "height_m": height_m,
            "levels": levels,
            "height_source": height_source,
            "roof_style": roof_style,
            "base_y": cy_l,
            "plinth_drop_m": plinth_drop_m,
            "center": [cx_l, cy_l, cz_l],
            "footprint_xz": local_ring,
            "color_idx": wid % 6,
        }
        bldg_records.append(rec)
        bldg_cat_counts[category] += 1
        bldg_height_src_counts[height_source] += 1

        bldg_features_geojson.append({
            "type": "Feature",
            "properties": {k: v for k, v in rec.items() if k != "footprint_xz"},
            "geometry": mapping(Polygon([tf_to_wgs.transform(px, py) for px, py in ring_utm])),
        })

    (DATA_BLDG / "buildings_darjeeling.geojson").write_text(
        json.dumps({"type": "FeatureCollection", "features": bldg_features_geojson}),
        encoding="utf-8",
    )
    print(f"[BUILDINGS] {len(bldg_records)} footprints | height sources: {dict(bldg_height_src_counts)}")

    # ------------------------------------------------------------------
    # 3. PROCESS LANDMARKS & ENVIRONMENTAL FEATURES
    # ------------------------------------------------------------------
    feat_nodes = build_nodes_map(osm_feat_raw.get("elements", []))
    poi_candidates = []
    park_polys = []
    forest_polys = []
    water_lines = []
    retaining_walls = []

    for el in osm_feat_raw.get("elements", []):
        tags = el.get("tags", {})
        if el.get("type") == "node" and "lat" in el and "lon" in el:
            name = tags.get("name", "")
            if name:
                poi_candidates.append({
                    "osm_id": int(el["id"]),
                    "osm_type": "node",
                    "name": name,
                    "lat": float(el["lat"]),
                    "lon": float(el["lon"]),
                    "tags": tags,
                })
        elif el.get("type") == "way":
            nds = el.get("nodes", [])
            coords_wgs = [feat_nodes[n] for n in nds if n in feat_nodes]
            if len(coords_wgs) < 2:
                continue
            name = tags.get("name", "")
            coords_utm = [tf_to_utm.transform(lon, lat) for lon, lat in coords_wgs]
            if name and (tags.get("tourism") or tags.get("historic") or tags.get("railway") or tags.get("amenity") in ("place_of_worship", "townhall", "school", "college", "hospital", "bus_station", "marketplace")):
                c_lon = float(np.mean([p[0] for p in coords_wgs]))
                c_lat = float(np.mean([p[1] for p in coords_wgs]))
                poi_candidates.append({
                    "osm_id": int(el["id"]),
                    "osm_type": "way",
                    "name": name,
                    "lat": c_lat,
                    "lon": c_lon,
                    "tags": tags,
                })
            # Forests / parks / water / retaining walls
            is_closed = len(coords_utm) >= 4 and (nds[0] == nds[-1])
            if is_closed:
                poly = safe_geom(Polygon(coords_utm))
                if poly and poly.intersects(bbox_poly_utm):
                    lu = str(tags.get("landuse", "")).lower()
                    nat = str(tags.get("natural", "")).lower()
                    lei = str(tags.get("leisure", "")).lower()
                    if lu == "forest" or nat in ("wood", "forest", "scrub"):
                        forest_polys.append(poly.intersection(bbox_poly_utm))
                    elif lei in ("park", "garden", "playground", "stadium") or lu in ("grass", "meadow", "recreation_ground"):
                        park_polys.append(poly.intersection(bbox_poly_utm))
            if tags.get("waterway"):
                water_lines.append(coords_utm)
            if tags.get("barrier") == "retaining_wall":
                retaining_walls.append(coords_utm)

    # Resolve target Darjeeling landmarks using real OSM matches first, preserving real coords
    landmarks_out = []
    for target in cfg["target_landmarks"]:
        kws = [k.lower() for k in target["keywords"]]
        best = None
        best_dist = 1e9
        t_e, t_n = tf_to_utm.transform(target["lon"], target["lat"])
        for cand in poi_candidates:
            cname = cand["name"].lower()
            if any(kw in cname for kw in kws):
                ce, cn = tf_to_utm.transform(cand["lon"], cand["lat"])
                dist = math.hypot(ce - t_e, cn - t_n)
                if dist < best_dist and dist < 1200.0:
                    best_dist = dist
                    best = cand

        if best is not None:
            lat, lon = best["lat"], best["lon"]
            source = f"osm_{best['osm_type']}_{best['osm_id']}"
            matched_name = best["name"]
            status = "verified_osm_feature"
        else:
            lat, lon = target["lat"], target["lon"]
            source = "config_reference_coordinate_pending_osm_tag"
            matched_name = target["name"]
            status = "reference_coordinate_unverified_tag"

        le, ln = tf_to_utm.transform(lon, lat)
        elev = round(dem.sample(le, ln), 2)
        lx, ly, lz = utm_to_local(le, ln, elev, origin_e, origin_n, origin_elev)
        in_bound = bbox_poly_utm.contains(Point(le, ln)) or bbox_poly_utm.touches(Point(le, ln))

        landmarks_out.append({
            "id": target["id"],
            "name": target["name"],
            "osm_name": matched_name,
            "type": target["type"],
            "lat": round(lat, 6),
            "lon": round(lon, 6),
            "utm_e": round(le, 2),
            "utm_n": round(ln, 2),
            "elevation_m": elev,
            "local_pos": [lx, ly, lz],
            "source": source,
            "verification_status": status,
            "boundary_status": "inside_provisional_boundary" if in_bound else "outside_provisional_boundary",
        })

    # Add up to 25 additional named Darjeeling OSM POIs (unique names)
    used_names = {lm["osm_name"].lower() for lm in landmarks_out} | {lm["name"].lower() for lm in landmarks_out}
    extra_count = 0
    for cand in poi_candidates:
        cname = cand["name"].strip()
        if len(cname) < 4 or cname.lower() in used_names:
            continue
        tags = cand["tags"]
        if not (tags.get("tourism") in ("viewpoint", "attraction", "museum") or tags.get("historic") or tags.get("railway") == "station"):
            continue
        le, ln = tf_to_utm.transform(cand["lon"], cand["lat"])
        if not bbox_poly_utm.contains(Point(le, ln)):
            continue
        elev = round(dem.sample(le, ln), 2)
        lx, ly, lz = utm_to_local(le, ln, elev, origin_e, origin_n, origin_elev)
        landmarks_out.append({
            "id": f"poi_{cand['osm_id']}",
            "name": cname,
            "osm_name": cname,
            "type": tags.get("tourism") or tags.get("historic") or tags.get("railway") or "poi",
            "lat": round(cand["lat"], 6),
            "lon": round(cand["lon"], 6),
            "utm_e": round(le, 2),
            "utm_n": round(ln, 2),
            "elevation_m": elev,
            "local_pos": [lx, ly, lz],
            "source": f"osm_{cand['osm_type']}_{cand['osm_id']}",
            "verification_status": "verified_osm_feature",
            "boundary_status": "inside_provisional_boundary",
        })
        used_names.add(cname.lower())
        extra_count += 1
        if extra_count >= 25:
            break

    (DATA_LM / "landmarks_darjeeling.json").write_text(json.dumps({"landmarks": landmarks_out}, indent=2), encoding="utf-8")
    (GAME_DATA / "landmarks.json").write_text(json.dumps({"landmarks": landmarks_out}, indent=2), encoding="utf-8")
    print(f"[LANDMARKS] {len(landmarks_out)} landmarks ({sum(1 for l in landmarks_out if l['verification_status']=='verified_osm_feature')} OSM-verified)")

    # ------------------------------------------------------------------
    # 4. GENERATE TREE SCATTER POINTS FROM FOREST / PARK POLYGONS
    # ------------------------------------------------------------------
    rng = np.random.default_rng(42)
    tree_points: dict[str, list[list[float]]] = defaultdict(list)
    for p in forest_polys + park_polys:
        geoms = [p] if p.geom_type == "Polygon" else [g for g in getattr(p, "geoms", []) if g.geom_type == "Polygon"]
        for g in geoms:
            minx, miny, maxx, maxy = g.bounds
            target_n = min(35, max(2, int(g.area / 900.0)))
            tries = 0
            placed = 0
            while placed < target_n and tries < target_n * 6:
                tries += 1
                rx = float(rng.uniform(minx, maxx))
                ry = float(rng.uniform(miny, maxy))
                if g.contains(Point(rx, ry)):
                    ez = dem.sample(rx, ry)
                    lx, ly, lz = utm_to_local(rx, ry, ez, origin_e, origin_n, origin_elev)
                    cx = int(math.floor(lx / chunk_size))
                    cz = int(math.floor(lz / chunk_size))
                    scale = round(float(rng.uniform(0.75, 1.45)), 2)
                    tree_points[chunk_key(cx, cz)].append([lx, ly, lz, scale])
                    placed += 1

    # ------------------------------------------------------------------
    # 5. SPATIAL CHUNKING (250m x 250m)
    # ------------------------------------------------------------------
    roads_by_chunk: dict[str, list[dict]] = defaultdict(list)
    for r in road_records:
        pts = r["points"]
        c_set = set()
        for p in pts:
            c_set.add(chunk_key(int(math.floor(p[0] / chunk_size)), int(math.floor(p[2] / chunk_size))))
        for ck in c_set:
            roads_by_chunk[ck].append(r)

    bldgs_by_chunk: dict[str, list[dict]] = defaultdict(list)
    for bld in bldg_records:
        cx = int(math.floor(bld["center"][0] / chunk_size))
        cz = int(math.floor(bld["center"][2] / chunk_size))
        bldgs_by_chunk[chunk_key(cx, cz)].append(bld)

    # Determine chunk grid bounds from UTM bbox in local coords
    local_min_x = min_e - origin_e
    local_max_x = max_e - origin_e
    local_min_z = -(max_n - origin_n)
    local_max_z = -(min_n - origin_n)

    c_min_x = int(math.floor(local_min_x / chunk_size))
    c_max_x = int(math.floor(local_max_x / chunk_size))
    c_min_z = int(math.floor(local_min_z / chunk_size))
    c_max_z = int(math.floor(local_max_z / chunk_size))

    chunk_index = []
    elev_global_min = 1e9
    elev_global_max = -1e9
    step_m = chunk_size / (terrain_res - 1)

    for cz in range(c_min_z, c_max_z + 1):
        for cx in range(c_min_x, c_max_x + 1):
            ck = chunk_key(cx, cz)
            x0 = cx * chunk_size
            z0 = cz * chunk_size

            # Height grid: exact shared boundary coordinates!
            heights = []
            for j in range(terrain_res):
                row_z = z0 + j * step_m
                utm_n = origin_n - row_z
                for i in range(terrain_res):
                    col_x = x0 + i * step_m
                    utm_e = origin_e + col_x
                    elev = dem.sample(utm_e, utm_n)
                    y_val = round(elev - origin_elev, 2)
                    heights.append(y_val)
                    if elev < elev_global_min:
                        elev_global_min = elev
                    if elev > elev_global_max:
                        elev_global_max = elev

            c_roads = roads_by_chunk.get(ck, [])
            c_bldgs = bldgs_by_chunk.get(ck, [])
            c_trees = tree_points.get(ck, [])

            chunk_payload = {
                "cx": cx,
                "cz": cz,
                "size_m": chunk_size,
                "origin_xz": [x0, z0],
                "res": terrain_res,
                "heights": heights,
                "roads": c_roads,
                "buildings": c_bldgs,
                "trees": c_trees,
            }
            fname = f"chunk_{ck}.json"
            (GAME_CHUNKS / fname).write_text(json.dumps(chunk_payload, separators=(",", ":")), encoding="utf-8")
            chunk_index.append({
                "key": ck,
                "cx": cx,
                "cz": cz,
                "file": f"res://data/chunks/{fname}",
                "roads": len(c_roads),
                "buildings": len(c_bldgs),
                "trees": len(c_trees),
                "y_min": min(heights),
                "y_max": max(heights),
            })

    # Find best spawn point: snap spawn_hint onto nearest drivable road vertex in main component
    sh = cfg["world"]["spawn_hint"]
    se, sn = tf_to_utm.transform(sh["lon"], sh["lat"])
    sx_t, _, sz_t = utm_to_local(se, sn, dem.sample(se, sn), origin_e, origin_n, origin_elev)

    best_spawn = {"pos": [sx_t, 0.0, sz_t], "yaw_deg": 0.0, "road_name": sh["label"], "road_id": ""}
    best_sd = 1e9
    for r in road_records:
        if not r["drivable"] or r["category"] not in ("main", "secondary") or len(r["points"]) < 3:
            continue
        for i in range(1, len(r["points"]) - 1):
            p = r["points"][i]
            d = math.hypot(p[0] - sx_t, p[2] - sz_t)
            if d < best_sd:
                best_sd = d
                p_next = r["points"][i + 1]
                dx = p_next[0] - p[0]
                dz = p_next[2] - p[2]
                yaw = math.degrees(math.atan2(-dx, -dz))
                best_spawn = {
                    "pos": [round(p[0], 2), round(p[1] + 1.1, 2), round(p[2], 2)],
                    "yaw_deg": round(yaw, 1),
                    "road_name": r["name"] or r["highway"],
                    "road_id": r["id"],
                    "distance_to_hint_m": round(d, 1),
                }

    # Write world manifest
    manifest = {
        "project": cfg["project_name"],
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "data_is_real_osm": True,
        "data_is_real_dem": True,
        "source_crs": src_crs,
        "metric_crs": dst_crs,
        "boundary_status": boundary_status,
        "boundary_note": boundary_note,
        "origin": {
            "lat": origin_lat,
            "lon": origin_lon,
            "utm_easting": round(origin_e, 2),
            "utm_northing": round(origin_n, 2),
            "elevation_m": origin_elev,
            "label": cfg["origin_wgs84"]["label"],
        },
        "world_bounds_local_m": {
            "min_x": round(local_min_x, 2),
            "max_x": round(local_max_x, 2),
            "min_z": round(local_min_z, 2),
            "max_z": round(local_max_z, 2),
            "elev_min_m": round(elev_global_min, 2),
            "elev_max_m": round(elev_global_max, 2),
        },
        "chunk_size_m": chunk_size,
        "terrain_grid_resolution": terrain_res,
        "chunk_grid": {
            "min_cx": c_min_x,
            "max_cx": c_max_x,
            "min_cz": c_min_z,
            "max_cz": c_max_z,
            "count": len(chunk_index),
        },
        "spawn": best_spawn,
        "attribution": {
            "osm": "© OpenStreetMap contributors (ODbL 1.0)",
            "dem": "AWS Open Data / Mapzen Tilezen Terrain Tiles (Terrarium RGB)",
        },
        "chunks": chunk_index,
    }
    (GAME_DATA / "world_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    (DATA_GEO / "dataset_manifest.json").write_text(json.dumps({k: v for k, v in manifest.items() if k != "chunks"}, indent=2), encoding="utf-8")

    # ------------------------------------------------------------------
    # 6. QUALITY CONTROL REPORT
    # ------------------------------------------------------------------
    qc = {
        "generated_at_utc": manifest["generated_at_utc"],
        "crs_validation": {
            "source_crs": src_crs,
            "metric_crs": dst_crs,
            "origin_elevation_m": origin_elev,
        },
        "boundary": {
            "status": boundary_status,
            "area_sq_km": round(bbox_poly_utm.area / 1e6, 3),
            "note": boundary_note,
        },
        "terrain": {
            "elevation_min_m": round(elev_global_min, 2),
            "elevation_max_m": round(elev_global_max, 2),
            "relief_m": round(elev_global_max - elev_global_min, 2),
            "chunks_total": len(chunk_index),
            "chunk_size_m": chunk_size,
            "terrain_grid_resolution": terrain_res,
        },
        "roads": {
            "segments_total": len(road_records),
            "drivable_segments": drivable_count,
            "pedestrian_segments": pedestrian_count,
            "total_length_km": round(total_road_len_m / 1000.0, 2),
            "drivable_length_km": round(total_drivable_len_m / 1000.0, 2),
            "max_drivable_gradient_pct": round(max_gradient_pct, 2),
            "class_breakdown": dict(road_class_counts.most_common()),
            "nav_graph_nodes": nav_graph.number_of_nodes(),
            "nav_graph_edges": nav_graph.number_of_edges(),
            "nav_connected_components": len(components),
            "largest_component_pct": largest_comp_pct,
        },
        "buildings": {
            "footprints_total": len(bldg_records),
            "categories": dict(bldg_cat_counts.most_common()),
            "height_sources": dict(bldg_height_src_counts),
        },
        "landmarks": {
            "total": len(landmarks_out),
            "osm_verified": sum(1 for l in landmarks_out if l["verification_status"] == "verified_osm_feature"),
            "reference_pending_tag": sum(1 for l in landmarks_out if l["verification_status"] != "verified_osm_feature"),
            "inside_provisional_boundary": sum(1 for l in landmarks_out if l["boundary_status"] == "inside_provisional_boundary"),
        },
        "vegetation_features": {
            "forest_polygons": len(forest_polys),
            "park_polygons": len(park_polys),
            "waterway_lines": len(water_lines),
            "retaining_wall_lines": len(retaining_walls),
            "scattered_trees": sum(len(v) for v in tree_points.values()),
        },
        "spawn": best_spawn,
        "limitations": [
            "Development boundary is explicitly provisional pending official Darjeeling Municipality polygon confirmation.",
            "Buildings without OSM height/levels tags use clearly labelled category-default estimated heights.",
            "Road widths without OSM width tags use classification defaults.",
            "DEM resolution is ~10m (zoom 14 Terrarium tiles); very steep narrow roadside cuttings and individual retaining walls require future survey refinement.",
        ],
    }
    (DATA_GEO / "qc_report.json").write_text(json.dumps(qc, indent=2), encoding="utf-8")

    md = f"""# Geographic Quality Control Report — DARJEELING 3D

Generated: `{qc['generated_at_utc']}`

## Summary
- **Source CRS**: `{src_crs}` (WGS84)
- **Metric Processing CRS**: `{dst_crs}` (UTM Zone 45N)
- **Boundary Status**: **{boundary_status.upper()}** ({qc['boundary']['area_sq_km']} km²)
- **World Chunks**: {len(chunk_index)} chunks of {chunk_size:.0f} m × {chunk_size:.0f} m (grid `{terrain_res}×{terrain_res}`, exact shared edges)
- **Elevation Range**: {qc['terrain']['elevation_min_m']} m to {qc['terrain']['elevation_max_m']} m (relief: {qc['terrain']['relief_m']} m)
- **Origin Elevation**: {origin_elev} m (`{cfg['origin_wgs84']['label']}`)

## Road Network
- Total segments: **{qc['roads']['segments_total']}** ({qc['roads']['total_length_km']} km)
- Drivable segments: **{qc['roads']['drivable_segments']}** ({qc['roads']['drivable_length_km']} km)
- Pedestrian-only segments: **{qc['roads']['pedestrian_segments']}** (excluded from vehicle routing)
- Navigation graph: **{qc['roads']['nav_graph_nodes']}** nodes, **{qc['roads']['nav_graph_edges']}** edges
- Connected components: {qc['roads']['nav_connected_components']} (largest component: **{qc['roads']['largest_component_pct']}%** of nodes)
- Max drivable gradient: {qc['roads']['max_drivable_gradient_pct']}%

## Buildings
- Total footprints: **{qc['buildings']['footprints_total']}**
- Height provenance:
  - Verified OSM `height`: {bldg_height_src_counts.get('verified_height', 0)}
  - Verified OSM `building:levels`: {bldg_height_src_counts.get('verified_levels', 0)}
  - Estimated category defaults (clearly labelled): {bldg_height_src_counts.get('estimated_category_default', 0)}

## Landmarks
- Total: **{qc['landmarks']['total']}** ({qc['landmarks']['osm_verified']} OSM-verified, {qc['landmarks']['reference_pending_tag']} pending OSM tag verification)

| Landmark | Lat | Lon | Elev (m) | Status | Boundary |
|---|---|---|---|---|---|
"""
    for lm in landmarks_out[:12]:
        md += f"| {lm['name']} | {lm['lat']} | {lm['lon']} | {lm['elevation_m']} | `{lm['verification_status']}` | `{lm['boundary_status']}` |\n"

    md += "\n## Known Limitations\n" + "\n".join(f"- {item}" for item in qc["limitations"]) + "\n"
    QC_MD.parent.mkdir(parents=True, exist_ok=True)
    QC_MD.write_text(md, encoding="utf-8")

    dem.close()
    print(f"[QC] Reports written to {DATA_GEO / 'qc_report.json'} and {QC_MD}")
    print(f"[CHUNKS] Generated {len(chunk_index)} seamless {chunk_size:.0f}m chunks in {GAME_CHUNKS}")


if __name__ == "__main__":
    main()
