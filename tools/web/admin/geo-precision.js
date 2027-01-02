// Precision Geographical Positioning System for DARJEELING 3D Super Owner Studio
// 1 Three.js world unit = 1 metre, anchored at Darjeeling Town (EPSG:4326 & EPSG:32645).

export const ORIGIN = {
  lat: 27.037758,
  lon: 88.263172,
  eleM: 2080.66,
  mPerDegLat: 110802.0,
  mPerDegLon: 99130.0,
};

export function wgs84ToWorld(lat, lon, eleM = null, getTerrainY = null) {
  const x = (Number(lon) - ORIGIN.lon) * ORIGIN.mPerDegLon;
  const z = -(Number(lat) - ORIGIN.lat) * ORIGIN.mPerDegLat;
  let y = 0;
  if (eleM !== null && Number.isFinite(Number(eleM))) {
    y = Number(eleM) - ORIGIN.eleM;
  } else if (getTerrainY) {
    y = getTerrainY(x, z);
  }
  return { x, y, z };
}

export function worldToWgs84(x, y, z) {
  const lon = ORIGIN.lon + Number(x) / ORIGIN.mPerDegLon;
  const lat = ORIGIN.lat - Number(z) / ORIGIN.mPerDegLat;
  const eleM = ORIGIN.eleM + Number(y);
  return { lat, lon, eleM };
}

// Forward WGS84 -> EPSG:32645 (UTM Zone 45N, central meridian 87°E)
export function wgs84ToUtm45n(latDeg, lonDeg) {
  const a = 6378137.0;
  const f = 1 / 298.257223563;
  const k0 = 0.9996;
  const e2 = f * (2 - f);
  const ep2 = e2 / (1 - e2);

  const lat = (latDeg * Math.PI) / 180;
  const lon = (lonDeg * Math.PI) / 180;
  const lon0 = (87.0 * Math.PI) / 180;

  const N = a / Math.sqrt(1 - e2 * Math.sin(lat) ** 2);
  const T = Math.tan(lat) ** 2;
  const C = ep2 * Math.cos(lat) ** 2;
  const A = Math.cos(lat) * (lon - lon0);

  const M = a * (
    (1 - e2 / 4 - (3 * e2 ** 2) / 64 - (5 * e2 ** 3) / 256) * lat
    - ((3 * e2) / 8 + (3 * e2 ** 2) / 32 + (45 * e2 ** 3) / 1024) * Math.sin(2 * lat)
    + ((15 * e2 ** 2) / 256 + (45 * e2 ** 3) / 1024) * Math.sin(4 * lat)
    - ((35 * e2 ** 3) / 3072) * Math.sin(6 * lat)
  );

  const easting = 500000 + k0 * N * (
    A + ((1 - T + C) * A ** 3) / 6
    + ((5 - 18 * T + T ** 2 + 72 * C - 58 * ep2) * A ** 5) / 120
  );
  const northing = k0 * (
    M + N * Math.tan(lat) * (
      (A ** 2) / 2
      + ((5 - T + 9 * C + 4 * C ** 2) * A ** 4) / 24
      + ((61 - 58 * T + T ** 2 + 600 * C - 330 * ep2) * A ** 6) / 720
    )
  );
  return { easting, northing, zone: '45N' };
}

// Inverse EPSG:32645 (UTM Zone 45N) -> WGS84
export function utm45nToWgs84(easting, northing) {
  const a = 6378137.0;
  const e = 0.0818191908426215;
  const e1sq = 0.00673949674227643;
  const k0 = 0.9996;
  const x = easting - 500000.0;
  const M = northing / k0;
  const mu = M / (a * (1 - e ** 2 / 4 - (3 * e ** 4) / 64 - (5 * e ** 6) / 256));
  const e1 = (1 - Math.sqrt(1 - e * e)) / (1 + Math.sqrt(1 - e * e));
  const fp = mu
    + ((3 * e1) / 2 - (27 * e1 ** 3) / 32) * Math.sin(2 * mu)
    + ((21 * e1 ** 2) / 16 - (55 * e1 ** 4) / 32) * Math.sin(4 * mu)
    + ((151 * e1 ** 3) / 96) * Math.sin(6 * mu)
    + ((1097 * e1 ** 4) / 512) * Math.sin(8 * mu);

  const sinFp = Math.sin(fp), cosFp = Math.cos(fp), tanFp = Math.tan(fp);
  const C1 = e1sq * cosFp * cosFp;
  const T1 = tanFp * tanFp;
  const R1 = (a * (1 - e * e)) / Math.pow(1 - e * e * sinFp * sinFp, 1.5);
  const N1 = a / Math.sqrt(1 - e * e * sinFp * sinFp);
  const D = x / (N1 * k0);

  const latRad = fp - ((N1 * tanFp) / R1) * (
    (D ** 2) / 2
    - ((5 + 3 * T1 + 10 * C1 - 4 * C1 ** 2 - 9 * e1sq) * D ** 4) / 24
    + ((61 + 90 * T1 + 298 * C1 + 45 * T1 ** 2 - 3 * C1 ** 2 - 252 * e1sq) * D ** 6) / 720
  );
  const lonRad = (87.0 * Math.PI) / 180 + (
    D - ((1 + 2 * T1 + C1) * D ** 3) / 6
    + ((5 - 2 * C1 + 28 * T1 - 3 * C1 ** 2 + 8 * e1sq + 24 * T1 ** 2) * D ** 5) / 120
  ) / cosFp;

  return { lat: (latRad * 180) / Math.PI, lon: (lonRad * 180) / Math.PI };
}

export const ENVIRONMENT_CATEGORIES = [
  'buildings',
  'roads',
  'bridges',
  'rivers',
  'terrain',
  'vegetation',
  'infrastructure',
  'landmarks',
  'residential',
  'commercial',
  'administrative',
];

export const DEFAULT_LAYERS = [
  { id: 'buildings', name: 'Buildings', color: '#e8c468', visible: true, locked: false, opacity: 1.0 },
  { id: 'roads', name: 'Roads', color: '#94a3b8', visible: true, locked: false, opacity: 1.0 },
  { id: 'bridges', name: 'Bridges', color: '#f97316', visible: true, locked: false, opacity: 1.0 },
  { id: 'rivers', name: 'Rivers & Jhoras', color: '#38bdf8', visible: true, locked: false, opacity: 0.9 },
  { id: 'terrain', name: 'Terrain & DEM', color: '#3f6212', visible: true, locked: false, opacity: 1.0 },
  { id: 'vegetation', name: 'Vegetation & Forests', color: '#22c55e', visible: true, locked: false, opacity: 1.0 },
  { id: 'infrastructure', name: 'Public Infrastructure', color: '#14b8a6', visible: true, locked: false, opacity: 1.0 },
  { id: 'landmarks', name: 'Historical Landmarks', color: '#a855f7', visible: true, locked: false, opacity: 1.0 },
  { id: 'residential', name: 'Residential Areas', color: '#fbbf24', visible: true, locked: false, opacity: 1.0 },
  { id: 'commercial', name: 'Commercial Areas', color: '#fb7185', visible: true, locked: false, opacity: 1.0 },
  { id: 'administrative', name: 'Administrative Buildings', color: '#60a5fa', visible: true, locked: false, opacity: 1.0 },
];

export const SEED_DARJEELING_OBJECTS = [
  {
    id: 'obj_capital_hall',
    name: 'Capital Hall',
    category: 'landmarks',
    layer: 'landmarks',
    lat: 27.0422,
    lon: 88.2652,
    elevationM: 2110,
    rotX: 0, rotY: 18, rotZ: 0,
    scaleX: 1, scaleY: 1, scaleZ: 1,
    dimensions: { width: 18, depth: 14, floorHeight: 3.4 },
    arch: {
      floors: 3, roofStyle: 'colonial_dormer', windowStyle: 'colonial_arched',
      wallMaterial: 'stone_masonry', wallColor: '#e2d9c8', roofColor: '#8b3a2b', trimColor: '#4a3525',
      balcony: true, signage: 'CAPITAL HALL · DARJEELING',
    },
    status: 'published',
  },
  {
    id: 'obj_darjeeling_station',
    name: 'Darjeeling Railway Station (DHR)',
    category: 'infrastructure',
    layer: 'infrastructure',
    lat: 27.0394,
    lon: 88.2627,
    elevationM: 2076,
    rotX: 0, rotY: -12, rotZ: 0,
    scaleX: 1, scaleY: 1, scaleZ: 1,
    dimensions: { width: 22, depth: 10, floorHeight: 3.6 },
    arch: {
      floors: 2, roofStyle: 'pitched_corrugated', windowStyle: 'timber_frame',
      wallMaterial: 'plaster_colonial', wallColor: '#f1efe7', roofColor: '#2563eb', trimColor: '#1e3a8a',
      balcony: false, signage: 'DARJEELING · 2076M',
    },
    status: 'published',
  },
  {
    id: 'obj_chowrasta_pavilion',
    name: 'Chowrasta Mall Pavilion',
    category: 'landmarks',
    layer: 'landmarks',
    lat: 27.0439,
    lon: 88.2683,
    elevationM: 2134,
    rotX: 0, rotY: 0, rotZ: 0,
    scaleX: 1, scaleY: 1, scaleZ: 1,
    dimensions: { width: 14, depth: 14, floorHeight: 3.8 },
    arch: {
      floors: 1, roofStyle: 'gable', windowStyle: 'colonial_arched',
      wallMaterial: 'stone_masonry', wallColor: '#e7e2d5', roofColor: '#991b1b', trimColor: '#f59e0b',
      balcony: true, signage: 'CHOWRASTA',
    },
    status: 'published',
  },
  {
    id: 'obj_st_andrews_church',
    name: "St. Andrew's Church",
    category: 'landmarks',
    layer: 'landmarks',
    lat: 27.0452,
    lon: 88.2678,
    elevationM: 2146,
    rotX: 0, rotY: 32, rotZ: 0,
    scaleX: 1, scaleY: 1, scaleZ: 1,
    dimensions: { width: 14, depth: 22, floorHeight: 4.2 },
    arch: {
      floors: 2, roofStyle: 'gable', windowStyle: 'colonial_arched',
      wallMaterial: 'stone_masonry', wallColor: '#9ca3af', roofColor: '#475569', trimColor: '#cbd5e1',
      balcony: false, signage: "ST. ANDREW'S CHURCH",
    },
    status: 'published',
  },
  {
    id: 'obj_gorkha_rangamanch',
    name: 'Darjeeling Municipal Office',
    category: 'administrative',
    layer: 'administrative',
    lat: 27.0405,
    lon: 88.2644,
    elevationM: 2092,
    rotX: 0, rotY: 8, rotZ: 0,
    scaleX: 1, scaleY: 1, scaleZ: 1,
    dimensions: { width: 20, depth: 12, floorHeight: 3.4 },
    arch: {
      floors: 3, roofStyle: 'hip', windowStyle: 'modern_glass',
      wallMaterial: 'concrete', wallColor: '#dbeafe', roofColor: '#334155', trimColor: '#1d4ed8',
      balcony: true, signage: 'MUNICIPALITY',
    },
    status: 'published',
  },
];
