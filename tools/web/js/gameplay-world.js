// Playable Three.js Open-World Controller for DARJEELING 3D
// Supports Human, Dog, Cat, Eagle, and Taxi Vehicle with terrain-following physics,
// 1st-person & 3rd-person cameras, Day/Night/Weather/Fog/Lighting, and Admin-only Build Mode.

import { localToWgs84, wgs84ToLocal } from './gis-parsers.js';

export const AVATAR_TYPES = ['human', 'dog', 'cat', 'eagle', 'vehicle'];

export const DARJEELING_LANDMARKS = [
  { name: 'Darjeeling Railway Station', lat: 27.0394, lon: 88.2627, ele: 2076 },
  { name: 'Chowrasta / The Mall', lat: 27.0439, lon: 88.2683, ele: 2134 },
  { name: 'Capital Hall', lat: 27.0422, lon: 88.2652, ele: 2110 },
  { name: 'Observatory Hill', lat: 27.0462, lon: 88.2687, ele: 2158 },
  { name: 'Batasia Loop', lat: 27.0196, lon: 88.2484, ele: 2085 },
  { name: 'Ghoom Monastery', lat: 27.0108, lon: 88.2422, ele: 2258 },
  { name: 'Japanese Peace Pagoda', lat: 27.0289, lon: 88.2672, ele: 2135 },
  { name: 'Himalayan Mountaineering Institute', lat: 27.0581, lon: 88.2547, ele: 2120 },
];

export class GameplayWorld {
  constructor(THREE, scene, camera, getHeightFn, lightingRefs, gisRenderer) {
    this.THREE = THREE;
    this.scene = scene;
    this.camera = camera;
    this.getHeight = getHeightFn;
    this.lighting = lightingRefs;
    this.gisRenderer = gisRenderer;

    this.active = false;
    this.mode = 'explore'; // 'explore' | 'build'
    this.avatar = 'human'; // 'human' | 'dog' | 'cat' | 'eagle' | 'vehicle'
    this.cameraView = 'third'; // 'third' | 'first'
    this.cameraSettings = { fov: 54, sensitivity: 1.0, invertY: false };

    // Player physical state
    this.pos = new THREE.Vector3(0, 12, 16);
    this.vel = new THREE.Vector3();
    this.yaw = 0;
    this.camYaw = 0;
    this.camPitch = 0.25;
    this.camDist = 11;
    this.grounded = true;

    // Speed & Eagle state
    this.speedMultiplier = 1.0;
    this.eagleAirborne = false;
    this.eagleGliding = false;
    this.wingPhase = 0;

    // Atmosphere state
    this.atmo = {
      timeOfDay: 'sunrise', // 'sunrise' | 'day' | 'sunset' | 'night'
      weather: 'mist',      // 'clear' | 'mist' | 'heavy_fog' | 'rain' | 'snow'
      fogDensity: 0.0048,
      sunIntensity: 2.6,
    };

    // Avatar 3D meshes
    this.avatarGroup = new THREE.Group();
    this.avatarGroup.visible = false;
    this.scene.add(this.avatarGroup);
    this.avatarMeshes = {};
    this._buildAvatarMeshes();

    // Weather particles (rain / snow)
    this.precipPoints = null;
    this._buildPrecipSystem();

    // Build mode ghost preview & placed structures
    this.buildGroup = new THREE.Group();
    this.scene.add(this.buildGroup);
    this.buildConfig = { floors: 2, roofStyle: 'pitched', colorHex: '#e8c468' };
  }

  _buildAvatarMeshes() {
    const THREE = this.THREE;

    // 1. Human explorer
    const human = new THREE.Group();
    const torso = new THREE.Mesh(
      new THREE.CapsuleGeometry(0.28, 0.72, 6, 10),
      new THREE.MeshStandardMaterial({ color: 0x2563eb, roughness: 0.7 })
    );
    torso.position.y = 0.95;
    torso.castShadow = true;
    const head = new THREE.Mesh(
      new THREE.SphereGeometry(0.21, 12, 10),
      new THREE.MeshStandardMaterial({ color: 0xf1c27d, roughness: 0.6 })
    );
    head.position.y = 1.58;
    head.castShadow = true;
    const pack = new THREE.Mesh(
      new THREE.BoxGeometry(0.38, 0.48, 0.22),
      new THREE.MeshStandardMaterial({ color: 0xd97706, roughness: 0.8 })
    );
    pack.position.set(0, 1.0, 0.24);
    human.add(torso, head, pack);
    this.avatarMeshes.human = human;
    this.avatarGroup.add(human);

    // 2. Himalayan Dog (Bhutia)
    const dog = new THREE.Group();
    const dogBody = new THREE.Mesh(
      new THREE.BoxGeometry(0.42, 0.38, 0.88),
      new THREE.MeshStandardMaterial({ color: 0x7c4a2d, roughness: 0.85 })
    );
    dogBody.position.y = 0.46;
    dogBody.castShadow = true;
    const dogHead = new THREE.Mesh(
      new THREE.BoxGeometry(0.32, 0.3, 0.36),
      new THREE.MeshStandardMaterial({ color: 0x5c331c, roughness: 0.85 })
    );
    dogHead.position.set(0, 0.68, -0.48);
    dog.add(dogBody, dogHead);
    for (const lx of [-0.14, 0.14]) {
      for (const lz of [-0.3, 0.3]) {
        const leg = new THREE.Mesh(
          new THREE.CylinderGeometry(0.06, 0.05, 0.38, 6),
          new THREE.MeshStandardMaterial({ color: 0x4a2816, roughness: 0.9 })
        );
        leg.position.set(lx, 0.19, lz);
        dog.add(leg);
      }
    }
    this.avatarMeshes.dog = dog;
    this.avatarGroup.add(dog);

    // 3. Himalayan Cat
    const cat = new THREE.Group();
    const catBody = new THREE.Mesh(
      new THREE.BoxGeometry(0.28, 0.24, 0.62),
      new THREE.MeshStandardMaterial({ color: 0xd97706, roughness: 0.75 })
    );
    catBody.position.y = 0.32;
    catBody.castShadow = true;
    const catHead = new THREE.Mesh(
      new THREE.SphereGeometry(0.16, 10, 8),
      new THREE.MeshStandardMaterial({ color: 0xf59e0b, roughness: 0.75 })
    );
    catHead.position.set(0, 0.46, -0.34);
    const catTail = new THREE.Mesh(
      new THREE.CylinderGeometry(0.03, 0.04, 0.42, 6),
      new THREE.MeshStandardMaterial({ color: 0xb45309, roughness: 0.8 })
    );
    catTail.position.set(0, 0.48, 0.38);
    catTail.rotation.x = 0.6;
    cat.add(catBody, catHead, catTail);
    this.avatarMeshes.cat = cat;
    this.avatarGroup.add(cat);

    // 4. Himalayan Eagle (with animated wings)
    const eagle = new THREE.Group();
    const eBody = new THREE.Mesh(
      new THREE.ConeGeometry(0.24, 0.95, 8),
      new THREE.MeshStandardMaterial({ color: 0x4b3322, roughness: 0.8 })
    );
    eBody.rotation.x = -Math.PI / 2;
    eBody.castShadow = true;
    const eHead = new THREE.Mesh(
      new THREE.SphereGeometry(0.16, 10, 8),
      new THREE.MeshStandardMaterial({ color: 0xf3ead8, roughness: 0.65 })
    );
    eHead.position.set(0, 0.08, -0.48);
    const eBeak = new THREE.Mesh(
      new THREE.ConeGeometry(0.06, 0.18, 6),
      new THREE.MeshStandardMaterial({ color: 0xeab308, roughness: 0.4 })
    );
    eBeak.rotation.x = -Math.PI / 2;
    eBeak.position.set(0, 0.05, -0.62);

    const wingGeo = new THREE.BoxGeometry(1.45, 0.06, 0.52);
    const wingMat = new THREE.MeshStandardMaterial({ color: 0x3a2618, roughness: 0.85 });
    const leftWing = new THREE.Mesh(wingGeo, wingMat);
    leftWing.position.set(-0.75, 0.05, -0.05);
    leftWing.castShadow = true;
    const rightWing = new THREE.Mesh(wingGeo, wingMat);
    rightWing.position.set(0.75, 0.05, -0.05);
    rightWing.castShadow = true;

    eagle.add(eBody, eHead, eBeak, leftWing, rightWing);
    eagle.userData = { leftWing, rightWing };
    this.avatarMeshes.eagle = eagle;
    this.avatarGroup.add(eagle);

    // 5. Darjeeling Hatchback Taxi
    const veh = new THREE.Group();
    const chassis = new THREE.Mesh(
      new THREE.BoxGeometry(1.55, 0.72, 3.15),
      new THREE.MeshStandardMaterial({ color: 0x164e9e, roughness: 0.38, metalness: 0.35 })
    );
    chassis.position.y = 0.58;
    chassis.castShadow = true;
    const cabin = new THREE.Mesh(
      new THREE.BoxGeometry(1.36, 0.58, 1.72),
      new THREE.MeshStandardMaterial({ color: 0xf4ecd8, roughness: 0.45, metalness: 0.2 })
    );
    cabin.position.set(0, 1.18, 0.1);
    cabin.castShadow = true;
    const taxiSign = new THREE.Mesh(
      new THREE.BoxGeometry(0.45, 0.16, 0.22),
      new THREE.MeshStandardMaterial({ color: 0xfacc15, emissive: 0xca8a04, emissiveIntensity: 0.5 })
    );
    taxiSign.position.set(0, 1.54, -0.1);
    veh.add(chassis, cabin, taxiSign);
    const wheelGeo = new THREE.CylinderGeometry(0.32, 0.32, 0.24, 12);
    wheelGeo.rotateZ(Math.PI / 2);
    const wheelMat = new THREE.MeshStandardMaterial({ color: 0x18181b, roughness: 0.9 });
    for (const wx of [-0.76, 0.76]) {
      for (const wz of [-0.95, 0.95]) {
        const w = new THREE.Mesh(wheelGeo, wheelMat);
        w.position.set(wx, 0.32, wz);
        veh.add(w);
      }
    }
    this.avatarMeshes.vehicle = veh;
    this.avatarGroup.add(veh);
  }

  _buildPrecipSystem() {
    const THREE = this.THREE;
    const count = 900;
    const pos = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      pos[i * 3] = (Math.random() - 0.5) * 90;
      pos[i * 3 + 1] = Math.random() * 45;
      pos[i * 3 + 2] = (Math.random() - 0.5) * 90;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    const mat = new THREE.PointsMaterial({
      color: 0xdbeafe,
      size: 0.28,
      transparent: true,
      opacity: 0.65,
    });
    this.precipPoints = new THREE.Points(geo, mat);
    this.precipPoints.visible = false;
    this.scene.add(this.precipPoints);
  }

  enterExploration(startCharCode = '1') {
    const mapCode = { '1': 'human', '2': 'dog', '3': 'cat', '4': 'eagle', '5': 'vehicle' };
    this.active = true;
    this.avatarGroup.visible = true;
    const y = this.getHeight(this.pos.x, this.pos.z);
    this.pos.y = y;
    this.setAvatar(mapCode[String(startCharCode)] || 'human');
    this.applyAtmosphere();
  }

  setAvatar(kind) {
    if (!AVATAR_TYPES.includes(kind)) return;
    this.avatar = kind;
    for (const k of AVATAR_TYPES) {
      if (this.avatarMeshes[k]) this.avatarMeshes[k].visible = (k === kind);
    }
    if (kind === 'eagle') {
      this.eagleAirborne = true;
      this.pos.y = Math.max(this.pos.y, this.getHeight(this.pos.x, this.pos.z) + 12);
    } else {
      this.eagleAirborne = false;
    }
    this.camDist = kind === 'vehicle' ? 14 : kind === 'eagle' ? 10 : 8.5;
  }

  setCameraView(view) {
    this.cameraView = view === 'first' ? 'first' : 'third';
  }

  toggleCameraView() {
    this.cameraView = this.cameraView === 'third' ? 'first' : 'third';
    return this.cameraView;
  }

  adjustSpeed(delta) {
    this.speedMultiplier = Math.max(0.4, Math.min(3.0, Number((this.speedMultiplier + delta).toFixed(2))));
    return this.speedMultiplier;
  }

  triggerAction(action) {
    if (action === 'jump' && this.grounded && this.avatar !== 'eagle' && this.avatar !== 'vehicle') {
      this.vel.y = this.avatar === 'cat' ? 10.5 : 8.0;
      this.grounded = false;
    } else if (action === 'takeoff' && this.avatar === 'eagle') {
      this.eagleAirborne = true;
      this.eagleGliding = false;
      this.vel.y = Math.max(this.vel.y, 6.0);
    } else if (action === 'land' && this.avatar === 'eagle') {
      this.eagleAirborne = false;
      this.eagleGliding = false;
    } else if (action === 'flap' && this.avatar === 'eagle') {
      this.eagleAirborne = true;
      this.eagleGliding = false;
      this.vel.y = 7.2;
    } else if (action === 'glide' && this.avatar === 'eagle') {
      this.eagleAirborne = true;
      this.eagleGliding = !this.eagleGliding;
    } else if (action === 'toggle_vehicle') {
      this.setAvatar(this.avatar === 'vehicle' ? 'human' : 'vehicle');
    }
  }

  applyAtmosphere() {
    const { skyMat, sunLight, hemiLight, scene } = this.lighting;
    const tod = this.atmo.timeOfDay;
    if (tod === 'sunrise') {
      skyMat.uniforms.uTopColor.value.setHex(0x1f3a60);
      skyMat.uniforms.uHorizonColor.value.setHex(0xf0b889);
      skyMat.uniforms.uSunDir.value.set(0.45, 0.28, -0.85).normalize();
      sunLight.color.setHex(0xffdfb4);
      hemiLight.intensity = 0.85;
    } else if (tod === 'day') {
      skyMat.uniforms.uTopColor.value.setHex(0x1b4c89);
      skyMat.uniforms.uHorizonColor.value.setHex(0xa8cbe8);
      skyMat.uniforms.uSunDir.value.set(0.38, 0.72, -0.58).normalize();
      sunLight.color.setHex(0xfff6e5);
      hemiLight.intensity = 1.05;
    } else if (tod === 'sunset') {
      skyMat.uniforms.uTopColor.value.setHex(0x1a1b41);
      skyMat.uniforms.uHorizonColor.value.setHex(0xe07a5f);
      skyMat.uniforms.uSunDir.value.set(-0.6, 0.18, -0.78).normalize();
      sunLight.color.setHex(0xffa97a);
      hemiLight.intensity = 0.65;
    } else {
      skyMat.uniforms.uTopColor.value.setHex(0x050914);
      skyMat.uniforms.uHorizonColor.value.setHex(0x18263d);
      skyMat.uniforms.uSunDir.value.set(0.2, 0.55, -0.8).normalize();
      sunLight.color.setHex(0x8ab4f8);
      hemiLight.intensity = 0.35;
    }

    sunLight.intensity = tod === 'night' ? this.atmo.sunIntensity * 0.28 : this.atmo.sunIntensity;
    sunLight.position.copy(skyMat.uniforms.uSunDir.value).multiplyScalar(170);

    const w = this.atmo.weather;
    let fogHex = tod === 'night' ? 0x0b1322 : tod === 'sunrise' ? 0xc9b8b0 : 0xc5d2dd;
    let density = this.atmo.fogDensity;
    if (w === 'heavy_fog') density = Math.max(density, 0.014);
    else if (w === 'clear') density = Math.min(density, 0.0022);
    scene.fog.color.setHex(fogHex);
    scene.fog.density = density;

    if (this.precipPoints) {
      const isSnow = w === 'snow' || (this.pos.y > 22 && w === 'rain');
      this.precipPoints.visible = (w === 'rain' || w === 'snow');
      this.precipPoints.material.color.setHex(isSnow ? 0xffffff : 0xbae6fd);
      this.precipPoints.material.size = isSnow ? 0.42 : 0.24;
    }
  }

  placeBuildStructureAt(worldPoint) {
    if (this.mode !== 'build') return null;
    const THREE = this.THREE;
    const h = this.buildConfig.floors * 1.1;
    const w = 2.6;
    const d = 2.6;
    const col = new THREE.Color(this.buildConfig.colorHex || '#e8c468');
    const bldg = new THREE.Group();
    const body = new THREE.Mesh(
      new THREE.BoxGeometry(w, h, d),
      new THREE.MeshStandardMaterial({ color: col, roughness: 0.78 })
    );
    body.position.y = h * 0.5;
    body.castShadow = true;
    body.receiveShadow = true;
    bldg.add(body);
    if (this.buildConfig.roofStyle === 'pitched') {
      const roof = new THREE.Mesh(
        new THREE.ConeGeometry(w * 0.78, 0.85, 4),
        new THREE.MeshStandardMaterial({ color: 0x8b3a2b, roughness: 0.6 })
      );
      roof.rotation.y = Math.PI / 4;
      roof.position.y = h + 0.42;
      bldg.add(roof);
    }
    bldg.position.copy(worldPoint);
    this.buildGroup.add(bldg);
    const geo = localToWgs84(worldPoint.x, worldPoint.z);
    return { x: worldPoint.x, y: worldPoint.y, z: worldPoint.z, lat: geo.lat, lon: geo.lon, floors: this.buildConfig.floors };
  }

  teleportToLandmark(lm) {
    const p = wgs84ToLocal(lm.lon, lm.lat, lm.ele);
    this.pos.x = Math.max(-165, Math.min(165, p.x));
    this.pos.z = Math.max(-190, Math.min(130, p.z));
    this.pos.y = this.getHeight(this.pos.x, this.pos.z) + (this.avatar === 'eagle' ? 14 : 0.2);
  }

  update(dt, input) {
    if (!this.active) return;

    this.camera.fov = this.cameraSettings.fov;
    this.camera.updateProjectionMatrix();

    // Camera rotation from RHS buttons, keyboard, or gamepad
    this.camYaw -= input.camRotX * dt * 1.9 * this.cameraSettings.sensitivity;
    const inv = this.cameraSettings.invertY ? -1 : 1;
    this.camPitch = Math.max(-0.35, Math.min(1.05, this.camPitch + input.camRotY * dt * 1.4 * inv * this.cameraSettings.sensitivity));

    // Combine Joystick + D-Pad + Keyboard/Gamepad movement
    let moveX = input.moveX;
    let moveY = input.moveY;
    const mag = Math.hypot(moveX, moveY);
    if (mag > 1) { moveX /= mag; moveY /= mag; }

    const baseSpeed = {
      human: 8.5,
      dog: 12.5,
      cat: 13.5,
      eagle: 20.0,
      vehicle: 24.0,
    }[this.avatar] || 9.0;

    const spd = baseSpeed * this.speedMultiplier * (input.boost ? 1.55 : 1.0);

    // Move relative to camera yaw
    const sinY = Math.sin(this.camYaw);
    const cosY = Math.cos(this.camYaw);
    const worldDirX = moveX * cosY + moveY * sinY;
    const worldDirZ = -moveX * sinY + moveY * cosY;

    if (mag > 0.05) {
      this.pos.x += worldDirX * spd * dt;
      this.pos.z += worldDirZ * spd * dt;
      const targetYaw = Math.atan2(-worldDirX, -worldDirZ);
      let diff = targetYaw - this.yaw;
      while (diff > Math.PI) diff -= Math.PI * 2;
      while (diff < -Math.PI) diff += Math.PI * 2;
      this.yaw += diff * Math.min(1, dt * 10);
    }

    // Clamp to playable Eastern Himalayan terrain bounds
    this.pos.x = Math.max(-172, Math.min(172, this.pos.x));
    this.pos.z = Math.max(-220, Math.min(138, this.pos.z));

    const groundY = this.getHeight(this.pos.x, this.pos.z);

    if (this.avatar === 'eagle' && this.eagleAirborne) {
      const targetVert = (input.ascend ? 1 : 0) - (input.descend ? 1 : 0);
      if (targetVert !== 0) {
        this.vel.y = targetVert * 9.5 * this.speedMultiplier;
      } else if (this.eagleGliding) {
        this.vel.y = Math.max(-1.1, this.vel.y - 1.5 * dt);
      } else {
        this.vel.y *= Math.pow(0.15, dt);
      }
      this.pos.y += this.vel.y * dt;
      if (this.pos.y <= groundY + 0.45) {
        this.pos.y = groundY + 0.45;
        this.vel.y = 0;
        this.eagleAirborne = false;
      }
      // Animate eagle wings
      this.wingPhase += dt * (this.eagleGliding ? 1.5 : 8.5);
      const flapAngle = this.eagleGliding ? Math.sin(this.wingPhase) * 0.06 : Math.sin(this.wingPhase) * 0.48;
      const { leftWing, rightWing } = this.avatarMeshes.eagle.userData;
      leftWing.rotation.z = flapAngle;
      rightWing.rotation.z = -flapAngle;
    } else {
      this.vel.y -= 22.0 * dt;
      this.pos.y += this.vel.y * dt;
      if (this.pos.y <= groundY) {
        this.pos.y = groundY;
        this.vel.y = 0;
        this.grounded = true;
      }
    }

    this.avatarGroup.position.copy(this.pos);
    this.avatarGroup.rotation.y = this.yaw;

    // Update precipitation around player
    if (this.precipPoints && this.precipPoints.visible) {
      this.precipPoints.position.set(this.pos.x, this.pos.y, this.pos.z);
      const pAttr = this.precipPoints.geometry.attributes.position;
      const fallSpeed = this.atmo.weather === 'snow' ? 4.5 : 22.0;
      for (let i = 0; i < pAttr.count; i++) {
        let py = pAttr.getY(i) - fallSpeed * dt;
        if (py < -8) py = 36;
        pAttr.setY(i, py);
      }
      pAttr.needsUpdate = true;
    }

    // Update Camera (First-Person vs Third-Person)
    if (this.cameraView === 'first') {
      this.avatarGroup.visible = (this.avatar === 'vehicle');
      const eyeH = this.avatar === 'vehicle' ? 1.25 : this.avatar === 'dog' ? 0.65 : this.avatar === 'cat' ? 0.42 : this.avatar === 'eagle' ? 0.25 : 1.62;
      this.camera.position.set(this.pos.x, this.pos.y + eyeH, this.pos.z);
      const lookX = this.pos.x - Math.sin(this.camYaw) * 20;
      const lookZ = this.pos.z - Math.cos(this.camYaw) * 20;
      const lookY = this.pos.y + eyeH - Math.sin(this.camPitch) * 14;
      this.camera.lookAt(lookX, lookY, lookZ);
    } else {
      this.avatarGroup.visible = true;
      const focusH = this.avatar === 'vehicle' ? 1.4 : 1.2;
      const cx = this.pos.x + Math.sin(this.camYaw) * Math.cos(this.camPitch) * this.camDist;
      const cz = this.pos.z + Math.cos(this.camYaw) * Math.cos(this.camPitch) * this.camDist;
      const cy = Math.max(this.getHeight(cx, cz) + 1.4, this.pos.y + focusH + Math.sin(this.camPitch) * this.camDist);
      this.camera.position.lerp(new this.THREE.Vector3(cx, cy, cz), Math.min(1, dt * 12));
      this.camera.lookAt(this.pos.x, this.pos.y + focusH, this.pos.z);
    }
  }
}
