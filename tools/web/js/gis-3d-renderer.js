// Three.js 3D GIS Overlay & Elevation Renderer for DARJEELING 3D
// Supports simultaneous multi-layer rendering, terrain-draped roads/rivers/boundaries,
// architectural polygon extrusion (with unverified placeholder tagging), GeoTIFF DEM elevation,
// and click-to-inspect 3D feature metadata.

import { wgs84ToLocal, localToWgs84, DARJEELING_ORIGIN } from './gis-parsers.js';

export class GIS3DRenderer {
  constructor(THREE, scene, layerManager, getBaseTerrainHeight, onRebuildTerrain) {
    this.THREE = THREE;
    this.scene = scene;
    this.layerManager = layerManager;
    this.getBaseTerrainHeight = getBaseTerrainHeight;
    this.onRebuildTerrain = onRebuildTerrain;

    this.rootGroup = new THREE.Group();
    this.rootGroup.name = 'GIS_Root_Group';
    this.scene.add(this.rootGroup);
    this.interactiveMeshes = [];

    this.layerManager.onChange((event, detail) => {
      if (event === 'layer-added' || event === 'layer-reprocess') {
        this.buildLayerMeshes(detail);
        if (detail?.elevationGrid && this.onRebuildTerrain) {
          this.onRebuildTerrain();
        }
      } else if (event === 'layer-removed') {
        this.disposeLayerMeshes(detail);
        if (detail?.elevationGrid && this.onRebuildTerrain) {
          this.onRebuildTerrain();
        }
      } else if (event === 'layer-style') {
        this.applyLayerStyle(detail);
      } else if (event === 'layer-order') {
        this.rebuildAll();
      }
    });
  }

  // Sample combined terrain height (GeoTIFF DEM overrides base terrain within its bbox)
  getCombinedTerrainHeight(x, z) {
    const baseY = this.getBaseTerrainHeight(x, z);
    const { lon, lat } = localToWgs84(x, z);

    for (const layer of this.layerManager.layers) {
      if (!layer.enabled || !layer.visible || !layer.elevationGrid) continue;
      const g = layer.elevationGrid;
      const [minLon, minLat, maxLon, maxLat] = g.bbox;
      if (lon < minLon || lon > maxLon || lat < minLat || lat > maxLat) continue;
      const u = (lon - minLon) / Math.max(1e-9, maxLon - minLon);
      const v = 1.0 - (lat - minLat) / Math.max(1e-9, maxLat - minLat);
      const gx = Math.min(g.gridW - 1, Math.max(0, Math.round(u * (g.gridW - 1))));
      const gy = Math.min(g.gridH - 1, Math.max(0, Math.round(v * (g.gridH - 1))));
      const eleM = g.grid[gy * g.gridW + gx];
      if (Number.isFinite(eleM)) {
        return (eleM - DARJEELING_ORIGIN.ele) / DARJEELING_ORIGIN.metersPerUnit + 4.0;
      }
    }
    return baseY;
  }

  rebuildAll() {
    for (const layer of this.layerManager.layers) {
      this.buildLayerMeshes(layer);
    }
  }

  disposeLayerMeshes(layer) {
    if (!layer || !layer.threeGroup) return;
    this.rootGroup.remove(layer.threeGroup);
    layer.threeGroup.traverse((obj) => {
      if (obj.geometry) obj.geometry.dispose();
      if (obj.material) {
        if (Array.isArray(obj.material)) obj.material.forEach((m) => m.dispose());
        else obj.material.dispose();
      }
    });
    layer.threeGroup = null;
    this._refreshInteractiveList();
  }

  _refreshInteractiveList() {
    this.interactiveMeshes = [];
    this.rootGroup.traverse((obj) => {
      if (obj.isMesh && obj.userData?.gisFeature) {
        this.interactiveMeshes.push(obj);
      }
    });
  }

  applyLayerStyle(layer) {
    if (!layer?.threeGroup) return;
    layer.threeGroup.visible = Boolean(layer.enabled && layer.visible);
    const col = new this.THREE.Color(layer.color || '#e8c468');
    layer.threeGroup.traverse((obj) => {
      if (obj.material) {
        const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
        for (const m of mats) {
          if (m.userData?.preserveColor !== true && m.color) m.color.copy(col);
          m.opacity = layer.opacity;
          m.transparent = layer.opacity < 0.99;
          if ('wireframe' in m && obj.userData?.isBuilding) {
            m.wireframe = Boolean(this.layerManager.renderOptions.wireframeBuildings);
          }
          m.needsUpdate = true;
        }
      }
    });
  }

  buildLayerMeshes(layer) {
    if (!layer) return;
    this.disposeLayerMeshes(layer);

    const THREE = this.THREE;
    const group = new THREE.Group();
    group.name = `GIS_Layer_${layer.id}`;
    group.visible = Boolean(layer.enabled && layer.visible);

    const baseColor = new THREE.Color(layer.color || '#e8c468');
    const yLift = 0.08 + (layer.priority || 1) * 0.035;
    const drape = this.layerManager.renderOptions.drapeOnTerrain;
    const extScale = this.layerManager.renderOptions.extrusionScale || 1.0;

    const lineMat = new THREE.LineBasicMaterial({
      color: baseColor,
      transparent: true,
      opacity: layer.opacity,
    });
    const pointMat = new THREE.MeshStandardMaterial({
      color: baseColor,
      emissive: baseColor.clone().multiplyScalar(0.35),
      roughness: 0.4,
      metalness: 0.2,
      transparent: layer.opacity < 0.99,
      opacity: layer.opacity,
    });
    const verifiedBldgMat = new THREE.MeshStandardMaterial({
      color: baseColor,
      roughness: 0.72,
      metalness: 0.1,
      transparent: layer.opacity < 0.99,
      opacity: layer.opacity,
      wireframe: Boolean(this.layerManager.renderOptions.wireframeBuildings),
    });
    const placeholderBldgMat = new THREE.MeshStandardMaterial({
      color: baseColor.clone().lerp(new THREE.Color('#f59e0b'), 0.35),
      roughness: 0.85,
      metalness: 0.05,
      transparent: true,
      opacity: Math.min(layer.opacity, 0.78),
      wireframe: Boolean(this.layerManager.renderOptions.wireframeBuildings),
    });

    const maxRender = 600; // Keep mobile WebGL smooth
    const features = (layer.features || []).slice(0, maxRender);

    for (let i = 0; i < features.length; i++) {
      const f = features[i];
      if (!f?.geometry) continue;
      const g = f.geometry;
      const props = f.properties || {};

      if (g.type === 'Point') {
        this._addPointMesh(group, g.coordinates, layer, f, props, pointMat, yLift, drape);
      } else if (g.type === 'MultiPoint') {
        for (const c of g.coordinates) this._addPointMesh(group, c, layer, f, props, pointMat, yLift, drape);
      } else if (g.type === 'LineString') {
        this._addLineMesh(group, g.coordinates, layer, f, lineMat, yLift, drape);
      } else if (g.type === 'MultiLineString') {
        for (const ring of g.coordinates) this._addLineMesh(group, ring, layer, f, lineMat, yLift, drape);
      } else if (g.type === 'Polygon') {
        this._addPolygonMesh(group, g.coordinates, layer, f, props, verifiedBldgMat, placeholderBldgMat, lineMat, yLift, drape, extScale);
      } else if (g.type === 'MultiPolygon') {
        for (const poly of g.coordinates) {
          this._addPolygonMesh(group, poly, layer, f, props, verifiedBldgMat, placeholderBldgMat, lineMat, yLift, drape, extScale);
        }
      }
    }

    layer.threeGroup = group;
    this.rootGroup.add(group);
    this._refreshInteractiveList();
  }

  _sampleY(lon, lat, ele, yLift, drape) {
    const p = wgs84ToLocal(lon, lat, ele);
    if (!drape && p.y !== null) return p.y + yLift;
    return this.getCombinedTerrainHeight(p.x, p.z) + yLift;
  }

  _addPointMesh(group, coord, layer, feature, props, mat, yLift, drape) {
    const THREE = this.THREE;
    const p = wgs84ToLocal(coord[0], coord[1], coord[2] ?? null);
    const y = this._sampleY(coord[0], coord[1], coord[2] ?? null, yLift, drape);
    const marker = new THREE.Mesh(new THREE.OctahedronGeometry(0.65, 0), mat);
    marker.position.set(p.x, y + 0.85, p.z);
    marker.castShadow = true;
    marker.userData = {
      gisFeature: feature,
      gisLayerId: layer.id,
      unverified: false,
    };
    group.add(marker);
  }

  _addLineMesh(group, coords, layer, feature, mat, yLift, drape) {
    const THREE = this.THREE;
    if (!Array.isArray(coords) || coords.length < 2) return;
    const pts = [];
    for (const c of coords) {
      const p = wgs84ToLocal(c[0], c[1], c[2] ?? null);
      const y = this._sampleY(c[0], c[1], c[2] ?? null, yLift + 0.15, drape);
      pts.push(new THREE.Vector3(p.x, y, p.z));
    }
    const geo = new THREE.BufferGeometry().setFromPoints(pts);
    const line = new THREE.Line(geo, mat);
    line.userData = { gisFeature: feature, gisLayerId: layer.id };
    group.add(line);
  }

  _addPolygonMesh(group, rings, layer, feature, props, verifiedMat, placeholderMat, lineMat, yLift, drape, extScale) {
    const THREE = this.THREE;
    const outer = rings?.[0];
    if (!Array.isArray(outer) || outer.length < 3) return;

    const isBuildingLayer =
      layer.category === 'Buildings' ||
      Boolean(props.building || props['building:levels'] || props.floors || props.height);

    if (!isBuildingLayer) {
      // Draped boundary / park / water outline
      this._addLineMesh(group, outer, layer, feature, lineMat, yLift, drape);
      return;
    }

    // Architectural footprint extrusion
    const localPts = outer.map((c) => wgs84ToLocal(c[0], c[1], c[2] ?? null));
    let cx = 0, cz = 0;
    for (const pt of localPts) { cx += pt.x; cz += pt.z; }
    cx /= localPts.length;
    cz /= localPts.length;

    const shape = new THREE.Shape();
    localPts.forEach((pt, idx) => {
      const sx = pt.x - cx;
      const sy = -(pt.z - cz);
      if (idx === 0) shape.moveTo(sx, sy);
      else shape.lineTo(sx, sy);
    });

    const rawHeight = Number(props.height ?? props['building:height']);
    const rawFloors = Number(props.floors ?? props['building:levels']);
    const hasVerifiedHeight = (Number.isFinite(rawHeight) && rawHeight > 0) || (Number.isFinite(rawFloors) && rawFloors > 0);
    const meters = Number.isFinite(rawHeight) && rawHeight > 0
      ? rawHeight
      : (Number.isFinite(rawFloors) && rawFloors > 0 ? rawFloors * 3.2 : 7.5);
    const depthUnits = Math.max(0.4, (meters / DARJEELING_ORIGIN.metersPerUnit) * extScale * 2.4);

    const extrudeGeo = new THREE.ExtrudeGeometry(shape, { depth: depthUnits, bevelEnabled: false });
    extrudeGeo.rotateX(-Math.PI / 2);

    const baseY = this.getCombinedTerrainHeight(cx, cz) + yLift;
    const mesh = new THREE.Mesh(extrudeGeo, hasVerifiedHeight ? verifiedMat : placeholderMat);
    mesh.position.set(cx, baseY, cz);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.userData = {
      gisFeature: feature,
      gisLayerId: layer.id,
      isBuilding: true,
      unverified: !hasVerifiedHeight,
      estimatedHeightM: meters,
    };

    if (!hasVerifiedHeight) {
      const edges = new THREE.EdgesGeometry(extrudeGeo);
      const outline = new THREE.LineSegments(
        edges,
        new THREE.LineBasicMaterial({ color: 0xf59e0b, transparent: true, opacity: 0.75 })
      );
      outline.material.userData = { preserveColor: true };
      mesh.add(outline);
    }
    group.add(mesh);
  }
}
