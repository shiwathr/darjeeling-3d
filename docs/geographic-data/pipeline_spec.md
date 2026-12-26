# Geographic Data Pipeline Specification

## Reproducible Pipeline
Run end-to-end:
```bash
python tools/python/run_pipeline.py
```
Reuse already-downloaded raw data:
```bash
python tools/python/run_pipeline.py --skip-download
```

## Stages
1. **`fetch_osm.py`**: Queries Overpass API (with automatic mirror fallback) for roads, buildings, landmarks, railways, natural/landuse polygons, waterways, and retaining walls within the provisional Darjeeling Town bounding polygon.
2. **`fetch_dem.py`**: Downloads AWS Open Data / Tilezen Terrarium RGB PNG tiles at zoom 14 (~9.5 m/px at 27°N), sanitizes any void/negative edge pixels, mosaics, and reprojects to `EPSG:32645` GeoTIFF at 10 m resolution.
3. **`process_gis.py`**:
   - Validates and repairs invalid geometries via `shapely.validation.make_valid`.
   - Reprojects all vectors from `EPSG:4326` to `EPSG:32645`.
   - Densifies road polylines (≤ 12 m spacing), samples DEM bilinearly, applies Gaussian smoothing + 20% local grade limiter on drivable roads to eliminate raw DEM cut-and-fill cliff spikes.
   - Separates drivable road classes from pedestrian-only classes (`pedestrian`, `footway`, `steps`, `path`).
   - Builds exact topological `networkx` road connectivity graph split at shared OSM junction nodes.
   - Classifies buildings and transparently tags height provenance (`verified_height`, `verified_levels`, `estimated_category_default`).
   - Resolves named Darjeeling landmarks against live OSM features and records `inside_provisional_boundary` / `outside_provisional_boundary`.
   - Tiles the world into **250 m × 250 m** chunks with exact shared borders.
   - Emits `data/geographic/qc_report.json` and `docs/geographic-data/qc_report.md`.

## Attribution & Boundary Notice
- OpenStreetMap vectors: `© OpenStreetMap contributors` under **ODbL 1.0**.
- Elevation raster: **AWS Open Data / Mapzen Tilezen Terrain Tiles** (SRTM/GMTED2010).
- Boundary status: **PROVISIONAL** bounding polygon pending official Darjeeling Municipality confirmation.
