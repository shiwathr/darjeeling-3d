# Testing & Verification Plan

## Automated Checks
1. **GIS & Data Quality (`pytest tests/geography -v`)**
   - CRS validation (`EPSG:4326` → `EPSG:32645`) and provenance metadata.
   - Road graph connectivity & strict exclusion of pedestrian-only ways from drivable graph.
   - Transparent building height provenance tags (`verified_height`, `verified_levels`, `estimated_category_default`).
   - Real Darjeeling landmark WGS84 & elevation bounds check.
   - Exact shared-edge elevation continuity across neighboring 250 m terrain chunks (no loading gaps).
   - QC report presence and completeness.

2. **Godot 4 Headless Engine Suite (`godot4 --headless --path game -s ../tests/run_godot_tests.gd`)**
   - `WorldDatabase` loads manifest, chunks, landmarks, minimap roads.
   - `RoutePlanner` A* computes valid routes between real Darjeeling landmarks.
   - `main_menu.tscn` & `world.tscn` instantiate without errors.
   - `WorldStreamer` loads surrounding chunks around spawn.
   - `VehicleBase` throttle acceleration, steering angle, braking/handbrake, headlights, and indicator overrides.
   - `CameraRig` cycles Cockpit → Chase → Cinematic cleanly.
   - `EnvironmentController` time & weather transitions.
   - `SaveManager` JSON persistence round-trip.

   - On-screen joystick, pedals and buttons with several fingers, and their size and place on four screen shapes.
   - Hotels, cafes and shops: the door, paying, sleeping and eating.
   - Roads, trees, landmarks and models: nothing overlaps, and the ground is solid.

3. **Explore Suite (`godot4 --headless --path game -s ../tests/run_explore_tests.gd`)**
   - Main menu, HUD, the four characters, motorcycles, wildlife and roofs.
   - St. Andrew's Church and St. Pauls School stand clear of roads and houses.

## Manual Platform Checklist (Pre-Release)
- [ ] Windows PC 60 FPS soak test on High preset.
- [ ] Mid-range Android 30+ FPS test on Medium/Low presets (ETC2/ASTC textures, touch ergonomics).
- [ ] Visual driving test along Hill Cart Road → Darjeeling Railway Station → Chowrasta approach → Batasia Loop → Ghoom.
- [ ] On a real phone: walk and look around with two thumbs, hold and tap RUN, jump, take the stairs, get in and out of the car.
- [ ] Verify retaining walls and building plinths on steep slopes under heavy fog and rain.
