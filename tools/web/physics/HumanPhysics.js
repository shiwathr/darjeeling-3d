/**
 * Human Character Physics Controller (Rapier.js).
 * Supports walking, running, sprinting, jumping, falling, climbing, stairs & slopes,
 * foot-ground contact, body balance, sitting/standing, object interaction, and ragdoll knockdown.
 */
import { COLLISION_GROUPS, makeInteractionGroups } from "./PhysicsManager.js";

export class HumanPhysics {
  constructor(physicsManager, id = "human_1", startPos = { x: 0, y: 2.0, z: 0 }) {
    this.pm = physicsManager;
    this.RAPIER = physicsManager.RAPIER;
    this.id = id;

    this.radius = 0.34;
    this.halfHeight = 0.52;
    this.mass = 72;

    const desc = this.RAPIER.RigidBodyDesc.dynamic()
      .setTranslation(startPos.x, startPos.y, startPos.z)
      .lockRotations()
      .setLinearDamping(0.6)
      .setCanSleep(false);
    this.body = this.pm.world.createRigidBody(desc);

    const colDesc = this.RAPIER.ColliderDesc.capsule(this.halfHeight, this.radius)
      .setMass(this.mass)
      .setFriction(0.15)
      .setRestitution(0.0)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.HUMAN, COLLISION_GROUPS.ALL));
    this.collider = this.pm.world.createCollider(colDesc, this.body);

    this.state = "IDLE"; // IDLE | WALK | RUN | SPRINT | JUMP | FALL | CLIMB | SIT | RAGDOLL
    this.yaw = 0;
    this.isGrounded = false;
    this.isSitting = false;
    this.isRagdoll = false;
    this.ragdollTimer = 0;
    this.floorNormal = { x: 0, y: 1, z: 0 };
    this.bodyLean = { pitch: 0, roll: 0 };
    this.pm.registerEntity(this.id, "human", this.body, null, this.radius);
  }

  triggerRagdoll(impulseVec = { x: 0, y: 3.0, z: 0 }, duration = 3.2) {
    this.isRagdoll = true;
    this.ragdollTimer = duration;
    this.state = "RAGDOLL";
    this.body.setEnabledRotations(true, true, true, true);
    this.body.applyImpulse(impulseVec, true);
  }

  recoverFromRagdoll() {
    this.isRagdoll = false;
    this.body.setRotation({ x: 0, y: 0, z: 0, w: 1 }, true);
    this.body.setAngvel({ x: 0, y: 0, z: 0 }, true);
    this.body.lockRotations();
    this.state = "IDLE";
  }

  interactWithObject(targetBody, pushStrength = 180) {
    if (!targetBody) return false;
    const fwd = { x: Math.sin(this.yaw), y: 0.15, z: Math.cos(this.yaw) };
    targetBody.applyImpulse(
      { x: fwd.x * pushStrength, y: fwd.y * pushStrength, z: fwd.z * pushStrength },
      true
    );
    return true;
  }

  step(dt, input = { moveX: 0, moveZ: 0, sprint: false, jump: false, climb: false, sit: false }) {
    const pos = this.body.translation();
    const vel = this.body.linvel();

    if (this.isRagdoll) {
      this.ragdollTimer -= dt;
      if (this.ragdollTimer <= 0) this.recoverFromRagdoll();
      return { pos, vel, state: this.state, isGrounded: false, yaw: this.yaw, bodyLean: this.bodyLean };
    }

    // Foot-ground contact raycast
    const footOrigin = { x: pos.x, y: pos.y - this.halfHeight - this.radius + 0.08, z: pos.z };
    const ray = new this.RAPIER.Ray(footOrigin, { x: 0, y: -1, z: 0 });
    const hit = this.pm.world.castRayAndGetNormal(
      ray, 0.28, true, undefined,
      makeInteractionGroups(COLLISION_GROUPS.HUMAN, COLLISION_GROUPS.TERRAIN | COLLISION_GROUPS.ROAD | COLLISION_GROUPS.BUILDING | COLLISION_GROUPS.DYNAMIC_PROP),
      this.collider
    );
    this.isGrounded = Boolean(hit);
    this.floorNormal = hit ? hit.normal : { x: 0, y: 1, z: 0 };

    if (input.sit && this.isGrounded) {
      this.isSitting = true;
      this.state = "SIT";
      this.body.setLinvel({ x: 0, y: vel.y, z: 0 }, true);
      return { pos, vel, state: this.state, isGrounded: true, yaw: this.yaw, bodyLean: { pitch: 0, roll: 0 } };
    }
    this.isSitting = false;

    const mag = Math.hypot(input.moveX, input.moveZ);
    const nx = mag > 1e-4 ? input.moveX / Math.max(1, mag) : 0;
    const nz = mag > 1e-4 ? input.moveZ / Math.max(1, mag) : 0;
    if (mag > 0.1) {
      this.yaw = Math.atan2(nx, nz);
    }

    const baseSpeed = input.sprint ? 7.6 : (mag > 0.65 ? 4.8 : 2.6);
    const friction = this.pm.getEffectiveFriction("asphalt", pos.y);
    const slopeDot = Math.max(0.55, this.floorNormal.y);
    const targetVx = nx * baseSpeed * slopeDot;
    const targetVz = nz * baseSpeed * slopeDot;

    const accelRate = this.isGrounded ? 14.0 * friction : 4.2;
    const newVx = vel.x + (targetVx - vel.x) * Math.min(1, dt * accelRate);
    const newVz = vel.z + (targetVz - vel.z) * Math.min(1, dt * accelRate);
    let newVy = vel.y;

    if (input.climb) {
      newVy = 4.8;
      this.state = "CLIMB";
    } else if (input.jump && this.isGrounded) {
      newVy = 6.4;
      this.state = "JUMP";
    } else if (!this.isGrounded) {
      this.state = newVy > 0.2 ? "JUMP" : "FALL";
    } else if (mag > 0.1) {
      this.state = input.sprint ? "SPRINT" : (mag > 0.65 ? "RUN" : "WALK");
    } else {
      this.state = "IDLE";
    }

    // Water buoyancy & drag
    const buoy = this.pm.computeBuoyancyForce(pos, 0.072, 1.72, { x: newVx, y: newVy, z: newVz });
    this.body.setLinvel({
      x: newVx + (buoy.x / this.mass) * dt,
      y: newVy + (buoy.y / this.mass) * dt,
      z: newVz + (buoy.z / this.mass) * dt,
    }, true);

    this.bodyLean = {
      pitch: Math.min(0.25, Math.hypot(newVx, newVz) * 0.025),
      roll: 0,
    };

    return {
      pos,
      vel: this.body.linvel(),
      state: this.state,
      isGrounded: this.isGrounded,
      yaw: this.yaw,
      bodyLean: this.bodyLean,
      floorNormal: this.floorNormal,
    };
  }
}
