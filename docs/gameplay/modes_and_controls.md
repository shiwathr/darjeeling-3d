# Gameplay Modes & Controls

## Modes
- **Free Drive**: Unbounded exploration across Darjeeling Town with vehicle reset, time/weather cycling, and real geographic minimap.
- **Taxi Mode**: Picks verified Darjeeling landmarks/nodes as pickup and drop-off points, computes A* route guidance on the real OSM road graph, displays a 3D beacon and minimap polyline, and awards fares in ₹ (INR).
- **Driving Challenges**: Timed Hill Climb trials between iconic Darjeeling landmarks.
- **Parking Drill**: Precision stop inside a designated taxi bay using low speed and handbrake.

## Controls
- **PC**: `WASD`/Arrows drive, `Space` handbrake, `C` camera switch, `F` headlights, `Q`/`E` indicators, `H` horn, `R` reset onto nearest road, `N` cycle time of day, `M` cycle weather (Clear / Misty Fog / Heavy Fog / Rain), `T` Taxi pickup, `Esc` pause, Mouse Wheel chase camera distance.
- **Game Controller (Xbox / PlayStation / Bluetooth)**:
  - `RT` / `R2`: Analog Accelerate · `LT` / `L2`: Analog Brake / Reverse
  - `Left Stick`: Analog Steering (precision curved response) · `Right Stick Y`: Chase Camera Zoom
  - `B` / `Circle`: Handbrake · `Y` / `Triangle`: Switch Camera · `X` / `Square`: Reset to Road
  - `LB` / `RB` (`L1` / `R1`): Left / Right Indicators · `L3` / `D-Pad Down`: Horn
  - `D-Pad Up`: Headlights · `D-Pad Left`: Weather · `D-Pad Right`: Time of Day
  - `Back` / `Share`: Taxi Mission · `Start` / `Options`: Pause Menu
- **Android / Touch Screen**:
  - **1-finger drag**: orbit camera (Chase/Cinematic) or pan map (Bird's-Eye View).
  - **2-finger pinch**: smooth zoom in/out.
  - **Tap in Build Mode**: place a new building on terrain or select an authored building to edit.
  - Adaptive on-screen buttons switch automatically between **Car** (`◀`/`▶`, `GAS`, `BRK`, `REV`, `P-BRK`) and **Avatars** (`◀`/`▶`/`GO`/`BACK`, plus `UP`/`DN` altitude for Eagle).

## Avatars & Unique Skills (`V` to cycle, `X` for Skill)
| Avatar | Physics & Role | Unique Skill (`X` / `SKILL`) |
|---|---|---|
| **Car (Himalayan Taxi)** | High-speed road driving, hill torque, lights, horn | **Turbo Horn** — burst impulse + horn pulse |
| **Man (Explorer)** | Grounded walking, climbs steps & pedestrian paths | **Sprint Leap** — speed burst & vault jump |
| **Dog (Bhutia Hill Dog)** | Fast agile quadruped, tight alleys | **Bark & Sense** — radar pulse + reveals Place Names |
| **Cat (Hill Town Cat)** | Low-gravity rooftop & retaining-wall parkour | **High Pounce** — super jump onto ledges/roofs |
| **Eagle (Golden Eagle)** | Free 3D soaring flight over Darjeeling ridges | **Thermal Boost** — rapid lift & glide surge |

## Digital Twin Tools
- **`G`**: Toggle **Bird's-Eye View** (aerial overview of Darjeeling Town).
- **`L`**: Toggle **3D Place Names** (OSM landmarks + major road names, auto-scaled in Bird's-Eye view).
- **`B`**: Toggle **Build / Edit Mode** (add/select/rotate/resize/flip roof/recolor/delete custom buildings tagged `user_authored_edit`, persisted to `user://darjeeling_edits.json` and exportable as JSON).

## Camera Modes
1. **First-person Cockpit**: Right-hand drive (India) interior with dashboard, gauge hood, rotating steering wheel, A-pillars, and windscreen (or avatar FPV).
2. **Third-person Chase**: Smooth velocity-aligned follow camera with drag orbit, pinch zoom, and raycast collision avoidance.
3. **Cinematic**: Smooth orbiting hero view around the active avatar/vehicle.
4. **Bird's-Eye**: High-altitude aerial overview for exploring geography, viewing place names, and placing/editing buildings.
