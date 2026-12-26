# DARJEELING 3D — System Architecture

## High-Level Design
DARJEELING 3D separates **offline reproducible GIS processing** from **real-time Godot 4 rendering & vehicle simulation**.

```mermaid
flowchart LR
    OSM["OpenStreetMap (ODbL 1.0)"] --> PY["Python GIS Pipeline (tools/python/)"]
    DEM["AWS Terrain Tiles (Terrarium RGB)"] --> PY
    PY --> DB["Master GeoJSON + QC Report (data/)"]
    PY --> CHUNKS["250 m Chunks + Road Graph (game/data/)"]
    CHUNKS --> WDB["WorldDatabase Autoload"]
    WDB --> STREAM["WorldStreamer (Terrain, Roads, Buildings, Trees)"]
    WDB --> RP["RoutePlanner (A* Navigation)"]
    WDB --> MM["MinimapControl"]
    RP --> MIS["MissionManager (Taxi / Challenges / Parking)"]
    RP --> TRF["TrafficManager (AI Vehicles)"]
    STREAM --> TAXI["TaxiWagon (VehicleBody3D)"]
    TAXI --> CAM["CameraRig (Cockpit / Chase / Cinematic)"]
    TAXI --> HUD["GameHUD (PC + Android Touch)"]
```

## Coordinate System Contract
| Layer | CRS / Frame | Units | Axis Mapping |
|---|---|---|---|
| Source acquisition | `EPSG:4326` (WGS84) | Degrees | `(lat, lon)` |
| GIS processing | `EPSG:32645` (UTM Zone 45N) | Metres | `(Easting, Northing, Elev)` |
| Godot 4 runtime | Local game origin (`origin_wgs84` near Railway Station) | Metres | `+X = East`, `-Z = North`, `+Y = Up` |

## Autoload Singletons
- `GameConfig` — active mode, vehicle catalogue, livery paints, graphics preset, time/weather state, platform detection.
- `SaveManager` — JSON persistence (`user://darjeeling_save.json`) for position, heading, road, trips, earnings, challenge times.
- `GraphicsManager` — `Low` / `Medium` / `High` presets scaling render resolution, shadows, draw distance, MSAA, chunk radius, and vegetation density.
- `AudioManager` — procedural engine RPM synthesizer, dual-tone horn, and rain ambience (zero missing external asset risk).
- `WorldDatabase` — full Darjeeling geographic metadata independent of currently loaded chunks.
- `RoutePlanner` — A* pathfinder on the real drivable OSM road network.

## Streaming & Memory Strategy (Mid-Range Android First)
- Seamless **250 m × 250 m** chunks with exact shared heightfield border vertices (`25×25` grid).
- Road segments are assigned exclusively to the chunk containing their midpoint to prevent double-rendering or z-fighting.
- Maximum **2 chunks loaded per frame** during movement; immediate `3×3` neighborhood loaded synchronously on spawn.
- Shared `MaterialLibrary` keeps draw calls low across buildings, roads, walls, and roofs.
- Vegetation uses `MultiMeshInstance3D` per chunk scaled by graphics preset.
