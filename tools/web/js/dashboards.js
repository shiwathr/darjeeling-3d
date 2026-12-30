// Auth Modal, Role-Based Dashboards (OWNER / ADMIN / PLAYER),
// and Owner GIS Control Centre for DARJEELING 3D.

import { LAYER_CATEGORIES } from './gis-layer-manager.js';
import { wgs84ToLocal } from './gis-parsers.js';

function esc(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

export function initAuthAndDashboards({ authManager, layerManager, gisRenderer, onFocusLayer, onEnterExplore }) {
  const authBtn = document.getElementById('auth-toggle');
  const authModal = document.getElementById('auth-modal');
  const dashDrawer = document.getElementById('dashboard-drawer');
  const dashBody = document.getElementById('dash-body');
  const dashTabs = document.getElementById('dash-tabs');
  const dashTitle = document.getElementById('dash-title');
  const dashBadge = document.getElementById('dash-role-badge');
  const inspectorCard = document.getElementById('gis-inspector');

  let activeTab = 'gis';
  let filterQuery = '';
  let filterCat = 'ALL';
  let filterStatus = 'ALL';
  let selectedLayerId = null;

  // --- Auth Modal Logic ---
  const authTabBtns = authModal.querySelectorAll('[data-auth-mode]');
  const authForm = document.getElementById('auth-form');
  const authNameRow = document.getElementById('auth-name-row');
  const authPassRow = document.getElementById('auth-pass-row');
  const authSubmitBtn = document.getElementById('auth-submit');
  const authStatusEl = document.getElementById('auth-status');
  let authMode = 'login';

  function setAuthMode(mode) {
    authMode = mode;
    authTabBtns.forEach((b) => b.classList.toggle('active', b.dataset.authMode === mode));
    authNameRow.style.display = mode === 'register' ? 'flex' : 'none';
    authPassRow.style.display = mode === 'reset' ? 'none' : 'flex';
    authSubmitBtn.textContent = mode === 'login' ? 'Sign In' : mode === 'register' ? 'Create Account' : 'Send Reset Email';
    authStatusEl.textContent = '';
  }

  authTabBtns.forEach((b) => b.addEventListener('click', () => setAuthMode(b.dataset.authMode)));
  document.getElementById('auth-close').addEventListener('click', () => authModal.classList.remove('open'));
  document.getElementById('dash-close').addEventListener('click', () => dashDrawer.classList.remove('open'));

  authBtn.addEventListener('click', () => {
    const st = authManager.getState();
    if (st.authenticated) {
      dashDrawer.classList.toggle('open');
      renderDashboard();
    } else {
      authModal.classList.add('open');
      setAuthMode('login');
    }
  });

  authForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    const email = document.getElementById('auth-email').value.trim();
    const password = document.getElementById('auth-password').value;
    const displayName = document.getElementById('auth-name').value.trim();
    authStatusEl.style.color = '#e8c468';
    authStatusEl.textContent = 'Processing...';
    try {
      if (authMode === 'login') {
        await authManager.loginWithEmail(email, password);
        authModal.classList.remove('open');
        dashDrawer.classList.add('open');
      } else if (authMode === 'register') {
        await authManager.registerWithEmail(email, password, displayName);
        authStatusEl.style.color = '#4ade80';
        authStatusEl.textContent = 'Account created! Verification email sent. Check your inbox.';
        setTimeout(() => { authModal.classList.remove('open'); dashDrawer.classList.add('open'); }, 1200);
      } else {
        await authManager.sendPasswordReset(email);
        authStatusEl.style.color = '#4ade80';
        authStatusEl.textContent = 'Password reset link sent to your email.';
      }
    } catch (err) {
      authStatusEl.style.color = '#f87171';
      authStatusEl.textContent = err?.message || 'Authentication failed';
    }
  });

  document.getElementById('auth-google-btn').addEventListener('click', async () => {
    authStatusEl.style.color = '#e8c468';
    authStatusEl.textContent = 'Connecting Google Sign-In...';
    try {
      await authManager.loginWithGoogle();
      authModal.classList.remove('open');
      dashDrawer.classList.add('open');
    } catch (err) {
      authStatusEl.style.color = '#f87171';
      authStatusEl.textContent = err?.message || 'Google Sign-In failed';
    }
  });

  // Update top-bar button & load shared GIS layers on auth state change
  authManager.onChange(async (state) => {
    if (state.authenticated) {
      authBtn.innerHTML = `<span class="role-dot role-${state.role.toLowerCase()}"></span> ${esc(state.displayName)} (${state.role})`;
      // Set default tab per role
      if (state.role === 'OWNER') activeTab = 'gis';
      else if (state.role === 'ADMIN') activeTab = 'assigned';
      else activeTab = 'profile';

      // Sync cloud GIS layers
      try {
        const cloudLayers = await authManager.listGISLayers();
        for (const docData of cloudLayers) {
          layerManager.loadSerializedLayer(docData);
        }
      } catch (_) {}
      renderDashboard();
    } else {
      authBtn.textContent = 'Login / Register';
      dashDrawer.classList.remove('open');
    }
  });

  layerManager.onChange(() => {
    if (dashDrawer.classList.contains('open')) renderDashboard();
  });

  // --- Role-Based Dashboard Renderer ---
  function getTabsForRole(role) {
    if (role === 'OWNER') {
      return [
        { id: 'gis', label: 'GIS Manager' },
        { id: 'buildings', label: 'Building Editor' },
        { id: 'users', label: 'User Management' },
        { id: 'system', label: 'System Settings' },
        { id: 'logs', label: 'Activity Logs' },
      ];
    }
    if (role === 'ADMIN') {
      return [
        { id: 'assigned', label: 'Assigned Layers' },
        { id: 'buildings', label: 'Construction Tools' },
        { id: 'profile', label: 'Profile' },
      ];
    }
    return [
      { id: 'profile', label: 'Profile' },
      { id: 'explore', label: 'Explore' },
      { id: 'gameplay', label: 'Gameplay' },
    ];
  }

  function renderDashboard() {
    const st = authManager.getState();
    if (!st.authenticated) return;
    dashTitle.textContent = st.role === 'OWNER'
      ? 'Owner Control Centre'
      : st.role === 'ADMIN'
        ? 'Admin Construction Desk'
        : 'Explorer Dashboard';
    dashBadge.textContent = st.role;
    dashBadge.className = `role-pill role-${st.role.toLowerCase()}`;

    const tabs = getTabsForRole(st.role);
    if (!tabs.some((t) => t.id === activeTab)) activeTab = tabs[0].id;

    dashTabs.innerHTML = tabs
      .map((t) => `<button class="dash-tab ${t.id === activeTab ? 'active' : ''}" data-tab="${t.id}">${esc(t.label)}</button>`)
      .join('') + `<button class="dash-tab danger" id="dash-logout-btn">Logout</button>`;

    dashTabs.querySelectorAll('[data-tab]').forEach((b) => {
      b.addEventListener('click', () => {
        activeTab = b.dataset.tab;
        renderDashboard();
      });
    });
    document.getElementById('dash-logout-btn').addEventListener('click', () => authManager.logout());

    if (!st.emailVerified) {
      dashBody.innerHTML = `
        <div class="dash-alert">
          <strong>Email verification required</strong> for saving GIS layers or construction edits to the backend.
          <div style="margin-top:8px;display:flex;gap:8px;flex-wrap:wrap;">
            <button class="btn-sm" id="resend-verif-btn">Resend Verification Email</button>
            <button class="btn-sm" id="refresh-verif-btn">I Verified — Refresh</button>
          </div>
        </div>
        <div id="dash-tab-content"></div>
      `;
      document.getElementById('resend-verif-btn').addEventListener('click', async () => {
        await authManager.resendVerification();
        alert('Verification email sent.');
      });
      document.getElementById('refresh-verif-btn').addEventListener('click', () => authManager.reloadUser());
    } else {
      dashBody.innerHTML = `<div id="dash-tab-content"></div>`;
    }

    const container = document.getElementById('dash-tab-content');
    if (activeTab === 'gis' || activeTab === 'assigned') renderGISManager(container, st);
    else if (activeTab === 'buildings') renderBuildingEditor(container, st);
    else if (activeTab === 'users') renderUserManagement(container);
    else if (activeTab === 'system') renderSystemSettings(container);
    else if (activeTab === 'logs') renderAuditLogs(container);
    else if (activeTab === 'profile') renderProfile(container, st);
    else if (activeTab === 'explore' || activeTab === 'gameplay') renderPlayerExplore(container, st);
  }

  // --- OWNER GIS CONTROL CENTRE & ADMIN ASSIGNED LAYERS ---
  function renderGISManager(container, st) {
    const canImport = st.role === 'OWNER';
    const filtered = layerManager.filterLayers({ query: filterQuery, category: filterCat, status: filterStatus });
    const visibleLayers = st.role === 'OWNER'
      ? filtered
      : filtered.filter((l) => !st.allowedLayers.length || st.allowedLayers.includes(l.id));

    const sel = layerManager.getLayer(selectedLayerId) || visibleLayers[0] || null;
    if (sel) selectedLayerId = sel.id;

    container.innerHTML = `
      ${canImport ? `
        <div class="gis-dropzone" id="gis-dropzone">
          <div style="font-weight:600;color:#e8c468;">Multi-Layer GIS Ingestion</div>
          <div style="font-size:12px;opacity:0.8;margin:4px 0 10px;">
            KML, KMZ, GeoJSON, JSON, GPX, CSV, Shapefile (.zip/.shp), GeoTIFF (.tif/.tiff)
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap;justify-content:center;align-items:center;">
            <select id="gis-import-cat" class="inp-sm">
              <option value="">Auto-detect Category</option>
              ${LAYER_CATEGORIES.map((c) => `<option value="${c}">${c}</option>`).join('')}
            </select>
            <select id="gis-import-crs" class="inp-sm">
              <option value="EPSG:4326">EPSG:4326 (WGS84)</option>
              <option value="EPSG:32645">EPSG:32645 (UTM 45N)</option>
              <option value="EPSG:3857">EPSG:3857 (Web Mercator)</option>
            </select>
            <label class="btn-gold-sm" style="cursor:pointer;">
              + Import GIS Files
              <input type="file" id="gis-file-input" multiple accept=".kml,.kmz,.geojson,.json,.gpx,.csv,.tsv,.zip,.shp,.tif,.tiff" hidden />
            </label>
          </div>
          <div id="gis-import-msg" style="font-size:12px;margin-top:6px;color:#93c5fd;"></div>
        </div>
      ` : ''}

      <div class="gis-toolbar">
        <input type="search" id="gis-filter-q" class="inp-sm" placeholder="Filter layers by name, file, CRS..." value="${esc(filterQuery)}" />
        <select id="gis-filter-cat" class="inp-sm">
          <option value="ALL">All Categories</option>
          ${LAYER_CATEGORIES.map((c) => `<option value="${c}" ${filterCat === c ? 'selected' : ''}>${c}</option>`).join('')}
        </select>
        <select id="gis-filter-status" class="inp-sm">
          <option value="ALL" ${filterStatus === 'ALL' ? 'selected' : ''}>All Status</option>
          <option value="VISIBLE" ${filterStatus === 'VISIBLE' ? 'selected' : ''}>Visible</option>
          <option value="ENABLED" ${filterStatus === 'ENABLED' ? 'selected' : ''}>Enabled</option>
          <option value="LOCKED" ${filterStatus === 'LOCKED' ? 'selected' : ''}>Locked</option>
        </select>
        <button class="btn-sm" id="gis-export-manifest">Export Manifest</button>
      </div>

      <div class="gis-render-bar">
        <label><input type="checkbox" id="rnd-drape" ${layerManager.renderOptions.drapeOnTerrain ? 'checked' : ''} /> Terrain Drape</label>
        <label><input type="checkbox" id="rnd-wire" ${layerManager.renderOptions.wireframeBuildings ? 'checked' : ''} /> Wireframe</label>
        <label>Extrude <input type="range" id="rnd-ext" min="0.5" max="2.5" step="0.1" value="${layerManager.renderOptions.extrusionScale}" style="width:70px;" /></label>
      </div>

      <div class="gis-layer-list">
        ${visibleLayers.length === 0 ? '<div class="empty-msg">No GIS layers loaded yet. Import KML, KMZ, GeoJSON, GPX, CSV, Shapefile, or GeoTIFF above.</div>' : ''}
        ${visibleLayers.map((l) => `
          <div class="gis-layer-card ${sel?.id === l.id ? 'selected' : ''}" data-layer-id="${esc(l.id)}">
            <div class="layer-head">
              <input type="checkbox" class="lyr-vis" ${l.visible ? 'checked' : ''} title="Visibility" />
              <span class="lyr-swatch" style="background:${esc(l.color)}"></span>
              <div class="lyr-meta" style="flex:1;min-width:0;">
                <div class="lyr-name">${esc(l.name)} <span class="tag">${esc(l.category)}</span> <span class="tag">v${l.version}</span></div>
                <div class="lyr-sub">${esc(l.originalFilename)} · ${l.features.length} features · ${esc(l.crs)}</div>
              </div>
              <button class="btn-xs lyr-focus" title="Fly camera to layer">⌖</button>
              <button class="btn-xs lyr-up" title="Move Up">↑</button>
              <button class="btn-xs lyr-down" title="Move Down">↓</button>
            </div>
            <div class="layer-controls">
              <label>Opacity <input type="range" class="lyr-op" min="0.1" max="1" step="0.05" value="${l.opacity}" ${l.locked ? 'disabled' : ''} /></label>
              <input type="color" class="lyr-col" value="${esc(l.color)}" ${l.locked ? 'disabled' : ''} />
              <button class="btn-xs lyr-lock">${l.locked ? '🔒 Locked' : '🔓 Unlock'}</button>
              <button class="btn-xs lyr-enable">${l.enabled ? 'Enabled' : 'Disabled'}</button>
              <button class="btn-xs lyr-reprocess">Reprocess</button>
              <button class="btn-xs lyr-export">GeoJSON</button>
              ${st.emailVerified ? `<button class="btn-xs lyr-sync">☁ Save</button>` : ''}
              ${canImport && !l.locked ? `<button class="btn-xs danger lyr-del">✕</button>` : ''}
            </div>
          </div>
        `).join('')}
      </div>

      ${sel ? `
        <div class="gis-detail-box">
          <div class="set-title">Layer Provenance &amp; Version Control — ${esc(sel.name)}</div>
          <div class="detail-grid">
            <div><b>Layer ID:</b> ${esc(sel.id)}</div>
            <div><b>Original File:</b> ${esc(sel.originalFilename)}</div>
            <div><b>CRS:</b> ${esc(sel.crs)}</div>
            <div><b>Imported:</b> ${esc(sel.importedAt.slice(0, 19).replace('T', ' '))}</div>
            <div><b>SHA-256:</b> ${esc((sel.rawSource?.checksum || '').slice(0, 16))}...</div>
            <div><b>BBox:</b> ${sel.bbox ? `${sel.bbox.minLon.toFixed(4)}, ${sel.bbox.minLat.toFixed(4)} → ${sel.bbox.maxLon.toFixed(4)}, ${sel.bbox.maxLat.toFixed(4)}` : 'N/A'}</div>
          </div>
          ${canImport ? `
            <div style="margin-top:8px;display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
              <label class="btn-sm" style="cursor:pointer;">
                Replace Dataset (New Version)
                <input type="file" id="lyr-replace-input" accept=".kml,.kmz,.geojson,.json,.gpx,.csv,.tsv,.zip,.shp,.tif,.tiff" hidden />
              </label>
              ${sel.versions.length >= 2 ? `<button class="btn-sm" id="lyr-compare-btn">Compare v${sel.versions.length - 1} vs v${sel.versions.length}</button>` : ''}
            </div>
          ` : ''}
          <div id="lyr-version-diff" style="margin-top:6px;font-size:12px;color:#cbd5e1;">
            Versions: ${sel.versions.map((v) => `v${v.version} (${v.featureCount} feats)`).join(' → ')}
          </div>
        </div>
      ` : ''}
    `;

    // Wire import
    if (canImport) {
      const fileInput = document.getElementById('gis-file-input');
      const dropzone = document.getElementById('gis-dropzone');
      const msgEl = document.getElementById('gis-import-msg');

      const handleImport = async (files) => {
        if (!files?.length) return;
        msgEl.textContent = `Importing ${files.length} dataset(s)...`;
        try {
          const cat = document.getElementById('gis-import-cat').value || undefined;
          const crs = document.getElementById('gis-import-crs').value || undefined;
          const added = await layerManager.importFiles(files, { category: cat, crs });
          msgEl.textContent = `Imported ${added.length} layer(s). Original source preserved.`;
          if (added[0]) {
            selectedLayerId = added[0].id;
            onFocusLayer(added[0]);
            await authManager.logActivity('GIS_IMPORT', added[0].originalFilename, `${added[0].format}, ${added[0].features.length} features`);
          }
        } catch (err) {
          msgEl.style.color = '#f87171';
          msgEl.textContent = err?.message || 'Import failed';
        }
      };

      fileInput.addEventListener('change', (e) => handleImport(e.target.files));
      dropzone.addEventListener('dragover', (e) => { e.preventDefault(); dropzone.classList.add('drag'); });
      dropzone.addEventListener('dragleave', () => dropzone.classList.remove('drag'));
      dropzone.addEventListener('drop', (e) => {
        e.preventDefault();
        dropzone.classList.remove('drag');
        handleImport(e.dataTransfer.files);
      });
    }

    // Wire filters & render options
    document.getElementById('gis-filter-q').addEventListener('input', (e) => { filterQuery = e.target.value; renderDashboard(); });
    document.getElementById('gis-filter-cat').addEventListener('change', (e) => { filterCat = e.target.value; renderDashboard(); });
    document.getElementById('gis-filter-status').addEventListener('change', (e) => { filterStatus = e.target.value; renderDashboard(); });
    document.getElementById('gis-export-manifest').addEventListener('click', () => {
      downloadText('darjeeling3d_gis_manifest.json', layerManager.exportAllManifest());
    });

    document.getElementById('rnd-drape').addEventListener('change', (e) => {
      layerManager.renderOptions.drapeOnTerrain = e.target.checked;
      gisRenderer.rebuildAll();
    });
    document.getElementById('rnd-wire').addEventListener('change', (e) => {
      layerManager.renderOptions.wireframeBuildings = e.target.checked;
      layerManager.layers.forEach((l) => gisRenderer.applyLayerStyle(l));
    });
    document.getElementById('rnd-ext').addEventListener('input', (e) => {
      layerManager.renderOptions.extrusionScale = Number(e.target.value);
      gisRenderer.rebuildAll();
    });

    // Wire per-layer controls
    container.querySelectorAll('.gis-layer-card').forEach((card) => {
      const lid = card.dataset.layerId;
      card.addEventListener('click', (e) => {
        if (e.target.closest('button,input,label')) return;
        selectedLayerId = lid;
        renderDashboard();
      });
      card.querySelector('.lyr-vis').addEventListener('change', (e) => {
        layerManager.updateLayerProps(lid, { visible: e.target.checked });
      });
      card.querySelector('.lyr-op').addEventListener('input', (e) => {
        try { layerManager.updateLayerProps(lid, { opacity: Number(e.target.value) }); } catch (err) { alert(err.message); }
      });
      card.querySelector('.lyr-col').addEventListener('input', (e) => {
        try { layerManager.updateLayerProps(lid, { color: e.target.value }); } catch (err) { alert(err.message); }
      });
      card.querySelector('.lyr-lock').addEventListener('click', () => {
        const l = layerManager.getLayer(lid);
        layerManager.updateLayerProps(lid, { locked: !l.locked });
      });
      card.querySelector('.lyr-enable').addEventListener('click', () => {
        const l = layerManager.getLayer(lid);
        try { layerManager.updateLayerProps(lid, { enabled: !l.enabled }); } catch (err) { alert(err.message); }
      });
      card.querySelector('.lyr-up').addEventListener('click', () => layerManager.reorderLayer(lid, 'up'));
      card.querySelector('.lyr-down').addEventListener('click', () => layerManager.reorderLayer(lid, 'down'));
      card.querySelector('.lyr-focus').addEventListener('click', () => onFocusLayer(layerManager.getLayer(lid)));
      card.querySelector('.lyr-reprocess').addEventListener('click', () => layerManager.reprocessLayer(lid));
      card.querySelector('.lyr-export').addEventListener('click', () => {
        const l = layerManager.getLayer(lid);
        downloadText(`${l.name.replace(/\s+/g, '_')}.geojson`, layerManager.exportLayerGeoJSON(lid));
      });
      card.querySelector('.lyr-sync')?.addEventListener('click', async () => {
        try {
          const l = layerManager.getLayer(lid);
          await authManager.saveGISLayer(layerManager.serializeLayerMetadata(l));
          alert(`Saved "${l.name}" to cloud GIS repository.`);
        } catch (err) {
          alert(`Save failed: ${err.message}`);
        }
      });
      card.querySelector('.lyr-del')?.addEventListener('click', async () => {
        const l = layerManager.getLayer(lid);
        layerManager.removeLayer(lid);
        await authManager.deleteGISLayer(lid, l?.name).catch(() => {});
      });
    });

    if (sel && canImport) {
      document.getElementById('lyr-replace-input')?.addEventListener('change', async (e) => {
        const f = e.target.files?.[0];
        if (!f) return;
        try {
          await layerManager.replaceLayerDataset(sel.id, f, `Replaced via Control Centre (${f.name})`);
          await authManager.logActivity('GIS_REPLACE', sel.name, `v${sel.version} from ${f.name}`);
          renderDashboard();
        } catch (err) {
          alert(err.message);
        }
      });
      document.getElementById('lyr-compare-btn')?.addEventListener('click', () => {
        const diff = layerManager.compareVersions(sel.id, sel.versions.length - 1, sel.versions.length);
        if (diff) {
          document.getElementById('lyr-version-diff').innerHTML = `
            <b>Diff v${diff.from.version} → v${diff.to.version}:</b>
            Features ${diff.from.featureCount} → ${diff.to.featureCount} (${diff.featureDelta >= 0 ? '+' : ''}${diff.featureDelta}),
            Checksum changed: ${diff.checksumChanged ? 'Yes' : 'No'}, CRS changed: ${diff.crsChanged ? 'Yes' : 'No'}
          `;
        }
      });
    }
  }

  // --- BUILDING EDITOR (OWNER & ADMIN) ---
  function renderBuildingEditor(container) {
    container.innerHTML = `
      <div class="set-title">Architectural Building &amp; Placeholder Editor</div>
      <p style="font-size:12px;opacity:0.8;margin:6px 0 12px;">
        Add or refine Darjeeling structures. Imported polygons without verified height data are rendered as editable placeholders.
      </p>
      <form id="bldg-form" class="dash-form">
        <input class="inp-sm" id="bldg-name" placeholder="Building Name (e.g. Capital Hall Annex)" required />
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
          <select class="inp-sm" id="bldg-cat">
            <option value="commercial">Commercial</option>
            <option value="residential">Residential</option>
            <option value="hotel">Hotel</option>
            <option value="public">Heritage / Civic</option>
            <option value="religious">Religious</option>
          </select>
          <select class="inp-sm" id="bldg-roof">
            <option value="pitched">Pitched Corrugated Roof</option>
            <option value="flat_terrace">Flat Terrace</option>
          </select>
          <input class="inp-sm" id="bldg-floors" type="number" min="1" max="10" value="3" placeholder="Floors" />
          <input class="inp-sm" id="bldg-lat" type="number" step="0.0001" value="27.0410" placeholder="Latitude" />
          <input class="inp-sm" id="bldg-lon" type="number" step="0.0001" value="88.2663" placeholder="Longitude" />
          <input class="inp-sm" id="bldg-yaw" type="number" min="-360" max="360" value="0" placeholder="Yaw (deg)" />
        </div>
        <button class="btn-gold-sm" type="submit">Save Approved Structure</button>
        <div id="bldg-msg" style="font-size:12px;"></div>
      </form>
    `;

    document.getElementById('bldg-form').addEventListener('submit', async (e) => {
      e.preventDefault();
      const msg = document.getElementById('bldg-msg');
      try {
        const lat = Number(document.getElementById('bldg-lat').value);
        const lon = Number(document.getElementById('bldg-lon').value);
        const local = wgs84ToLocal(lon, lat, 2042);
        await authManager.saveBuildingOverride({
          name: document.getElementById('bldg-name').value,
          category: document.getElementById('bldg-cat').value,
          roof_style: document.getElementById('bldg-roof').value,
          floors: Number(document.getElementById('bldg-floors').value),
          x: local.x * 10,
          y: 0,
          z: local.z * 10,
          yaw_deg: Number(document.getElementById('bldg-yaw').value),
        });
        msg.style.color = '#4ade80';
        msg.textContent = 'Building saved to shared Firestore world_buildings.';
      } catch (err) {
        msg.style.color = '#f87171';
        msg.textContent = err?.message || 'Save failed (check backend permissions).';
      }
    });
  }

  // --- USER MANAGEMENT (OWNER ONLY) ---
  async function renderUserManagement(container) {
    container.innerHTML = '<div class="empty-msg">Loading registered users...</div>';
    try {
      const users = await authManager.listUsers();
      container.innerHTML = `
        <div class="set-title">User &amp; Admin Role Management</div>
        <div class="gis-layer-list" style="margin-top:8px;">
          ${users.map((u) => `
            <div class="gis-layer-card">
              <div class="layer-head">
                <div style="flex:1;">
                  <div class="lyr-name">${esc(u.displayName || u.email)} <span class="role-pill role-${String(u.role || 'PLAYER').toLowerCase()}">${esc(u.role)}</span></div>
                  <div class="lyr-sub">${esc(u.email)} · ${esc(u.uid)}</div>
                </div>
                <select class="inp-sm usr-role-sel" data-uid="${esc(u.uid)}">
                  <option value="PLAYER" ${u.role === 'PLAYER' ? 'selected' : ''}>PLAYER</option>
                  <option value="ADMIN" ${u.role === 'ADMIN' ? 'selected' : ''}>ADMIN</option>
                  <option value="OWNER" ${u.role === 'OWNER' ? 'selected' : ''}>OWNER</option>
                </select>
                <button class="btn-xs usr-save-btn" data-uid="${esc(u.uid)}">Apply</button>
              </div>
            </div>
          `).join('')}
        </div>
      `;
      container.querySelectorAll('.usr-save-btn').forEach((btn) => {
        btn.addEventListener('click', async () => {
          const uid = btn.dataset.uid;
          const role = container.querySelector(`.usr-role-sel[data-uid="${uid}"]`).value;
          try {
            await authManager.assignUserRole(uid, role, layerManager.layers.map((l) => l.id));
            alert(`Updated role to ${role}`);
          } catch (err) {
            alert(err.message);
          }
        });
      });
    } catch (err) {
      container.innerHTML = `<div class="dash-alert">${esc(err.message)}</div>`;
    }
  }

  // --- SYSTEM SETTINGS (OWNER ONLY) ---
  async function renderSystemSettings(container) {
    const current = (await authManager.loadSystemSettings()) || {
      activeRegion: 'Darjeeling & Eastern Himalayas',
      allowPublicGISOverlay: true,
      defaultCrs: 'EPSG:32645',
    };
    container.innerHTML = `
      <div class="set-title">Platform &amp; Regional Expansion Settings</div>
      <form id="sys-form" class="dash-form" style="margin-top:8px;">
        <label>Active Geographic Scope
          <select class="inp-sm" id="sys-region">
            <option value="Darjeeling & Eastern Himalayas" ${current.activeRegion === 'Darjeeling & Eastern Himalayas' ? 'selected' : ''}>Darjeeling &amp; Eastern Himalayas</option>
            <option value="Darjeeling Town">Darjeeling Town</option>
            <option value="Kalimpong">Kalimpong</option>
            <option value="Kurseong & Mirik">Kurseong &amp; Mirik</option>
          </select>
        </label>
        <label>Default Processing CRS
          <select class="inp-sm" id="sys-crs">
            <option value="EPSG:32645" ${current.defaultCrs === 'EPSG:32645' ? 'selected' : ''}>EPSG:32645 (UTM 45N)</option>
            <option value="EPSG:4326" ${current.defaultCrs === 'EPSG:4326' ? 'selected' : ''}>EPSG:4326 (WGS84)</option>
          </select>
        </label>
        <label><input type="checkbox" id="sys-pub" ${current.allowPublicGISOverlay ? 'checked' : ''} /> Show approved GIS overlays to all explorers</label>
        <button class="btn-gold-sm" type="submit">Save System Configuration</button>
        <div id="sys-msg" style="font-size:12px;"></div>
      </form>
    `;
    document.getElementById('sys-form').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        await authManager.saveSystemSettings({
          activeRegion: document.getElementById('sys-region').value,
          defaultCrs: document.getElementById('sys-crs').value,
          allowPublicGISOverlay: document.getElementById('sys-pub').checked,
        });
        document.getElementById('sys-msg').textContent = 'Saved.';
      } catch (err) {
        document.getElementById('sys-msg').textContent = err.message;
      }
    });
  }

  // --- ACTIVITY LOGS (OWNER ONLY) ---
  async function renderAuditLogs(container) {
    container.innerHTML = '<div class="empty-msg">Loading audit logs...</div>';
    try {
      const logs = await authManager.listAuditLogs();
      container.innerHTML = `
        <div class="set-title">Administrative Activity Logs</div>
        <div class="gis-layer-list" style="margin-top:8px;">
          ${logs.length === 0 ? '<div class="empty-msg">No recorded administrative actions yet.</div>' : ''}
          ${logs.map((l) => `
            <div class="gis-layer-card">
              <div class="lyr-name">${esc(l.action)} · <span class="tag">${esc(l.actorRole)}</span></div>
              <div class="lyr-sub">${esc(l.actorEmail)} → ${esc(l.target)} ${l.details ? `(${esc(l.details)})` : ''}</div>
            </div>
          `).join('')}
        </div>
      `;
    } catch (err) {
      container.innerHTML = `<div class="dash-alert">${esc(err.message)}</div>`;
    }
  }

  // --- PLAYER / ADMIN PROFILE ---
  function renderProfile(container, st) {
    container.innerHTML = `
      <div class="set-title">Account Profile</div>
      <div class="detail-grid" style="margin-top:8px;">
        <div><b>Name:</b> ${esc(st.displayName)}</div>
        <div><b>Email:</b> ${esc(st.email)}</div>
        <div><b>Role:</b> ${esc(st.role)}</div>
        <div><b>Email Verified:</b> ${st.emailVerified ? 'Verified ✓' : 'Pending'}</div>
      </div>
      <div style="margin-top:14px;">
        <button class="btn-gold-sm" id="prof-enter-btn">Enter 3D Exploration</button>
      </div>
    `;
    document.getElementById('prof-enter-btn').addEventListener('click', onEnterExplore);
  }

  function renderPlayerExplore(container, st) {
    container.innerHTML = `
      <div class="set-title">Darjeeling 3D Exploration &amp; Gameplay</div>
      <p style="font-size:12px;opacity:0.82;margin:8px 0 12px;">
        Signed in as <b>${esc(st.displayName)}</b> (${esc(st.role)}). Click any 3D landmark or GIS structure on the landscape to inspect it, or enter the full 3D world.
      </p>
      <div style="display:flex;gap:8px;flex-wrap:wrap;">
        <button class="btn-gold-sm" id="ply-enter-btn">Enter Full 3D World</button>
      </div>
    `;
    document.getElementById('ply-enter-btn').addEventListener('click', onEnterExplore);
  }

  // Feature Inspector Card
  function showFeatureInspector(mesh) {
    if (!mesh?.userData?.gisFeature) {
      inspectorCard.style.display = 'none';
      return;
    }
    const f = mesh.userData.gisFeature;
    const layer = layerManager.getLayer(mesh.userData.gisLayerId);
    const props = f.properties || {};
    const unverified = Boolean(mesh.userData.unverified);

    inspectorCard.style.display = 'block';
    inspectorCard.innerHTML = `
      <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;">
        <strong style="color:#e8c468;">${esc(props.name || layer?.name || 'GIS Feature')}</strong>
        <button class="btn-xs" id="insp-close">✕</button>
      </div>
      <div style="font-size:11px;opacity:0.8;margin:4px 0;">
        Layer: ${esc(layer?.name || 'Unknown')} (${esc(layer?.category || '')}) · Source: ${esc(layer?.originalFilename || '')}
      </div>
      ${unverified ? `<div class="tag" style="background:rgba(245,158,11,0.22);color:#fbbf24;margin-bottom:6px;">Unverified Height (Editable Placeholder ~${mesh.userData.estimatedHeightM}m)</div>` : ''}
      <div style="max-height:110px;overflow:auto;font-size:11px;opacity:0.9;">
        ${Object.entries(props).slice(0, 12).map(([k, v]) => `<div><b>${esc(k)}:</b> ${esc(v)}</div>`).join('') || '<div>No attributes</div>'}
      </div>
    `;
    document.getElementById('insp-close').addEventListener('click', () => { inspectorCard.style.display = 'none'; });
  }

  return { showFeatureInspector };
}

function downloadText(filename, content) {
  const blob = new Blob([content], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = filename;
  a.click();
  URL.revokeObjectURL(a.href);
}
