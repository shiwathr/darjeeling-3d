# Changelog

All notable changes to **DARJEELING 3D** are documented in this file.

## [Unreleased]

### Added
- St. Andrew's Church above the Mall, with steps up from the road, and St. Paul's School on its hill, from 3D models made for the game.
- A new way to move on foot: walking, running, sprinting, stepping back, sidestepping, jumping, falling and landing, with smooth starts, stops and turns. People climb kerbs and stairs up to 40 cm.
- The figure has knees and elbows and moves differently in each of these.
- JUMP and RUN buttons on foot. The camera also looks up and down, with its speed and direction in the menu.
- Getting into a car: the driver walks to the door and sits down. Getting out finds a free place beside the car. Works in Explore mode too.
- Real 3D models: a `.glb` file with the right name in `game/assets/models/` replaces the built-in car, landmark or plant. The names and rules are in the README there, and `tools/godot/check_models.gd` checks the files.
- 20 real hotels, cafes and shops can be entered. Each has a door with its name, steps from the road and a letter on the map (H, C, S).
- Hotels: take a room at reception, sleep, choose when to wake up, and the game is saved. Cafes: order and eat to run faster for a while. Shops: jackets, running shoes and snacks.
- Woods, leafy trees and bushes on open hillsides, drawn in one call for each kind and with simple shapes far away.

### Changed
- The Gas and Brake buttons on the screen work again, and let go when you get out of the car. Three button symbols that the fonts cannot draw are replaced.
- Hotels, cafes and shops can be entered again, and everything in them is free.
- Phones with sharp screens are no longer taken for tablets, which gave them small buttons and heavier graphics.
- On phones, every button is large enough for a thumb, and the controls step aside while a window is open.
- The main test suite matches the explore-only game.
- A more natural look: softer light, clouds, stars, haze that matches the sky, and Kanchenjunga as a real snow range instead of cones.
- People, animals and cars are rounded instead of made of boxes. Walkers move their arms and legs.
- Roads, stone walls, roofs, paving, gravel, grass, earth and plaster are real photographs from Poly Haven (free for any use), drawn at their real size.
- Hills, trees and walkers have the same colours on the web as on Android. The web version converted them twice and made them too dark.
- Landmark roofs are visible from outside.
- About 440 roadside buildings that were left out because their outline touched a road are now cut back and shown.
- On-screen joystick for walking and steering. A controller's left stick now walks too.
- Story mode, "Shadows of the Hills": a narrated opening and all eight missions of Act I (1980-1982), played as Aarav, Maya and Karan. The story, places and dialogue are in `game/data/story_missions.json`.
- Talking to people, hands-on jobs, film photographs, and choices the game remembers.
- Switch between the three leads in free roam (`Tab` or the SWITCH button).
- Get in and out of any parked car. Taking someone's car in front of a witness, or driving dangerously near people, brings the police.
- Police with a wanted level of 1 to 3 stars. Break their line of sight to lose them; fog, night and going on foot make hiding easier.
- Models placed in `game/assets/characters/` replace the simple figures without code changes.
- Taxi game: ten story trips in English and Nepali, with comfort, stars, tips, a garage and a leaderboard. It is now the main menu's first choice.
- Route guidance that follows the real road shape, with arrows on the road, and avoids doubling back at junctions.
- Phones in a browser get larger buttons, lower graphics, less traffic and a "turn your phone" hint. Graphics also step down by themselves when the frame rate stays low.
- An autopilot test that drives every trip with the real car physics.
- A loading screen with the percentage and time left, visible however the phone is held, and another while the town loads.

### Fixed
- People no longer run on the spot at some places far from the middle of the map.
- The camera stays outside buildings when following a person.
- A car's wheels no longer vanish when the driver gets out while they are still turning.
- Capital Hall stands beside the road, facing it. It no longer cuts into the house next door or sinks into the hill.
- People are no longer thrown into the air where a road is cut deep into the hill. Someone under the edge of a road steps up onto it.
- Where roads and footpaths overlap, the bigger road is on top and the smaller one goes smoothly under it. Slabs, walls and banks no longer lie across roads.
- Footpaths have the same height as the roads they touch, and people can stand on them.
- One jump at a time.
- The taxi's steering wheel and the driver's view are on the right, as in India, and its left and right indicators are no longer swapped.
- A taxi left at the roadside has its wheels.
- Plain houses no longer hide the Peace Pagoda, Ghoom station and the Municipality.
- White lines and gravel no longer run across the road at junctions, street lamps no longer float beside their posts, and walls no longer look bent at the corners.
- The TAXI sign no longer stays on other cars.
- Wind, rain, crickets and all short sounds are made once in the background and kept, so they no longer slow the game down. The engine is quiet while the game is paused.
- Touching the screen no longer searches the whole 3D world for buttons.
- The Android app plays the shared songs: it reads the admin's list, downloads a song once and keeps it. YouTube songs stay on the website. The app now asks for internet access.
- Phones: one joystick drives and walks, and one large button changes with the situation (punch, talk, get in, next, horn). The Menu can bring the other buttons back.
- Tapping the small map opens a large one that can be dragged and zoomed. The game waits meanwhile.
- The town no longer freezes the game while it loads: map pieces are built on a background thread (not on the web, which has no threads).
- Android: back button, pausing when another app opens, an app icon, and frame-rate, traffic and people limits for Low, Medium and High.
- Settings has "Show speed test numbers" for testing on real phones.
- On foot, the person faces where the joystick points instead of spinning, and the camera follows gently.
- Phone screens: large driving buttons under the thumbs, one Menu for everything else, and windows that cover the controls instead of mixing with them.
- Names in the town keep one readable size, never overlap, and no longer break up in the distance. The station and taxi signs can be read.
- Empty boxes where the fonts lacked a symbol, keyboard hints on phones, and unclear wording across all menus.
- Lists scroll when a finger drags them by a button.
- The owner's tools and email address no longer show to other players.
- People in story missions could start talking before you reached them.
- Whole buildings glowed white at night. Now only the windows light up.
- Night was too dark to see people, and sunset was far too red.
- Getting caught by the police restarted missions that have nothing to do with the police. It now only costs the fine.
- People walked straight between junctions, through houses and below the road. They now keep to the edge of the road and jump clear of cars.
- Road surfaces faced downwards: roads were invisible from above and cars drove on the ground beneath them.
- Roads met at different heights at most junctions, by up to 10 m. They now join level.
- Guardrails no longer block side roads, road shoulders are solid, and buildings that stood in a lane are left out.
- Traffic follows the road instead of cutting straight between junctions.

### Changed
- Player positions are saved every 2 seconds only while moving near other online players, otherwise every 12 seconds, to use less of the Firebase quota.
- Liveries now cost money; the one already in use stays owned.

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
