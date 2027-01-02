// 3D Map Editor, Transform Studio, Model Loader (.glb/.gltf/.obj/.fbx/.stl/.blend)
// and Terrain Brush Engine for DARJEELING 3D Super Owner System.

import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { TransformControls } from 'three/addons/controls/TransformControls.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { OBJLoader } from 'three/addons/loaders/OBJLoader.js';
import { FBXLoader } from 'three/addons/loaders/FBXLoader.js';
import { STLLoader } from 'three/addons/loaders/STLLoader.js';

import { wgs84ToWorld, worldToWgs84, ORIGIN } from './geo-precision.js';
import { createArchitecturalBuilding } from './arch-builder.js';

export class Studio3DEngine {
  constructor(canvas, { onSelect, onTransformChange, onTerrainEdit }) {
    this.canvas = canvas;
    this.onSelect = onSelect;
    this.onTransformChange = onTransformChange;
    this.onTerrainEdit = onTerrainEdit;

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x0d1b2a);
    this.scene.fog = new THREE.FogExp2(0x16273b, 0.00075);

    const initW = Math.max(300, canvas.clientWidth || canvas.parentElement?.clientWidth || window.innerWidth);
    const initH = Math.max(240, canvas.clientHeight || canvas.parentElement?.clientHeight || window.innerHeight - 52);
    this.camera = new THREE.PerspectiveCamera(50, initW / initH, 1.0, 9000);
    this.camera.position.set(180, 460, 380);

    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.setSize(initW, initH, false);
    this.renderer.shadowMap.enabled = true;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;

    this.orbit = new OrbitControls(this.camera, canvas);
    this.orbit.enableDamping = true;
    this.orbit.dampingFactor = 0.08;
    this.orbit.maxPolarAngle = Math.PI * 0.48;
    this.orbit.target.set(160, 10, -320);
    this.orbit.update();

    this.transform = new TransformControls(this.camera, canvas);
    this.transform.setSize(1.15); // Larger for tablet touch
    this.transform.addEventListener('dragging-changed', (e) => {
      this.orbit.enabled = !e.value;
      if (!e.value && this.selectedIds.size > 0 && this.onTransformChange) {
        this._syncSelectedFromMeshes();
      }
    });
    this.scene.add(this.transform.getHelper ? this.transform.getHelper() : this.transform);

    // Loaders
    this.gltfLoader = new GLTFLoader();
    this.objLoader = new OBJLoader();
    this.fbxLoader = new FBXLoader();
    this.stlLoader = new STLLoader();

    // State
    this.objectMap = new Map(); // id -> { data, mesh }
    this.selectedIds = new Set();
    this.multiSelectMode = false;
    this.terrainBrush = 'off'; // 'off' | 'raise' | 'lower' | 'flatten'
    this.terrainBrushRadius = 24;
    this.layerGroups = new Map();
    this.roadPolylines = [];

    this._setupLighting();
    this._setupTerrain();
    this._setupOsmBasemap();
    this._loadRealDarjeelingMap();
    this._bindPointer();
    this._setupResizeObserver();
    this._animate();
  }

  _setupResizeObserver() {
    const resize = () => {
      const parent = this.canvas.parentElement;
      const w = Math.max(1, parent?.clientWidth || this.canvas.clientWidth || window.innerWidth);
      const h = Math.max(1, parent?.clientHeight || this.canvas.clientHeight || window.innerHeight - 52);
      this.camera.aspect = w / h;
      this.camera.updateProjectionMatrix();
      this.renderer.setSize(w, h, false);
    };
    if (typeof ResizeObserver !== 'undefined' && this.canvas.parentElement) {
      new ResizeObserver(resize).observe(this.canvas.parentElement);
    }
    window.addEventListener('resize', resize);
    requestAnimationFrame(resize);
  }

  _setupLighting() {
    this.scene.add(new THREE.HemisphereLight(0xdbeafe, 0x1e293b, 1.0));
    const sun = new THREE.DirectionalLight(0xfff1d6, 2.2);
    sun.position.set(280, 420, -240);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    sun.shadow.camera.near = 20;
    sun.shadow.camera.far = 1600;
    const d = 600;
    sun.shadow.camera.left = -d; sun.shadow.camera.right = d;
    sun.shadow.camera.top = d; sun.shadow.camera.bottom = -d;
    this.scene.add(sun);
  }

  getBaseTerrainY(x, z) {
    const ridge = Math.exp(-(((z + 300) / 520) ** 2)) * (26 - Math.abs(x) * 0.012);
    const valley = -42 * Math.exp(-(((z + 1200) / 420) ** 2));
    const detail = Math.sin(x * 0.004) * Math.cos(z * 0.004) * 18 + Math.sin(x * 0.012 + z * 0.011) * 6;
    return ridge + valley + detail;
  }

  _setupTerrain() {
    const geo = new THREE.PlaneGeometry(5200, 6800, 96, 112);
    geo.rotateX(-Math.PI / 2);
    const pos = geo.attributes.position;
    const cols = new Float32Array(pos.count * 3);
    const cLow = new THREE.Color(0x1f3a24);
    const cHigh = new THREE.Color(0x4a5e44);
    const tmp = new THREE.Color();

    for (let i = 0; i < pos.count; i++) {
      const x = pos.getX(i);
      const z = pos.getZ(i) + 300;
      pos.setZ(i, z);
      const y = this.getBaseTerrainY(x, z);
      pos.setY(i, y);
      tmp.copy(cLow).lerp(cHigh, Math.max(0, Math.min(1, (y + 30) / 70)));
      cols[i * 3] = tmp.r; cols[i * 3 + 1] = tmp.g; cols[i * 3 + 2] = tmp.b;
    }
    geo.setAttribute('color', new THREE.BufferAttribute(cols, 3));
    geo.computeVertexNormals();

    this.terrainMesh = new THREE.Mesh(
      geo,
      new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.92, metalness: 0.02 })
    );
    this.terrainMesh.receiveShadow = true;
    this.scene.add(this.terrainMesh);

    const grid = new THREE.GridHelper(5200, 80, 0xe8c468, 0x334155);
    grid.position.set(0, 0.3, 300);
    grid.material.opacity = 0.14;
    grid.material.transparent = true;
    this.scene.add(grid);
  }

  _setupOsmBasemap() {
    // Slippy map zoom 15 tiles centered on Darjeeling Town (27.0378°N, 88.2632°E)
    const z = 15;
    const n = 2 ** z;
    const lon2x = (lon) => ((lon + 180) / 360) * n;
    const lat2y = (lat) => {
      const r = (lat * Math.PI) / 180;
      return ((1 - Math.log(Math.tan(r) + 1 / Math.cos(r)) / Math.PI) / 2) * n;
    };
    const x2lon = (xt) => (xt / n) * 360 - 180;
    const y2lat = (yt) => {
      const t = Math.PI - (2 * Math.PI * yt) / n;
      return (180 / Math.PI) * Math.atan(0.5 * (Math.exp(t) - Math.exp(-t)));
    };

    const cx = Math.floor(lon2x(ORIGIN.lon));
    const cy = Math.floor(lat2y(ORIGIN.lat));
    const terrainGrp = this._getLayerGroup('terrain');

    for (let dx = -2; dx <= 2; dx++) {
      for (let dy = -2; dy <= 2; dy++) {
        const tx = cx + dx;
        const ty = cy + dy;
        const nw = wgs84ToWorld(y2lat(ty), x2lon(tx), ORIGIN.eleM);
        const se = wgs84ToWorld(y2lat(ty + 1), x2lon(tx + 1), ORIGIN.eleM);
        const tileW = Math.abs(se.x - nw.x);
        const tileH = Math.abs(se.z - nw.z);
        const midX = (nw.x + se.x) * 0.5;
        const midZ = (nw.z + se.z) * 0.5;

        const loader = new THREE.TextureLoader();
        loader.setCrossOrigin('anonymous');
        loader.load(`https://tile.openstreetmap.org/${z}/${tx}/${ty}.png`, (tex) => {
          tex.colorSpace = THREE.SRGBColorSpace;
          const plane = new THREE.Mesh(
            new THREE.PlaneGeometry(tileW, tileH),
            new THREE.MeshBasicMaterial({
              map: tex,
              transparent: true,
              opacity: 0.72,
              depthWrite: false,
              polygonOffset: true,
              polygonOffsetFactor: -1,
            })
          );
          plane.rotation.x = -Math.PI / 2;
          plane.position.set(midX, this.getTerrainHeightAt(midX, midZ) + 0.6, midZ);
          terrainGrp.add(plane);
        });
      }
    }
  }

  getTerrainHeightAt(x, z) {
    const rc = new THREE.Raycaster(new THREE.Vector3(x, 600, z), new THREE.Vector3(0, -1, 0));
    const hits = rc.intersectObject(this.terrainMesh, false);
    if (hits.length > 0) return hits[0].point.y;
    return this.getBaseTerrainY(x, z);
  }

  async _loadRealDarjeelingMap() {
    const roadGrp = this._getLayerGroup('roads');
    const lmGrp = this._getLayerGroup('landmarks');
    const riverGrp = this._getLayerGroup('rivers');

    try {
      const res = await fetch('./admin/data/minimap_roads.json?v=3');
      if (res.ok) {
        const data = await res.json();
        const roads = data.roads || [];
        const matMain = new THREE.LineBasicMaterial({ color: 0xf59e0b });
        const matSec = new THREE.LineBasicMaterial({ color: 0xe2e8f0 });
        const matPed = new THREE.LineBasicMaterial({ color: 0x34d399 });
        const matRes = new THREE.LineBasicMaterial({ color: 0x94a3b8 });

        for (const r of roads) {
          if (!Array.isArray(r.pts) || r.pts.length < 2) continue;
          const pts = r.pts.map(([rx, rz]) => new THREE.Vector3(rx, this.getBaseTerrainY(rx, rz) + 1.2, rz));
          this.roadPolylines.push(pts);
          const geo = new THREE.BufferGeometry().setFromPoints(pts);
          const mat = r.cat === 'main' ? matMain : r.cat === 'secondary' ? matSec : r.cat === 'pedestrian_only' ? matPed : matRes;
          roadGrp.add(new THREE.Line(geo, mat));
        }
      }
    } catch (e) {
      console.warn('[Studio3D] minimap_roads load fallback:', e);
    }

    try {
      const res = await fetch('./admin/data/landmarks.json?v=3');
      if (res.ok) {
        const data = await res.json();
        const pinMat = new THREE.MeshStandardMaterial({ color: 0xa855f7, emissive: 0x7e22ce, emissiveIntensity: 0.6 });
        for (const lm of data.landmarks || []) {
          const lp = lm.local_pos || [0, 0, 0];
          const lx = Number(lp[0]), lz = Number(lp[2]);
          const ly = this.getBaseTerrainY(lx, lz) + 2.0;

          const pin = new THREE.Mesh(new THREE.OctahedronGeometry(4.5, 0), pinMat);
          pin.position.set(lx, ly + 6, lz);
          lmGrp.add(pin);

          const c = document.createElement('canvas');
          c.width = 256; c.height = 48;
          const ctx = c.getContext('2d');
          ctx.fillStyle = 'rgba(10, 16, 26, 0.85)';
          ctx.fillRect(0, 0, 256, 48);
          ctx.strokeStyle = '#e8c468';
          ctx.strokeRect(1, 1, 254, 46);
          ctx.fillStyle = '#f8fafc';
          ctx.font = 'bold 18px Inter, sans-serif';
          ctx.textAlign = 'center';
          ctx.textBaseline = 'middle';
          ctx.fillText(String(lm.name || '').slice(0, 24), 128, 24);

          const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: new THREE.CanvasTexture(c), depthTest: false }));
          sprite.position.set(lx, ly + 17, lz);
          sprite.scale.set(42, 8, 1);
          lmGrp.add(sprite);
        }
      }
    } catch (e) {
      console.warn('[Studio3D] landmarks load fallback:', e);
    }

    const rPts = [[-650, -920], [-200, -1040], [150, -1110], [520, -1150], [960, -1290]].map(
      ([rx, rz]) => new THREE.Vector3(rx, this.getBaseTerrainY(rx, rz) + 1.4, rz)
    );
    riverGrp.add(new THREE.Line(new THREE.BufferGeometry().setFromPoints(rPts), new THREE.LineBasicMaterial({ color: 0x38bdf8 })));
  }

  _getLayerGroup(layerId) {
    const key = layerId || 'buildings';
    if (!this.layerGroups.has(key)) {
      const g = new THREE.Group();
      g.name = `Layer_${key}`;
      this.scene.add(g);
      this.layerGroups.set(key, g);
    }
    return this.layerGroups.get(key);
  }

  applyLayerStates(layers) {
    for (const l of layers) {
      const g = this._getLayerGroup(l.id);
      g.visible = l.visible !== false;
      g.traverse((o) => {
        if (o.material) {
          o.material.transparent = (l.opacity ?? 1) < 0.99;
          o.material.opacity = l.opacity ?? 1;
        }
      });
    }
  }

  async syncObjectMesh(obj, assets = []) {
    // Remove old mesh if present
    const existing = this.objectMap.get(obj.id);
    if (existing?.mesh) {
      existing.mesh.parent?.remove(existing.mesh);
      if (this.transform.object === existing.mesh) this.transform.detach();
    }

    if (obj.status === 'deleted') {
      this.objectMap.delete(obj.id);
      return;
    }

    let mesh;
    const asset = obj.assetRef ? assets.find((a) => a.id === obj.assetRef) : null;
    if (asset && asset.downloadUrl) {
      mesh = await this._loadAssetMesh(asset);
    } else {
      mesh = createArchitecturalBuilding(THREE, obj);
    }

    const pos = wgs84ToWorld(obj.lat, obj.lon, obj.elevationM, (x, z) => this.getTerrainHeightAt(x, z));
    mesh.position.set(Number(obj.x ?? pos.x), Number(obj.y ?? pos.y), Number(obj.z ?? pos.z));
    mesh.rotation.set(
      THREE.MathUtils.degToRad(obj.rotX || 0),
      THREE.MathUtils.degToRad(obj.rotY || 0),
      THREE.MathUtils.degToRad(obj.rotZ || 0)
    );
    mesh.scale.set(obj.scaleX || 1, obj.scaleY || 1, obj.scaleZ || 1);
    mesh.userData.objectId = obj.id;

    const grp = this._getLayerGroup(obj.layer || obj.category || 'buildings');
    grp.add(mesh);
    this.objectMap.set(obj.id, { data: obj, mesh });

    if (this.selectedIds.has(obj.id)) {
      this.transform.attach(mesh);
    }
  }

  async _loadAssetMesh(asset) {
    const ext = String(asset.format || '').toLowerCase();
    try {
      if (ext === 'glb' || ext === 'gltf') {
        const gltf = await this.gltfLoader.loadAsync(asset.downloadUrl);
        return gltf.scene;
      }
      if (ext === 'obj') {
        return await this.objLoader.loadAsync(asset.downloadUrl);
      }
      if (ext === 'fbx') {
        return await this.fbxLoader.loadAsync(asset.downloadUrl);
      }
      if (ext === 'stl') {
        const geom = await this.stlLoader.loadAsync(asset.downloadUrl);
        return new THREE.Mesh(geom, new THREE.MeshStandardMaterial({ color: 0xe8c468, roughness: 0.6 }));
      }
    } catch (err) {
      console.warn('[Studio3D] Asset load fallback:', err);
    }
    // Proxy mesh for .blend or fallback
    const grp = new THREE.Group();
    const box = new THREE.Mesh(
      new THREE.BoxGeometry(8, 8, 8),
      new THREE.MeshStandardMaterial({ color: 0xa855f7, wireframe: ext === 'blend', roughness: 0.5 })
    );
    box.position.y = 4;
    grp.add(box);
    return grp;
  }

  selectObject(id, additive = false) {
    if (!additive && !this.multiSelectMode) this.selectedIds.clear();
    if (id) this.selectedIds.add(id);

    const entry = id ? this.objectMap.get(id) : null;
    if (entry?.mesh) {
      this.transform.attach(entry.mesh);
    } else if (this.selectedIds.size === 0) {
      this.transform.detach();
    }
    this.onSelect?.(Array.from(this.selectedIds));
  }

  focusObject(id) {
    const entry = this.objectMap.get(id);
    if (!entry?.mesh) return;
    const p = entry.mesh.position;
    this.orbit.target.copy(p);
    this.camera.position.set(p.x + 38, p.y + 28, p.z + 44);
    this.orbit.update();
  }

  setTransformMode(mode) {
    this.transform.setMode(mode); // 'translate' | 'rotate' | 'scale'
  }

  snapSelectedToGround() {
    for (const id of this.selectedIds) {
      const entry = this.objectMap.get(id);
      if (!entry) continue;
      const p = entry.mesh.position;
      p.y = this.getTerrainHeightAt(p.x, p.z);
    }
    this._syncSelectedFromMeshes();
  }

  alignSelectedToRoad() {
    for (const id of this.selectedIds) {
      const entry = this.objectMap.get(id);
      if (!entry || this.roadPolylines.length === 0) continue;
      const p = entry.mesh.position;
      let bestDist = Infinity, bestYaw = entry.mesh.rotation.y;
      for (const poly of this.roadPolylines) {
        for (let i = 0; i < poly.length - 1; i++) {
          const a = poly[i], b = poly[i + 1];
          const mid = a.clone().add(b).multiplyScalar(0.5);
          const d = mid.distanceTo(p);
          if (d < bestDist) {
            bestDist = d;
            bestYaw = Math.atan2(b.x - a.x, b.z - a.z);
          }
        }
      }
      entry.mesh.rotation.y = bestYaw;
    }
    this._syncSelectedFromMeshes();
  }

  alignSelectedToNearestBuilding() {
    for (const id of this.selectedIds) {
      const entry = this.objectMap.get(id);
      if (!entry) continue;
      let bestDist = Infinity, bestYaw = entry.mesh.rotation.y;
      for (const [otherId, other] of this.objectMap.entries()) {
        if (otherId === id) continue;
        const d = other.mesh.position.distanceTo(entry.mesh.position);
        if (d < bestDist) {
          bestDist = d;
          bestYaw = other.mesh.rotation.y;
        }
      }
      entry.mesh.rotation.y = bestYaw;
    }
    this._syncSelectedFromMeshes();
  }

  _syncSelectedFromMeshes() {
    const updated = [];
    for (const id of this.selectedIds) {
      const entry = this.objectMap.get(id);
      if (!entry) continue;
      const m = entry.mesh;
      const geo = worldToWgs84(m.position.x, m.position.y, m.position.z);
      Object.assign(entry.data, {
        x: Number(m.position.x.toFixed(3)),
        y: Number(m.position.y.toFixed(3)),
        z: Number(m.position.z.toFixed(3)),
        lat: Number(geo.lat.toFixed(6)),
        lon: Number(geo.lon.toFixed(6)),
        elevationM: Number(geo.eleM.toFixed(2)),
        rotX: Number(THREE.MathUtils.radToDeg(m.rotation.x).toFixed(2)),
        rotY: Number(THREE.MathUtils.radToDeg(m.rotation.y).toFixed(2)),
        rotZ: Number(THREE.MathUtils.radToDeg(m.rotation.z).toFixed(2)),
        scaleX: Number(m.scale.x.toFixed(3)),
        scaleY: Number(m.scale.y.toFixed(3)),
        scaleZ: Number(m.scale.z.toFixed(3)),
      });
      updated.push(entry.data);
    }
    this.onTransformChange?.(updated);
  }

  _applyTerrainBrush(hitPoint) {
    const pos = this.terrainMesh.geometry.attributes.position;
    const r = this.terrainBrushRadius;
    const delta = this.terrainBrush === 'raise' ? 2.2 : this.terrainBrush === 'lower' ? -2.2 : 0;
    for (let i = 0; i < pos.count; i++) {
      const vx = pos.getX(i), vz = pos.getZ(i);
      const d = Math.hypot(vx - hitPoint.x, vz - hitPoint.z);
      if (d < r) {
        const falloff = 1 - d / r;
        if (this.terrainBrush === 'flatten') {
          pos.setY(i, THREE.MathUtils.lerp(pos.getY(i), hitPoint.y, falloff * 0.5));
        } else {
          pos.setY(i, pos.getY(i) + delta * falloff);
        }
      }
    }
    pos.needsUpdate = true;
    this.terrainMesh.geometry.computeVertexNormals();
    this.onTerrainEdit?.(hitPoint);
  }

  _bindPointer() {
    const rc = new THREE.Raycaster();
    const ndc = new THREE.Vector2();
    let down = { x: 0, y: 0 };

    this.canvas.addEventListener('pointerdown', (e) => { down = { x: e.clientX, y: e.clientY }; });
    this.canvas.addEventListener('pointerup', (e) => {
      if (this.transform.dragging) return;
      if (Math.hypot(e.clientX - down.x, e.clientY - down.y) > 8) return;
      const rect = this.canvas.getBoundingClientRect();
      ndc.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      ndc.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
      rc.setFromCamera(ndc, this.camera);

      if (this.terrainBrush !== 'off') {
        const tHits = rc.intersectObject(this.terrainMesh, false);
        if (tHits.length > 0) this._applyTerrainBrush(tHits[0].point);
        return;
      }

      const roots = Array.from(this.objectMap.values()).map((v) => v.mesh);
      const hits = rc.intersectObjects(roots, true);
      if (hits.length > 0) {
        let cur = hits[0].object;
        while (cur && !cur.userData.objectId) cur = cur.parent;
        if (cur?.userData.objectId) {
          this.selectObject(cur.userData.objectId, e.shiftKey);
        }
      }
    });

    window.addEventListener('resize', () => {
      const w = this.canvas.clientWidth;
      const h = Math.max(1, this.canvas.clientHeight);
      this.camera.aspect = w / h;
      this.camera.updateProjectionMatrix();
      this.renderer.setSize(w, h, false);
    });
  }

  _animate() {
    requestAnimationFrame(() => this._animate());
    this.orbit.update();
    this.renderer.render(this.scene, this.camera);
  }
}
