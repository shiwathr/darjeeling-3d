# Gameplay Modes & Controls

## Modes
- **Explore** (Free Drive): Unbounded exploration across Darjeeling Town with vehicle reset, time/weather cycling, and real geographic minimap.
- **Taxi Trips** (the main game): ten story trips with passengers who speak English and Nepali. See [Taxi Trips](#taxi-trips).
- **Driving Challenges**: Timed Hill Climb trials between iconic Darjeeling landmarks.
- **Parking Drill**: Precision stop inside a designated taxi bay using low speed and handbrake.

## Taxi Trips
Follow the green arrows, stop beside the passenger, drive them to their stop, then stop again. Trips open one at a time and can be replayed.

- **Fare**: fixed per trip. **Tip**: up to 50% more, scaled by comfort; halved if you arrive late.
- **Comfort**: starts at 100%. Bumps, driving over 55 km/h and resetting to the road lower it.
- **Stars**: one for finishing, one for comfort of 70% or more, one for arriving on time.
- **Garage**: spend earnings on three more liveries (₹300, ₹700, ₹1500).
- **Leaderboard**: the best payout of every trip added up, at most 1920. Needs Google sign-in and the current `firestore.rules`.

Trips, stops and passenger lines live in `game/data/taxi_trips.json`. If fares or the number of trips change, update the score limits in `firestore.rules` as well; a test checks they match.

## Controls
- **PC**: `WASD`/Arrows drive, `Space` handbrake, `C` camera switch, `F` headlights, `Q`/`E` indicators, `H` horn, `R` reset onto nearest road, `N` cycle time of day, `M` cycle weather (Clear / Misty Fog / Heavy Fog / Rain), `T` next taxi trip, `Esc` pause, Mouse Wheel chase camera distance.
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
