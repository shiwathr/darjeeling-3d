// 10-Module SUPER OWNER Administration UI, Undo/Redo, Copy/Paste, Group/Ungroup,
// Autosave, Revisions, Backups & Tablet Touch Manipulation for DARJEELING 3D.

import {
  DEFAULT_LAYERS,
  ENVIRONMENT_CATEGORIES,
  SEED_DARJEELING_OBJECTS,
  wgs84ToWorld,
  worldToWgs84,
  wgs84ToUtm45n,
  utm45nToWgs84,
} from './geo-precision.js';

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

export class SuperOwnerStudioUI {
  constructor(backend, engine) {
    this.backend = backend;
    this.engine = engine;

    this.objects = [];
    this.layers = structuredClone(DEFAULT_LAYERS);
    this.assets = [];
    this.clipboard = [];
    this.undoStack = [];
    this.redoStack = [];
    this.activeModule = 'map';
    this.settings = { autosave: true, autosaveSec: 15, defaultStatus: 'draft' };

    this._bindAuthGate();
    this._bindTopBar();
    this._bindTouchNudgePad();
    this._startAutosaveTimer();
  }

  _bindAuthGate() {
    const gate = document.getElementById('auth-gate');
    const authBadge = document.getElementById('owner-badge');
    const msg = document.getElementById('gate-msg');

    document.getElementById('gate-google-btn').addEventListener('click', async () => {
      msg.textContent = 'Signing in with Google...';
      try {
        await this.backend.loginWithGoogle();
      } catch (e) {
        msg.textContent = e.message;
      }
    });

    document.getElementById('gate-email-form').addEventListener('submit', async (e) => {
      e.preventDefault();
      msg.textContent = 'Authenticating...';
      try {
        await this.backend.loginWithEmail(
          document.getElementById('gate-email').value,
          document.getElementById('gate-pass').value
        );
      } catch (err) {
        msg.textContent = err.message;
      }
    });

    document.getElementById('btn-logout').addEventListener('click', () => this.backend.logout());

    this.backend.onChange(async (st) => {
      if (!st.authenticated) {
        gate.style.display = 'flex';
        authBadge.textContent = 'Signed Out';
        return;
      }
      authBadge.textContent = `${st.displayName} · ${st.role}`;
      if (!st.canEdit) {
        gate.style.display = 'flex';
        msg.textContent = !st.emailVerified
          ? `Signed in as ${st.email}, but email is not verified. Use "Sign in with Google" for instant SUPER_OWNER access.`
          : `Signed in as ${st.email} (${st.role}). SUPER_OWNER or ADMIN privileges required to edit.`;
        return;
      }
      gate.style.display = 'none';
      await this.loadInitialData();
      this.renderModule();
    });
  }

  async loadInitialData() {
    try {
      const [cloudObjs, cloudLayers, cloudAssets, cloudSettings] = await Promise.all([
        this.backend.loadObjects().catch(() => []),
        this.backend.loadLayers().catch(() => []),
        this.backend.listAssets().catch(() => []),
        this.backend.loadPlatformSettings().catch(() => null),
      ]);

      if (cloudSettings) Object.assign(this.settings, cloudSettings);
      if (cloudLayers.length > 0) {
        for (const cl of cloudLayers) {
          const idx = this.layers.findIndex((l) => l.id === cl.id);
          if (idx !== -1) Object.assign(this.layers[idx], cl);
          else this.layers.push(cl);
        }
      }
      this.assets = cloudAssets;

      if (cloudObjs.length > 0) {
        this.objects = cloudObjs.map((o) => ({
          ...o,
          dimensions: o.dimensionsJson ? JSON.parse(o.dimensionsJson) : (o.dimensions || { width: 12, depth: 10, floorHeight: 3.2 }),
          arch: o.archJson ? JSON.parse(o.archJson) : (o.arch || {}),
        }));
      } else {
        this.objects = structuredClone(SEED_DARJEELING_OBJECTS);
      }
    } catch (_) {
      this.objects = structuredClone(SEED_DARJEELING_OBJECTS);
    }

    this.engine.applyLayerStates(this.layers);
    for (const obj of this.objects) {
      await this.engine.syncObjectMesh(obj, this.assets);
    }
    if (this.objects[0]) this.engine.selectObject(this.objects[0].id);
  }

  _bindTopBar() {
    document.querySelectorAll('[data-mod]').forEach((btn) => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('[data-mod]').forEach((b) => b.classList.remove('active'));
        btn.classList.add('active');
        this.activeModule = btn.dataset.mod;
        this.renderModule();
      });
    });

    document.getElementById('btn-save-all').addEventListener('click', () => this.saveSelected('Manual save'));
    document.getElementById('btn-publish-all').addEventListener('click', () => this.publishSelected());
    document.getElementById('btn-undo').addEventListener('click', () => this.undo());
    document.getElementById('btn-redo').addEventListener('click', () => this.redo());
    document.getElementById('btn-toggle-sidebar').addEventListener('click', () => {
      document.getElementById('studio-sidebar').classList.toggle('collapsed');
    });
  }

  _bindTouchNudgePad() {
    const nudge = (dx, dy, dz, drotY = 0) => {
      const sel = this.getSelectedObjects();
      if (!sel.length) return;
      this.pushUndo(sel[0]);
      for (const obj of sel) {
        obj.x = Number(((obj.x || 0) + dx).toFixed(3));
        obj.y = Number(((obj.y || 0) + dy).toFixed(3));
        obj.z = Number(((obj.z || 0) + dz).toFixed(3));
        obj.rotY = Number(((obj.rotY || 0) + drotY).toFixed(2));
        const g = worldToWgs84(obj.x, obj.y, obj.z);
        obj.lat = Number(g.lat.toFixed(6));
        obj.lon = Number(g.lon.toFixed(6));
        obj.elevationM = Number(g.eleM.toFixed(2));
        this.engine.syncObjectMesh(obj, this.assets);
      }
      this.renderModule();
    };

    document.getElementById('nudge-xn').addEventListener('click', () => nudge(-1, 0, 0));
    document.getElementById('nudge-xp').addEventListener('click', () => nudge(1, 0, 0));
    document.getElementById('nudge-zn').addEventListener('click', () => nudge(0, 0, -1));
    document.getElementById('nudge-zp').addEventListener('click', () => nudge(0, 0, 1));
    document.getElementById('nudge-yp').addEventListener('click', () => nudge(0, 0.5, 0));
    document.getElementById('nudge-yn').addEventListener('click', () => nudge(0, -0.5, 0));
    document.getElementById('nudge-rl').addEventListener('click', () => nudge(0, 0, 0, -15));
    document.getElementById('nudge-rr').addEventListener('click', () => nudge(0, 0, 0, 15));
    document.getElementById('nudge-snap').addEventListener('click', () => {
      this.engine.snapSelectedToGround();
      this.renderModule();
    });
  }

  getSelectedObjects() {
    const ids = Array.from(this.engine.selectedIds);
    return this.objects.filter((o) => ids.includes(o.id) && o.status !== 'deleted');
  }

  pushUndo(obj) {
    this.undoStack.push(structuredClone(obj));
    if (this.undoStack.length > 40) this.undoStack.shift();
    this.redoStack = [];
  }

  async undo() {
    const prev = this.undoStack.pop();
    if (!prev) return;
    const cur = this.objects.find((o) => o.id === prev.id);
    if (cur) this.redoStack.push(structuredClone(cur));
    const idx = this.objects.findIndex((o) => o.id === prev.id);
    if (idx !== -1) this.objects[idx] = prev;
    await this.engine.syncObjectMesh(prev, this.assets);
    this.renderModule();
  }

  async redo() {
    const next = this.redoStack.pop();
    if (!next) return;
    const cur = this.objects.find((o) => o.id === next.id);
    if (cur) this.undoStack.push(structuredClone(cur));
    const idx = this.objects.findIndex((o) => o.id === next.id);
    if (idx !== -1) this.objects[idx] = next;
    await this.engine.syncObjectMesh(next, this.assets);
    this.renderModule();
  }

  async saveSelected(note = 'Save') {
    const statusEl = document.getElementById('save-status');
    const sel = this.getSelectedObjects();
    if (!sel.length) return;
    statusEl.textContent = 'Saving...';
    try {
      for (const o of sel) {
        const saved = await this.backend.saveObject(o, note);
        Object.assign(o, saved);
      }
      statusEl.textContent = `Saved (${new Date().toLocaleTimeString()})`;
    } catch (e) {
      statusEl.textContent = `Save error: ${e.message}`;
    }
  }

  async publishSelected() {
    for (const o of this.getSelectedObjects()) o.status = 'published';
    await this.saveSelected('Published to live map');
    this.renderModule();
  }

  _startAutosaveTimer() {
    setInterval(() => {
      if (this.settings.autosave && this.backend.getState().canEdit && this.getSelectedObjects().length > 0) {
        this.saveSelected('Autosave');
      }
    }, 20000);
  }

  // --- Render Active Dashboard Module ---
  async renderModule() {
    const panel = document.getElementById('inspector-body');
    const sel = this.getSelectedObjects();
    const primary = sel[0] || null;
    const st = this.backend.getState();

    if (this.activeModule === 'map') {
      panel.innerHTML = `
        <div class="sec-h">Map Editor &amp; Transform</div>
        <div class="btn-grid-3">
          <button class="btn-ui" id="t-move">Move</button>
          <button class="btn-ui" id="t-rot">Rotate</button>
          <button class="btn-ui" id="t-scale">Scale</button>
        </div>
        <div class="btn-grid-2" style="margin-top:6px;">
          <button class="btn-ui" id="t-snap">Snap to Ground</button>
          <button class="btn-ui" id="t-road">Align to Road</button>
          <button class="btn-ui" id="t-bldg">Align to Building</button>
          <button class="btn-ui" id="t-multi">${this.engine.multiSelectMode ? 'Multi: ON' : 'Multi: OFF'}</button>
          <button class="btn-ui" id="t-copy">Copy (${sel.length})</button>
          <button class="btn-ui" id="t-paste">Paste (${this.clipboard.length})</button>
          <button class="btn-ui" id="t-group">Group Selected</button>
          <button class="btn-ui" id="t-ungroup">Ungroup</button>
        </div>
        <div class="sec-h" style="margin-top:12px;">Selected (${sel.length})</div>
        ${primary ? `
          <div class="card-box">
            <b>${esc(primary.name)}</b> <span class="pill">${esc(primary.status)} v${primary.version || 1}</span>
            <div class="sub-txt">ID: ${esc(primary.id)} · Category: ${esc(primary.category)}</div>
            <div class="sub-txt">GPS: ${Number(primary.lat).toFixed(5)}°, ${Number(primary.lon).toFixed(5)}° · ${Number(primary.elevationM).toFixed(1)}m ASL</div>
            <div class="btn-grid-2" style="margin-top:8px;">
              <button class="btn-ui" id="t-focus">Focus Camera</button>
              <button class="btn-ui" id="t-draft">${primary.status === 'draft' ? 'Set Published' : 'Set Draft'}</button>
            </div>
          </div>
        ` : '<div class="sub-txt">Tap any object in the 3D viewport to edit.</div>'}
      `;
      panel.querySelector('#t-move').addEventListener('click', () => this.engine.setTransformMode('translate'));
      panel.querySelector('#t-rot').addEventListener('click', () => this.engine.setTransformMode('rotate'));
      panel.querySelector('#t-scale').addEventListener('click', () => this.engine.setTransformMode('scale'));
      panel.querySelector('#t-snap').addEventListener('click', () => { this.engine.snapSelectedToGround(); this.renderModule(); });
      panel.querySelector('#t-road').addEventListener('click', () => { this.engine.alignSelectedToRoad(); this.renderModule(); });
      panel.querySelector('#t-bldg').addEventListener('click', () => { this.engine.alignSelectedToNearestBuilding(); this.renderModule(); });
      panel.querySelector('#t-multi').addEventListener('click', () => {
        this.engine.multiSelectMode = !this.engine.multiSelectMode;
        this.renderModule();
      });
      panel.querySelector('#t-copy').addEventListener('click', () => {
        this.clipboard = sel.map((o) => structuredClone(o));
        this.renderModule();
      });
      panel.querySelector('#t-paste').addEventListener('click', async () => {
        for (const c of this.clipboard) {
          const copy = {
            ...structuredClone(c),
            id: `obj_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 5)}`,
            name: `${c.name} (Copy)`,
            x: (c.x || 0) + 14,
            z: (c.z || 0) + 14,
            version: 0,
            status: this.settings.defaultStatus,
          };
          const g = worldToWgs84(copy.x, copy.y || 0, copy.z);
          copy.lat = g.lat; copy.lon = g.lon;
          this.objects.push(copy);
          await this.engine.syncObjectMesh(copy, this.assets);
          this.engine.selectObject(copy.id);
        }
        this.renderModule();
      });
      panel.querySelector('#t-group').addEventListener('click', () => {
        const gid = `grp_${Date.now().toString(36)}`;
        sel.forEach((o) => { o.groupId = gid; });
        this.saveSelected('Grouped objects');
      });
      panel.querySelector('#t-ungroup').addEventListener('click', () => {
        sel.forEach((o) => { o.groupId = ''; });
        this.saveSelected('Ungrouped objects');
      });
      panel.querySelector('#t-focus')?.addEventListener('click', () => this.engine.focusObject(primary.id));
      panel.querySelector('#t-draft')?.addEventListener('click', () => {
        primary.status = primary.status === 'draft' ? 'published' : 'draft';
        this.saveSelected(`Status -> ${primary.status}`);
        this.renderModule();
      });
      return;
    }

    if (this.activeModule === 'buildings') {
      const activeObjs = this.objects.filter((o) => o.status !== 'deleted');
      panel.innerHTML = `
        <div class="sec-h">Building &amp; Object Manager</div>
        <button class="btn-gold" id="b-new" style="width:100%;margin-bottom:8px;">+ Create New Building</button>
        <div class="list-stack">
          ${activeObjs.map((o) => `
            <div class="card-box ${sel.some((s) => s.id === o.id) ? 'sel' : ''}">
              <div style="display:flex;justify-content:space-between;align-items:center;gap:6px;">
                <div>
                  <b>${esc(o.name)}</b> <span class="pill">${esc(o.category)}</span>
                  <div class="sub-txt">${esc(o.status)} · v${o.version || 1}</div>
                </div>
                <div style="display:flex;gap:4px;">
                  <button class="btn-xs b-sel" data-id="${esc(o.id)}">Select</button>
                  <button class="btn-xs b-dup" data-id="${esc(o.id)}">Dup</button>
                  <button class="btn-xs danger b-del" data-id="${esc(o.id)}">Del</button>
                </div>
              </div>
            </div>
          `).join('')}
        </div>
      `;
      panel.querySelector('#b-new').addEventListener('click', async () => {
        const t = this.engine.orbit.target;
        const y = this.engine.getTerrainHeightAt(t.x, t.z);
        const geo = worldToWgs84(t.x, y, t.z);
        const obj = {
          id: `obj_${Date.now().toString(36)}`,
          name: 'New Darjeeling Structure',
          category: 'buildings',
          layer: 'buildings',
          lat: Number(geo.lat.toFixed(6)),
          lon: Number(geo.lon.toFixed(6)),
          elevationM: Number(geo.eleM.toFixed(2)),
          x: Number(t.x.toFixed(2)),
          y: Number(y.toFixed(2)),
          z: Number(t.z.toFixed(2)),
          rotX: 0, rotY: 0, rotZ: 0,
          scaleX: 1, scaleY: 1, scaleZ: 1,
          dimensions: { width: 12, depth: 10, floorHeight: 3.2 },
          arch: {
            floors: 2, roofStyle: 'pitched_corrugated', windowStyle: 'timber_frame',
            wallMaterial: 'stone_masonry', wallColor: '#e2d9c8', roofColor: '#8b3a2b', trimColor: '#4a3525',
            balcony: true, signage: '',
          },
          status: this.settings.defaultStatus,
          version: 0,
        };
        this.objects.push(obj);
        await this.engine.syncObjectMesh(obj, this.assets);
        this.engine.selectObject(obj.id);
        await this.saveSelected('Created building');
        this.renderModule();
      });
      panel.querySelectorAll('.b-sel').forEach((b) => b.addEventListener('click', () => {
        this.engine.selectObject(b.dataset.id);
        this.engine.focusObject(b.dataset.id);
        this.renderModule();
      }));
      panel.querySelectorAll('.b-dup').forEach((b) => b.addEventListener('click', async () => {
        const src = this.objects.find((o) => o.id === b.dataset.id);
        if (!src) return;
        const copy = { ...structuredClone(src), id: `obj_${Date.now().toString(36)}`, name: `${src.name} Copy`, x: (src.x || 0) + 16, version: 0 };
        this.objects.push(copy);
        await this.engine.syncObjectMesh(copy, this.assets);
        this.engine.selectObject(copy.id);
        this.renderModule();
      }));
      panel.querySelectorAll('.b-del').forEach((b) => b.addEventListener('click', async () => {
        const target = this.objects.find((o) => o.id === b.dataset.id);
        if (!target) return;
        target.status = 'deleted';
        await this.engine.syncObjectMesh(target, this.assets);
        await this.backend.saveObject(target, 'Soft-deleted to recovery bin');
        this.renderModule();
      }));
      return;
    }

    if (this.activeModule === 'assets') {
      panel.innerHTML = `
        <div class="sec-h">3D Asset Library</div>
        <div class="sub-txt" style="margin-bottom:8px;">Import .glb, .gltf, .obj, .fbx, .stl, or .blend (with Blender CLI conversion pipeline).</div>
        <label class="btn-gold" style="display:block;text-align:center;cursor:pointer;margin-bottom:10px;">
          + Upload 3D Model
          <input type="file" id="asset-upload" accept=".glb,.gltf,.obj,.fbx,.stl,.blend" hidden />
        </label>
        <div id="asset-msg" class="sub-txt"></div>
        <div class="list-stack">
          ${this.assets.map((a) => `
            <div class="card-box">
              <b>${esc(a.name)}</b> <span class="pill">${esc(a.format)} v${a.version}</span>
              <div class="sub-txt">${esc(a.filename)} · ${Math.round((a.sizeBytes || 0) / 1024)} KB</div>
              <div style="display:flex;gap:6px;margin-top:6px;flex-wrap:wrap;">
                <button class="btn-xs a-assign" data-aid="${esc(a.id)}">Assign to Selected</button>
                <label class="btn-xs" style="cursor:pointer;">Replace <input type="file" class="a-rep" data-aid="${esc(a.id)}" accept=".glb,.gltf,.obj,.fbx,.stl,.blend" hidden /></label>
              </div>
            </div>
          `).join('') || '<div class="sub-txt">No 3D models uploaded yet.</div>'}
        </div>
      `;
      panel.querySelector('#asset-upload').addEventListener('change', async (e) => {
        const file = e.target.files?.[0];
        if (!file) return;
        panel.querySelector('#asset-msg').textContent = `Uploading ${file.name}...`;
        try {
          const uploaded = await this.backend.uploadModelAsset(file);
          this.assets.unshift(uploaded);
          panel.querySelector('#asset-msg').textContent = file.name.endsWith('.blend')
            ? `Uploaded ${file.name}. Run tools/blender/convert_blend_to_glb.py for full mesh export.`
            : `Uploaded ${file.name}.`;
          this.renderModule();
        } catch (err) {
          panel.querySelector('#asset-msg').textContent = err.message;
        }
      });
      panel.querySelectorAll('.a-assign').forEach((btn) => btn.addEventListener('click', async () => {
        if (!primary) return alert('Select a building or object first.');
        this.pushUndo(primary);
        primary.assetRef = btn.dataset.aid;
        await this.engine.syncObjectMesh(primary, this.assets);
        await this.saveSelected(`Assigned 3D model ${btn.dataset.aid}`);
      }));
      panel.querySelectorAll('.a-rep').forEach((inp) => inp.addEventListener('change', async (e) => {
        const f = e.target.files?.[0];
        const prev = this.assets.find((a) => a.id === inp.dataset.aid);
        if (!f || !prev) return;
        const updated = await this.backend.uploadModelAsset(f, {
          id: prev.id,
          name: prev.name,
          version: (prev.version || 1) + 1,
          history: prev.historyJson ? JSON.parse(prev.historyJson) : [],
        });
        Object.assign(prev, updated);
        for (const o of this.objects.filter((x) => x.assetRef === prev.id)) {
          await this.engine.syncObjectMesh(o, this.assets);
        }
        this.renderModule();
      }));
      return;
    }

    if (this.activeModule === 'arch') {
      if (!primary) {
        panel.innerHTML = '<div class="sec-h">Architectural Editor</div><div class="sub-txt">Select a building in the 3D viewport to customize its architecture.</div>';
        return;
      }
      const arch = primary.arch || {};
      const dims = primary.dimensions || { width: 12, depth: 10, floorHeight: 3.2 };
      panel.innerHTML = `
        <div class="sec-h">Architectural Editor — ${esc(primary.name)}</div>
        <div class="form-grid">
          <label>Name <input class="inp" id="ar-name" value="${esc(primary.name)}" /></label>
          <label>Floors <input class="inp" id="ar-floors" type="number" min="1" max="12" value="${arch.floors || 2}" /></label>
          <label>Width (m) <input class="inp" id="ar-w" type="number" min="3" max="80" step="0.5" value="${dims.width || 12}" /></label>
          <label>Depth (m) <input class="inp" id="ar-d" type="number" min="3" max="80" step="0.5" value="${dims.depth || 10}" /></label>
          <label>Floor H (m) <input class="inp" id="ar-fh" type="number" min="2.2" max="8" step="0.2" value="${dims.floorHeight || 3.2}" /></label>
          <label>Roof Style
            <select class="inp" id="ar-roof">
              ${['pitched_corrugated', 'gable', 'hip', 'flat_terrace', 'colonial_dormer', 'pagoda'].map((r) => `<option value="${r}" ${arch.roofStyle === r ? 'selected' : ''}>${r}</option>`).join('')}
            </select>
          </label>
          <label>Wall Material
            <select class="inp" id="ar-mat">
              ${['stone_masonry', 'red_brick', 'timber_plank', 'plaster_colonial', 'concrete'].map((m) => `<option value="${m}" ${arch.wallMaterial === m ? 'selected' : ''}>${m}</option>`).join('')}
            </select>
          </label>
          <label>Windows &amp; Doors
            <select class="inp" id="ar-win">
              ${['colonial_arched', 'timber_frame', 'modern_glass', 'shopfront'].map((w) => `<option value="${w}" ${arch.windowStyle === w ? 'selected' : ''}>${w}</option>`).join('')}
            </select>
          </label>
          <label>Wall Color <input class="inp" id="ar-wc" type="color" value="${esc(arch.wallColor || '#e2d9c8')}" /></label>
          <label>Roof Color <input class="inp" id="ar-rc" type="color" value="${esc(arch.roofColor || '#8b3a2b')}" /></label>
          <label>Trim Color <input class="inp" id="ar-tc" type="color" value="${esc(arch.trimColor || '#4a3525')}" /></label>
          <label>Signage <input class="inp" id="ar-sign" value="${esc(arch.signage || '')}" /></label>
        </div>
        <label style="display:flex;align-items:center;gap:8px;margin-top:8px;font-size:12px;">
          <input type="checkbox" id="ar-bal" ${arch.balcony ? 'checked' : ''} /> Wooden / Iron Balconies
        </label>
        <div class="btn-grid-2" style="margin-top:10px;">
          <button class="btn-gold" id="ar-apply">Apply to 3D</button>
          <button class="btn-ui" id="ar-reset-model">Use Procedural</button>
        </div>
      `;
      panel.querySelector('#ar-apply').addEventListener('click', async () => {
        this.pushUndo(primary);
        primary.name = panel.querySelector('#ar-name').value;
        primary.dimensions = {
          width: Number(panel.querySelector('#ar-w').value),
          depth: Number(panel.querySelector('#ar-d').value),
          floorHeight: Number(panel.querySelector('#ar-fh').value),
        };
        primary.arch = {
          floors: Number(panel.querySelector('#ar-floors').value),
          roofStyle: panel.querySelector('#ar-roof').value,
          wallMaterial: panel.querySelector('#ar-mat').value,
          windowStyle: panel.querySelector('#ar-win').value,
          wallColor: panel.querySelector('#ar-wc').value,
          roofColor: panel.querySelector('#ar-rc').value,
          trimColor: panel.querySelector('#ar-tc').value,
          signage: panel.querySelector('#ar-sign').value,
          balcony: panel.querySelector('#ar-bal').checked,
        };
        await this.engine.syncObjectMesh(primary, this.assets);
        await this.saveSelected('Architectural update');
      });
      panel.querySelector('#ar-reset-model').addEventListener('click', async () => {
        primary.assetRef = '';
        await this.engine.syncObjectMesh(primary, this.assets);
      });
      return;
    }

    if (this.activeModule === 'geo') {
      if (!primary) {
        panel.innerHTML = '<div class="sec-h">Geolocation Manager</div><div class="sub-txt">Select any object to view or edit its GPS / UTM 45N / 3D coordinates.</div>';
        return;
      }
      const utm = wgs84ToUtm45n(primary.lat, primary.lon);
      panel.innerHTML = `
        <div class="sec-h">Precision Geolocation — ${esc(primary.name)}</div>
        <div class="form-grid">
          <label>Latitude (°N) <input class="inp" id="g-lat" type="number" step="0.000001" value="${primary.lat}" /></label>
          <label>Longitude (°E) <input class="inp" id="g-lon" type="number" step="0.000001" value="${primary.lon}" /></label>
          <label>Elevation (m ASL) <input class="inp" id="g-ele" type="number" step="0.1" value="${primary.elevationM}" /></label>
          <label>UTM Easting (45N) <input class="inp" id="g-utme" type="number" step="0.1" value="${utm.easting.toFixed(2)}" /></label>
          <label>UTM Northing (45N) <input class="inp" id="g-utmn" type="number" step="0.1" value="${utm.northing.toFixed(2)}" /></label>
          <label>Rot X / Y / Z (°) <input class="inp" id="g-roty" type="number" step="1" value="${primary.rotY || 0}" /></label>
          <label>Scale Uniform <input class="inp" id="g-scale" type="number" step="0.05" value="${primary.scaleX || 1}" /></label>
        </div>
        <div class="btn-grid-2" style="margin-top:10px;">
          <button class="btn-gold" id="g-apply-gps">Apply GPS Coords</button>
          <button class="btn-ui" id="g-apply-utm">Apply UTM 45N</button>
        </div>
      `;
      panel.querySelector('#g-apply-gps').addEventListener('click', async () => {
        this.pushUndo(primary);
        primary.lat = Number(panel.querySelector('#g-lat').value);
        primary.lon = Number(panel.querySelector('#g-lon').value);
        primary.elevationM = Number(panel.querySelector('#g-ele').value);
        primary.rotY = Number(panel.querySelector('#g-roty').value);
        const s = Number(panel.querySelector('#g-scale').value);
        primary.scaleX = s; primary.scaleY = s; primary.scaleZ = s;
        const w = wgs84ToWorld(primary.lat, primary.lon, primary.elevationM);
        primary.x = w.x; primary.y = w.y; primary.z = w.z;
        await this.engine.syncObjectMesh(primary, this.assets);
        this.engine.focusObject(primary.id);
        await this.saveSelected('GPS coordinates updated');
        this.renderModule();
      });
      panel.querySelector('#g-apply-utm').addEventListener('click', async () => {
        const wgs = utm45nToWgs84(Number(panel.querySelector('#g-utme').value), Number(panel.querySelector('#g-utmn').value));
        primary.lat = Number(wgs.lat.toFixed(6));
        primary.lon = Number(wgs.lon.toFixed(6));
        const w = wgs84ToWorld(primary.lat, primary.lon, primary.elevationM);
        primary.x = w.x; primary.y = w.y; primary.z = w.z;
        await this.engine.syncObjectMesh(primary, this.assets);
        this.engine.focusObject(primary.id);
        this.renderModule();
      });
      return;
    }

    if (this.activeModule === 'terrain') {
      panel.innerHTML = `
        <div class="sec-h">Terrain Editor</div>
        <div class="sub-txt">Select a brush and tap/click the 3D Himalayan terrain to sculpt elevation.</div>
        <div class="btn-grid-2" style="margin-top:8px;">
          ${['off', 'raise', 'lower', 'flatten'].map((b) => `
            <button class="btn-ui ${this.engine.terrainBrush === b ? 'active' : ''}" data-brush="${b}">${b.toUpperCase()}</button>
          `).join('')}
        </div>
        <label style="display:block;margin-top:10px;font-size:12px;">Brush Radius (${this.engine.terrainBrushRadius}m)
          <input type="range" id="ter-rad" min="8" max="90" value="${this.engine.terrainBrushRadius}" style="width:100%;" />
        </label>
      `;
      panel.querySelectorAll('[data-brush]').forEach((b) => b.addEventListener('click', () => {
        this.engine.terrainBrush = b.dataset.brush;
        this.renderModule();
      }));
      panel.querySelector('#ter-rad').addEventListener('input', (e) => {
        this.engine.terrainBrushRadius = Number(e.target.value);
      });
      return;
    }

    if (this.activeModule === 'layers') {
      panel.innerHTML = `
        <div class="sec-h">Map Environment Layer Manager</div>
        <div class="list-stack">
          ${this.layers.map((l) => `
            <div class="card-box">
              <div style="display:flex;align-items:center;justify-content:space-between;gap:6px;">
                <label style="display:flex;align-items:center;gap:6px;font-size:12px;">
                  <input type="checkbox" class="ly-vis" data-lid="${esc(l.id)}" ${l.visible ? 'checked' : ''} />
                  <b>${esc(l.name)}</b>
                </label>
                <input type="range" class="ly-op" data-lid="${esc(l.id)}" min="0.1" max="1" step="0.1" value="${l.opacity ?? 1}" style="width:70px;" />
              </div>
            </div>
          `).join('')}
        </div>
      `;
      panel.querySelectorAll('.ly-vis').forEach((cb) => cb.addEventListener('change', (e) => {
        const l = this.layers.find((x) => x.id === cb.dataset.lid);
        if (l) {
          l.visible = e.target.checked;
          this.engine.applyLayerStates(this.layers);
          this.backend.saveLayer(l).catch(() => {});
        }
      }));
      panel.querySelectorAll('.ly-op').forEach((rng) => rng.addEventListener('input', (e) => {
        const l = this.layers.find((x) => x.id === rng.dataset.lid);
        if (l) {
          l.opacity = Number(e.target.value);
          this.engine.applyLayerStates(this.layers);
        }
      }));
      return;
    }

    if (this.activeModule === 'users') {
      if (!st.isSuperOwner) {
        panel.innerHTML = '<div class="sec-h">User &amp; Permission Manager</div><div class="sub-txt">Restricted to SUPER_OWNER (shiwathr@gmail.com).</div>';
        return;
      }
      panel.innerHTML = '<div class="sec-h">User &amp; Permission Manager</div><div class="sub-txt">Loading users...</div>';
      const users = await this.backend.listUsers().catch(() => []);
      panel.innerHTML = `
        <div class="sec-h">User &amp; Permission Manager (SUPER_OWNER)</div>
        <div class="list-stack">
          ${users.map((u) => `
            <div class="card-box">
              <b>${esc(u.displayName || u.email)}</b> <span class="pill">${esc(u.role)}</span>
              <div class="sub-txt">${esc(u.email)}</div>
              ${String(u.email).toLowerCase() === 'shiwathr@gmail.com' ? '<div class="sub-txt">Protected SUPER_OWNER</div>' : `
                <div style="display:flex;gap:6px;margin-top:6px;">
                  <select class="inp u-role" data-uid="${esc(u.uid)}">
                    ${['ADMIN', 'EDITOR', 'VIEWER'].map((r) => `<option value="${r}" ${u.role === r ? 'selected' : ''}>${r}</option>`).join('')}
                  </select>
                  <button class="btn-xs u-apply" data-uid="${esc(u.uid)}">Apply</button>
                </div>
              `}
            </div>
          `).join('')}
        </div>
      `;
      panel.querySelectorAll('.u-apply').forEach((b) => b.addEventListener('click', async () => {
        const uid = b.dataset.uid;
        const role = panel.querySelector(`.u-role[data-uid="${uid}"]`).value;
        await this.backend.setUserRole(uid, role);
        this.renderModule();
      }));
      return;
    }

    if (this.activeModule === 'revisions') {
      panel.innerHTML = '<div class="sec-h">Revision History, Recovery &amp; Backups</div><div class="sub-txt">Loading history...</div>';
      const [revs, logs] = await Promise.all([
        this.backend.listRevisions().catch(() => []),
        this.backend.listAuditLogs().catch(() => []),
      ]);
      const deleted = this.objects.filter((o) => o.status === 'deleted');
      panel.innerHTML = `
        <div class="sec-h">Database Backup &amp; Recovery</div>
        <div class="btn-grid-2" style="margin-bottom:10px;">
          <button class="btn-gold" id="rev-backup">Create Cloud Backup</button>
          <button class="btn-ui" id="rev-export">Download JSON Backup</button>
        </div>
        ${deleted.length ? `<div class="sec-h">Deleted Objects (${deleted.length})</div>` + deleted.map((d) => `
          <div class="card-box" style="display:flex;justify-content:space-between;align-items:center;">
            <span>${esc(d.name)}</span>
            <button class="btn-xs r-recover" data-id="${esc(d.id)}">Restore</button>
          </div>
        `).join('') : ''}
        <div class="sec-h" style="margin-top:10px;">Revisions (${revs.length})</div>
        <div class="list-stack" style="max-height:180px;overflow:auto;">
          ${revs.map((r) => `
            <div class="card-box">
              <b>${esc(r.objectName)}</b> v${r.version} · <span class="sub-txt">${esc(r.note)}</span>
              <button class="btn-xs r-restore" data-snap="${esc(r.snapshotJson)}" style="margin-top:4px;">Restore Version</button>
            </div>
          `).join('')}
        </div>
        <div class="sec-h" style="margin-top:10px;">Activity Logs (${logs.length})</div>
        <div class="list-stack" style="max-height:160px;overflow:auto;">
          ${logs.map((l) => `<div class="sub-txt"><b>${esc(l.action)}</b> · ${esc(l.target)} (${esc(l.actorEmail)})</div>`).join('')}
        </div>
      `;
      panel.querySelector('#rev-backup').addEventListener('click', async () => {
        const res = await this.backend.createBackup(this.objects, this.layers, this.assets);
        alert(`Backup ${res.id} saved to Firestore.`);
      });
      panel.querySelector('#rev-export').addEventListener('click', () => {
        const blob = new Blob([JSON.stringify({ objects: this.objects, layers: this.layers, assets: this.assets }, null, 2)], { type: 'application/json' });
        const a = document.createElement('a');
        a.href = URL.createObjectURL(blob);
        a.download = `darjeeling3d_backup_${Date.now()}.json`;
        a.click();
      });
      panel.querySelectorAll('.r-recover').forEach((b) => b.addEventListener('click', async () => {
        const o = this.objects.find((x) => x.id === b.dataset.id);
        if (!o) return;
        o.status = 'draft';
        await this.engine.syncObjectMesh(o, this.assets);
        await this.backend.saveObject(o, 'Recovered from trash');
        this.renderModule();
      }));
      panel.querySelectorAll('.r-restore').forEach((b) => b.addEventListener('click', async () => {
        const snap = JSON.parse(b.dataset.snap);
        const restored = {
          ...snap,
          dimensions: snap.dimensionsJson ? JSON.parse(snap.dimensionsJson) : {},
          arch: snap.archJson ? JSON.parse(snap.archJson) : {},
        };
        const idx = this.objects.findIndex((o) => o.id === restored.id);
        if (idx !== -1) this.objects[idx] = restored;
        else this.objects.push(restored);
        await this.engine.syncObjectMesh(restored, this.assets);
        await this.backend.saveObject(restored, `Restored to v${snap.version}`);
        this.renderModule();
      }));
      return;
    }

    if (this.activeModule === 'settings') {
      panel.innerHTML = `
        <div class="sec-h">Platform Settings</div>
        <label style="display:flex;align-items:center;gap:8px;font-size:12px;margin:8px 0;">
          <input type="checkbox" id="st-auto" ${this.settings.autosave ? 'checked' : ''} /> Enable Autosave (20s)
        </label>
        <label style="display:block;font-size:12px;margin-bottom:10px;">Default New Object Status
          <select class="inp" id="st-def">
            <option value="draft" ${this.settings.defaultStatus === 'draft' ? 'selected' : ''}>Draft</option>
            <option value="published" ${this.settings.defaultStatus === 'published' ? 'selected' : ''}>Published</option>
          </select>
        </label>
        <button class="btn-gold" id="st-save" style="width:100%;">Save Platform Settings</button>
      `;
      panel.querySelector('#st-save').addEventListener('click', async () => {
        this.settings.autosave = panel.querySelector('#st-auto').checked;
        this.settings.defaultStatus = panel.querySelector('#st-def').value;
        await this.backend.savePlatformSettings(this.settings);
        alert('Platform settings saved.');
      });
    }
  }
}
