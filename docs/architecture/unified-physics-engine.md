# DARJEELING 3D — Unified Open-World Physics Engine

## Overview
DARJEELING 3D implements a unified, multi-entity physics architecture across both:
1. **Godot 4.8 Live Game (`game/scripts/`)** — exported to WebGL2 (`https://darjeeling-3d.vercel.app/`), Android, and Windows.
2. **Three.js + Rapier.js Modular Physics Engine (`tools/web/physics/`)** — with an interactive test sandbox (`tools/web/physics_sandbox.html`) and automated Node.js verification (`tools/web/physics/test_physics.mjs`).

## 1. Core Physics Manager
- **Godot:** `game/scripts/core/physics_manager.gd` (Autoload `PhysicsManager`)
- **Rapier.js:** `tools/web/physics/PhysicsManager.js`
- **Parameters:**
  - Gravity: `9.81 m/s^2`
  - Darjeeling Altitude: `2,042 m` ASL (`rho = 1.002 kg/m^3`)
  - Fixed Timestep: `60 Hz` (`dt = 1/60 s`) with accumulator & interpolation alpha
  - Spatial Hash Grid: `50 m x 50 m` cells for `O(1)` neighbor queries
  - Distance-Based Update Prioritization: `60 Hz` (`<80 m`), `30 Hz` (`80–160 m`), `15 Hz` (`160–260 m`), `SLEEP` (`>260 m`)
  - Surface Friction Table: `asphalt (1.00)`, `cobblestone (0.88)`, `gravel (0.72)`, `grass (0.68)`, `mud (0.52)`, `snow (0.42)` above `2,220 m` snowline, `water (0.35)` with rain scaling (`0.72x` asphalt, `0.62x` gravel)

## 2. Vehicle Dynamics
- **Godot:** `game/scripts/vehicles/vehicle_base.gd`
- **Rapier.js:** `tools/web/physics/VehiclePhysics.js`
- **Supported Classes (`VEHICLE_PRESETS` / `VEHICLE_SPECS`):**
  - `taxi` (Wagon-R Hill Taxi): `980 kg`, `3,400 N`, `95 km/h`
  - `jeep` (Bolero Mountain Jeep): `1,680 kg`, `5,200 N`, `105 km/h`
  - `bus` (Darjeeling Hill Bus): `7,800 kg`, `14,500 N`, `72 km/h`
  - `truck` (Cargo Hill Truck): `9,200 kg`, `16,800 N`, `68 km/h`
  - `motorcycle` (Himalayan Motorcycle): `210 kg`, `1,450 N`, `118 km/h`
- **Features:** 4-wheel raycast suspension, speed-sensitive Ackermann steering, 5-speed + reverse gearbox, hill-climb torque assist, downhill engine braking, longitudinal/lateral weight transfer, rollover detection, collision damage (`structural_integrity`), wet/gravel tyre friction, and water buoyancy.

## 3. Human Physics
- **Godot:** `game/scripts/avatars/human_movement.gd` + `avatar_controller.gd`
- **Rapier.js:** `tools/web/physics/HumanPhysics.js`
- **Features:** Capsule character controller, walk/run/sprint, jump/fall, climbing, stairs & slope normal scaling, foot-ground contact, body lean, sitting/standing, dynamic object pushing, water buoyancy, and ragdoll knockdown + recovery.

## 4. Dog & Cat Quadruped Physics
- **Godot:** `game/scripts/avatars/quadruped_physics.gd`
- **Rapier.js:** `tools/web/physics/DogPhysics.js` & `tools/web/physics/CatPhysics.js`
- **Dog Features:** 4-paw ground raycast sampling, slope pitch/roll alignment, walk/trot/run/jump/sit/lie-down gaits, tail counter-balance, traffic avoidance, and cat-chase/bark AI.
- **Cat Features:** Stalking, high feline pounce, wall/rooftop climbing, landing, tail balance, and dog-evasion onto rooftops.

## 5. Eagle 6-DOF Aerodynamic Flight (`EAGLE_001`)
- **Godot:** `game/scripts/avatars/eagle_aerodynamics.gd`
- **Rapier.js:** `tools/web/physics/EagleAerodynamics.js`
- **Physical Constants:** `mass = 4.6 kg`, `wing_area = 0.62 m^2`, `wing_span = 2.15 m`, `aspect_ratio = 7.45`, `Cd0 = 0.032`, `e = 0.82`, `max_thrust = 82 N`.
- **Aerodynamics:** Real lift (`L = 0.5 * rho * V^2 * S * Cl(alpha)` with 18° stall curve), parasitic + induced drag, wing-generated thrust, coordinated banking turns, Darjeeling thermal updrafts & ridge lift, turbulence, diving, take-off, landing, and perching, synchronized with `EAGLE_001.glb` skeletal animations (`Flap`, `Glide`, `Dive`, `TakeOff`, `Land`, `Perch`).

## 6. Unified AI & Verification
- **Godot AI:** `game/scripts/world/world_life_manager.gd`
- **Rapier.js AI:** `tools/web/physics/UnifiedAI.js`
- **Test Suites:**
  - `node tools/web/physics/test_physics.mjs` (`25 PASSED, 0 FAILED`, `~0.31 ms/step`)
  - `godot4 --headless --path game -s ../tests/run_physics_tests.gd`
  - `godot4 --headless --path game -s ../tests/run_godot_tests.gd`
