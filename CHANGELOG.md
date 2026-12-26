# Changelog

All notable changes to **DARJEELING 3D** are documented in this file.

## [0.1.0-alpha] - 2026-12-26

### Added
- Complete repository structure (`game/`, `data/`, `tools/`, `docs/`, `tests/`, `builds/`).
- Automated Python GIS pipeline (`tools/python/`) using GeoPandas, Shapely, PyProj, Rasterio, NetworkX, and NumPy:
  - Acquires OpenStreetMap road, building, landmark, natural, and infrastructure datasets.
  - Acquires real Terrain Tiles (Terrarium RGB DEM) from AWS Open Data.
  - Reprojects from WGS84 (`EPSG:4326`) to UTM Zone 45N (`EPSG:32645`) and transforms to a local metric game origin.
  - Builds road connectivity graph, computes road elevation profiles, gradients, and curvatures.
  - Splits world into 250 m × 250 m spatial chunks with seamless overlap metadata.
  - Labels estimated vs. verified building heights transparently.
  - Generates JSON/Markdown Quality Control report and dataset provenance manifest.
- Godot 4.8 project (`game/`) with Mobile renderer tuned for mid-range Android & Windows PC.
- Dynamic chunk streaming world loader (`world_streamer.gd`) generating terrain heightfields, collision shapes, procedural roads with shoulders/markings/retaining walls, Himalayan hill-town buildings, landmarks, and MultiMesh forest vegetation.
- Modular vehicle framework with Wagon R-inspired Indian hatchback taxi (`taxi_wagon.tscn`), 5-speed + reverse gearbox, mountain-road torque/braking physics, lighting (headlights, brake lights, reverse lights, indicators), horn, and cockpit interior.
- Three camera modes: First-person cockpit, Third-person chase with collision avoidance, Cinematic orbit/roadside shots.
- Environmental controller: Sunrise, Day, Sunset, Night, Darjeeling fog density presets, rain particles, wet road roughness, street lights.
- Gameplay modes: Free Drive, Taxi Mode (real road-graph A* routing, fare & trip completion), Challenges (hill climb, downhill control, hairpin trial), Parking zones.
- Extensible road-graph AI traffic manager.
- Main menu, settings (Low/Medium/High graphics presets), pause menu, save/load system.
- Adaptive HUD with speedometer, gear indicator, real geographic minimap, PC keyboard controls, and Android touch controls.
- Blender Python generator script (`tools/blender/generate_taxi_model.py`) for exporting/refining the original taxi mesh.
- Automated GIS test suite (`tests/geography/`) and Godot headless validation suite (`tests/vehicles/`, `tests/roads/`, `tests/performance/`).
- Architecture, GIS pipeline, gameplay, testing, and deployment documentation.
