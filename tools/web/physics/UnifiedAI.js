/**
 * Unified AI Interaction System for DARJEELING 3D.
 * Coordinates collision-aware navigation and cross-entity behaviors:
 * - Pedestrians avoid moving vehicles
 * - Dogs react to traffic and chase/alert on nearby cats
 * - Cats evade dogs and seek rooftops/ledges
 * - Eagles perch on trees/rocks or soar in thermals
 */
export class UnifiedAI {
  constructor(physicsManager) {
    this.pm = physicsManager;
    this.agents = [];
  }

  addAgent(type, controller, homePos) {
    this.agents.push({
      type,
      controller,
      homePos: { ...homePos },
      wanderAngle: Math.random() * Math.PI * 2,
      timer: 0,
      reaction: "PATROL",
    });
  }

  step(dt, focusPos = { x: 0, y: 0, z: 0 }, frameIndex = 0) {
    for (let i = 0; i < this.agents.length; i++) {
      const ag = this.agents[i];
      const pos = ag.controller.body ? ag.controller.body.translation() : ag.controller.pos;
      const stride = this.pm.getUpdatePriorityStride(pos, focusPos);
      if (stride === 0) continue;
      if (stride > 1 && (frameIndex + i) % stride !== 0) continue;

      ag.timer += dt * stride;
      const nearbyVehicles = this.pm.queryNearby(pos, 11.0, "vehicle");
      let input = { moveX: 0, moveZ: 0, sprint: false, jump: false, climb: false, sit: false };
      ag.reaction = "PATROL";

      // 1. Vehicle hazard avoidance (Humans, Dogs, Cats)
      let vehicleThreat = null;
      for (const v of nearbyVehicles) {
        const vVel = v.body.linvel();
        const spd = Math.hypot(vVel.x, vVel.z);
        if (spd > 2.2) {
          vehicleThreat = v;
          break;
        }
      }

      if (vehicleThreat && ag.type !== "eagle") {
        const dx = pos.x - vehicleThreat.pos.x;
        const dz = pos.z - vehicleThreat.pos.z;
        const len = Math.hypot(dx, dz) || 1;
        input.moveX = dx / len;
        input.moveZ = dz / len;
        input.sprint = true;
        ag.reaction = "AVOID_VEHICLE";
      } else if (ag.type === "dog") {
        // Dogs react to nearby cats
        const cats = this.pm.queryNearby(pos, 14.0, "cat");
        if (cats.length > 0) {
          const c = cats[0];
          const dx = c.pos.x - pos.x;
          const dz = c.pos.z - pos.z;
          const d = Math.hypot(dx, dz) || 1;
          if (d > 1.5) {
            input.moveX = dx / d;
            input.moveZ = dz / d;
            input.sprint = true;
            ag.reaction = "CHASE_CAT";
          } else {
            input.sit = true;
            ag.reaction = "BARK_AT_CAT";
          }
        }
      } else if (ag.type === "cat") {
        // Cats evade dogs and seek rooftops
        const dogs = this.pm.queryNearby(pos, 10.0, "dog");
        if (dogs.length > 0) {
          const dog = dogs[0];
          const dx = pos.x - dog.pos.x;
          const dz = pos.z - dog.pos.z;
          const d = Math.hypot(dx, dz) || 1;
          input.moveX = dx / d;
          input.moveZ = dz / d;
          input.sprint = true;
          if (this.pm.rooftopPoints.length > 0) {
            input.climb = true;
            input.jump = d < 4.5;
          }
          ag.reaction = "EVADE_DOG_ROOFTOP";
        }
      }

      // Default gentle patrol around homePos if no threat/target
      if (ag.reaction === "PATROL" && ag.type !== "eagle") {
        if (ag.timer > 3.5) {
          ag.timer = 0;
          ag.wanderAngle += (Math.random() - 0.5) * 2.2;
        }
        const toHomeX = ag.homePos.x - pos.x;
        const toHomeZ = ag.homePos.z - pos.z;
        if (Math.hypot(toHomeX, toHomeZ) > 16) {
          ag.wanderAngle = Math.atan2(toHomeX, toHomeZ);
        }
        input.moveX = Math.sin(ag.wanderAngle) * 0.55;
        input.moveZ = Math.cos(ag.wanderAngle) * 0.55;
      }

      if (ag.type === "eagle") {
        // Eagle orbits thermal / perch points
        const wantPerch = this.pm.perchPoints.length > 0 && Math.floor(ag.timer / 18) % 2 === 1;
        ag.controller.step(dt * stride, {
          throttle: wantPerch ? 0.1 : 0.48,
          turn: 0.35,
          climb: wantPerch ? -0.25 : 0.12,
          sprint: false,
          perch: wantPerch,
        });
      } else {
        ag.controller.step(dt * stride, input);
      }
    }
  }
}
