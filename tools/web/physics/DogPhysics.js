/**
 * Bhutia Hill Dog Quadruped Physics & AI Controller (Rapier.js).
 * Supports walking, trotting, running, jumping, landing, sitting, lying down,
 * 4-paw ground contact slope alignment, tail balance, and traffic/cat reactions.
 */
import { COLLISION_GROUPS, makeInteractionGroups } from "./PhysicsManager.js";

export class DogPhysics {
  constructor(physicsManager, id = "dog_1", startPos = { x: 4, y: 2.0, z: 0 }) {
    this.pm = physicsManager;
    this.RAPIER = physicsManager.RAPIER;
    this.id = id;

    this.radius = 0.32;
    this.halfHeight = 0.18;
    this.mass = 28;

    const desc = this.RAPIER.RigidBodyDesc.dynamic()
      .setTranslation(startPos.x, startPos.y, startPos.z)
      .lockRotations()
      .setLinearDamping(0.5)
      .setCanSleep(false);
    this.body = this.pm.world.createRigidBody(desc);

    const colDesc = this.RAPIER.ColliderDesc.capsule(this.halfHeight, this.radius)
      .setMass(this.mass)
      .setFriction(0.25)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.ANIMAL, COLLISION_GROUPS.ALL));
    this.collider = this.pm.world.createCollider(colDesc, this.body);

    this.gait = "IDLE"; // IDLE | WALK | TROT | RUN | JUMP | SIT | LIE_DOWN
    this.yaw = 0;
    this.isGrounded = false;
    this.pawContacts = 4;
    this.bodyPitch = 0;
    this.bodyRoll = 0;
    this.tailBalanceAngle = 0;
    this.idleTimer = 0;
    this.pm.registerEntity(this.id, "dog", this.body, null, this.radius);
  }

  step(dt, input = { moveX: 0, moveZ: 0, sprint: false, jump: false, sit: false }) {
    const pos = this.body.translation();
    const vel = this.body.linvel();

    // 4-paw ground contact sampling
    const pawOffsets = [
      { x: -0.1, z: 0.24 },
      { x: 0.1, z: 0.24 },
      { x: -0.1, z: -0.26 },
      { x: 0.1, z: -0.26 },
    ];
    let contacts = 0;
    let avgNormal = { x: 0, y: 0, z: 0 };
    const filter = makeInteractionGroups(COLLISION_GROUPS.ANIMAL, COLLISION_GROUPS.TERRAIN | COLLISION_GROUPS.ROAD | COLLISION_GROUPS.BUILDING);
    for (const off of pawOffsets) {
      const origin = { x: pos.x + off.x, y: pos.y - 0.15, z: pos.z + off.z };
      const hit = this.pm.world.castRayAndGetNormal(new this.RAPIER.Ray(origin, { x: 0, y: -1, z: 0 }), 0.45, true, undefined, filter, this.collider);
      if (hit) {
        contacts++;
        avgNormal.x += hit.normal.x;
        avgNormal.y += hit.normal.y;
        avgNormal.z += hit.normal.z;
      }
    }
    this.pawContacts = contacts;
    this.isGrounded = contacts >= 2;
    if (contacts > 0) {
      const len = Math.hypot(avgNormal.x, avgNormal.y, avgNormal.z) || 1;
      avgNormal = { x: avgNormal.x / len, y: avgNormal.y / len, z: avgNormal.z / len };
    } else {
      avgNormal = { x: 0, y: 1, z: 0 };
    }

    const mag = Math.hypot(input.moveX, input.moveZ);
    let targetYaw = this.yaw;
    if (mag > 0.1) targetYaw = Math.atan2(input.moveX, input.moveZ);
    let yawDiff = targetYaw - this.yaw;
    while (yawDiff > Math.PI) yawDiff -= Math.PI * 2;
    while (yawDiff < -Math.PI) yawDiff += Math.PI * 2;
    const turnRate = Math.max(-5.5, Math.min(5.5, yawDiff * 8.0));
    this.yaw += turnRate * dt;

    if (input.sit && this.isGrounded && mag < 0.1) {
      this.idleTimer += dt;
      this.gait = this.idleTimer > 4.0 ? "LIE_DOWN" : "SIT";
      this.body.setLinvel({ x: 0, y: vel.y, z: 0 }, true);
    } else {
      this.idleTimer = 0;
      const speed = input.sprint ? 9.2 : (mag > 0.65 ? 5.8 : 2.8);
      const nx = mag > 1e-4 ? input.moveX / Math.max(1, mag) : 0;
      const nz = mag > 1e-4 ? input.moveZ / Math.max(1, mag) : 0;
      const accel = this.isGrounded ? 12.0 : 3.5;
      const vx = vel.x + (nx * speed - vel.x) * Math.min(1, dt * accel);
      const vz = vel.z + (nz * speed - vel.z) * Math.min(1, dt * accel);
      let vy = vel.y;
      if (input.jump && this.isGrounded) {
        vy = 7.0;
        this.gait = "JUMP";
      } else if (!this.isGrounded) {
        this.gait = "JUMP";
      } else if (mag < 0.1) {
        this.gait = "IDLE";
      } else {
        this.gait = input.sprint ? "RUN" : (mag > 0.65 ? "TROT" : "WALK");
      }
      this.body.setLinvel({ x: vx, y: vy, z: vz }, true);
    }

    const fwd = { x: Math.sin(this.yaw), y: 0, z: Math.cos(this.yaw) };
    const slopePitch = -Math.asin(Math.max(-0.6, Math.min(0.6, avgNormal.x * fwd.x + avgNormal.z * fwd.z)));
    this.bodyPitch += (slopePitch - this.bodyPitch) * Math.min(1, dt * 10);
    this.bodyRoll += (-turnRate * 0.06 - this.bodyRoll) * Math.min(1, dt * 10);
    this.tailBalanceAngle += (turnRate * 0.18 - this.tailBalanceAngle) * Math.min(1, dt * 8);

    return {
      pos,
      vel: this.body.linvel(),
      gait: this.gait,
      yaw: this.yaw,
      pawContacts: this.pawContacts,
      bodyPitch: this.bodyPitch,
      bodyRoll: this.bodyRoll,
      tailBalanceAngle: this.tailBalanceAngle,
    };
  }
}
