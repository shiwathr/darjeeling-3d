/**
 * Separate 6-DOF Aerodynamic Flight Simulation for Himalayan Eagle (EAGLE_001).
 * Uses real Lift, Induced + Parasitic Drag, Gravity, Wing-Generated Thrust,
 * Pitch/Roll/Yaw, Darjeeling Wind, Thermal Updrafts, Turbulence, Take-off, Landing, and Perching.
 * Synchronizes flight states with EAGLE_001 GLB skeletal animations.
 */
import { COLLISION_GROUPS, makeInteractionGroups } from "./PhysicsManager.js";

export class EagleAerodynamics {
  constructor(physicsManager, id = "eagle_1", startPos = { x: 0, y: 24, z: -12 }) {
    this.pm = physicsManager;
    this.RAPIER = physicsManager.RAPIER;
    this.id = id;

    // Himalayan Golden Eagle physical constants
    this.mass = 4.6;
    this.wingArea = 0.62;
    this.wingSpan = 2.15;
    this.aspectRatio = 7.45;
    this.cd0 = 0.032;
    this.oswaldE = 0.82;
    this.maxThrust = 82.0;

    // Custom aerodynamic state (not driven as a conventional rigid character controller)
    this.pos = { ...startPos };
    this.vel = { x: 0, y: 0, z: 13.5 };
    this.yaw = 0;
    this.pitch = 0.04;
    this.bank = 0;
    this.airspeed = 13.5;
    this.liftN = 0;
    this.dragN = 0;
    this.thrustN = 0;
    this.aoaRad = 0.08;
    this.state = "GLIDING"; // PERCHING | TAKEOFF | FLAPPING | GLIDING | SOARING | DIVING | LANDING
    this.animName = "Glide";
    this.takeoffTimer = 0;

    // Kinematic sensor/collider body for spatial queries and perch/obstacle detection
    const bodyDesc = this.RAPIER.RigidBodyDesc.kinematicPositionBased().setTranslation(startPos.x, startPos.y, startPos.z);
    this.body = this.pm.world.createRigidBody(bodyDesc);
    const colDesc = this.RAPIER.ColliderDesc.ball(0.45)
      .setSensor(true)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.ANIMAL, COLLISION_GROUPS.TERRAIN | COLLISION_GROUPS.BUILDING));
    this.collider = this.pm.world.createCollider(colDesc, this.body);
    this.pm.registerEntity(this.id, "eagle", this.body, null, 0.9);
  }

  triggerTakeoff() {
    this.state = "TAKEOFF";
    this.takeoffTimer = 0.65;
    this.vel.x += Math.sin(this.yaw) * 8.0;
    this.vel.y += 9.5;
    this.vel.z += Math.cos(this.yaw) * 8.0;
  }

  step(dt, input = { throttle: 0.4, turn: 0, climb: 0, sprint: false, perch: false }) {
    // Check ground/perch clearance below eagle
    const ray = new this.RAPIER.Ray({ x: this.pos.x, y: this.pos.y, z: this.pos.z }, { x: 0, y: -1, z: 0 });
    const hit = this.pm.world.castRay(
      ray, 3.5, true, undefined,
      makeInteractionGroups(COLLISION_GROUPS.ANIMAL, COLLISION_GROUPS.TERRAIN | COLLISION_GROUPS.ROAD | COLLISION_GROUPS.BUILDING),
      this.collider
    );
    const nearPerch = Boolean(hit && hit.timeOfImpact < 1.1);

    if (input.perch && nearPerch) {
      this.state = "PERCHING";
      this.animName = "Perch";
      this.vel = { x: 0, y: 0, z: 0 };
      this.bank *= 0.85;
      this.pitch *= 0.85;
      this.body.setNextKinematicTranslation(this.pos);
      return this.getSnapshot();
    }

    if (this.takeoffTimer > 0) this.takeoffTimer = Math.max(0, this.takeoffTimer - dt);

    // Control surfaces: bank, pitch, coordinated yaw
    const targetBank = Math.max(-0.78, Math.min(0.78, -input.turn * 0.68));
    this.bank += (targetBank - this.bank) * Math.min(1, dt * 5.2);

    const targetPitch = Math.max(-0.75, Math.min(0.58, input.climb * 0.45));
    this.pitch += (targetPitch - this.pitch) * Math.min(1, dt * 4.5);

    const bankTurnRate = -Math.tan(this.bank) * 1.45;
    this.yaw += (bankTurnRate + input.turn * 1.2) * dt;

    const cp = Math.cos(this.pitch), sp = Math.sin(this.pitch);
    const cy = Math.cos(this.yaw), sy = Math.sin(this.yaw);
    const fwd = { x: sy * cp, y: sp, z: cy * cp };
    const up = { x: -sy * sp, y: cp, z: -cy * sp };
    const right = { x: cy, y: 0, z: -sy };

    // Wind, thermal updraft & turbulence
    const wind = this.pm.getWindAt(this.pos);
    const updraft = this.pm.getThermalUpdraftAt(this.pos);
    const rel = {
      x: this.vel.x - wind.x,
      y: this.vel.y - (wind.y + updraft),
      z: this.vel.z - wind.z,
    };
    this.airspeed = Math.hypot(rel.x, rel.y, rel.z);
    const invSpd = 1 / Math.max(0.25, this.airspeed);
    const relDir = { x: rel.x * invSpd, y: rel.y * invSpd, z: rel.z * invSpd };

    const flowPitch = Math.asin(Math.max(-0.95, Math.min(0.95, relDir.x * up.x + relDir.y * up.y + relDir.z * up.z)));
    this.aoaRad = Math.max(-0.35, Math.min(0.55, 0.08 - flowPitch + this.pitch * 0.55));

    // Lift coefficient with stall curve above 18 deg (0.314 rad)
    let cl;
    if (Math.abs(this.aoaRad) <= 0.314) {
      cl = 2 * Math.PI * 0.72 * (this.aoaRad + 0.05);
    } else {
      const blend = Math.min(1, (Math.abs(this.aoaRad) - 0.314) / 0.35);
      cl = (1.42 * (1 - blend) + 0.58 * blend) * Math.sign(this.aoaRad + 0.05);
    }
    cl = Math.max(-0.6, Math.min(1.55, cl));

    const isDiving = input.climb < -0.45 || this.pitch < -0.28;
    const area = this.wingArea * (isDiving ? 0.48 : 1.0);
    const q = 0.5 * this.pm.airDensity * this.airspeed * this.airspeed;
    this.liftN = q * area * cl;

    const cdInduced = (cl * cl) / (Math.PI * this.aspectRatio * this.oswaldE);
    const cd = this.cd0 + cdInduced;
    this.dragN = q * area * cd;

    const wantsFlap = !isDiving && (input.throttle > 0.15 || input.climb > 0.15 || input.sprint || this.airspeed < 10.5 || this.takeoffTimer > 0);
    const thrustCmd = Math.min(1.35, Math.max(0, input.throttle) * (input.sprint ? 1.25 : 0.92) + Math.max(0, input.climb) * 0.65);
    this.thrustN = wantsFlap ? this.maxThrust * Math.max(this.airspeed < 10 ? 0.85 : 0, thrustCmd) : 0;

    // Sum forces F = F_grav + F_lift + F_drag + F_thrust
    const fx = up.x * this.liftN - relDir.x * this.dragN + fwd.x * this.thrustN;
    const fy = -this.mass * 9.81 + up.y * this.liftN - relDir.y * this.dragN + fwd.y * this.thrustN + up.y * this.thrustN * 0.24;
    const fz = up.z * this.liftN - relDir.z * this.dragN + fwd.z * this.thrustN;

    this.vel.x += (fx / this.mass) * dt;
    this.vel.y += (fy / this.mass) * dt;
    this.vel.z += (fz / this.mass) * dt;

    // Damp sideways slip
    const sideSlip = this.vel.x * right.x + this.vel.z * right.z;
    this.vel.x -= right.x * sideSlip * Math.min(0.85, dt * 4.5);
    this.vel.z -= right.z * sideSlip * Math.min(0.85, dt * 4.5);

    this.pos.x += this.vel.x * dt;
    this.pos.y += this.vel.y * dt;
    this.pos.z += this.vel.z * dt;

    // Prevent terrain penetration
    if (hit && hit.timeOfImpact < 1.8 && this.vel.y < 0) {
      this.pos.y += (1.8 - hit.timeOfImpact);
      this.vel.y = Math.max(0.5, this.vel.y * -0.2);
    }

    if (this.takeoffTimer > 0) {
      this.state = "TAKEOFF";
      this.animName = "TakeOff";
    } else if (isDiving) {
      this.state = "DIVING";
      this.animName = "Dive";
    } else if (wantsFlap) {
      this.state = "FLAPPING";
      this.animName = "Flap";
    } else if (updraft > 1.2 && this.vel.y >= -0.2) {
      this.state = "SOARING";
      this.animName = "Glide";
    } else if (input.perch) {
      this.state = "LANDING";
      this.animName = "Land";
    } else {
      this.state = "GLIDING";
      this.animName = "Glide";
    }

    this.body.setNextKinematicTranslation(this.pos);
    return this.getSnapshot();
  }

  getSnapshot() {
    return {
      pos: { ...this.pos },
      vel: { ...this.vel },
      yaw: this.yaw,
      pitch: this.pitch,
      bank: this.bank,
      airspeed: this.airspeed,
      liftN: this.liftN,
      dragN: this.dragN,
      thrustN: this.thrustN,
      state: this.state,
      anim: this.animName,
    };
  }
}
