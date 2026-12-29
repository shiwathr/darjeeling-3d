# Gameplay Modes & Controls

## Modes
- **Explore** (Free Drive): Unbounded exploration across Darjeeling Town with vehicle reset, time/weather cycling, and real geographic minimap.
- **Taxi Trips** (the main game): ten story trips with passengers who speak English and Nepali. See [Taxi Trips](#taxi-trips).
- **Story**: "Shadows of the Hills", set in 1980. See [Story](#story).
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

## Story
The first mission of each lead (Aarav, Maya and Karan) is open from the start. The 1981 missions open when all three are done, then 1982. Play them from the main menu, or choose "Free roam" and go to the yellow marker.

- **Action button** (`E`, controller `A`, or on screen): talk, go to the next line, take a photo, repair, pick up. Beside a car it gets in or out.
- **Photos**: stand 3 to 16 m away and face the subject.
- **Choices** are saved. They change later lines and hidden relationship values from 0 to 100, and replaying a mission replaces the old choice.
- **Switching leads**: `Tab` or the SWITCH button, in free roam. Each lead waits where you left them until you leave story mode. Money is shared for now.

- **Get in / out**: `E`, controller `A`, or the on-screen button. The car has to be nearly still.
- **Any parked car** can be taken. If someone within 25 m sees it, you get a star.
- **Dangerous driving** (over 30 km/h right beside people) also earns a star. People jump clear and are never hurt.
- **Losing the police**: stay out of their sight for 9, 12 or 15 seconds with 1, 2 or 3 stars. The stars blink while you are hidden. Fog, rain, night with the lights off, and going on foot all help. Getting caught costs a fine. It only ends the mission when that mission is about escaping the police.
- **Getting caught**: a jeep close by while you are slow or on foot fills the red bar. It costs ₹50 per star and fails the mission.
- **Money** is shared with the taxi game. Taxi trips can be driven as a side job from free roam.
- Story mode is single-player and sends nothing to Firebase.

The story is data: characters, dialogue, places, choices and rewards are in `game/data/story_missions.json`. Longer chases and races are kept in the drafts for later acts, in `tests/data/story_drafts.json`. For character models see `game/assets/characters/README.md`.

## Controls
- **On foot, PC**: `WASD`/Arrows move as seen from the camera, `Shift` sprint, `Space` jump, `Caps Lock` switches between walking and running, hold `O` to keep facing ahead and sidestep, mouse drag looks around, `E` gets in and out of a car or talks.
- **On foot, phone**: push the joystick a little to walk and fully to run. Hold `RUN` to sprint, or tap it to keep sprinting until you stop. `JUMP` jumps. Drag anywhere on the free part of the screen to look around, up and down too, while the other thumb walks. Pinch to zoom. The big button shows what is possible: `GET IN`, `TALK`, `GO IN`, `PUNCH`.
- **Camera speed** and up/down inversion are in the menu.
- **PC**: `WASD`/Arrows drive, `Space` handbrake, `C` camera switch, `F` headlights, `Q`/`E` indicators, `H` horn, `R` reset onto nearest road, `N` cycle time of day, `M` cycle weather (Clear / Misty Fog / Heavy Fog / Rain), `T` next taxi trip, `Esc` pause, Mouse Wheel chase camera distance.
- **Game Controller (Xbox / PlayStation / Bluetooth)**:
  - `RT` / `R2`: Analog Accelerate · `LT` / `L2`: Analog Brake / Reverse
  - `Left Stick`: Analog Steering, or walking when on foot · `Right Stick`: Look around (zoom in Bird's-Eye View)
  - `B` / `Circle`: Handbrake · `Y` / `Triangle`: Switch Camera · `X` / `Square`: Reset to Road
  - `LB` / `RB` (`L1` / `R1`): Left / Right Indicators · `L3` / `D-Pad Down`: Horn
  - `D-Pad Up`: Headlights · `D-Pad Left`: Weather · `D-Pad Right`: Time of Day
  - `Back` / `Share`: Taxi Mission · `Start` / `Options`: Pause Menu
- **Android / Touch Screen**:
  - **1-finger drag**: orbit camera (Chase/Cinematic) or pan map (Bird's-Eye View).
  - **2-finger pinch**: smooth zoom in/out.
  - **Tap in Build Mode**: place a new building on terrain or select an authored building to edit.
  - A **joystick** on the left steers the car or walks: see "On foot, phone". The buttons on the right change between car (`GAS`, `BRK`, `REV`, `P-BRK`) and on foot (`RUN`, `JUMP`), and can be held while steering.

## Avatars & Unique Skills (`V` to cycle, `X` for Skill)
| Avatar | Physics & Role | Unique Skill (`X` / `SKILL`) |
|---|---|---|
| **Car (Himalayan Taxi)** | High-speed road driving, hill torque, lights, horn | **Turbo Horn** — burst impulse + horn pulse |
| **Man (Explorer)** | Grounded walking, climbs steps & pedestrian paths | **Sprint Leap** — speed burst & vault jump |
| **Dog (Bhutia Hill Dog)** | Fast agile quadruped, tight alleys | **Bark & Sense** — radar pulse + reveals Place Names |
| **Cat (Hill Town Cat)** | Low-gravity rooftop & retaining-wall parkour | **High Pounce** — super jump onto ledges/roofs |
| **Eagle (Golden Eagle)** | Free 3D soaring flight over Darjeeling ridges | **Thermal Boost** — rapid lift & glide surge |

## How a person moves (for developers)
| Part | Does |
|---|---|
| `avatars/avatar_controller.gd` | Reads keys, joystick and gamepad into one direction. Still moves the animals itself |
| `avatars/human_movement.gd` | Speed, turning, jumping, falling, steps and slopes. Signals `state_changed` and `landed` |
| `avatars/character_model.gd` | Shows a `.glb` model and picks its clip, or the stand-in figure |
| `avatars/human_animator.gd` | Poses the stand-in figure's joints |
| `avatars/vehicle_entry.gd` | `ON_FOOT`, `ENTERING_VEHICLE`, `DRIVING`, `EXITING_VEHICLE`, `PAUSED`: the walk to the door, sitting down, and a safe place to get out |
| `cameras/camera_rig.gd` | The camera for people, animals and cars |

Speeds, jump, step height (0.4 m) and steepest slope (50°) are exported properties at the top of `human_movement.gd`. Missions use `AvatarManager.exit_vehicle()`, which is instant. The buttons use `exit_vehicle(true)`, which shows the driver getting out.

## Digital Twin Tools
- **`G`**: Toggle **Bird's-Eye View** (aerial overview of Darjeeling Town).
- **`L`**: Toggle **3D Place Names** (OSM landmarks + major road names, auto-scaled in Bird's-Eye view).
- **`B`**: Toggle **Build / Edit Mode** (add/select/rotate/resize/flip roof/recolor/delete custom buildings tagged `user_authored_edit`, persisted to `user://darjeeling_edits.json` and exportable as JSON).

## Camera Modes
1. **First-person Cockpit**: Right-hand drive (India) interior with dashboard, gauge hood, rotating steering wheel, A-pillars, and windscreen (or avatar FPV).
2. **Third-person Chase**: Smooth velocity-aligned follow camera with drag orbit and tilt with limits, pinch zoom, and a ball-shaped collision check that keeps it out of buildings and hills.
3. **Cinematic**: Smooth orbiting hero view around the active avatar/vehicle.
4. **Bird's-Eye**: High-altitude aerial overview for exploring geography, viewing place names, and placing/editing buildings.
