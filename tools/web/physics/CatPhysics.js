/**
 * Himalayan Rooftop Cat Physics & Agility Controller (Rapier.js).
 * Supports walking, running, stalking, high jumping, wall/rooftop climbing,
 * safe landing, tail balance, paw-ground contact, and feline rooftop navigation.
 */
import { COLLISION_GROUPS, makeInteractionGroups } from "./PhysicsManager.js";

export class CatPhysics {
  constructor(physicsManager, id = "cat_1", startPos = { x: -4, y: 2.0, z: 2 }) {
    this.pm = physicsManager;
    this.RAPIER = physicsManager.RAPIER;
    this.id = id;

    this.radius = 0.22;
    this.halfHeight = 0.14;
    this.mass = 4.5;

    const desc = this.RAPIER.RigidBodyDesc.dynamic()
      .setTranslation(startPos.x, startPos.y, startPos.z)
      .lockRotations()
      .setLinearDamping(0.4)
      .setGravityScale(0.82)
      .setCanSleep(false);
    this.body = this.pm.world.createRigidBody(desc);

    const colDesc = this.RAPIER.ColliderDesc.capsule(this.halfHeight, this.radius)
      .setMass(this.mass)
      .setFriction(0.35)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.ANIMAL, COLLISION_GROUPS.ALL));
    this.collider = this.pm.world.createCollider(colDesc, this.body);

    this.gait = "IDLE"; // IDLE | STALK | WALK | RUN | JUMP | CLIMB | LAND
    this.yaw = 0;
    this.isGrounded = false;
    this.isClimbing = false;
    this.pawContacts = 4;
    this.bodyPitch = 0;
    this.bodyRoll = 0;
    this.tailAngle = 0;
    this.pm.registerEntity(this.id, "cat", this.body, null, this.radius);
  }

  step(dt, input = { moveX: 0, moveZ: 0, sprint: false, jump: false, climb: false }) {
    const pos = this.body.translation();
    const vel = this.body.linvel();
    const filter = makeInteractionGroups(COLLISION_GROUPS.ANIMAL, COLLISION_GROUPS.TERRAIN | COLLISION_GROUPS.ROAD | COLLISION_GROUPS.BUILDING);

    const footRay = new this.RAPIER.Ray({ x: pos.x, y: pos.y - 0.12, z: pos.z }, { x: 0, y: -1, z: 0 });
    const groundHit = this.pm.world.castRayAndGetNormal(footRay, 0.36, true, undefined, filter, this.collider);
    this.isGrounded = Boolean(groundHit);
    this.pawContacts = this.isGrounded ? 4 : 0;

    // Wall/rooftop climb check ahead
    const fwd = { x: Math.sin(this.yaw), y: 0, z: Math.cos(this.yaw) };
    const wallRay = new this.RAPIER.Ray({ x: pos.x, y: pos.y + 0.1, z: pos.z }, fwd);
    const wallHit = this.pm.world.castRay(wallRay, 0.55, true, undefined, filter, this.collider);
    this.isClimbing = Boolean(input.climb && wallHit);

    const mag = Math.hypot(input.moveX, input.moveZ);
    if (mag > 0.08) {
      this.yaw = Math.atan2(input.moveX, input.moveZ);
    }

    const speed = input.sprint ? 8.2 : (mag > 0.55 ? 4.8 : 1.9);
    const nx = mag > 1e-4 ? input.moveX / Math.max(1, mag) : 0;
    const nz = mag > 1e-4 ? input.moveZ / Math.max(1, mag) : 0;
    const accel = this.isGrounded ? 15.0 : 5.5;
    const vx = vel.x + (nx * speed - vel.x) * Math.min(1, dt * accel);
    const vz = vel.z + (nz * speed - vel.z) * Math.min(1, dt * accel);
    let vy = vel.y;

    if (this.isClimbing) {
      vy = 5.4;
      this.pawContacts = 4;
      this.gait = "CLIMB";
    } else if (input.jump && this.isGrounded) {
      vy = 9.2; // High feline pounce
      this.gait = "JUMP";
    } else if (!this.isGrounded) {
      this.gait = vy < -2.0 ? "LAND" : "JUMP";
    } else if (mag < 0.08) {
      this.gait = "IDLE";
    } else if (!input.sprint && mag <= 0.45) {
      this.gait = "STALK";
    } else {
      this.gait = input.sprint ? "RUN" : "WALK";
    }

    this.body.setLinvel({ x: vx, y: vy, z: vz }, true);

    const n = groundHit ? groundHit.normal : { x: 0, y: 1, z: 0 };
    const targetPitch = this.isClimbing ? -0.9 : -Math.asin(Math.max(-0.6, Math.min(0.6, n.x * fwd.x + n.z * fwd.z)));
    this.bodyPitch += (targetPitch - this.bodyPitch) * Math.min(1, dt * 12);
    this.tailAngle = Math.sin(this.pm.simTime * (this.gait === "STALK" ? 2.5 : 6.0)) * 0.45;

    return {
      pos,
      vel: this.body.linvel(),
      gait: this.gait,
      yaw: this.yaw,
      isGrounded: this.isGrounded,
      isClimbing: this.isClimbing,
      pawContacts: this.pawContacts,
      bodyPitch: this.bodyPitch,
      tailAngle: this.tailAngle,
    };
  }
}
