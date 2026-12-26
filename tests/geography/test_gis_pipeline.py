"""Automated geographic quality-control & pipeline validation tests for DARJEELING 3D."""
from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME_DATA = ROOT / "game" / "data"
CHUNKS_DIR = GAME_DATA / "chunks"
DATA_GEO = ROOT / "data" / "geographic"
DATA_BLDG = ROOT / "data" / "buildings"
DATA_ROADS = ROOT / "data" / "roads"
DATA_LM = ROOT / "data" / "landmarks"


def test_manifest_crs_and_boundary_provenance():
    m = json.loads((GAME_DATA / "world_manifest.json").read_text(encoding="utf-8"))
    assert m["source_crs"] == "EPSG:4326"
    assert m["metric_crs"] == "EPSG:32645"
    assert m["boundary_status"] == "provisional"
    assert m["data_is_real_osm"] is True
    assert m["data_is_real_dem"] is True
    assert m["chunk_size_m"] == 250.0
    assert 1500.0 <= m["origin"]["elevation_m"] <= 2600.0
    assert m["world_bounds_local_m"]["elev_min_m"] > 800.0
    assert m["world_bounds_local_m"]["elev_max_m"] < 2800.0


def test_road_network_connectivity_and_pedestrian_separation():
    rg = json.loads((GAME_DATA / "road_graph.json").read_text(encoding="utf-8"))
    assert len(rg["nodes"]) >= 100
    assert len(rg["edges"]) >= 100
    assert rg["largest_component_pct"] >= 60.0

    # Ensure no pedestrian-only road classes leak into drivable navigation graph
    ped_classes = {"pedestrian", "footway", "steps", "path"}
    for e in rg["edges"]:
        assert e["hw"] not in ped_classes
        assert e["w"] > 0.0

    roads_gj = json.loads((DATA_ROADS / "roads_darjeeling.geojson").read_text(encoding="utf-8"))
    assert len(roads_gj["features"]) >= 100
    ped_feats = [f for f in roads_gj["features"] if f["properties"]["category"] == "pedestrian_only"]
    assert all(not f["properties"]["drivable"] for f in ped_feats)


def test_building_height_provenance_transparency():
    gj = json.loads((DATA_BLDG / "buildings_darjeeling.geojson").read_text(encoding="utf-8"))
    feats = gj["features"]
    assert len(feats) >= 1000
    allowed_sources = {"verified_height", "verified_levels", "estimated_category_default"}
    for f in feats:
        p = f["properties"]
        assert p["height_source"] in allowed_sources
        assert p["height_m"] >= 1.5
        assert p["area_m2"] >= 9.0
        assert p["plinth_drop_m"] >= 1.5


def test_landmarks_real_coordinates_and_elevations():
    data = json.loads((DATA_LM / "landmarks_darjeeling.json").read_text(encoding="utf-8"))
    lms = {l["id"]: l for l in data["landmarks"]}
    for required in ("darjeeling_station", "chowrasta", "batasia_loop", "ghoom", "observatory_hill", "peace_pagoda", "hmi"):
        assert required in lms, f"Missing landmark {required}"
        lm = lms[required]
        assert 27.00 <= lm["lat"] <= 27.07
        assert 88.23 <= lm["lon"] <= 88.28
        assert 1800.0 <= lm["elevation_m"] <= 2450.0
        assert lm["boundary_status"] in ("inside_provisional_boundary", "outside_provisional_boundary")


def test_terrain_chunk_continuity_no_seams():
    m = json.loads((GAME_DATA / "world_manifest.json").read_text(encoding="utf-8"))
    res = int(m["terrain_grid_resolution"])
    chunks_by_key = {(c["cx"], c["cz"]): c for c in m["chunks"]}
    checked_pairs = 0
    for (cx, cz), meta in list(chunks_by_key.items())[:80]:
        if (cx + 1, cz) in chunks_by_key:
            left = json.loads((GAME_DATA / meta["file"].replace("res://data/", "")).read_text(encoding="utf-8"))
            right = json.loads((GAME_DATA / chunks_by_key[(cx + 1, cz)]["file"].replace("res://data/", "")).read_text(encoding="utf-8"))
            for row in range(res):
                h_l = left["heights"][row * res + (res - 1)]
                h_r = right["heights"][row * res + 0]
                assert math.isclose(h_l, h_r, abs_tol=0.02), f"Seam gap at ({cx},{cz})->({cx+1},{cz}) row {row}: {h_l} vs {h_r}"
            checked_pairs += 1
    assert checked_pairs >= 20


def test_qc_report_exists():
    qc = json.loads((DATA_GEO / "qc_report.json").read_text(encoding="utf-8"))
    assert qc["terrain"]["chunks_total"] > 100
    assert qc["roads"]["drivable_segments"] > 50
    assert qc["buildings"]["footprints_total"] > 1000
    assert (ROOT / "docs" / "geographic-data" / "qc_report.md").exists()
