# Data Attribution & Licence Register

DARJEELING 3D complies with open geographic data licensing and does **not** use
unauthorized scraping of proprietary imagery or 3D assets.

## Geographic Datasets

| Dataset | Source | License | Usage | Provenance Status |
|---|---|---|---|---|
| Road network, building footprints, landmarks, landuse, natural features | [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (via Overpass API / Nominatim) | [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/) | Vector centrelines, footprints, POIs, landcover, graph navigation | Real OSM data (acquisition date recorded in `data/geographic/dataset_manifest.json`) |
| Digital Elevation Model (DEM) | [Mapzen / Tilezen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) on AWS Open Data (`elevation-tiles-prod/terrarium`), blending SRTM / GMTED2010 / open elevation sources | Open public dataset (see AWS Terrain Tiles attribution notice below) | Terrain heightfield, road elevation profiling, slope/gradient calculation | Real elevation tiles (acquisition date & zoom recorded in `data/geographic/dataset_manifest.json`) |
| Darjeeling Town Development Boundary | Explicitly provisional WGS84 bounding polygon covering central Darjeeling Town & key nearby landmarks unless replaced with an official municipal polygon | Project metadata (non-official boundary) | Clipping and spatial chunking | **Provisional** — requires municipal administrator confirmation |

## Required Attributions

- **OpenStreetMap**: `© OpenStreetMap contributors` — Data available under the Open Database License (ODbL).
- **AWS / Tilezen Terrain Tiles**:
  - SRTM data courtesy of the U.S. Geological Survey / NASA.
  - GMTED2010 data courtesy of the U.S. Geological Survey.
  - Terrain Tiles hosted on Amazon Web Services (`https://registry.opendata.aws/terrain-tiles/`).
- **Engine**: Built with [Godot Engine 4](https://godotengine.org/) (MIT License).
- **Fonts**: a symbol subset of [DejaVu Sans](https://dejavu-fonts.github.io/) (Bitstream Vera / DejaVu licence) and [Noto Sans Devanagari](https://github.com/notofonts/devanagari) (SIL OFL 1.1). Licence texts are in `game/assets/fonts/`.
- **3D Vehicle & Architecture**: Original procedural models inspired by locally recognizable Himalayan hill-town architecture and Indian hatchback taxis. No manufacturer logos, trademarks, or proprietary 3D models are included.
