// Procedural Architectural Building Generator & PBR Material Library for DARJEELING 3D
// Supports floors, roof styles, windows/doors, balconies, signage, and procedural PBR textures.

export function createArchitecturalBuilding(THREE, obj) {
  const group = new THREE.Group();
  const dims = obj.dimensions || { width: 12, depth: 10, floorHeight: 3.2 };
  const arch = obj.arch || {};
  const w = Math.max(2, Number(dims.width || 12));
  const d = Math.max(2, Number(dims.depth || 10));
  const fh = Math.max(2.2, Number(dims.floorHeight || 3.2));
  const floors = Math.max(1, Math.min(12, Math.round(Number(arch.floors || 2))));
  const totalH = floors * fh;

  const wallCol = new THREE.Color(arch.wallColor || '#e2d9c8');
  const roofCol = new THREE.Color(arch.roofColor || '#8b3a2b');
  const trimCol = new THREE.Color(arch.trimColor || '#4a3525');

  const tex = makeWallTexture(THREE, arch.wallMaterial || 'stone_masonry', wallCol);
  const wallMat = new THREE.MeshStandardMaterial({
    map: tex,
    roughness: arch.wallMaterial === 'concrete' ? 0.85 : 0.78,
    metalness: 0.04,
  });

  // Main structural volume
  const body = new THREE.Mesh(new THREE.BoxGeometry(w, totalH, d), wallMat);
  body.position.y = totalH * 0.5;
  body.castShadow = true;
  body.receiveShadow = true;
  group.add(body);

  // Stone plinth foundation
  const plinth = new THREE.Mesh(
    new THREE.BoxGeometry(w + 0.35, 0.55, d + 0.35),
    new THREE.MeshStandardMaterial({ color: 0x475569, roughness: 0.92 })
  );
  plinth.position.y = 0.275;
  plinth.receiveShadow = true;
  group.add(plinth);

  // Windows & Doors per floor
  const winMat = new THREE.MeshStandardMaterial({
    color: arch.windowStyle === 'modern_glass' ? 0x38bdf8 : 0x1e293b,
    roughness: 0.18,
    metalness: 0.55,
    emissive: 0x1e293b,
    emissiveIntensity: 0.22,
  });
  const frameMat = new THREE.MeshStandardMaterial({ color: trimCol, roughness: 0.7 });

  const colsFront = Math.max(2, Math.floor(w / 3.2));
  for (let fl = 0; fl < floors; fl++) {
    const wy = fl * fh + fh * 0.55;
    for (let c = 0; c < colsFront; c++) {
      const wx = -w * 0.5 + ((c + 0.5) / colsFront) * w;
      const isDoor = fl === 0 && c === Math.floor(colsFront / 2);
      const winH = isDoor ? fh * 0.75 : fh * 0.44;
      const winW = isDoor ? 1.45 : 1.15;
      const winY = isDoor ? winH * 0.5 + 0.2 : wy;

      for (const side of [1, -1]) {
        if (isDoor && side === -1) continue;
        const pane = new THREE.Mesh(new THREE.BoxGeometry(winW, winH, 0.12), isDoor ? frameMat : winMat);
        pane.position.set(wx, winY, side * (d * 0.5 + 0.04));
        group.add(pane);

        const sill = new THREE.Mesh(new THREE.BoxGeometry(winW + 0.2, 0.12, 0.22), frameMat);
        sill.position.set(wx, winY - winH * 0.5, side * (d * 0.5 + 0.08));
        group.add(sill);
      }
    }

    // Optional Darjeeling wooden/iron balcony
    if (arch.balcony && fl > 0) {
      const bal = new THREE.Mesh(new THREE.BoxGeometry(w * 0.85, 0.16, 1.2), frameMat);
      bal.position.set(0, fl * fh + 0.1, d * 0.5 + 0.6);
      bal.castShadow = true;
      group.add(bal);

      const rail = new THREE.Mesh(
        new THREE.BoxGeometry(w * 0.85, 0.85, 0.08),
        new THREE.MeshStandardMaterial({ color: trimCol, roughness: 0.6 })
      );
      rail.position.set(0, fl * fh + 0.55, d * 0.5 + 1.15);
      group.add(rail);
    }
  }

  // Roof geometry
  const roofMat = new THREE.MeshStandardMaterial({ color: roofCol, roughness: 0.52, metalness: 0.28 });
  const roofStyle = arch.roofStyle || 'pitched_corrugated';
  if (roofStyle === 'flat_terrace') {
    const parapet = new THREE.Mesh(new THREE.BoxGeometry(w + 0.3, 0.45, d + 0.3), roofMat);
    parapet.position.y = totalH + 0.22;
    group.add(parapet);
  } else if (roofStyle === 'hip' || roofStyle === 'pagoda') {
    const roofH = roofStyle === 'pagoda' ? 3.2 : 2.1;
    const cone = new THREE.Mesh(new THREE.ConeGeometry(Math.max(w, d) * 0.78, roofH, 4), roofMat);
    cone.rotation.y = Math.PI / 4;
    cone.scale.set(w / Math.max(w, d), 1, d / Math.max(w, d));
    cone.position.y = totalH + roofH * 0.5;
    cone.castShadow = true;
    group.add(cone);
  } else {
    // Pitched / Gable / Colonial Dormer
    const roofH = 2.2;
    const shape = new THREE.Shape();
    shape.moveTo(-d * 0.55, 0);
    shape.lineTo(0, roofH);
    shape.lineTo(d * 0.55, 0);
    shape.closePath();
    const extrude = new THREE.ExtrudeGeometry(shape, { depth: w + 0.6, bevelEnabled: false });
    extrude.rotateY(Math.PI / 2);
    extrude.translate(-(w + 0.6) * 0.5, totalH, 0);
    const roofMesh = new THREE.Mesh(extrude, roofMat);
    roofMesh.castShadow = true;
    group.add(roofMesh);

    if (roofStyle === 'colonial_dormer') {
      const dormer = new THREE.Mesh(new THREE.BoxGeometry(2.4, 1.4, 1.8), wallMat);
      dormer.position.set(0, totalH + 0.85, d * 0.28);
      group.add(dormer);
    }
  }

  // Shopfront / Landmark Signage
  if (arch.signage && String(arch.signage).trim()) {
    const signCanvas = document.createElement('canvas');
    signCanvas.width = 512;
    signCanvas.height = 96;
    const ctx = signCanvas.getContext('2d');
    ctx.fillStyle = '#0f172a';
    ctx.fillRect(0, 0, 512, 96);
    ctx.strokeStyle = '#e8c468';
    ctx.lineWidth = 4;
    ctx.strokeRect(4, 4, 504, 88);
    ctx.fillStyle = '#f8fafc';
    ctx.font = 'bold 30px Inter, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(String(arch.signage).slice(0, 28), 256, 48);

    const signTex = new THREE.CanvasTexture(signCanvas);
    const signMesh = new THREE.Mesh(
      new THREE.PlaneGeometry(Math.min(w * 0.8, 7.5), 1.1),
      new THREE.MeshBasicMaterial({ map: signTex })
    );
    signMesh.position.set(0, fh + 0.15, d * 0.5 + 0.16);
    group.add(signMesh);
  }

  return group;
}

function makeWallTexture(THREE, materialKind, baseColor) {
  const c = document.createElement('canvas');
  c.width = 128;
  c.height = 128;
  const ctx = c.getContext('2d');
  ctx.fillStyle = `#${baseColor.getHexString()}`;
  ctx.fillRect(0, 0, 128, 128);

  ctx.strokeStyle = 'rgba(0,0,0,0.16)';
  ctx.lineWidth = 2;
  if (materialKind === 'stone_masonry' || materialKind === 'red_brick') {
    const rowH = materialKind === 'red_brick' ? 16 : 24;
    for (let y = 0; y < 128; y += rowH) {
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(128, y); ctx.stroke();
      const off = (y / rowH) % 2 === 0 ? 0 : 16;
      for (let x = off; x < 128; x += 32) {
        ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x, y + rowH); ctx.stroke();
      }
    }
  } else if (materialKind === 'timber_plank') {
    for (let y = 0; y < 128; y += 16) {
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(128, y); ctx.stroke();
    }
  }
  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(2, 2);
  return tex;
}
