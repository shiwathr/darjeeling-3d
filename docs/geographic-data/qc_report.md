# Geographic Quality Control Report — DARJEELING 3D

Generated: `2026-12-26T00:50:56.797250+00:00`

## Summary
- **Source CRS**: `EPSG:4326` (WGS84)
- **Metric Processing CRS**: `EPSG:32645` (UTM Zone 45N)
- **Boundary Status**: **PROVISIONAL** (20.53 km²)
- **World Chunks**: 375 chunks of 250 m × 250 m (grid `25×25`, exact shared edges)
- **Elevation Range**: 1217.69 m to 2391.38 m (relief: 1173.69 m)
- **Origin Elevation**: 2080.66 m (`Central Darjeeling Town (OSM town node 3411073296, near Railway Station / Hill Cart Road)`)

## Road Network
- Total segments: **465** (143.14 km)
- Drivable segments: **187** (88.65 km)
- Pedestrian-only segments: **278** (excluded from vehicle routing)
- Navigation graph: **429** nodes, **454** edges
- Connected components: 5 (largest component: **87.9%** of nodes)
- Max drivable gradient: 37.34%

## Buildings
- Total footprints: **4927**
- Height provenance:
  - Verified OSM `height`: 1
  - Verified OSM `building:levels`: 14
  - Estimated category defaults (clearly labelled): 4912

## Landmarks
- Total: **30** (30 OSM-verified, 0 pending OSM tag verification)

| Landmark | Lat | Lon | Elev (m) | Status | Boundary |
|---|---|---|---|---|---|
| Darjeeling Railway Station | 27.037405 | 88.262872 | 2076.29 | `verified_osm_feature` | `inside_provisional_boundary` |
| Chowrasta | 27.044688 | 88.267737 | 2127.4 | `verified_osm_feature` | `inside_provisional_boundary` |
| Mall Road | 27.044862 | 88.267652 | 2127.72 | `verified_osm_feature` | `inside_provisional_boundary` |
| Batasia Loop | 27.01668 | 88.247097 | 2187.18 | `verified_osm_feature` | `inside_provisional_boundary` |
| Ghoom Railway Station | 27.011694 | 88.250317 | 2221.72 | `verified_osm_feature` | `inside_provisional_boundary` |
| Observatory Hill | 27.047511 | 88.267854 | 2164.43 | `verified_osm_feature` | `inside_provisional_boundary` |
| Japanese Peace Pagoda | 27.027571 | 88.259001 | 2223.48 | `verified_osm_feature` | `inside_provisional_boundary` |
| Himalayan Mountaineering Institute | 27.05837 | 88.253939 | 2087.11 | `verified_osm_feature` | `inside_provisional_boundary` |
| Padmaja Naidu Himalayan Zoological Park | 27.056836 | 88.255265 | 2078.74 | `verified_osm_feature` | `inside_provisional_boundary` |
| Darjeeling Municipality | 27.040537 | 88.265936 | 2118.52 | `verified_osm_feature` | `inside_provisional_boundary` |
| Gombu Rock | 27.057955 | 88.256243 | 1977.43 | `verified_osm_feature` | `inside_provisional_boundary` |
| Darjeeling | 27.038115 | 88.263061 | 2072.95 | `verified_osm_feature` | `inside_provisional_boundary` |

## Known Limitations
- Development boundary is explicitly provisional pending official Darjeeling Municipality polygon confirmation.
- Buildings without OSM height/levels tags use clearly labelled category-default estimated heights.
- Road widths without OSM width tags use classification defaults.
- DEM resolution is ~10m (zoom 14 Terrarium tiles); very steep narrow roadside cuttings and individual retaining walls require future survey refinement.
