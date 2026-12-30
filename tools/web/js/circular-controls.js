// Reusable Circular Gameplay Control System, Resizable Upper-Left Map,
// Upper-Right Menu, and Drag-and-Drop HUD Customizer for DARJEELING 3D.

import { DARJEELING_LANDMARKS } from './gameplay-world.js';
import { wgs84ToLocal } from './gis-parsers.js';

const STORAGE_KEY = 'd3d_hud_layout_v2';

const APPEARANCES = {
  gold: {
    bg: 'rgba(12, 18, 28, 0.72)',
    border: 'rgba(232, 196, 104, 0.72)',
    text: '#f8fafc',
    accent: '#e8c468',
  },
  slate: {
    bg: 'rgba(24, 34, 48, 0.76)',
    border: 'rgba(148, 163, 184, 0.65)',
    text: '#f1f5f9',
    accent: '#38bdf8',
  },
  emerald: {
    bg: 'rgba(8, 28, 24, 0.76)',
    border: 'rgba(52, 211, 153, 0.72)',
    text: '#ecfdf5',
    accent: '#34d399',
  },
  contrast: {
    bg: 'rgba(0, 0, 0, 0.88)',
    border: '#ffffff',
    text: '#ffffff',
    accent: '#facc15',
  },
};

export class CircularControlSystem {
  constructor({ world, authManager, layerManager, onOpenDashboard, onOpenAuth, onOpenGodot }) {
    this.world = world;
    this.authManager = authManager;
    this.layerManager = layerManager;
    this.onOpenDashboard = onOpenDashboard;
    this.onOpenAuth = onOpenAuth;
    this.onOpenGodot = onOpenGodot;

    this.customizeMode = false;
    this.selectedControlId = null;
    this.mapOpen = false;
    this.menuOpen = false;
    this.mapSize = { w: 280, h: 240 };

    // Live input state read by GameplayWorld each frame
    this.input = {
      moveX: 0,
      moveY: 0,
      camRotX: 0,
      camRotY: 0,
      boost: false,
      ascend: false,
      descend: false,
    };
    this.keys = new Set();
    this.joyVec = { x: 0, y: 0 };
    this.dpadVec = { x: 0, y: 0 };
    this.rotBtnX = 0;

    this.savedConfig = this._loadConfig();
    this.controls = {}; // id -> { el, def, baseSize }
    this._buildDOM();
    this._bindGlobalInput();

    this.authManager.onChange(() => this._syncRoleVisibility());
    window.addEventListener('resize', () => this._applyLayout());
  }

  _defaultConfig() {
    return {
      globalScale: 1.0,
      opacity: 0.88,
      appearance: 'gold',
      perAvatar: {}, // avatar -> { controlId -> { xPct, yPct, scale } }
    };
  }

  _loadConfig() {
    try {
      const raw = JSON.parse(localStorage.getItem(STORAGE_KEY) || 'null');
      if (raw && typeof raw === 'object') {
        return { ...this._defaultConfig(), ...raw };
      }
    } catch (_) {}
    return this._defaultConfig();
  }

  saveConfig() {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(this.savedConfig));
    this._showToast('Custom control layout saved');
  }

  resetConfig() {
    this.savedConfig = this._defaultConfig();
    localStorage.removeItem(STORAGE_KEY);
    this._applyAppearance();
    this._applyLayout();
    this._syncCustomPanelValues();
    this._showToast('Default control layout restored');
  }

  // Responsive default positions in viewport percentages (0..100)
  _getDefaultPositions() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    const isPortrait = h > w;
    const isCompact = w < 640;

    if (isPortrait) {
      return {
        'map-btn': { x: 24, y: 24, size: 54, anchor: 'tl' },
        'menu-btn': { x: 24, y: 24, size: 54, anchor: 'tr' },
        'joystick': { x: 24, y: 30, size: isCompact ? 124 : 140, anchor: 'bl' },
        'btn-up': { x: 76, y: 128, size: 48, anchor: 'br' },
        'btn-down': { x: 76, y: 28, size: 48, anchor: 'br' },
        'btn-left': { x: 126, y: 78, size: 48, anchor: 'br' },
        'btn-right': { x: 26, y: 78, size: 48, anchor: 'br' },
        'btn-spd-plus': { x: 184, y: 112, size: 44, anchor: 'br' },
        'btn-spd-minus': { x: 184, y: 56, size: 44, anchor: 'br' },
        'btn-cam-switch': { x: 184, y: 168, size: 46, anchor: 'br' },
        'btn-cam-rot-l': { x: 126, y: 168, size: 44, anchor: 'br' },
        'btn-cam-rot-r': { x: 72, y: 168, size: 44, anchor: 'br' },
        'btn-act-1': { x: 26, y: 168, size: 52, anchor: 'br' },
        'btn-act-2': { x: 26, y: 228, size: 48, anchor: 'br' },
      };
    }

    const scalePad = isCompact ? 0.88 : 1.0;
    return {
      'map-btn': { x: 20, y: 20, size: 56, anchor: 'tl' },
      'menu-btn': { x: 20, y: 20, size: 56, anchor: 'tr' },
      'joystick': { x: 26, y: 26, size: Math.round(146 * scalePad), anchor: 'bl' },
      'btn-up': { x: 88, y: 136, size: 50, anchor: 'br' },
      'btn-down': { x: 88, y: 28, size: 50, anchor: 'br' },
      'btn-left': { x: 142, y: 82, size: 50, anchor: 'br' },
      'btn-right': { x: 34, y: 82, size: 50, anchor: 'br' },
      'btn-spd-plus': { x: 204, y: 118, size: 46, anchor: 'br' },
      'btn-spd-minus': { x: 204, y: 58, size: 46, anchor: 'br' },
      'btn-cam-switch': { x: 204, y: 178, size: 48, anchor: 'br' },
      'btn-cam-rot-l': { x: 142, y: 178, size: 46, anchor: 'br' },
      'btn-cam-rot-r': { x: 88, y: 178, size: 46, anchor: 'br' },
      'btn-act-1': { x: 30, y: 178, size: 54, anchor: 'br' },
      'btn-act-2': { x: 30, y: 242, size: 48, anchor: 'br' },
    };
  }

  _buildDOM() {
    this.root = document.createElement('div');
    this.root.id = 'd3d-gameplay-hud';
    this.root.style.display = 'none';
    document.body.appendChild(this.root);

    // Compact top-center status pill (Avatar + Speed + Coords, non-intrusive)
    this.statusPill = document.createElement('div');
    this.statusPill.className = 'hud-status-pill';
    this.statusPill.textContent = 'HUMAN · 1.0x';
    this.root.appendChild(this.statusPill);

    // Toast notification
    this.toastEl = document.createElement('div');
    this.toastEl.className = 'hud-toast';
    this.root.appendChild(this.toastEl);

    // 1. Upper-Left Circular MAP Button
    this._createRoundButton('map-btn', 'MAP', 'Navigation Map (M)', () => this.toggleMap());

    // 2. Upper-Right Circular MENU Button
    this._createRoundButton('menu-btn', 'MENU', 'Game Menu (Tab)', () => this.toggleMenu());

    // 3. LHS Large Circular Virtual Joystick
    this._createJoystick();

    // 4. RHS Round Directional, Speed, Camera & Character-Adaptive Controls
    this._createHoldRoundButton('btn-up', '▲', 'Move Forward', () => { this.dpadVec.y = 1; }, () => { this.dpadVec.y = 0; });
    this._createHoldRoundButton('btn-down', '▼', 'Move Backward', () => { this.dpadVec.y = -1; }, () => { this.dpadVec.y = 0; });
    this._createHoldRoundButton('btn-left', '◀', 'Move Left', () => { this.dpadVec.x = -1; }, () => { this.dpadVec.x = 0; });
    this._createHoldRoundButton('btn-right', '▶', 'Move Right', () => { this.dpadVec.x = 1; }, () => { this.dpadVec.x = 0; });

    this._createRoundButton('btn-spd-plus', 'SPD+', 'Increase Speed (+)', () => {
      const s = this.world.adjustSpeed(0.25);
      this._showToast(`Speed ${s.toFixed(2)}x`);
    });
    this._createRoundButton('btn-spd-minus', 'SPD−', 'Decrease Speed (-)', () => {
      const s = this.world.adjustSpeed(-0.25);
      this._showToast(`Speed ${s.toFixed(2)}x`);
    });
    this._createRoundButton('btn-cam-switch', 'CAM', 'Switch 1st/3rd Person (C)', () => {
      const v = this.world.toggleCameraView();
      this._showToast(v === 'first' ? 'First-Person View' : 'Third-Person View');
    });
    this._createHoldRoundButton('btn-cam-rot-l', '⟲', 'Rotate Camera Left', () => { this.rotBtnX = -1; }, () => { this.rotBtnX = 0; });
    this._createHoldRoundButton('btn-cam-rot-r', '⟳', 'Rotate Camera Right', () => { this.rotBtnX = 1; }, () => { this.rotBtnX = 0; });

    // Character-adaptive action buttons
    this._createHoldRoundButton('btn-act-1', 'JUMP', 'Primary Action', () => this._onPrimaryAction(true), () => this._onPrimaryAction(false));
    this._createHoldRoundButton('btn-act-2', 'TAXI', 'Secondary Action', () => this._onSecondaryAction(true), () => this._onSecondaryAction(false));

    // 5. Resizable Upper-Left Navigation Map Overlay
    this._buildMapOverlay();

    // 6. Upper-Right Collapsible MENU Drawer
    this._buildMenuDrawer();

    // 7. Customize Mode Floating Bar (Save / Reset / Per-button scale)
    this._buildCustomizeBar();

    // 8. Admin-only Build Mode Bar (only visible when Mode == BUILD & authorized)
    this._buildModeToolbar();

    this._applyAppearance();
    this._applyLayout();
    this._adaptButtonsToAvatar();
  }

  _createRoundButton(id, label, title, onClick) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'round-hud-btn';
    btn.dataset.controlId = id;
    btn.title = title;
    btn.textContent = label;
    btn.addEventListener('pointerdown', (e) => {
      e.stopPropagation();
      if (this.customizeMode) {
        this._startDragControl(id, e);
        return;
      }
      btn.classList.add('pressed');
      onClick();
    });
    const release = () => btn.classList.remove('pressed');
    btn.addEventListener('pointerup', release);
    btn.addEventListener('pointercancel', release);
    btn.addEventListener('pointerleave', release);
    this.root.appendChild(btn);
    this.controls[id] = { el: btn, baseSize: 50 };
    return btn;
  }

  _createHoldRoundButton(id, label, title, onDown, onUp) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'round-hud-btn';
    btn.dataset.controlId = id;
    btn.title = title;
    btn.textContent = label;
    btn.addEventListener('pointerdown', (e) => {
      e.stopPropagation();
      e.preventDefault();
      if (this.customizeMode) {
        this._startDragControl(id, e);
        return;
      }
      btn.setPointerCapture?.(e.pointerId);
      btn.classList.add('pressed');
      onDown();
    });
    const end = (e) => {
      btn.classList.remove('pressed');
      if (!this.customizeMode) onUp(e);
    };
    btn.addEventListener('pointerup', end);
    btn.addEventListener('pointercancel', end);
    this.root.appendChild(btn);
    this.controls[id] = { el: btn, baseSize: 50 };
    return btn;
  }

  _createJoystick() {
    const base = document.createElement('div');
    base.className = 'hud-joystick';
    base.dataset.controlId = 'joystick';
    const knob = document.createElement('div');
    knob.className = 'hud-joystick-knob';
    base.appendChild(knob);

    let activePid = null;
    const updateStick = (clientX, clientY) => {
      const rect = base.getBoundingClientRect();
      const cx = rect.left + rect.width * 0.5;
      const cy = rect.top + rect.height * 0.5;
      const maxR = rect.width * 0.36;
      let dx = clientX - cx;
      let dy = clientY - cy;
      const dist = Math.hypot(dx, dy);
      if (dist > maxR) {
        dx = (dx / dist) * maxR;
        dy = (dy / dist) * maxR;
      }
      knob.style.transform = `translate(${dx}px, ${dy}px)`;
      this.joyVec.x = dx / maxR;
      this.joyVec.y = -dy / maxR;
    };

    base.addEventListener('pointerdown', (e) => {
      e.stopPropagation();
      e.preventDefault();
      if (this.customizeMode) {
        this._startDragControl('joystick', e);
        return;
      }
      activePid = e.pointerId;
      base.setPointerCapture?.(e.pointerId);
      updateStick(e.clientX, e.clientY);
    });
    base.addEventListener('pointermove', (e) => {
      if (this.customizeMode || activePid !== e.pointerId) return;
      updateStick(e.clientX, e.clientY);
    });
    const resetStick = (e) => {
      if (activePid !== e.pointerId) return;
      activePid = null;
      knob.style.transform = 'translate(0px, 0px)';
      this.joyVec.x = 0;
      this.joyVec.y = 0;
    };
    base.addEventListener('pointerup', resetStick);
    base.addEventListener('pointercancel', resetStick);

    this.root.appendChild(base);
    this.controls['joystick'] = { el: base, baseSize: 146 };
  }

  _onPrimaryAction(down) {
    const av = this.world.avatar;
    if (av === 'eagle') {
      if (down) this.world.triggerAction('flap');
      this.input.ascend = down;
    } else if (av === 'vehicle') {
      this.input.boost = down;
    } else {
      if (down) this.world.triggerAction('jump');
    }
  }

  _onSecondaryAction(down) {
    const av = this.world.avatar;
    if (av === 'eagle') {
      this.input.descend = down;
      if (down && !this.world.eagleAirborne) this.world.triggerAction('takeoff');
    } else if (av === 'human' || av === 'vehicle') {
      if (down) {
        this.world.triggerAction('toggle_vehicle');
        this._adaptButtonsToAvatar();
      }
    } else {
      this.input.boost = down;
    }
  }

  _adaptButtonsToAvatar() {
    const av = this.world.avatar;
    const b1 = this.controls['btn-act-1']?.el;
    const b2 = this.controls['btn-act-2']?.el;
    if (!b1 || !b2) return;
    if (av === 'eagle') {
      b1.textContent = 'FLAP';
      b2.textContent = 'DESC';
    } else if (av === 'vehicle') {
      b1.textContent = 'BOOST';
      b2.textContent = 'EXIT';
    } else if (av === 'dog') {
      b1.textContent = 'JUMP';
      b2.textContent = 'RUN';
    } else if (av === 'cat') {
      b1.textContent = 'LEAP';
      b2.textContent = 'DASH';
    } else {
      b1.textContent = 'JUMP';
      b2.textContent = 'TAXI';
    }
    this._applyLayout();
  }

  // --- Drag & Drop Layout Customization ---
  _startDragControl(id, e) {
    this.selectedControlId = id;
    this._syncCustomPanelValues();
    const ctrl = this.controls[id];
    if (!ctrl) return;
    const el = ctrl.el;
    const rect = el.getBoundingClientRect();
    const offsetX = e.clientX - rect.left;
    const offsetY = e.clientY - rect.top;

    const onMove = (ev) => {
      const vw = window.innerWidth;
      const vh = window.innerHeight;
      const left = Math.max(8, Math.min(vw - rect.width - 8, ev.clientX - offsetX));
      const top = Math.max(8, Math.min(vh - rect.height - 8, ev.clientY - offsetY));
      el.style.left = `${left}px`;
      el.style.top = `${top}px`;
      el.style.right = 'auto';
      el.style.bottom = 'auto';

      const av = this.world.avatar;
      if (!this.savedConfig.perAvatar[av]) this.savedConfig.perAvatar[av] = {};
      const prev = this.savedConfig.perAvatar[av][id] || {};
      this.savedConfig.perAvatar[av][id] = {
        ...prev,
        xPct: (left / vw) * 100,
        yPct: (top / vh) * 100,
      };
    };
    const onUp = () => {
      window.removeEventListener('pointermove', onMove);
      window.removeEventListener('pointerup', onUp);
    };
    window.addEventListener('pointermove', onMove);
    window.addEventListener('pointerup', onUp);
  }

  _applyLayout() {
    const defs = this._getDefaultPositions();
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const avOverrides = this.savedConfig.perAvatar[this.world.avatar] || {};
    const gScale = this.savedConfig.globalScale || 1.0;

    for (const [id, ctrl] of Object.entries(this.controls)) {
      const d = defs[id];
      if (!d) continue;
      const ov = avOverrides[id];
      const sizePx = Math.round(d.size * gScale * (ov?.scale || 1.0));
      ctrl.el.style.width = `${sizePx}px`;
      ctrl.el.style.height = `${sizePx}px`;
      ctrl.el.style.fontSize = id === 'joystick' ? '' : `${Math.max(10, Math.round(sizePx * 0.23))}px`;

      if (ov && typeof ov.xPct === 'number' && typeof ov.yPct === 'number') {
        const lx = Math.max(6, Math.min(vw - sizePx - 6, (ov.xPct / 100) * vw));
        const ty = Math.max(6, Math.min(vh - sizePx - 6, (ov.yPct / 100) * vh));
        ctrl.el.style.left = `${lx}px`;
        ctrl.el.style.top = `${ty}px`;
        ctrl.el.style.right = 'auto';
        ctrl.el.style.bottom = 'auto';
      } else {
        ctrl.el.style.left = d.anchor.includes('l') ? `${d.x}px` : 'auto';
        ctrl.el.style.right = d.anchor.includes('r') ? `${d.x}px` : 'auto';
        ctrl.el.style.top = d.anchor.includes('t') ? `${d.y}px` : 'auto';
        ctrl.el.style.bottom = d.anchor.includes('b') ? `${d.y}px` : 'auto';
      }
      ctrl.el.classList.toggle('customizing', this.customizeMode);
      ctrl.el.classList.toggle('selected-ctrl', this.customizeMode && this.selectedControlId === id);
    }
  }

  _applyAppearance() {
    const theme = APPEARANCES[this.savedConfig.appearance] || APPEARANCES.gold;
    const op = this.savedConfig.opacity ?? 0.88;
    this.root.style.setProperty('--hud-bg', theme.bg);
    this.root.style.setProperty('--hud-border', theme.border);
    this.root.style.setProperty('--hud-text', theme.text);
    this.root.style.setProperty('--hud-accent', theme.accent);
    this.root.style.setProperty('--hud-opacity', String(op));
  }

  // --- Upper-Left Resizable Navigation Map ---
  _buildMapOverlay() {
    this.mapPanel = document.createElement('div');
    this.mapPanel.id = 'd3d-nav-map';
    this.mapPanel.innerHTML = `
      <div class="nav-map-head">
        <span>DARJEELING MAP</span>
        <div style="display:flex;gap:4px;">
          <button type="button" class="btn-xs" id="map-sz-s">S</button>
          <button type="button" class="btn-xs" id="map-sz-m">M</button>
          <button type="button" class="btn-xs" id="map-sz-l">L</button>
          <button type="button" class="btn-xs" id="map-close">✕</button>
        </div>
      </div>
      <canvas id="d3d-map-canvas" width="320" height="260"></canvas>
      <div class="nav-map-foot">Click a landmark to travel · Drag corner to resize</div>
    `;
    this.root.appendChild(this.mapPanel);
    this.mapCanvas = this.mapPanel.querySelector('#d3d-map-canvas');
    this.mapCtx = this.mapCanvas.getContext('2d');

    const setSize = (w, h) => {
      this.mapSize = { w: Math.min(w, window.innerWidth - 28), h: Math.min(h, window.innerHeight - 120) };
      this.mapPanel.style.width = `${this.mapSize.w}px`;
      this.mapCanvas.style.height = `${this.mapSize.h}px`;
    };
    setSize(280, 220);

    this.mapPanel.querySelector('#map-sz-s').addEventListener('click', () => setSize(220, 170));
    this.mapPanel.querySelector('#map-sz-m').addEventListener('click', () => setSize(310, 240));
    this.mapPanel.querySelector('#map-sz-l').addEventListener('click', () => setSize(440, 340));
    this.mapPanel.querySelector('#map-close').addEventListener('click', () => this.toggleMap(false));

    this.mapCanvas.addEventListener('click', (e) => {
      const rect = this.mapCanvas.getBoundingClientRect();
      const nx = (e.clientX - rect.left) / rect.width;
      const ny = (e.clientY - rect.top) / rect.height;
      let best = null, bestD = 999;
      for (const lm of DARJEELING_LANDMARKS) {
        const p = wgs84ToLocal(lm.lon, lm.lat, lm.ele);
        const mx = (p.x + 180) / 360;
        const my = (p.z + 220) / 360;
        const d = Math.hypot(mx - nx, my - ny);
        if (d < bestD && d < 0.14) { bestD = d; best = lm; }
      }
      if (best) {
        this.world.teleportToLandmark(best);
        this._showToast(`Moved to ${best.name}`);
      }
    });
  }

  toggleMap(force) {
    this.mapOpen = typeof force === 'boolean' ? force : !this.mapOpen;
    this.mapPanel.classList.toggle('open', this.mapOpen);
  }

  _renderMap() {
    if (!this.mapOpen) return;
    const ctx = this.mapCtx;
    const w = this.mapCanvas.width;
    const h = this.mapCanvas.height;
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = '#09111c';
    ctx.fillRect(0, 0, w, h);

    // Subtle elevation grid
    ctx.strokeStyle = 'rgba(232,196,104,0.12)';
    ctx.lineWidth = 1;
    for (let i = 1; i < 6; i++) {
      ctx.beginPath(); ctx.moveTo((w * i) / 6, 0); ctx.lineTo((w * i) / 6, h); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(0, (h * i) / 6); ctx.lineTo(w, (h * i) / 6); ctx.stroke();
    }

    // Imported GIS layer extents
    for (const l of this.layerManager.layers) {
      if (!l.enabled || !l.visible || !l.bbox) continue;
      const p1 = wgs84ToLocal(l.bbox.minLon, l.bbox.minLat, 2042);
      const p2 = wgs84ToLocal(l.bbox.maxLon, l.bbox.maxLat, 2042);
      const x1 = ((p1.x + 180) / 360) * w;
      const y1 = ((p1.z + 220) / 360) * h;
      const x2 = ((p2.x + 180) / 360) * w;
      const y2 = ((p2.z + 220) / 360) * h;
      ctx.strokeStyle = l.color || '#38bdf8';
      ctx.strokeRect(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1));
    }

    // Landmarks
    ctx.font = '10px Inter, sans-serif';
    for (const lm of DARJEELING_LANDMARKS) {
      const p = wgs84ToLocal(lm.lon, lm.lat, lm.ele);
      const x = ((p.x + 180) / 360) * w;
      const y = ((p.z + 220) / 360) * h;
      ctx.fillStyle = '#e8c468';
      ctx.beginPath(); ctx.arc(x, y, 3.5, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = 'rgba(241,245,249,0.85)';
      ctx.fillText(lm.name.split(' ')[0], x + 5, y + 3);
    }

    // Player Marker & Heading
    const px = ((this.world.pos.x + 180) / 360) * w;
    const py = ((this.world.pos.z + 220) / 360) * h;
    ctx.save();
    ctx.translate(px, py);
    ctx.rotate(-this.world.yaw);
    ctx.fillStyle = '#4ade80';
    ctx.beginPath();
    ctx.moveTo(0, -7); ctx.lineTo(5, 6); ctx.lineTo(-5, 6); ctx.closePath();
    ctx.fill();
    ctx.restore();
  }

  // --- Upper-Right Collapsible MENU ---
  _buildMenuDrawer() {
    this.menuDrawer = document.createElement('div');
    this.menuDrawer.id = 'd3d-upper-menu';
    this.menuDrawer.innerHTML = `
      <div class="nav-map-head">
        <span style="color:#e8c468;font-weight:700;">DARJEELING 3D MENU</span>
        <button type="button" class="btn-xs" id="menu-close">✕</button>
      </div>
      <div class="menu-scroll">
        <div class="menu-sec">
          <div class="set-title">Character Select</div>
          <div class="menu-grid-4">
            <button class="btn-sm m-char" data-av="human">Human</button>
            <button class="btn-sm m-char" data-av="dog">Dog</button>
            <button class="btn-sm m-char" data-av="cat">Cat</button>
            <button class="btn-sm m-char" data-av="eagle">Eagle</button>
          </div>
          <button class="btn-sm" style="width:100%;margin-top:6px;" data-av="vehicle">Darjeeling Taxi (Vehicle)</button>
        </div>

        <div class="menu-sec">
          <div class="set-title">View &amp; Atmosphere</div>
          <div class="menu-grid-2">
            <button class="btn-sm" id="m-cam-1p">First-Person</button>
            <button class="btn-sm" id="m-cam-3p">Third-Person</button>
          </div>
          <label class="m-row">Camera FOV <input type="range" id="m-fov" min="40" max="80" value="54" /></label>
          <label class="m-row">Camera Sens <input type="range" id="m-sens" min="0.4" max="2.5" step="0.1" value="1.0" /></label>
          <label class="m-row">Day &amp; Night
            <select id="m-tod" class="inp-sm" style="width:auto;">
              <option value="sunrise">Sunrise</option>
              <option value="day">Day</option>
              <option value="sunset">Sunset</option>
              <option value="night">Night</option>
            </select>
          </label>
          <label class="m-row">Weather
            <select id="m-weather" class="inp-sm" style="width:auto;">
              <option value="clear">Clear</option>
              <option value="mist">Misty Fog</option>
              <option value="heavy_fog">Heavy Fog</option>
              <option value="rain">Rain</option>
              <option value="snow">Snow</option>
            </select>
          </label>
          <label class="m-row">Fog Density <input type="range" id="m-fog" min="0.001" max="0.018" step="0.001" value="0.0048" /></label>
          <label class="m-row">Lighting <input type="range" id="m-sun" min="0.5" max="4.0" step="0.1" value="2.6" /></label>
        </div>

        <div class="menu-sec">
          <div class="set-title">Customize Buttons</div>
          <button class="btn-gold-sm" id="m-cust-toggle" style="width:100%;">Drag &amp; Drop Layout Editor</button>
          <label class="m-row" style="margin-top:6px;">Button Size <input type="range" id="m-btn-scale" min="0.65" max="1.5" step="0.05" value="1.0" /></label>
          <label class="m-row">Transparency <input type="range" id="m-btn-op" min="0.25" max="1.0" step="0.05" value="0.88" /></label>
          <label class="m-row">Appearance
            <select id="m-btn-theme" class="inp-sm" style="width:auto;">
              <option value="gold">Gold Glass</option>
              <option value="slate">Alpine Slate</option>
              <option value="emerald">Emerald</option>
              <option value="contrast">High Contrast</option>
            </select>
          </label>
          <div class="menu-grid-2" style="margin-top:6px;">
            <button class="btn-sm" id="m-cust-save">Save Layout</button>
            <button class="btn-sm" id="m-cust-reset">Restore Default</button>
          </div>
        </div>

        <div class="menu-sec">
          <div class="set-title">Modes</div>
          <div class="menu-grid-2">
            <button class="btn-sm" id="m-mode-explore">EXPLORE</button>
            <button class="btn-sm" id="m-mode-build" style="display:none;">BUILD (Admin)</button>
          </div>
          <div id="m-mode-hint" style="font-size:11px;opacity:0.72;margin-top:4px;">Explore Mode active (clean view).</div>
        </div>

        <div class="menu-sec" style="display:flex;gap:6px;flex-wrap:wrap;">
          <button class="btn-sm" id="m-account-btn" style="flex:1;">Account / GIS</button>
          <button class="btn-sm" id="m-godot-btn" style="flex:1;">Godot 4 Sim</button>
        </div>
      </div>
    `;
    this.root.appendChild(this.menuDrawer);

    this.menuDrawer.querySelector('#menu-close').addEventListener('click', () => this.toggleMenu(false));
    this.menuDrawer.querySelectorAll('[data-av]').forEach((b) => {
      b.addEventListener('click', () => {
        this.world.setAvatar(b.dataset.av);
        this._adaptButtonsToAvatar();
        this._showToast(`Switched to ${b.dataset.av.toUpperCase()}`);
      });
    });

    this.menuDrawer.querySelector('#m-cam-1p').addEventListener('click', () => this.world.setCameraView('first'));
    this.menuDrawer.querySelector('#m-cam-3p').addEventListener('click', () => this.world.setCameraView('third'));
    this.menuDrawer.querySelector('#m-fov').addEventListener('input', (e) => { this.world.cameraSettings.fov = Number(e.target.value); });
    this.menuDrawer.querySelector('#m-sens').addEventListener('input', (e) => { this.world.cameraSettings.sensitivity = Number(e.target.value); });
    this.menuDrawer.querySelector('#m-tod').addEventListener('change', (e) => { this.world.atmo.timeOfDay = e.target.value; this.world.applyAtmosphere(); });
    this.menuDrawer.querySelector('#m-weather').addEventListener('change', (e) => { this.world.atmo.weather = e.target.value; this.world.applyAtmosphere(); });
    this.menuDrawer.querySelector('#m-fog').addEventListener('input', (e) => { this.world.atmo.fogDensity = Number(e.target.value); this.world.applyAtmosphere(); });
    this.menuDrawer.querySelector('#m-sun').addEventListener('input', (e) => { this.world.atmo.sunIntensity = Number(e.target.value); this.world.applyAtmosphere(); });

    this.menuDrawer.querySelector('#m-cust-toggle').addEventListener('click', () => {
      this.setCustomizeMode(!this.customizeMode);
      if (this.customizeMode) this.toggleMenu(false);
    });
    this.menuDrawer.querySelector('#m-btn-scale').addEventListener('input', (e) => {
      this.savedConfig.globalScale = Number(e.target.value);
      this._applyLayout();
    });
    this.menuDrawer.querySelector('#m-btn-op').addEventListener('input', (e) => {
      this.savedConfig.opacity = Number(e.target.value);
      this._applyAppearance();
    });
    this.menuDrawer.querySelector('#m-btn-theme').addEventListener('change', (e) => {
      this.savedConfig.appearance = e.target.value;
      this._applyAppearance();
    });
    this.menuDrawer.querySelector('#m-cust-save').addEventListener('click', () => this.saveConfig());
    this.menuDrawer.querySelector('#m-cust-reset').addEventListener('click', () => this.resetConfig());

    this.menuDrawer.querySelector('#m-mode-explore').addEventListener('click', () => this.setMode('explore'));
    this.menuDrawer.querySelector('#m-mode-build').addEventListener('click', () => this.setMode('build'));
    this.menuDrawer.querySelector('#m-account-btn').addEventListener('click', () => {
      const st = this.authManager.getState();
      if (st.authenticated) this.onOpenDashboard();
      else this.onOpenAuth();
    });
    this.menuDrawer.querySelector('#m-godot-btn').addEventListener('click', () => this.onOpenGodot());

    this._syncCustomPanelValues();
    this._syncRoleVisibility();
  }

  _syncCustomPanelValues() {
    if (!this.menuDrawer) return;
    this.menuDrawer.querySelector('#m-btn-scale').value = this.savedConfig.globalScale;
    this.menuDrawer.querySelector('#m-btn-op').value = this.savedConfig.opacity;
    this.menuDrawer.querySelector('#m-btn-theme').value = this.savedConfig.appearance;
    if (this.custPerScale && this.selectedControlId) {
      const ov = this.savedConfig.perAvatar[this.world.avatar]?.[this.selectedControlId];
      this.custPerScale.value = ov?.scale || 1.0;
      this.custSelLabel.textContent = `Selected: ${this.selectedControlId}`;
    }
  }

  _syncRoleVisibility() {
    if (!this.menuDrawer) return;
    const st = this.authManager.getState();
    const isAuthAdmin = st.authenticated && (st.role === 'OWNER' || st.role === 'ADMIN');
    const buildBtn = this.menuDrawer.querySelector('#m-mode-build');
    buildBtn.style.display = isAuthAdmin ? 'inline-block' : 'none';
    if (!isAuthAdmin && this.world.mode === 'build') {
      this.setMode('explore');
    }
  }

  setMode(mode) {
    const st = this.authManager.getState();
    const isAuthAdmin = st.authenticated && (st.role === 'OWNER' || st.role === 'ADMIN');
    if (mode === 'build' && !isAuthAdmin) {
      this._showToast('Build Mode requires Owner or Admin authorisation');
      return;
    }
    this.world.mode = mode;
    this.buildToolbar.style.display = mode === 'build' ? 'flex' : 'none';
    this.menuDrawer.querySelector('#m-mode-hint').textContent =
      mode === 'build' ? 'BUILD MODE active — click terrain to place structures.' : 'Explore Mode active (clean view).';
    this._showToast(mode === 'build' ? 'BUILD MODE' : 'EXPLORE MODE');
  }

  _buildCustomizeBar() {
    this.custBar = document.createElement('div');
    this.custBar.className = 'hud-cust-bar';
    this.custBar.innerHTML = `
      <span id="cust-sel-lbl" style="font-size:12px;color:#e8c468;font-weight:600;">Drag any circle to move</span>
      <label style="font-size:11px;display:flex;align-items:center;gap:4px;">Size
        <input type="range" id="cust-per-scale" min="0.6" max="1.6" step="0.05" value="1.0" style="width:76px;" />
      </label>
      <button type="button" class="btn-gold-sm" id="cust-done-save">Save &amp; Done</button>
      <button type="button" class="btn-sm" id="cust-reset-btn">Reset</button>
    `;
    this.root.appendChild(this.custBar);
    this.custSelLabel = this.custBar.querySelector('#cust-sel-lbl');
    this.custPerScale = this.custBar.querySelector('#cust-per-scale');

    this.custPerScale.addEventListener('input', (e) => {
      if (!this.selectedControlId) return;
      const av = this.world.avatar;
      if (!this.savedConfig.perAvatar[av]) this.savedConfig.perAvatar[av] = {};
      const prev = this.savedConfig.perAvatar[av][this.selectedControlId] || {};
      this.savedConfig.perAvatar[av][this.selectedControlId] = { ...prev, scale: Number(e.target.value) };
      this._applyLayout();
    });
    this.custBar.querySelector('#cust-done-save').addEventListener('click', () => {
      this.saveConfig();
      this.setCustomizeMode(false);
    });
    this.custBar.querySelector('#cust-reset-btn').addEventListener('click', () => this.resetConfig());
  }

  setCustomizeMode(on) {
    this.customizeMode = on;
    this.custBar.classList.toggle('open', on);
    this._applyLayout();
  }

  _buildModeToolbar() {
    this.buildToolbar = document.createElement('div');
    this.buildToolbar.className = 'hud-build-bar';
    this.buildToolbar.style.display = 'none';
    this.buildToolbar.innerHTML = `
      <span style="font-size:11px;color:#e8c468;font-weight:700;">BUILD MODE</span>
      <select id="bld-floors" class="inp-sm" style="width:auto;padding:4px 6px;">
        <option value="1">1 Floor</option>
        <option value="2" selected>2 Floors</option>
        <option value="4">4 Floors</option>
        <option value="6">6 Floors</option>
      </select>
      <select id="bld-roof" class="inp-sm" style="width:auto;padding:4px 6px;">
        <option value="pitched">Pitched Roof</option>
        <option value="flat_terrace">Flat Terrace</option>
      </select>
      <input type="color" id="bld-col" value="#e8c468" title="Wall Colour" />
      <button type="button" class="btn-xs" id="bld-exit">Exit Build</button>
    `;
    this.root.appendChild(this.buildToolbar);
    this.buildToolbar.querySelector('#bld-floors').addEventListener('change', (e) => { this.world.buildConfig.floors = Number(e.target.value); });
    this.buildToolbar.querySelector('#bld-roof').addEventListener('change', (e) => { this.world.buildConfig.roofStyle = e.target.value; });
    this.buildToolbar.querySelector('#bld-col').addEventListener('input', (e) => { this.world.buildConfig.colorHex = e.target.value; });
    this.buildToolbar.querySelector('#bld-exit').addEventListener('click', () => this.setMode('explore'));
  }

  toggleMenu(force) {
    this.menuOpen = typeof force === 'boolean' ? force : !this.menuOpen;
    this.menuDrawer.classList.toggle('open', this.menuOpen);
  }

  show() {
    this.root.style.display = 'block';
    this._applyLayout();
    this._syncRoleVisibility();
  }

  _showToast(msg) {
    this.toastEl.textContent = msg;
    this.toastEl.classList.add('show');
    clearTimeout(this._toastTimer);
    this._toastTimer = setTimeout(() => this.toastEl.classList.remove('show'), 1800);
  }

  _bindGlobalInput() {
    window.addEventListener('keydown', (e) => {
      if (!this.world.active) return;
      if (['INPUT', 'TEXTAREA', 'SELECT'].includes(document.activeElement?.tagName)) return;
      const k = e.key.toLowerCase();
      this.keys.add(k);
      if (k === 'c') {
        const v = this.world.toggleCameraView();
        this._showToast(v === 'first' ? 'First-Person View' : 'Third-Person View');
      } else if (k === 'm') {
        this.toggleMap();
      } else if (k === 'escape' || k === 'tab') {
        e.preventDefault();
        this.toggleMenu();
      } else if (k === ' ') {
        e.preventDefault();
        this._onPrimaryAction(true);
      } else if (k === '=' || k === '+') {
        this.world.adjustSpeed(0.25);
      } else if (k === '-') {
        this.world.adjustSpeed(-0.25);
      }
    });
    window.addEventListener('keyup', (e) => {
      const k = e.key.toLowerCase();
      this.keys.delete(k);
      if (k === ' ') this._onPrimaryAction(false);
    });
  }

  sampleInput() {
    // Combine Virtual Joystick + RHS D-Pad + Keyboard + Gamepad
    let mx = this.joyVec.x + this.dpadVec.x;
    let my = this.joyVec.y + this.dpadVec.y;
    let crx = this.rotBtnX;

    if (this.keys.has('w') || this.keys.has('arrowup')) my += 1;
    if (this.keys.has('s') || this.keys.has('arrowdown')) my -= 1;
    if (this.keys.has('a') || this.keys.has('arrowleft')) mx -= 1;
    if (this.keys.has('d') || this.keys.has('arrowright')) mx += 1;
    if (this.keys.has('q')) crx -= 1;
    if (this.keys.has('e')) crx += 1;

    // Optional Gamepad API support
    const pads = navigator.getGamepads ? navigator.getGamepads() : [];
    const pad = pads && pads[0];
    if (pad) {
      if (Math.abs(pad.axes[0]) > 0.15) mx += pad.axes[0];
      if (Math.abs(pad.axes[1]) > 0.15) my -= pad.axes[1];
      if (Math.abs(pad.axes[2]) > 0.15) crx += pad.axes[2];
    }

    this.input.moveX = mx;
    this.input.moveY = my;
    this.input.camRotX = crx;
    this.input.boost = this.keys.has('shift') || this.input.boost;

    this.statusPill.textContent = `${this.world.avatar.toUpperCase()} · ${this.world.speedMultiplier.toFixed(1)}x · ${this.world.cameraView === 'first' ? '1P' : '3P'}`;
    this._renderMap();
    return this.input;
  }
}
