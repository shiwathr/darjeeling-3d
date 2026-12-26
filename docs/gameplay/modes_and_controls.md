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
- **Android**: Adaptive on-screen steer (`◀`/`▶`), `GAS`, `BRK`, `REV`, `P-BRK` handbrake toggle, plus utility buttons for camera, lights, indicators, weather, time, Taxi mode, zoom, and pause.

## Camera Modes
1. **First-person Cockpit**: Right-hand drive (India) interior with dashboard, gauge hood, rotating steering wheel, A-pillars, and windscreen.
2. **Third-person Chase**: Smooth velocity-aligned follow camera with raycast collision avoidance against steep walls and buildings.
3. **Cinematic**: Smooth orbiting hero view around the taxi.
