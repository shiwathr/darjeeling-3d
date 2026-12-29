/**
 * Realistic 4-Wheel Raycast Suspension & Mountain Vehicle Dynamics (Rapier.js + Three.js).
 * Supports Cars/Taxis, Jeeps, Buses, Trucks, and Motorcycles on Darjeeling grades.
 */
import { COLLISION_GROUPS, makeInteractionGroups } from "./PhysicsManager.js";

export const VEHICLE_PRESETS = {
  taxi: {
    label: "Wagon-R Hill Taxi",
    mass: 980,
    halfExtents: { x: 0.85, y: 0.55, z: 1.85 },
    wheelBase: 2.45,
    trackWidth: 1.48,
    wheelRadius: 0.31,
    restLength: 0.42,
    stiffness: 28000,
    damping: 3200,
    maxTorque: 3400,
    maxBrake: 3600,
    maxSteerRad: (38 * Math.PI) / 180,
    topSpeedKmh: 95,
    comOffsetY: -0.22,
  },
  jeep: {
    label: "Bolero Mountain Jeep",
    mass: 1680,
    halfExtents: { x: 0.96, y: 0.68, z: 2.15 },
    wheelBase: 2.75,
    trackWidth: 1.62,
    wheelRadius: 0.38,
    restLength: 0.5,
    stiffness: 44000,
    damping: 4600,
    maxTorque: 5200,
    maxBrake: 5400,
    maxSteerRad: (36 * Math.PI) / 180,
    topSpeedKmh: 105,
    comOffsetY: -0.18,
  },
  bus: {
    label: "Darjeeling Hill Bus",
    mass: 7800,
    halfExtents: { x: 1.22, y: 1.35, z: 4.4 },
    wheelBase: 5.2,
    trackWidth: 2.05,
    wheelRadius: 0.48,
    restLength: 0.52,
    stiffness: 165000,
    damping: 18500,
    maxTorque: 14500,
    maxBrake: 16000,
    maxSteerRad: (32 * Math.PI) / 180,
    topSpeedKmh: 72,
    comOffsetY: -0.25,
  },
  truck: {
    label: "Cargo Hill Truck",
    mass: 9200,
    halfExtents: { x: 1.25, y: 1.3, z: 4.1 },
    wheelBase: 4.8,
    trackWidth: 2.1,
    wheelRadius: 0.5,
    restLength: 0.54,
    stiffness: 185000,
    damping: 21000,
    maxTorque: 16800,
    maxBrake: 18500,
    maxSteerRad: (30 * Math.PI) / 180,
    topSpeedKmh: 68,
    comOffsetY: -0.22,
  },
  motorcycle: {
    label: "Himalayan Motorcycle",
    mass: 210,
    halfExtents: { x: 0.34, y: 0.52, z: 1.05 },
    wheelBase: 1.42,
    trackWidth: 0.12,
    wheelRadius: 0.3,
    restLength: 0.36,
    stiffness: 9500,
    damping: 1100,
    maxTorque: 1450,
    maxBrake: 1500,
    maxSteerRad: (42 * Math.PI) / 180,
    topSpeedKmh: 118,
    comOffsetY: -0.28,
  },
};

const GEAR_RATIOS = [1.0, 1.55, 1.22, 0.96, 0.78, 0.62];

export class VehiclePhysics {
  constructor(physicsManager, id = "vehicle_1", presetKey = "taxi", startPos = { x: 0, y: 2.5, z: 0 }) {
    this.pm = physicsManager;
    this.RAPIER = physicsManager.RAPIER;
    this.id = id;
    this.presetKey = presetKey;
    this.spec = VEHICLE_PRESETS[presetKey] ?? VEHICLE_PRESETS.taxi;

    const desc = this.RAPIER.RigidBodyDesc.dynamic()
      .setTranslation(startPos.x, startPos.y, startPos.z)
      .setLinearDamping(0.05)
      .setAngularDamping(0.35)
      .setCanSleep(false);
    this.body = this.pm.world.createRigidBody(desc);

    const he = this.spec.halfExtents;
    const colDesc = this.RAPIER.ColliderDesc.cuboid(he.x, he.y, he.z)
      .setMass(this.spec.mass)
      .setFriction(0.45)
      .setRestitution(0.08)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.VEHICLE, COLLISION_GROUPS.ALL));
    this.collider = this.pm.world.createCollider(colDesc, this.body);

    const halfL = this.spec.wheelBase * 0.5;
    const halfW = this.spec.trackWidth * 0.5;
    this.wheels = [
      { name: "FL", local: { x: -halfW, y: -he.y + 0.12, z: halfL }, front: true, compression: 0, prevCompression: 0, grounded: false, slip: 0 },
      { name: "FR", local: { x: halfW, y: -he.y + 0.12, z: halfL }, front: true, compression: 0, prevCompression: 0, grounded: false, slip: 0 },
      { name: "RL", local: { x: -halfW, y: -he.y + 0.12, z: -halfL }, front: false, compression: 0, prevCompression: 0, grounded: false, slip: 0 },
      { name: "RR", local: { x: halfW, y: -he.y + 0.12, z: -halfL }, front: false, compression: 0, prevCompression: 0, grounded: false, slip: 0 },
    ];

    this.steerAngle = 0;
    this.speedKmh = 0;
    this.gear = 1;
    this.surfaceKey = "asphalt";
    this.structuralIntegrity = 1.0;
    this.isRolledOver = false;
    this.longitudinalTransfer = 0;
    this.lateralTransfer = 0;
    this._prevSpeed = 0;
    this._prevVel = { x: 0, y: 0, z: 0 };

    this.pm.registerEntity(this.id, "vehicle", this.body, null, Math.max(he.x, he.z));
  }

  step(dt, input = { throttle: 0, brake: 0, steer: 0, handbrake: false }, surfaceKey = "asphalt") {
    this.body.resetForces(true);
    this.body.resetTorques(true);
    this.surfaceKey = surfaceKey;
    const pos = this.body.translation();
    const rot = this.body.rotation();
    const vel = this.body.linvel();
    const angVel = this.body.angvel();

    const { forward, right, up } = _quatToBasis(rot);
    const fwdSpeed = _dot(vel, forward);
    this.speedKmh = Math.abs(fwdSpeed) * 3.6;

    // Collision damage detection from sharp deceleration spikes
    const speedMag = Math.hypot(vel.x, vel.y, vel.z);
    const deltaV = Math.abs(speedMag - this._prevSpeed);
    if (deltaV > 5.5) {
      this.structuralIntegrity = Math.max(0.2, this.structuralIntegrity - (deltaV - 5.0) * 0.03);
    }
    this._prevSpeed = speedMag;

    // Weight transfer & rollover check
    const ax = (vel.x - this._prevVel.x) / Math.max(dt, 1e-4);
    const ay = (vel.y - this._prevVel.y) / Math.max(dt, 1e-4);
    const az = (vel.z - this._prevVel.z) / Math.max(dt, 1e-4);
    this._prevVel = { ...vel };
    this.longitudinalTransfer = (ax * forward.x + ay * forward.y + az * forward.z) / 9.81;
    this.lateralTransfer = (ax * right.x + ay * right.y + az * right.z) / 9.81;
    this.isRolledOver = up.y < 0.25;

    // Speed-sensitive Ackermann steering
    const speedFactor = 1.0 - 0.58 * Math.min(1, this.speedKmh / 75);
    const targetSteer = Math.max(-1, Math.min(1, input.steer)) * this.spec.maxSteerRad * speedFactor;
    this.steerAngle += (targetSteer - this.steerAngle) * Math.min(1, dt * 6.5);

    // Transmission gear selection
    if (input.brake > 0.1 && fwdSpeed <= 0.6) {
      this.gear = -1;
    } else if (this.speedKmh < 16) this.gear = 1;
    else if (this.speedKmh < 32) this.gear = 2;
    else if (this.speedKmh < 50) this.gear = 3;
    else if (this.speedKmh < 72) this.gear = 4;
    else this.gear = 5;

    const frictionMult = this.pm.getEffectiveFriction(surfaceKey, pos.y);
    const maxRayDist = this.spec.restLength + this.spec.wheelRadius;
    const filterGroups = makeInteractionGroups(COLLISION_GROUPS.VEHICLE, COLLISION_GROUPS.TERRAIN | COLLISION_GROUPS.ROAD | COLLISION_GROUPS.BUILDING | COLLISION_GROUPS.DYNAMIC_PROP);

    let groundedCount = 0;
    for (const w of this.wheels) {
      const wasGrounded = w.grounded;
      const worldPt = _localToWorld(pos, rot, w.local);
      const ray = new this.RAPIER.Ray(worldPt, { x: -up.x, y: -up.y, z: -up.z });
      const hit = this.pm.world.castRay(ray, maxRayDist, true, undefined, filterGroups, this.body);

      if (hit) {
        groundedCount++;
        w.grounded = true;
        const dist = hit.timeOfImpact;
        const comp = Math.max(0, Math.min(1, (maxRayDist - dist) / this.spec.restLength));
        const compVel = wasGrounded ? (comp - w.prevCompression) / Math.max(dt, 1e-4) : 0;
        w.prevCompression = comp;
        w.compression = comp;

        // Physically balanced per-wheel suspension spring + damper (equilibrium at ~45% sag)
        const wheelK = this.spec.mass * 9.81 * 0.56;
        const wheelC = this.spec.mass * 0.42;
        const maxSpring = this.spec.mass * 9.81 * 0.48;
        const springF = Math.max(0, Math.min(maxSpring, comp * wheelK + compVel * wheelC));
        const suspVec = { x: up.x * springF, y: up.y * springF, z: up.z * springF };
        this.body.addForceAtPoint(suspVec, worldPt, true);

        // Velocity at wheel contact point
        const r = { x: worldPt.x - pos.x, y: worldPt.y - pos.y, z: worldPt.z - pos.z };
        const wVel = {
          x: vel.x + (angVel.y * r.z - angVel.z * r.y),
          y: vel.y + (angVel.z * r.x - angVel.x * r.z),
          z: vel.z + (angVel.x * r.y - angVel.y * r.x),
        };

        const wheelSteer = w.front ? this.steerAngle : 0;
        const cs = Math.cos(wheelSteer), sn = Math.sin(wheelSteer);
        const wFwd = {
          x: forward.x * cs + right.x * sn,
          y: forward.y * cs + right.y * sn,
          z: forward.z * cs + right.z * sn,
        };
        const wRight = {
          x: right.x * cs - forward.x * sn,
          y: right.y * cs - forward.y * sn,
          z: right.z * cs - forward.z * sn,
        };

        // Lateral tyre friction
        const latSpeed = _dot(wVel, wRight);
        const gripLimit = springF * frictionMult * (input.handbrake && !w.front ? 0.35 : 1.15);
        const latForceMag = Math.max(-gripLimit, Math.min(gripLimit, -latSpeed * (this.spec.mass * 1.45)));
        w.slip = Math.abs(latSpeed);

        // Drive & brake longitudinal force
        let longForceMag = 0;
        if (input.handbrake && !w.front) {
          longForceMag = -Math.sign(_dot(wVel, wFwd)) * Math.min(gripLimit, this.spec.maxBrake * 0.65);
        } else if (input.brake > 0.05 && fwdSpeed > 0.6) {
          longForceMag = -Math.sign(_dot(wVel, wFwd)) * this.spec.maxBrake * 0.25 * input.brake;
        } else if (input.brake > 0.05 && fwdSpeed <= 0.6) {
          longForceMag = -this.spec.maxTorque * 0.22 * input.brake;
        } else if (input.throttle > 0.05 && this.speedKmh < this.spec.topSpeedKmh) {
          const gMult = GEAR_RATIOS[Math.max(1, this.gear)] ?? 1.0;
          const hillAssist = 1.0 + Math.max(0, forward.y) * 1.8;
          longForceMag = (this.spec.maxTorque * 0.25) * input.throttle * gMult * hillAssist * frictionMult;
        } else {
          // Rolling resistance + downhill engine braking
          longForceMag = -_dot(wVel, wFwd) * 24.0;
        }

        const totalWheelForce = {
          x: wFwd.x * longForceMag + wRight.x * latForceMag,
          y: wFwd.y * longForceMag + wRight.y * latForceMag,
          z: wFwd.z * longForceMag + wRight.z * latForceMag,
        };
        this.body.addForceAtPoint(totalWheelForce, worldPt, true);
      } else {
        w.grounded = false;
        w.compression = 0;
        w.prevCompression = 0;
      }
    }

    // Water buoyancy if vehicle enters water
    const buoy = this.pm.computeBuoyancyForce(pos, 1.8, 1.4, vel);
    if (buoy.y !== 0) {
      this.body.addForce(buoy, true);
    }

    return {
      pos,
      rot,
      speedKmh: this.speedKmh,
      gear: this.gear,
      groundedWheels: groundedCount,
      isRolledOver: this.isRolledOver,
      structuralIntegrity: this.structuralIntegrity,
      longitudinalTransfer: this.longitudinalTransfer,
      lateralTransfer: this.lateralTransfer,
    };
  }
}

function _dot(a, b) {
  return a.x * b.x + a.y * b.y + a.z * b.z;
}

function _quatToBasis(q) {
  const x = q.x, y = q.y, z = q.z, w = q.w;
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  return {
    right: { x: 1 - (yy + zz), y: xy + wz, z: xz - wy },
    up: { x: xy - wz, y: 1 - (xx + zz), z: yz + wx },
    forward: { x: xz + wy, y: yz - wx, z: 1 - (xx + yy) },
  };
}

function _localToWorld(pos, q, local) {
  const b = _quatToBasis(q);
  return {
    x: pos.x + b.right.x * local.x + b.up.x * local.y + b.forward.x * local.z,
    y: pos.y + b.right.y * local.x + b.up.y * local.y + b.forward.y * local.z,
    z: pos.z + b.right.z * local.x + b.up.z * local.y + b.forward.z * local.z,
  };
}
