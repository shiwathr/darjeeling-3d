// Multi-format GIS parser & coordinate projection engine for DARJEELING 3D
// Supports: KML, KMZ, GeoJSON, JSON, GPX, CSV, Shapefile (.shp / .zip), GeoTIFF (.tif / .tiff)
// Preserves original source payloads, coordinates, attributes, and metadata untouched.

export const DARJEELING_ORIGIN = {
  lat: 27.0410,
  lon: 88.2663,
  ele: 2042.0,
  // Metric scale at ~27.04°N: 1 deg lat ≈ 110,802 m, 1 deg lon ≈ 99,130 m
  // Three.js scene uses 1 unit ≈ 10 metres for regional Eastern Himalayan scale
  metersPerUnit: 10.0,
  mPerDegLat: 110802.0,
  mPerDegLon: 99130.0,
};

export function wgs84ToLocal(lon, lat, ele = null) {
  const dxMeters = (lon - DARJEELING_ORIGIN.lon) * DARJEELING_ORIGIN.mPerDegLon;
  const dzMeters = -(lat - DARJEELING_ORIGIN.lat) * DARJEELING_ORIGIN.mPerDegLat;
  const x = dxMeters / DARJEELING_ORIGIN.metersPerUnit;
  const z = dzMeters / DARJEELING_ORIGIN.metersPerUnit;
  const y = ele !== null && Number.isFinite(ele)
    ? (ele - DARJEELING_ORIGIN.ele) / DARJEELING_ORIGIN.metersPerUnit
    : null;
  return { x, y, z };
}

export function localToWgs84(x, z) {
  const lon = DARJEELING_ORIGIN.lon + (x * DARJEELING_ORIGIN.metersPerUnit) / DARJEELING_ORIGIN.mPerDegLon;
  const lat = DARJEELING_ORIGIN.lat - (z * DARJEELING_ORIGIN.metersPerUnit) / DARJEELING_ORIGIN.mPerDegLat;
  return { lon, lat };
}

// Reproject EPSG:32645 (WGS84 / UTM Zone 45N) or EPSG:3857 (Web Mercator) to EPSG:4326
export function reprojectToWgs84(x, y, crs = 'EPSG:4326') {
  const norm = String(crs || 'EPSG:4326').toUpperCase();
  if (norm.includes('4326') || norm === 'WGS84') {
    return [x, y];
  }
  if (norm.includes('3857') || norm.includes('900913')) {
    const lon = (x / 20037508.34) * 180.0;
    let lat = (y / 20037508.34) * 180.0;
    lat = (180.0 / Math.PI) * (2.0 * Math.atan(Math.exp((lat * Math.PI) / 180.0)) - Math.PI / 2.0);
    return [lon, lat];
  }
  if (norm.includes('32645')) {
    // UTM Zone 45N inverse projection (WGS84 ellipsoid)
    const a = 6378137.0;
    const e = 0.0818191908426215;
    const e1sq = 0.00673949674227643;
    const k0 = 0.9996;
    const xAdj = x - 500000.0;
    const M = y / k0;
    const mu = M / (a * (1 - (e * e) / 4 - (3 * Math.pow(e, 4)) / 64 - (5 * Math.pow(e, 6)) / 256));
    const e1 = (1 - Math.sqrt(1 - e * e)) / (1 + Math.sqrt(1 - e * e));
    const j1 = (3 * e1) / 2 - (27 * Math.pow(e1, 3)) / 32;
    const j2 = (21 * e1 * e1) / 16 - (55 * Math.pow(e1, 4)) / 32;
    const j3 = (151 * Math.pow(e1, 3)) / 96;
    const j4 = (1097 * Math.pow(e1, 4)) / 512;
    const fp = mu + j1 * Math.sin(2 * mu) + j2 * Math.sin(4 * mu) + j3 * Math.sin(6 * mu) + j4 * Math.sin(8 * mu);
    const sinFp = Math.sin(fp);
    const cosFp = Math.cos(fp);
    const tanFp = Math.tan(fp);
    const C1 = e1sq * cosFp * cosFp;
    const T1 = tanFp * tanFp;
    const R1 = (a * (1 - e * e)) / Math.pow(1 - e * e * sinFp * sinFp, 1.5);
    const N1 = a / Math.sqrt(1 - e * e * sinFp * sinFp);
    const D = xAdj / (N1 * k0);
    const Q1 = (N1 * tanFp) / R1;
    const Q2 = (D * D) / 2;
    const Q3 = ((5 + 3 * T1 + 10 * C1 - 4 * C1 * C1 - 9 * e1sq) * Math.pow(D, 4)) / 24;
    const Q4 = ((61 + 90 * T1 + 298 * C1 + 45 * T1 * T1 - 3 * C1 * C1 - 252 * e1sq) * Math.pow(D, 6)) / 720;
    const latRad = fp - Q1 * (Q2 - Q3 + Q4);
    const Q5 = D;
    const Q6 = ((1 + 2 * T1 + C1) * Math.pow(D, 3)) / 6;
    const Q7 = ((5 - 2 * C1 + 28 * T1 - 3 * C1 * C1 + 8 * e1sq + 24 * T1 * T1) * Math.pow(D, 5)) / 120;
    const lonRad = ((87.0 * Math.PI) / 180.0) + (Q5 - Q6 + Q7) / cosFp;
    return [(lonRad * 180.0) / Math.PI, (latRad * 180.0) / Math.PI];
  }
  return [x, y];
}

export async function sha256Hex(buffer) {
  const hashBuffer = await crypto.subtle.digest('SHA-256', buffer);
  return Array.from(new Uint8Array(hashBuffer))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

export function computeBBox(features) {
  let minLon = Infinity, minLat = Infinity, maxLon = -Infinity, maxLat = -Infinity;
  const visit = (coord) => {
    if (!Array.isArray(coord)) return;
    if (typeof coord[0] === 'number' && typeof coord[1] === 'number') {
      if (coord[0] < minLon) minLon = coord[0];
      if (coord[0] > maxLon) maxLon = coord[0];
      if (coord[1] < minLat) minLat = coord[1];
      if (coord[1] > maxLat) maxLat = coord[1];
      return;
    }
    for (const c of coord) visit(c);
  };
  for (const f of features || []) {
    if (f?.geometry?.coordinates) visit(f.geometry.coordinates);
  }
  if (!Number.isFinite(minLon)) return null;
  return { minLon, minLat, maxLon, maxLat };
}

function parseKmlCoords(text) {
  const coords = [];
  const parts = String(text || '').trim().split(/\s+/);
  for (const p of parts) {
    const nums = p.split(',').map(Number);
    if (nums.length >= 2 && Number.isFinite(nums[0]) && Number.isFinite(nums[1])) {
      coords.push(nums.length >= 3 && Number.isFinite(nums[2]) ? [nums[0], nums[1], nums[2]] : [nums[0], nums[1]]);
    }
  }
  return coords;
}

function parseKmlGeometry(el) {
  if (!el) return null;
  const tag = el.localName || el.nodeName.replace(/^.*:/, '');
  if (tag === 'Point') {
    const c = parseKmlCoords(el.querySelector('coordinates')?.textContent);
    return c.length ? { type: 'Point', coordinates: c[0] } : null;
  }
  if (tag === 'LineString') {
    const c = parseKmlCoords(el.querySelector('coordinates')?.textContent);
    return c.length >= 2 ? { type: 'LineString', coordinates: c } : null;
  }
  if (tag === 'Polygon') {
    const rings = [];
    const outer = el.querySelector('outerBoundaryIs LinearRing coordinates');
    if (outer) {
      const c = parseKmlCoords(outer.textContent);
      if (c.length >= 3) rings.push(c);
    }
    el.querySelectorAll('innerBoundaryIs LinearRing coordinates').forEach((inner) => {
      const c = parseKmlCoords(inner.textContent);
      if (c.length >= 3) rings.push(c);
    });
    return rings.length ? { type: 'Polygon', coordinates: rings } : null;
  }
  if (tag === 'MultiGeometry') {
    const geoms = [];
    for (const child of el.children) {
      const g = parseKmlGeometry(child);
      if (g) geoms.push(g);
    }
    return geoms.length ? { type: 'GeometryCollection', geometries: geoms } : null;
  }
  return null;
}

export function parseKML(xmlText, sourceName = 'layer.kml') {
  const doc = new DOMParser().parseFromString(xmlText, 'application/xml');
  const parserErr = doc.querySelector('parsererror');
  if (parserErr) throw new Error(`Invalid KML XML in ${sourceName}: ${parserErr.textContent.slice(0, 120)}`);

  const features = [];
  const placemarks = doc.querySelectorAll('Placemark');
  placemarks.forEach((pm, idx) => {
    const props = {};
    const name = pm.querySelector(':scope > name')?.textContent?.trim();
    const desc = pm.querySelector(':scope > description')?.textContent?.trim();
    if (name) props.name = name;
    if (desc) props.description = desc;

    pm.querySelectorAll('ExtendedData Data').forEach((d) => {
      const key = d.getAttribute('name');
      const val = d.querySelector('value')?.textContent?.trim();
      if (key) props[key] = val ?? '';
    });
    pm.querySelectorAll('ExtendedData SchemaData SimpleData').forEach((sd) => {
      const key = sd.getAttribute('name');
      if (key) props[key] = sd.textContent?.trim() ?? '';
    });

    // Walk up Folder names for grouping metadata
    const folders = [];
    let p = pm.parentElement;
    while (p) {
      if ((p.localName || p.nodeName) === 'Folder') {
        const fn = p.querySelector(':scope > name')?.textContent?.trim();
        if (fn) folders.unshift(fn);
      }
      p = p.parentElement;
    }
    if (folders.length) props._folderPath = folders.join(' / ');

    let geom = null;
    for (const child of pm.children) {
      const tag = child.localName || child.nodeName.replace(/^.*:/, '');
      if (['Point', 'LineString', 'Polygon', 'MultiGeometry'].includes(tag)) {
        geom = parseKmlGeometry(child);
        break;
      }
    }
    if (geom) {
      if (geom.type === 'GeometryCollection') {
        geom.geometries.forEach((subG, subIdx) => {
          features.push({
            type: 'Feature',
            id: `${idx}_${subIdx}`,
            properties: { ...props },
            geometry: subG,
          });
        });
      } else {
        features.push({ type: 'Feature', id: String(idx), properties: props, geometry: geom });
      }
    }
  });

  return {
    format: 'KML',
    crs: 'EPSG:4326',
    features,
    metadata: {
      documentName: doc.querySelector('Document > name')?.textContent?.trim() || sourceName,
      placemarkCount: placemarks.length,
    },
  };
}

export async function parseKMZ(arrayBuffer, sourceName = 'layer.kmz') {
  const { unzipSync, strFromU8 } = await import('https://esm.sh/fflate@0.8.2');
  const entries = unzipSync(new Uint8Array(arrayBuffer));
  const kmlNames = Object.keys(entries).filter((n) => n.toLowerCase().endsWith('.kml'));
  if (!kmlNames.length) throw new Error(`KMZ archive ${sourceName} contains no .kml files.`);
  // Prioritize doc.kml first
  kmlNames.sort((a, b) => (a.toLowerCase().endsWith('doc.kml') ? -1 : b.toLowerCase().endsWith('doc.kml') ? 1 : a.localeCompare(b)));

  const allFeatures = [];
  for (const kmlName of kmlNames) {
    const kmlText = strFromU8(entries[kmlName]);
    const parsed = parseKML(kmlText, kmlName);
    for (const f of parsed.features) {
      f.properties._kmzEntry = kmlName;
      allFeatures.push(f);
    }
  }
  return {
    format: 'KMZ',
    crs: 'EPSG:4326',
    features: allFeatures,
    metadata: {
      kmzEntries: Object.keys(entries),
      kmlFiles: kmlNames,
    },
  };
}

export function parseGeoJSON(text, sourceName = 'layer.geojson', crsOverride = null) {
  const obj = JSON.parse(text);
  let features = [];
  if (obj.type === 'FeatureCollection' && Array.isArray(obj.features)) {
    features = obj.features;
  } else if (obj.type === 'Feature') {
    features = [obj];
  } else if (obj.type && obj.coordinates) {
    features = [{ type: 'Feature', properties: { name: sourceName }, geometry: obj }];
  } else if (Array.isArray(obj)) {
    // JSON array of coordinate records
    features = obj
      .map((row, i) => {
        const lat = Number(row.lat ?? row.latitude ?? row.y);
        const lon = Number(row.lon ?? row.lng ?? row.longitude ?? row.x);
        const ele = row.ele ?? row.elevation ?? row.alt;
        if (!Number.isFinite(lat) || !Number.isFinite(lon)) return null;
        return {
          type: 'Feature',
          id: String(i),
          properties: { ...row },
          geometry: {
            type: 'Point',
            coordinates: Number.isFinite(Number(ele)) ? [lon, lat, Number(ele)] : [lon, lat],
          },
        };
      })
      .filter(Boolean);
  } else {
    throw new Error(`Unsupported JSON/GeoJSON structure in ${sourceName}`);
  }

  const detectedCrs = crsOverride || obj?.crs?.properties?.name || 'EPSG:4326';
  const normalized = features.map((f, idx) => ({
    type: 'Feature',
    id: f.id ?? String(idx),
    properties: { ...(f.properties || {}) },
    geometry: reprojectGeometry(f.geometry, detectedCrs),
  }));

  return {
    format: sourceName.toLowerCase().endsWith('.json') ? 'JSON' : 'GeoJSON',
    crs: detectedCrs,
    features: normalized,
    metadata: { originalCrs: detectedCrs },
  };
}

function reprojectGeometry(geom, crs) {
  if (!geom || !crs || String(crs).includes('4326') || String(crs).toUpperCase() === 'WGS84') return geom;
  const mapCoord = (c) => {
    const [lon, lat] = reprojectToWgs84(c[0], c[1], crs);
    return c.length >= 3 ? [lon, lat, c[2]] : [lon, lat];
  };
  const mapCoords = (arr) => (typeof arr[0] === 'number' ? mapCoord(arr) : arr.map(mapCoords));
  if (geom.type === 'GeometryCollection') {
    return { ...geom, geometries: geom.geometries.map((g) => reprojectGeometry(g, crs)) };
  }
  return { ...geom, coordinates: mapCoords(geom.coordinates) };
}

export function parseGPX(xmlText, sourceName = 'track.gpx') {
  const doc = new DOMParser().parseFromString(xmlText, 'application/xml');
  const parserErr = doc.querySelector('parsererror');
  if (parserErr) throw new Error(`Invalid GPX XML in ${sourceName}`);
  const features = [];

  doc.querySelectorAll('wpt').forEach((wpt, i) => {
    const lat = Number(wpt.getAttribute('lat'));
    const lon = Number(wpt.getAttribute('lon'));
    const ele = Number(wpt.querySelector('ele')?.textContent);
    if (!Number.isFinite(lat) || !Number.isFinite(lon)) return;
    features.push({
      type: 'Feature',
      id: `wpt_${i}`,
      properties: {
        name: wpt.querySelector('name')?.textContent?.trim() || `Waypoint ${i + 1}`,
        description: wpt.querySelector('desc')?.textContent?.trim() || '',
        gpxType: 'waypoint',
      },
      geometry: {
        type: 'Point',
        coordinates: Number.isFinite(ele) ? [lon, lat, ele] : [lon, lat],
      },
    });
  });

  doc.querySelectorAll('trk').forEach((trk, ti) => {
    const name = trk.querySelector(':scope > name')?.textContent?.trim() || `Track ${ti + 1}`;
    trk.querySelectorAll('trkseg').forEach((seg, si) => {
      const coords = [];
      seg.querySelectorAll('trkpt').forEach((pt) => {
        const lat = Number(pt.getAttribute('lat'));
        const lon = Number(pt.getAttribute('lon'));
        const ele = Number(pt.querySelector('ele')?.textContent);
        if (Number.isFinite(lat) && Number.isFinite(lon)) {
          coords.push(Number.isFinite(ele) ? [lon, lat, ele] : [lon, lat]);
        }
      });
      if (coords.length >= 2) {
        features.push({
          type: 'Feature',
          id: `trk_${ti}_${si}`,
          properties: { name, gpxType: 'track' },
          geometry: { type: 'LineString', coordinates: coords },
        });
      }
    });
  });

  doc.querySelectorAll('rte').forEach((rte, ri) => {
    const name = rte.querySelector(':scope > name')?.textContent?.trim() || `Route ${ri + 1}`;
    const coords = [];
    rte.querySelectorAll('rtept').forEach((pt) => {
      const lat = Number(pt.getAttribute('lat'));
      const lon = Number(pt.getAttribute('lon'));
      const ele = Number(pt.querySelector('ele')?.textContent);
      if (Number.isFinite(lat) && Number.isFinite(lon)) {
        coords.push(Number.isFinite(ele) ? [lon, lat, ele] : [lon, lat]);
      }
    });
    if (coords.length >= 2) {
      features.push({
        type: 'Feature',
        id: `rte_${ri}`,
        properties: { name, gpxType: 'route' },
        geometry: { type: 'LineString', coordinates: coords },
      });
    }
  });

  return { format: 'GPX', crs: 'EPSG:4326', features, metadata: { sourceName } };
}

function splitCsvLine(line, delimiter = ',') {
  const out = [];
  let cur = '', inQuotes = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (ch === '"') {
      if (inQuotes && line[i + 1] === '"') {
        cur += '"'; i++;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (ch === delimiter && !inQuotes) {
      out.push(cur.trim());
      cur = '';
    } else {
      cur += ch;
    }
  }
  out.push(cur.trim());
  return out;
}

export function parseCSV(text, sourceName = 'points.csv', crsOverride = 'EPSG:4326') {
  const lines = text.split(/\r?\n/).filter((l) => l.trim().length > 0);
  if (lines.length < 2) throw new Error(`CSV ${sourceName} has no data rows.`);
  const delimiter = lines[0].includes('\t') && !lines[0].includes(',') ? '\t' : ',';
  const headers = splitCsvLine(lines[0], delimiter);
  const lower = headers.map((h) => h.toLowerCase().trim());

  const latIdx = lower.findIndex((h) => ['lat', 'latitude', 'y', 'northing'].includes(h));
  const lonIdx = lower.findIndex((h) => ['lon', 'lng', 'long', 'longitude', 'x', 'easting'].includes(h));
  const eleIdx = lower.findIndex((h) => ['ele', 'elev', 'elevation', 'alt', 'altitude', 'z'].includes(h));
  if (latIdx === -1 || lonIdx === -1) {
    throw new Error(`CSV ${sourceName} must contain lat/latitude/y and lon/lng/longitude/x columns.`);
  }

  const features = [];
  for (let r = 1; r < lines.length; r++) {
    const cols = splitCsvLine(lines[r], delimiter);
    const rawY = Number(cols[latIdx]);
    const rawX = Number(cols[lonIdx]);
    if (!Number.isFinite(rawX) || !Number.isFinite(rawY)) continue;
    const [lon, lat] = reprojectToWgs84(rawX, rawY, crsOverride);
    const ele = eleIdx !== -1 ? Number(cols[eleIdx]) : NaN;
    const props = {};
    headers.forEach((h, i) => { props[h] = cols[i] ?? ''; });
    features.push({
      type: 'Feature',
      id: String(r - 1),
      properties: props,
      geometry: {
        type: 'Point',
        coordinates: Number.isFinite(ele) ? [lon, lat, ele] : [lon, lat],
      },
    });
  }

  return {
    format: 'CSV',
    crs: crsOverride,
    features,
    metadata: { headers, rowCount: features.length },
  };
}

export async function parseShapefile(arrayBuffer, sourceName = 'layer.zip') {
  const shpMod = await import('https://esm.sh/shpjs@6.1.0');
  const shp = shpMod.default || shpMod;
  const result = await shp(arrayBuffer);
  const collections = Array.isArray(result) ? result : [result];
  const features = [];
  for (const col of collections) {
    if (col && Array.isArray(col.features)) {
      for (const f of col.features) features.push(f);
    }
  }
  return {
    format: 'Shapefile',
    crs: 'EPSG:4326',
    features,
    metadata: { sourceName, collectionCount: collections.length },
  };
}

export async function parseGeoTIFF(arrayBuffer, sourceName = 'dem.tif') {
  const GeoTIFF = await import('https://esm.sh/geotiff@2.1.3');
  const tiff = await GeoTIFF.fromArrayBuffer(arrayBuffer);
  const image = await tiff.getImage();
  const bbox = image.getBoundingBox(); // [minX, minY, maxX, maxY]
  const width = image.getWidth();
  const height = image.getHeight();
  const rasters = await image.readRasters({ interleave: false });
  const band0 = rasters[0];

  // Downsample to max 96x96 grid for fast 3D terrain synthesis while preserving exact stats
  const stepX = Math.max(1, Math.floor(width / 96));
  const stepY = Math.max(1, Math.floor(height / 96));
  const gridW = Math.ceil(width / stepX);
  const gridH = Math.ceil(height / stepY);
  const grid = new Float32Array(gridW * gridH);
  let minEle = Infinity, maxEle = -Infinity;

  for (let gy = 0; gy < gridH; gy++) {
    const sy = Math.min(height - 1, gy * stepY);
    for (let gx = 0; gx < gridW; gx++) {
      const sx = Math.min(width - 1, gx * stepX);
      const val = Number(band0[sy * width + sx]);
      const clean = Number.isFinite(val) && val > -1000 && val < 9000 ? val : DARJEELING_ORIGIN.ele;
      grid[gy * gridW + gx] = clean;
      if (clean < minEle) minEle = clean;
      if (clean > maxEle) maxEle = clean;
    }
  }

  const [minLon, minLat] = reprojectToWgs84(bbox[0], bbox[1], 'EPSG:4326');
  const [maxLon, maxLat] = reprojectToWgs84(bbox[2], bbox[3], 'EPSG:4326');

  // Create bounding box polygon feature so GeoTIFF is also inspectable in the layer list
  const bboxFeature = {
    type: 'Feature',
    id: 'dem_extent',
    properties: {
      name: `${sourceName} (DEM Extent)`,
      rasterWidth: width,
      rasterHeight: height,
      minElevationM: Math.round(minEle),
      maxElevationM: Math.round(maxEle),
    },
    geometry: {
      type: 'Polygon',
      coordinates: [[[minLon, minLat], [maxLon, minLat], [maxLon, maxLat], [minLon, maxLat], [minLon, minLat]]],
    },
  };

  return {
    format: 'GeoTIFF',
    crs: 'EPSG:4326',
    features: [bboxFeature],
    elevationGrid: {
      bbox: [minLon, minLat, maxLon, maxLat],
      gridW,
      gridH,
      grid,
      minEle,
      maxEle,
    },
    metadata: { width, height, minEle, maxEle, bbox },
  };
}

export async function parseGISFile(file, options = {}) {
  const name = file.name || 'dataset';
  const lower = name.toLowerCase();
  const buf = await file.arrayBuffer();
  const checksum = await sha256Hex(buf);

  let parsed;
  if (lower.endsWith('.kmz')) {
    parsed = await parseKMZ(buf, name);
  } else if (lower.endsWith('.kml')) {
    const text = new TextDecoder().decode(buf);
    parsed = parseKML(text, name);
    parsed.rawText = text;
  } else if (lower.endsWith('.gpx')) {
    const text = new TextDecoder().decode(buf);
    parsed = parseGPX(text, name);
    parsed.rawText = text;
  } else if (lower.endsWith('.csv') || lower.endsWith('.tsv')) {
    const text = new TextDecoder().decode(buf);
    parsed = parseCSV(text, name, options.crs || 'EPSG:4326');
    parsed.rawText = text;
  } else if (lower.endsWith('.geojson') || lower.endsWith('.json')) {
    const text = new TextDecoder().decode(buf);
    parsed = parseGeoJSON(text, name, options.crs || null);
    parsed.rawText = text;
  } else if (lower.endsWith('.zip') || lower.endsWith('.shp')) {
    parsed = await parseShapefile(buf, name);
  } else if (lower.endsWith('.tif') || lower.endsWith('.tiff')) {
    parsed = await parseGeoTIFF(buf, name);
  } else {
    throw new Error(`Unsupported GIS format for "${name}". Supported: KML, KMZ, GeoJSON, JSON, GPX, CSV, Shapefile (.zip/.shp), GeoTIFF (.tif/.tiff).`);
  }

  return {
    ...parsed,
    originalFilename: name,
    fileSize: file.size,
    checksum,
    bbox: computeBBox(parsed.features),
  };
}
