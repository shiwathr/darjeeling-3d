/**
 * Central Unified Physics Manager for DARJEELING 3D (Three.js + Rapier.js).
 * Coordinates fixed-timestep simulation, physics interpolation, collision filtering,
 * Darjeeling atmospheric density, surface friction, wind & thermal updrafts,
 * water buoyancy, spatial partitioning, and distance-based prioritization.
 */

export const COLLISION_GROUPS = {
  TERRAIN: 0x0001,
  ROAD: 0x0002,
  BUILDING: 0x0004,
  VEHICLE: 0x0008,
  HUMAN: 0x0010,
  ANIMAL: 0x0020,
  DYNAMIC_PROP: 0x0040,
  ALL: 0xffff,
};

export const SURFACES = {
  asphalt: { label: "Paved Road", friction: 1.0, rollingDrag: 0.015 },
  cobblestone: { label: "Cobblestone", friction: 0.88, rollingDrag: 0.028 },
  gravel: { label: "Gravel Road", friction: 0.72, rollingDrag: 0.048 },
  grass: { label: "Hillside Grass", friction: 0.68, rollingDrag: 0.065 },
  mud: { label: "Wet Mud", friction: 0.52, rollingDrag: 0.095 },
  snow: { label: "Alpine Snow", friction: 0.42, rollingDrag: 0.08 },
  water: { label: "Water", friction: 0.35, rollingDrag: 0.22 },
};

export function makeInteractionGroups(membership, mask) {
  return ((membership & 0xffff) << 16) | (mask & 0xffff);
}

export class PhysicsManager {
  constructor(RAPIER, options = {}) {
    this.RAPIER = RAPIER;
    this.gravity = { x: 0.0, y: options.gravity ?? -9.81, z: 0.0 };
    this.world = new RAPIER.World(this.gravity);
    this.fixedDt = options.fixedDt ?? 1 / 60;
    this.maxSubsteps = options.maxSubsteps ?? 4;
    this.accumulator = 0;
    this.simTime = 0;
    this.alpha = 0;

    // Darjeeling atmospheric parameters (~2,042m ASL)
    this.airDensity = options.airDensity ?? 1.002;
    this.waterDensity = 1000.0;
    this.isRaining = false;
    this.windBase = { x: 2.6, y: 0.0, z: 1.1 };

    // Spatial hash grid (50m cells)
    this.cellSize = 50;
    this.grid = new Map();
    this.entities = new Map();
    this.windZones = [];
    this.waterZones = [];
    this.perchPoints = [];
    this.rooftopPoints = [];

    // Telemetry
    this.lastStepMs = 0;
    this.stepCount = 0;
  }

  setRaining(raining) {
    this.isRaining = Boolean(raining);
  }

  getEffectiveFriction(surfaceKey = "asphalt", elevationM = 0) {
    let key = surfaceKey;
    if (elevationM >= 2220 && key === "grass") key = "snow";
    let base = (SURFACES[key] ?? SURFACES.asphalt).friction;
    if (this.isRaining) {
      if (key === "asphalt") base *= 0.72;
      else if (key === "cobblestone") base *= 0.68;
      else if (key === "gravel") base *= 0.62;
      else base *= 0.75;
    }
    return Math.max(0.2, Math.min(1.15, base));
  }

  registerWindZone(center, radius, wind, updraft = 2.5) {
    this.windZones.push({ center, radius: Math.max(1, radius), wind, updraft });
  }

  registerWaterZone(center, radius, waterY) {
    this.waterZones.push({ center, radius: Math.max(1, radius), waterY });
  }

  registerPerchPoint(pos, label = "Tree/Rock") {
    this.perchPoints.push({ pos, label });
  }

  registerRooftopPoint(pos, label = "Rooftop") {
    this.rooftopPoints.push({ pos, label });
  }

  getWindAt(pos) {
    const altFactor = Math.max(0.6, Math.min(1.8, 1.0 + (pos.y - 20) * 0.005));
    const gustX = Math.sin(this.simTime * 0.85 + pos.x * 0.03) * 1.1;
    const gustY = Math.sin(this.simTime * 1.25 + pos.z * 0.03) * 0.35;
    const gustZ = Math.cos(this.simTime * 0.72 + pos.z * 0.025) * 0.9;
    let wx = this.windBase.x * altFactor + gustX;
    let wy = this.windBase.y + gustY;
    let wz = this.windBase.z * altFactor + gustZ;

    for (const wzZone of this.windZones) {
      const dx = pos.x - wzZone.center.x;
      const dz = pos.z - wzZone.center.z;
      const d = Math.hypot(dx, dz);
      if (d < wzZone.radius) {
        const w = 1 - d / wzZone.radius;
        wx += wzZone.wind.x * w;
        wy += wzZone.updraft * w;
        wz += wzZone.wind.z * w;
      }
    }
    return { x: wx, y: wy, z: wz };
  }

  getThermalUpdraftAt(pos) {
    let updraft = 0;
    for (const wz of this.windZones) {
      const d = Math.hypot(pos.x - wz.center.x, pos.z - wz.center.z);
      if (d < wz.radius) {
        const f = 1 - d / wz.radius;
        updraft += wz.updraft * f * f;
      }
    }
    const ridge = Math.max(0, Math.sin(pos.x * 0.015 + this.simTime * 0.2) * Math.cos(pos.z * 0.015)) * 1.3;
    return (this.isRaining ? updraft * 0.45 : updraft) + ridge;
  }

  getWaterDepth(pos) {
    let maxD = 0;
    for (const wz of this.waterZones) {
      const d = Math.hypot(pos.x - wz.center.x, pos.z - wz.center.z);
      if (d <= wz.radius) {
        const depth = wz.waterY - pos.y;
        if (depth > maxD) maxD = depth;
      }
    }
    return maxD;
  }

  computeBuoyancyForce(pos, volumeM3, heightM, vel) {
    const depth = this.getWaterDepth(pos);
    if (depth <= 0) return { x: 0, y: 0, z: 0 };
    const sub = Math.max(0, Math.min(1, depth / Math.max(0.2, heightM)));
    const lift = this.waterDensity * 9.81 * volumeM3 * sub;
    const dragK = 18.0 * sub;
    return {
      x: -vel.x * dragK,
      y: lift - vel.y * dragK,
      z: -vel.z * dragK,
    };
  }

  _cellKey(pos) {
    return `${Math.floor(pos.x / this.cellSize)},${Math.floor(pos.z / this.cellSize)}`;
  }

  registerEntity(id, category, body, mesh = null, radius = 0.8) {
    const pos = body ? body.translation() : { x: 0, y: 0, z: 0 };
    const key = this._cellKey(pos);
    const rec = { id, category, body, mesh, pos: { ...pos }, prevPos: { ...pos }, radius, key, sleeping: false };
    this.entities.set(id, rec);
    if (!this.grid.has(key)) this.grid.set(key, new Set());
    this.grid.get(key).add(id);
    return rec;
  }

  updateEntityGrid(id) {
    const rec = this.entities.get(id);
    if (!rec || !rec.body) return;
    rec.prevPos = { ...rec.pos };
    const p = rec.body.translation();
    rec.pos = { x: p.x, y: p.y, z: p.z };
    rec.sleeping = rec.body.isSleeping ? rec.body.isSleeping() : false;
    const newKey = this._cellKey(p);
    if (newKey !== rec.key) {
      this.grid.get(rec.key)?.delete(id);
      if (!this.grid.has(newKey)) this.grid.set(newKey, new Set());
      this.grid.get(newKey).add(id);
      rec.key = newKey;
    }
  }

  queryNearby(pos, radius, categoryFilter = null) {
    const out = [];
    const span = Math.ceil(radius / this.cellSize);
    const cx = Math.floor(pos.x / this.cellSize);
    const cz = Math.floor(pos.z / this.cellSize);
    const r2 = radius * radius;
    for (let dx = -span; dx <= span; dx++) {
      for (let dz = -span; dz <= span; dz++) {
        const set = this.grid.get(`${cx + dx},${cz + dz}`);
        if (!set) continue;
        for (const id of set) {
          const rec = this.entities.get(id);
          if (!rec) continue;
          if (categoryFilter && rec.category !== categoryFilter) continue;
          const ddx = rec.pos.x - pos.x;
          const ddy = rec.pos.y - pos.y;
          const ddz = rec.pos.z - pos.z;
          if (ddx * ddx + ddy * ddy + ddz * ddz <= r2) out.push(rec);
        }
      }
    }
    return out;
  }

  getUpdatePriorityStride(pos, focusPos) {
    const d = Math.hypot(pos.x - focusPos.x, pos.y - focusPos.y, pos.z - focusPos.z);
    if (d < 80) return 1;
    if (d < 160) return 2;
    if (d < 260) return 4;
    return 0;
  }

  createStaticBox(pos, halfExtents, rotEuler = { x: 0, y: 0, z: 0 }, group = COLLISION_GROUPS.TERRAIN, friction = 0.9, restitution = 0.05) {
    const desc = this.RAPIER.RigidBodyDesc.fixed().setTranslation(pos.x, pos.y, pos.z);
    const q = _eulerToQuat(rotEuler.x, rotEuler.y, rotEuler.z);
    desc.setRotation(q);
    const body = this.world.createRigidBody(desc);
    const col = this.RAPIER.ColliderDesc.cuboid(halfExtents.x, halfExtents.y, halfExtents.z)
      .setFriction(friction)
      .setRestitution(restitution)
      .setCollisionGroups(makeInteractionGroups(group, COLLISION_GROUPS.ALL));
    this.world.createCollider(col, body);
    return body;
  }

  createStaticHeightfield(nrows, ncols, heights, scale) {
    const body = this.world.createRigidBody(this.RAPIER.RigidBodyDesc.fixed());
    const col = this.RAPIER.ColliderDesc.heightfield(nrows, ncols, heights, scale)
      .setFriction(0.85)
      .setRestitution(0.02)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.TERRAIN, COLLISION_GROUPS.ALL));
    this.world.createCollider(col, body);
    return body;
  }

  createDynamicProp(pos, halfExtents, density = 400, friction = 0.7) {
    const body = this.world.createRigidBody(
      this.RAPIER.RigidBodyDesc.dynamic().setTranslation(pos.x, pos.y, pos.z).setCanSleep(true)
    );
    const col = this.RAPIER.ColliderDesc.cuboid(halfExtents.x, halfExtents.y, halfExtents.z)
      .setDensity(density)
      .setFriction(friction)
      .setRestitution(0.15)
      .setCollisionGroups(makeInteractionGroups(COLLISION_GROUPS.DYNAMIC_PROP, COLLISION_GROUPS.ALL));
    this.world.createCollider(col, body);
    return body;
  }

  step(frameDt, onFixedStep = null) {
    const t0 = typeof performance !== "undefined" ? performance.now() : Date.now();
    this.accumulator = Math.min(this.accumulator + frameDt, this.fixedDt * this.maxSubsteps);
    let substeps = 0;
    while (this.accumulator >= this.fixedDt && substeps < this.maxSubsteps) {
      this.simTime += this.fixedDt;
      if (onFixedStep) onFixedStep(this.fixedDt);
      this.world.step();
      for (const id of this.entities.keys()) {
        this.updateEntityGrid(id);
      }
      this.accumulator -= this.fixedDt;
      this.stepCount++;
      substeps++;
    }
    this.alpha = this.accumulator / this.fixedDt;
    const t1 = typeof performance !== "undefined" ? performance.now() : Date.now();
    this.lastStepMs = t1 - t0;
    return substeps;
  }

  getStats() {
    let sleeping = 0;
    let active = 0;
    for (const rec of this.entities.values()) {
      if (rec.sleeping) sleeping++;
      else active++;
    }
    return {
      totalEntities: this.entities.size,
      active,
      sleeping,
      gridCells: this.grid.size,
      stepCount: this.stepCount,
      lastStepMs: this.lastStepMs,
    };
  }
}

export function _eulerToQuat(rx, ry, rz) {
  const cx = Math.cos(rx * 0.5), sx = Math.sin(rx * 0.5);
  const cy = Math.cos(ry * 0.5), sy = Math.sin(ry * 0.5);
  const cz = Math.cos(rz * 0.5), sz = Math.sin(rz * 0.5);
  return {
    w: cx * cy * cz + sx * sy * sz,
    x: sx * cy * cz - cx * sy * sz,
    y: cx * sy * cz + sx * cy * sz,
    z: cx * cy * sz - sx * sy * cz,
  };
}
