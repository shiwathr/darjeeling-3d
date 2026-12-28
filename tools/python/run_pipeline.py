#!/usr/bin/env python3
"""End-to-end runner for the DARJEELING 3D GIS pipeline."""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fetch_dem
import fetch_osm
import process_gis
import add_route_geometry
import level_junctions
import level_paths


def main() -> None:
    ap = argparse.ArgumentParser(description="DARJEELING 3D reproducible GIS pipeline")
    ap.add_argument("--skip-download", action="store_true", help="Reuse cached raw OSM & DEM files")
    ap.add_argument("--force", action="store_true", help="Re-download raw OSM & DEM files")
    args = ap.parse_args()

    if not args.skip_download:
        fetch_osm.fetch_all(force=args.force)
        fetch_dem.fetch_dem(force=args.force)
    process_gis.main()
    level_junctions.main()
    level_paths.main()
    add_route_geometry.main()
    print("=== DARJEELING 3D GIS PIPELINE COMPLETE ===")


if __name__ == "__main__":
    main()
