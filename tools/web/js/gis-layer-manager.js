// Dedicated GIS Layer Manager for DARJEELING 3D
// Manages multi-layer import, non-destructive source preservation, versioning,
// comparison, grouping, filtering, priority ordering, permissions, and export.

import { parseGISFile, computeBBox } from './gis-parsers.js';

export const LAYER_CATEGORIES = [
  'Buildings',
  'Roads',
  'Terrain',
  'Rivers',
  'Boundaries',
  'Landmarks',
  'Infrastructure',
  'Other',
];

const CATEGORY_COLORS = {
  Buildings: '#e8c468',
  Roads: '#f59e0b',
  Terrain: '#22c55e',
  Rivers: '#38bdf8',
  Boundaries: '#f43f5e',
  Landmarks: '#a855f7',
  Infrastructure: '#14b8a6',
  Other: '#94a3b8',
};

export function inferCategory(filename, features = []) {
  const lower = String(filename || '').toLowerCase();
  if (lower.endsWith('.tif') || lower.endsWith('.tiff') || lower.includes('dem') || lower.includes('elev')) return 'Terrain';
  if (lower.includes('build') || lower.includes('house') || lower.includes('hall')) return 'Buildings';
  if (lower.includes('road') || lower.includes('street') || lower.includes('highway') || lower.includes('track')) return 'Roads';
  if (lower.includes('river') || lower.includes('stream') || lower.includes('water') || lower.includes('jhora')) return 'Rivers';
  if (lower.includes('bound') || lower.includes('ward') || lower.includes('district') || lower.includes('border')) return 'Boundaries';
  if (lower.includes('land') || lower.includes('poi') || lower.includes('temple') || lower.includes('station')) return 'Landmarks';
  if (lower.includes('infra') || lower.includes('bridge') || lower.includes('power')) return 'Infrastructure';

  const sampleProps = features[0]?.properties || {};
  if (sampleProps.building || sampleProps['building:levels'] || sampleProps.floors) return 'Buildings';
  if (sampleProps.highway) return 'Roads';
  if (sampleProps.waterway) return 'Rivers';
  if (sampleProps.boundary || sampleProps.admin_level) return 'Boundaries';
  return 'Other';
}

export class GISLayerManager {
  constructor() {
    this.layers = [];
    this.listeners = new Set();
    this.renderOptions = {
      drapeOnTerrain: true,
      showLabels: true,
      wireframeBuildings: false,
      extrusionScale: 1.0,
    };
  }

  onChange(fn) {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  emit(event = 'update', detail = null) {
    for (const fn of this.listeners) {
      try { fn(event, detail, this); } catch (err) { console.error('[GISLayerManager listener]', err); }
    }
  }

  async importFiles(files, options = {}) {
    const imported = [];
    for (const file of Array.from(files)) {
      const parsed = await parseGISFile(file, options);
      const category = options.category || inferCategory(file.name, parsed.features);
      const layerId = `gis_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 7)}`;
      const now = new Date().toISOString();
      const baseName = file.name.replace(/\.[^/.]+$/, '');

      const layer = {
        id: layerId,
        originalFilename: parsed.originalFilename,
        name: options.name || baseName,
        category,
        group: options.group || category,
        region: options.region || 'Eastern Himalayas',
        format: parsed.format,
        crs: parsed.crs || 'EPSG:4326',
        importedAt: now,
        updatedAt: now,
        visible: true,
        opacity: 0.9,
        color: options.color || CATEGORY_COLORS[category] || '#e8c468',
        priority: this.layers.length + 1,
        locked: false,
        enabled: true,
        allowedAdmins: [],
        version: 1,
        // Original geographical data preserved untouched
        rawSource: {
          filename: parsed.originalFilename,
          checksum: parsed.checksum,
          fileSize: parsed.fileSize,
          rawText: parsed.rawText ? parsed.rawText.slice(0, 120000) : null,
          rawTruncated: Boolean(parsed.rawText && parsed.rawText.length > 120000),
          metadata: parsed.metadata,
        },
        features: parsed.features,
        elevationGrid: parsed.elevationGrid || null,
        bbox: parsed.bbox || computeBBox(parsed.features),
        versions: [
          {
            version: 1,
            importedAt: now,
            filename: parsed.originalFilename,
            checksum: parsed.checksum,
            featureCount: parsed.features.length,
            crs: parsed.crs || 'EPSG:4326',
            bbox: parsed.bbox,
            notes: options.notes || 'Initial import',
          },
        ],
        threeGroup: null,
      };

      this.layers.push(layer);
      imported.push(layer);
      this.emit('layer-added', layer);
    }
    this.emit('update', imported);
    return imported;
  }

  getLayer(layerId) {
    return this.layers.find((l) => l.id === layerId) || null;
  }

  async replaceLayerDataset(layerId, file, notes = 'Dataset update') {
    const layer = this.getLayer(layerId);
    if (!layer) throw new Error('Layer not found');
    if (layer.locked) throw new Error(`Layer "${layer.name}" is locked. Unlock it before replacing its dataset.`);

    const parsed = await parseGISFile(file, { crs: layer.crs });
    const now = new Date().toISOString();
    const nextVersion = layer.version + 1;

    layer.version = nextVersion;
    layer.updatedAt = now;
    layer.originalFilename = parsed.originalFilename;
    layer.format = parsed.format;
    layer.crs = parsed.crs || layer.crs;
    layer.features = parsed.features;
    layer.elevationGrid = parsed.elevationGrid || layer.elevationGrid;
    layer.bbox = parsed.bbox || computeBBox(parsed.features);
    layer.rawSource = {
      filename: parsed.originalFilename,
      checksum: parsed.checksum,
      fileSize: parsed.fileSize,
      rawText: parsed.rawText ? parsed.rawText.slice(0, 120000) : null,
      rawTruncated: Boolean(parsed.rawText && parsed.rawText.length > 120000),
      metadata: parsed.metadata,
    };
    layer.versions.push({
      version: nextVersion,
      importedAt: now,
      filename: parsed.originalFilename,
      checksum: parsed.checksum,
      featureCount: parsed.features.length,
      crs: layer.crs,
      bbox: layer.bbox,
      notes,
    });

    this.emit('layer-reprocess', layer);
    this.emit('update', layer);
    return layer;
  }

  compareVersions(layerId, vA, vB) {
    const layer = this.getLayer(layerId);
    if (!layer) return null;
    const a = layer.versions.find((v) => v.version === Number(vA));
    const b = layer.versions.find((v) => v.version === Number(vB));
    if (!a || !b) return null;
    return {
      layerName: layer.name,
      from: a,
      to: b,
      featureDelta: b.featureCount - a.featureCount,
      checksumChanged: a.checksum !== b.checksum,
      crsChanged: a.crs !== b.crs,
    };
  }

  reprocessLayer(layerId) {
    const layer = this.getLayer(layerId);
    if (!layer) return;
    layer.updatedAt = new Date().toISOString();
    this.emit('layer-reprocess', layer);
    this.emit('update', layer);
  }

  updateLayerProps(layerId, patch) {
    const layer = this.getLayer(layerId);
    if (!layer) return null;
    if (layer.locked && !('locked' in patch) && !('visible' in patch)) {
      throw new Error(`Layer "${layer.name}" is locked.`);
    }
    Object.assign(layer, patch, { updatedAt: new Date().toISOString() });
    this.emit('layer-style', layer);
    this.emit('update', layer);
    return layer;
  }

  reorderLayer(layerId, direction) {
    const idx = this.layers.findIndex((l) => l.id === layerId);
    if (idx === -1) return;
    const targetIdx = direction === 'up' ? idx - 1 : idx + 1;
    if (targetIdx < 0 || targetIdx >= this.layers.length) return;
    const [item] = this.layers.splice(idx, 1);
    this.layers.splice(targetIdx, 0, item);
    this.layers.forEach((l, i) => { l.priority = i + 1; });
    this.emit('layer-order', this.layers);
    this.emit('update', this.layers);
  }

  removeLayer(layerId) {
    const idx = this.layers.findIndex((l) => l.id === layerId);
    if (idx === -1) return;
    const [removed] = this.layers.splice(idx, 1);
    this.emit('layer-removed', removed);
    this.emit('update', this.layers);
  }

  filterLayers({ query = '', category = 'ALL', status = 'ALL' } = {}) {
    const q = query.trim().toLowerCase();
    return this.layers.filter((l) => {
      if (category !== 'ALL' && l.category !== category) return false;
      if (status === 'ENABLED' && !l.enabled) return false;
      if (status === 'VISIBLE' && (!l.enabled || !l.visible)) return false;
      if (status === 'LOCKED' && !l.locked) return false;
      if (q) {
        const hay = `${l.name} ${l.originalFilename} ${l.category} ${l.group} ${l.crs} ${l.id}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }

  exportLayerGeoJSON(layerId) {
    const layer = this.getLayer(layerId);
    if (!layer) return null;
    const payload = {
      type: 'FeatureCollection',
      darjeeling3d_provenance: {
        layerId: layer.id,
        name: layer.name,
        originalFilename: layer.originalFilename,
        category: layer.category,
        crs: layer.crs,
        version: layer.version,
        checksum: layer.rawSource?.checksum,
        importedAt: layer.importedAt,
        exportedAt: new Date().toISOString(),
      },
      features: layer.features,
    };
    return JSON.stringify(payload, null, 2);
  }

  exportAllManifest() {
    return JSON.stringify({
      exportedAt: new Date().toISOString(),
      layerCount: this.layers.length,
      layers: this.layers.map((l) => ({
        id: l.id,
        name: l.name,
        originalFilename: l.originalFilename,
        category: l.category,
        group: l.group,
        format: l.format,
        crs: l.crs,
        version: l.version,
        featureCount: l.features.length,
        bbox: l.bbox,
        checksum: l.rawSource?.checksum,
        visible: l.visible,
        enabled: l.enabled,
        locked: l.locked,
        priority: l.priority,
      })),
    }, null, 2);
  }

  serializeLayerMetadata(layer) {
    return {
      id: layer.id,
      originalFilename: layer.originalFilename,
      name: layer.name,
      category: layer.category,
      group: layer.group,
      region: layer.region,
      format: layer.format,
      crs: layer.crs,
      visible: layer.visible,
      opacity: layer.opacity,
      color: layer.color,
      priority: layer.priority,
      locked: layer.locked,
      enabled: layer.enabled,
      version: layer.version,
      featureCount: layer.features.length,
      checksum: layer.rawSource?.checksum || '',
      bboxJson: JSON.stringify(layer.bbox || null),
      allowedAdmins: layer.allowedAdmins || [],
      // Store compact preview of features (up to 400KB) for cloud sync
      featuresJson: JSON.stringify(layer.features).slice(0, 400000),
      versionsJson: JSON.stringify(layer.versions),
    };
  }

  loadSerializedLayer(docData) {
    if (!docData || !docData.id) return null;
    if (this.getLayer(docData.id)) return this.getLayer(docData.id);
    let features = [];
    let bbox = null;
    let versions = [];
    try { features = JSON.parse(docData.featuresJson || '[]'); } catch (_) {}
    try { bbox = JSON.parse(docData.bboxJson || 'null'); } catch (_) {}
    try { versions = JSON.parse(docData.versionsJson || '[]'); } catch (_) {}

    const layer = {
      id: docData.id,
      originalFilename: docData.originalFilename || `${docData.name}.geojson`,
      name: docData.name || docData.id,
      category: docData.category || 'Other',
      group: docData.group || docData.category || 'Other',
      region: docData.region || 'Eastern Himalayas',
      format: docData.format || 'GeoJSON',
      crs: docData.crs || 'EPSG:4326',
      importedAt: docData.importedAt || new Date().toISOString(),
      updatedAt: new Date().toISOString(),
      visible: docData.visible !== false,
      opacity: typeof docData.opacity === 'number' ? docData.opacity : 0.9,
      color: docData.color || '#e8c468',
      priority: Number(docData.priority || this.layers.length + 1),
      locked: Boolean(docData.locked),
      enabled: docData.enabled !== false,
      allowedAdmins: Array.isArray(docData.allowedAdmins) ? docData.allowedAdmins : [],
      version: Number(docData.version || 1),
      rawSource: {
        filename: docData.originalFilename || '',
        checksum: docData.checksum || '',
        metadata: { syncedFromCloud: true },
      },
      features,
      elevationGrid: null,
      bbox,
      versions,
      threeGroup: null,
    };
    this.layers.push(layer);
    this.emit('layer-added', layer);
    this.emit('update', layer);
    return layer;
  }
}
