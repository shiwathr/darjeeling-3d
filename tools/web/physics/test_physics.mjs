/**
 * Automated Verification Suite for DARJEELING 3D Unified Open-World Physics Engine (Rapier.js).
 * Tests Core PhysicsManager, VehiclePhysics (5 presets), HumanPhysics, DogPhysics,
 * CatPhysics, EagleAerodynamics, Environment Physics, and UnifiedAI interactions.
 */
import assert from "node:assert/strict";
import RAPIER from "@dimforge/rapier3d-compat";
import { PhysicsManager, COLLISION_GROUPS } from "./PhysicsManager.js";
import { VehiclePhysics, VEHICLE_PRESETS } from "./VehiclePhysics.js";
import { HumanPhysics } from "./HumanPhysics.js";
import { DogPhysics } from "./DogPhysics.js";
import { CatPhysics } from "./CatPhysics.js";
import { EagleAerodynamics } from "./EagleAerodynamics.js";
import { UnifiedAI } from "./UnifiedAI.js";

await RAPIER.init();

let passed = 0;
let failed = 0;
function check(name, cond, detail = "") {
  if (cond) {
    passed++;
    console.log(`  [PASS] ${name}${detail ? " — " + detail : ""}`);
  } else {
    failed++;
    console.error(`  [FAIL] ${name}${detail ? " — " + detail : ""}`);
  }
}

const pm = new PhysicsManager(RAPIER);

// Build sloped Darjeeling mountain test arena:
// - Flat plaza + 10-degree sloped mountain road + building + rock + water pond + wind zone + dynamic crate
pm.createStaticBox({ x: 0, y: -0.5, z: 0 }, { x: 80, y: 0.5, z: 80 }, { x: 0, y: 0, z: 0 }, COLLISION_GROUPS.TERRAIN, 0.9);
pm.createStaticBox({ x: 0, y: 2.6, z: 32 }, { x: 6, y: 0.4, z: 18 }, { x: -0.1745, y: 0, z: 0 }, COLLISION_GROUPS.ROAD, 1.0); // ~10 deg ramp
pm.createStaticBox({ x: -12, y: 3.0, z: 6 }, { x: 3.5, y: 3.0, z: 3.5 }, { x: 0, y: 0, z: 0 }, COLLISION_GROUPS.BUILDING, 0.8);
const rockBody = pm.createStaticBox({ x: 14, y: 1.5, z: 8 }, { x: 2.0, y: 1.5, z: 2.0 }, { x: 0, y: 0, z: 0 }, COLLISION_GROUPS.TERRAIN, 0.9);
const crateBody = pm.createDynamicProp({ x: 2, y: 1.0, z: 2 }, { x: 0.5, y: 0.5, z: 0.5 }, 250);
pm.registerWindZone({ x: 0, y: 25, z: -10 }, 60, { x: 3.5, y: 0, z: 1.2 }, 3.8);
pm.registerWaterZone({ x: 22, y: 0, z: 0 }, 10, 1.2);
pm.registerPerchPoint({ x: 14, y: 3.0, z: 8 }, "Mountain Rock");
pm.registerRooftopPoint({ x: -12, y: 6.0, z: 6 }, "Darjeeling Roof");

console.log("=== 1. Core PhysicsManager & Environment ===");
check("Air density at Darjeeling altitude", Math.abs(pm.airDensity - 1.002) < 0.01, `rho=${pm.airDensity}`);
pm.setRaining(false);
const dryAsphalt = pm.getEffectiveFriction("asphalt");
pm.setRaining(true);
const wetAsphalt = pm.getEffectiveFriction("asphalt");
pm.setRaining(false);
check("Rain reduces asphalt friction", wetAsphalt < dryAsphalt, `dry=${dryAsphalt}, wet=${wetAsphalt.toFixed(2)}`);
const snowFriction = pm.getEffectiveFriction("grass", 2350);
check("Snowline switches grass to snow friction", snowFriction < 0.5, `snow=${snowFriction}`);
const windAtPeak = pm.getWindAt({ x: 0, y: 30, z: -10 });
const updraft = pm.getThermalUpdraftAt({ x: 0, y: 25, z: -10 });
check("Wind & thermal updraft active", windAtPeak.x > 2.0 && updraft > 2.0, `windX=${windAtPeak.x.toFixed(2)}, updraft=${updraft.toFixed(2)}`);
const buoy = pm.computeBuoyancyForce({ x: 22, y: 0.4, z: 0 }, 0.5, 1.0, { x: 2, y: -1, z: 0 });
check("Water buoyancy & drag active", buoy.y > 0 && buoy.x < 0, `buoyY=${buoy.y.toFixed(1)}`);

console.log("=== 2. Vehicle Physics (5 Presets) ===");
const taxi = new VehiclePhysics(pm, "taxi_1", "taxi", { x: 0, y: 2.0, z: -8 });
for (let i = 0; i < 60; i++) pm.step(1 / 60, (dt) => taxi.step(dt, { throttle: 0, brake: 0, steer: 0, handbrake: false }, "asphalt"));
let vSnap = taxi.step(1 / 60, { throttle: 0, brake: 0, steer: 0, handbrake: false }, "asphalt");
check("Taxi suspension settles on ground", vSnap.groundedWheels === 4, `grounded=${vSnap.groundedWheels}/4`);

for (let i = 0; i < 120; i++) pm.step(1 / 60, (dt) => taxi.step(dt, { throttle: 1.0, brake: 0, steer: 0.15, handbrake: false }, "asphalt"));
vSnap = taxi.step(1 / 60, { throttle: 1.0, brake: 0, steer: 0.15, handbrake: false }, "asphalt");
check("Taxi accelerates & shifts gears", vSnap.speedKmh > 20 && vSnap.gear >= 2, `speed=${vSnap.speedKmh.toFixed(1)} km/h, gear=${vSnap.gear}`);

for (let i = 0; i < 90; i++) pm.step(1 / 60, (dt) => taxi.step(dt, { throttle: 0, brake: 1.0, steer: 0, handbrake: false }, "asphalt"));
const brakedSnap = taxi.step(1 / 60, { throttle: 0, brake: 1.0, steer: 0, handbrake: false }, "asphalt");
check("Taxi braking slows vehicle", brakedSnap.speedKmh < vSnap.speedKmh * 0.5, `afterBrake=${brakedSnap.speedKmh.toFixed(1)} km/h`);

for (const key of Object.keys(VEHICLE_PRESETS)) {
  const veh = new VehiclePhysics(pm, `veh_${key}`, key, { x: -20 + Object.keys(VEHICLE_PRESETS).indexOf(key) * 6, y: 1.5, z: -20 });
  for (let i = 0; i < 75; i++) pm.step(1 / 60, (dt) => veh.step(dt, { throttle: 0.8, brake: 0, steer: 0, handbrake: false }, "gravel"));
  check(`Preset '${key}' (${veh.spec.label}) simulates`, veh.speedKmh > 1.0, `mass=${veh.spec.mass}kg, speed=${veh.speedKmh.toFixed(1)} km/h`);
}

console.log("=== 3. Human Physics ===");
const human = new HumanPhysics(pm, "human_1", { x: 2, y: 2.0, z: 0 });
for (let i = 0; i < 40; i++) pm.step(1 / 60, (dt) => human.step(dt, { moveX: 0, moveZ: 0 }));
let hSnap = human.step(1 / 60, { moveX: 0, moveZ: 1, sprint: true });
check("Human grounded & sprints", hSnap.isGrounded && hSnap.state === "SPRINT", `state=${hSnap.state}`);
hSnap = human.step(1 / 60, { moveX: 0, moveZ: 0, jump: true });
check("Human jump impulse", hSnap.state === "JUMP" && hSnap.vel.y > 4.0, `vy=${hSnap.vel.y.toFixed(2)}`);
human.interactWithObject(crateBody, 220);
pm.step(1 / 60);
check("Human pushes dynamic crate", Math.hypot(crateBody.linvel().x, crateBody.linvel().z) > 0.1);
human.triggerRagdoll({ x: 40, y: 120, z: 0 }, 1.0);
pm.step(1 / 60, (dt) => human.step(dt));
check("Human ragdoll activates", human.isRagdoll && human.state === "RAGDOLL");
human.recoverFromRagdoll();
check("Human recovers from ragdoll", !human.isRagdoll && human.state === "IDLE");

console.log("=== 4. Dog Physics ===");
const dog = new DogPhysics(pm, "dog_1", { x: 5, y: 2.0, z: 0 });
for (let i = 0; i < 40; i++) pm.step(1 / 60, (dt) => dog.step(dt));
let dSnap = dog.step(1 / 60, { moveX: 0.5, moveZ: 0.8, sprint: true });
check("Dog 4-paw contact & run gait", dSnap.pawContacts === 4 && dSnap.gait === "RUN", `paws=${dSnap.pawContacts}, gait=${dSnap.gait}`);
for (let i = 0; i < 30; i++) dSnap = dog.step(1 / 60, { moveX: 0, moveZ: 0, sit: true });
check("Dog sit & tail balance", dSnap.gait === "SIT");

console.log("=== 5. Cat Physics ===");
const cat = new CatPhysics(pm, "cat_1", { x: -12, y: 1.5, z: 2.2 });
for (let i = 0; i < 40; i++) pm.step(1 / 60, (dt) => cat.step(dt));
let cSnap = cat.step(1 / 60, { moveX: 0, moveZ: 0.3 });
check("Cat stalking gait", cSnap.gait === "STALK", `gait=${cSnap.gait}`);
cSnap = cat.step(1 / 60, { moveX: 0, moveZ: 0, jump: true });
check("Cat high feline pounce", cSnap.gait === "JUMP" && cSnap.vel.y > 7.5, `vy=${cSnap.vel.y.toFixed(2)}`);

console.log("=== 6. Eagle 6-DOF Aerodynamic Flight ===");
const eagle = new EagleAerodynamics(pm, "eagle_1", { x: 0, y: 28, z: -10 });
eagle.triggerTakeoff();
let eSnap;
for (let i = 0; i < 90; i++) {
  eSnap = eagle.step(1 / 60, { throttle: 0.65, turn: 0.4, climb: 0.15, sprint: false, perch: false });
}
check("Eagle generates real lift & thrust", eSnap.liftN > 10 && eSnap.airspeed > 8.0, `lift=${eSnap.liftN.toFixed(1)}N, airspeed=${eSnap.airspeed.toFixed(1)}m/s, state=${eSnap.state}`);
const diveSnap = eagle.step(1 / 60, { throttle: 0, turn: 0, climb: -0.8, sprint: false, perch: false });
check("Eagle diving state & animation sync", diveSnap.state === "DIVING" && diveSnap.anim === "Dive", `anim=${diveSnap.anim}`);

console.log("=== 7. Unified AI & Performance ===");
const ai = new UnifiedAI(pm);
ai.addAgent("human", human, { x: 2, y: 2, z: 0 });
ai.addAgent("dog", dog, { x: 5, y: 2, z: 0 });
ai.addAgent("cat", cat, { x: -12, y: 2, z: 2 });
ai.addAgent("eagle", eagle, { x: 0, y: 28, z: -10 });

const tStart = performance.now();
for (let f = 0; f < 180; f++) {
  pm.step(1 / 60, (dt) => {
    ai.step(dt, { x: 0, y: 0, z: 0 }, f);
  });
}
const elapsedMs = performance.now() - tStart;
const avgStepMs = elapsedMs / 180;
const stats = pm.getStats();
check("Unified AI + 180 fixed steps (<5ms/step)", avgStepMs < 5.0, `avgStep=${avgStepMs.toFixed(3)}ms, entities=${stats.totalEntities}, cells=${stats.gridCells}`);

console.log(`\n=== RESULT: ${passed} PASSED, ${failed} FAILED ===`);
if (failed > 0) process.exit(1);
