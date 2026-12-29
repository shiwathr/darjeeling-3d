# DARJEELING 3D

**Realistic Open-World Driving Simulator — V1.0**

**Play Online (Vercel Live WebGL2 Build):** https://darjeeling-3d.vercel.app  
**Source Repository:** https://github.com/shiwathr/darjeeling-3d  
*(Automatically rebuilt and deployed to Vercel on every push to `main` via `vercel.json` and `tools/vercel/build_web.sh`.)*

Geographically grounded 3D driving simulator based on **Darjeeling Town, West Bengal, India**, built with **Godot 4**, **Python GIS (GeoPandas / Shapely / PyProj / Rasterio)**, and **OpenStreetMap + AWS Terrain Tiles** elevation data.

## Quick Start

### 1. Run the Geographic Data Pipeline
```bash
python3 -m venv .venv
source .venv/bin/activate
pip install geopandas shapely pyproj rasterio numpy scipy requests pillow networkx pytest

# Acquire real OSM + DEM data and build game chunks (250 m × 250 m)
python tools/python/run_pipeline.py
```

### 2. Validate Geographic Data
```bash
pytest tests/geography -v
```

### 3. Open or Run in Godot 4
- Open `game/project.godot` in **Godot 4.8+** (or 4.3+ compatible).
- Press **F5** to launch the Main Menu (`scenes/main/main_menu.tscn`).
- Run headless verification tests:
```bash
godot4 --headless --path game -s ../tests/run_godot_tests.gd
# Walking, jumping, camera, touch, and getting in and out of cars
godot4 --headless --fixed-fps 60 --path game -s ../tests/run_character_tests.gd
# Drives every taxi trip with the real car physics; takes several minutes
godot4 --headless --fixed-fps 60 --path game -s ../tests/taxi_autopilot.gd
# Plays every story mission
godot4 --headless --fixed-fps 60 --path game -s ../tests/taxi_autopilot.gd -- --story=0
```

## Controls

### Windows PC
| Key | Action |
|---|---|
| `W` / `Up` | Accelerate |
| `S` / `Down` | Brake / Reverse |
| `A` / `D` or `Left` / `Right` | Steer |
| `Space` | Handbrake |
| `C` | Switch Camera (Cockpit / Chase / Cinematic) |
| `F` | Toggle Headlights |
| `Q` / `E` | Left / Right Indicator |
| `H` | Horn |
| `R` | Reset Vehicle onto Nearest Road |
| `N` / `M` | Cycle Time of Day / Weather (Fog & Rain) |
| `T` | Next Taxi Trip |
| `Esc` | Pause Menu |
| On foot: `WASD` / Arrows | Move, as seen from the camera |
| On foot: `Shift` / `Space` | Sprint / Jump |
| On foot: `Caps Lock` / hold `O` | Walk or run / Face ahead and sidestep |
| `E` | Get in or out, talk, go inside |

### Android
Adaptive on-screen touch controls are automatically enabled on mobile devices (and can be toggled in **Settings** for desktop testing).

## Key Features
- **Story**: "Shadows of the Hills", a crime drama set in 1980, played as three leads. See [Gameplay Modes](docs/gameplay/modes_and_controls.md).
- **Taxi Trips**: Ten story trips across the real town, with earnings, liveries and a leaderboard. See [Gameplay Modes](docs/gameplay/modes_and_controls.md).
- **Geographic Accuracy**: Source coordinates in WGS84 (`EPSG:4326`), metric processing in `EPSG:32645` (UTM Zone 45N), local origin centered in Darjeeling Town.
- **250 m × 250 m Chunk Streaming**: Dynamic terrain, roads, buildings, landmarks, and MultiMesh forest loading with no gaps.
- **Realistic Hill Driving**: Uphill torque, downhill engine braking, tight turning radius, speed-sensitive steering, suspension tuning, and wet/foggy road handling.
- **Transparent Data Provenance**: Every building height is explicitly marked `verified` or `estimated`, and the development boundary is marked `provisional` until confirmed by municipal records.

## Repository Layout
```text
darjeeling-3d/
├── game/          # Godot 4 project (scenes, scripts, assets)
├── data/          # Geographic datasets, roads, buildings, landmarks, config
├── tools/         # Python GIS pipeline, QGIS helpers, Blender scripts, validation
├── docs/          # Architecture, geographic-data, gameplay, testing, deployment
├── tests/         # Automated geography, vehicle, road, and performance tests
└── builds/        # Android and Windows export output directories
```

## Licensing & Attribution
Code is MIT licensed. OpenStreetMap data is `© OpenStreetMap contributors` (ODbL 1.0). See [ATTRIBUTION.md](ATTRIBUTION.md) for the complete dataset licence register.
