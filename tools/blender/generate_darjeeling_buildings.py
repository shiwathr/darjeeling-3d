"""Blender 4.x & Standalone GLB Generator for DARJEELING 3D Architectural Assets.

Produces Colonial-era & Traditional Himalayan Darjeeling building modules with PBR materials
and multiple LOD levels:
  - colonial_chimney.glb / colonial_chimney_lod1.glb
  - wooden_balcony.glb / wooden_balcony_lod1.glb
  - shop_awning.glb / shop_awning_lod1.glb
  - roof_water_tank.glb

Run in Blender:
    blender --background --python tools/blender/generate_darjeeling_buildings.py
Run standalone (without Blender installed):
    .venv/bin/python tools/blender/generate_darjeeling_buildings.py --standalone
"""
import argparse
import json
import math
import struct
from pathlib import Path


def _pack_glb(meshes_spec: list[dict], materials_spec: list[dict], out_path: Path) -> None:
    """Writes a valid binary glTF 2.0 (.glb) file with PBR materials and normals."""
    bin_chunks = bytearray()
    buffer_views = []
    accessors = []
    glb_meshes = []
    nodes = []

    def pad4(buf: bytearray) -> None:
        while len(buf) % 4 != 0:
            buf.append(0)

    def add_accessor(data_bytes: bytes, comp_type: int, acc_type: str, count: int,
                     target: int, min_v=None, max_v=None) -> int:
        pad4(bin_chunks)
        offset = len(bin_chunks)
        bin_chunks.extend(data_bytes)
        bv_idx = len(buffer_views)
        buffer_views.append({
            "buffer": 0,
            "byteOffset": offset,
            "byteLength": len(data_bytes),
            "target": target,
        })
        acc = {
            "bufferView": bv_idx,
            "componentType": comp_type,
            "count": count,
            "type": acc_type,
        }
        if min_v is not None and max_v is not None:
            acc["min"] = min_v
            acc["max"] = max_v
        acc_idx = len(accessors)
        accessors.append(acc)
        return acc_idx

    for m_idx, m in enumerate(meshes_spec):
        primitives = []
        for prim in m["primitives"]:
            verts = prim["positions"]
            norms = prim["normals"]
            inds = prim["indices"]

            pos_bytes = b"".join(struct.pack("<3f", *v) for v in verts)
            nrm_bytes = b"".join(struct.pack("<3f", *n) for n in norms)
            ind_bytes = b"".join(struct.pack("<H", idx) for idx in inds)

            xs = [v[0] for v in verts]
            ys = [v[1] for v in verts]
            zs = [v[2] for v in verts]

            pos_acc = add_accessor(
                pos_bytes, 5126, "VEC3", len(verts), 34962,
                [min(xs), min(ys), min(zs)], [max(xs), max(ys), max(zs)]
            )
            nrm_acc = add_accessor(nrm_bytes, 5126, "VEC3", len(norms), 34962)
            ind_acc = add_accessor(ind_bytes, 5123, "SCALAR", len(inds), 34963)

            primitives.append({
                "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc},
                "indices": ind_acc,
                "material": prim["material"],
            })

        glb_meshes.append({"name": m["name"], "primitives": primitives})
        nodes.append({"name": m["name"], "mesh": m_idx})

    glb_materials = []
    for mat in materials_spec:
        glb_materials.append({
            "name": mat["name"],
            "pbrMetallicRoughness": {
                "baseColorFactor": [*mat["color"], 1.0],
                "metallicFactor": mat.get("metallic", 0.0),
                "roughnessFactor": mat.get("roughness", 0.8),
            },
        })

    gltf = {
        "asset": {"version": "2.0", "generator": "DARJEELING-3D Architectural Asset Pipeline"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": glb_meshes,
        "materials": glb_materials,
        "buffers": [{"byteLength": len(bin_chunks)}],
        "bufferViews": buffer_views,
        "accessors": accessors,
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    pad4(bin_chunks)
    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_chunks)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("wb") as f:
        f.write(struct.pack("<3I", 0x46546C67, 2, total_len))
        f.write(struct.pack("<2I", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<2I", len(bin_chunks), 0x004E4942))
        f.write(bin_chunks)


def _add_box(prim: dict, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float) -> None:
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    faces = [
        ((0, 0, 1), [(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)]),
        ((0, 0, -1), [(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)]),
        ((1, 0, 0), [(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)]),
        ((-1, 0, 0), [(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)]),
        ((0, 1, 0), [(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)]),
        ((0, -1, 0), [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)]),
    ]
    pos = prim["positions"]
    nrm = prim["normals"]
    ind = prim["indices"]
    for n, quad in faces:
        base = len(pos)
        for vx, vy, vz in quad:
            pos.append((cx + vx, cy + vy, cz + vz))
            nrm.append(n)
        ind.extend([base, base + 1, base + 2, base, base + 2, base + 3])


def _new_prim(mat_idx: int) -> dict:
    return {"material": mat_idx, "positions": [], "normals": [], "indices": []}


def generate_standalone(out_dir: Path) -> None:
    # 1. Colonial Brick & Stone Chimney (LOD0 + LOD1)
    chim_mats = [
        {"name": "ColonialBrick", "color": [0.56, 0.25, 0.19], "roughness": 0.88},
        {"name": "StoneCap", "color": [0.52, 0.50, 0.46], "roughness": 0.90},
        {"name": "TerracottaPot", "color": [0.68, 0.34, 0.22], "roughness": 0.78},
    ]
    p_brick, p_cap, p_pot = _new_prim(0), _new_prim(1), _new_prim(2)
    _add_box(p_brick, 0.0, 0.9, 0.0, 0.72, 1.8, 0.58)
    _add_box(p_cap, 0.0, 1.88, 0.0, 0.88, 0.18, 0.74)
    _add_box(p_pot, -0.18, 2.16, 0.0, 0.18, 0.42, 0.18)
    _add_box(p_pot, 0.18, 2.16, 0.0, 0.18, 0.42, 0.18)
    _pack_glb([{"name": "ColonialChimney", "primitives": [p_brick, p_cap, p_pot]}], chim_mats, out_dir / "colonial_chimney.glb")

    p_lod1 = _new_prim(0)
    _add_box(p_lod1, 0.0, 1.0, 0.0, 0.76, 2.0, 0.62)
    _pack_glb([{"name": "ColonialChimney_LOD1", "primitives": [p_lod1]}], chim_mats[:1], out_dir / "colonial_chimney_lod1.glb")

    # 2. Traditional Himalayan Wooden Balcony (LOD0 + LOD1)
    bal_mats = [
        {"name": "AgedTimber", "color": [0.30, 0.19, 0.11], "roughness": 0.86},
        {"name": "CorrugatedTin", "color": [0.18, 0.42, 0.27], "roughness": 0.58, "metallic": 0.22},
    ]
    p_wood, p_tin = _new_prim(0), _new_prim(1)
    _add_box(p_wood, 0.0, 0.06, 0.55, 3.2, 0.12, 1.1)       # Deck
    _add_box(p_wood, 0.0, 0.92, 1.06, 3.2, 0.08, 0.08)      # Front top rail
    _add_box(p_wood, -1.56, 0.92, 0.55, 0.08, 0.08, 1.05)   # Left rail
    _add_box(p_wood, 1.56, 0.92, 0.55, 0.08, 0.08, 1.05)    # Right rail
    for bx in [-1.52, -1.0, -0.5, 0.0, 0.5, 1.0, 1.52]:
        _add_box(p_wood, bx, 0.50, 1.06, 0.07, 0.82, 0.07)  # Balusters
    for kx in [-1.3, 0.0, 1.3]:
        _add_box(p_wood, kx, -0.18, 0.42, 0.12, 0.38, 0.78) # Brackets
    _add_box(p_tin, 0.0, 2.28, 0.58, 3.35, 0.08, 1.25)      # Rain canopy
    _pack_glb([{"name": "WoodenBalcony", "primitives": [p_wood, p_tin]}], bal_mats, out_dir / "wooden_balcony.glb")

    p_b1 = _new_prim(0)
    _add_box(p_b1, 0.0, 0.45, 0.55, 3.2, 0.95, 1.1)
    _pack_glb([{"name": "WoodenBalcony_LOD1", "primitives": [p_b1]}], bal_mats[:1], out_dir / "wooden_balcony_lod1.glb")

    # 3. Bazaar Shopfront Awning & Signboard (LOD0 + LOD1)
    shop_mats = [
        {"name": "AwningGreen", "color": [0.15, 0.38, 0.24], "roughness": 0.65, "metallic": 0.15},
        {"name": "SignBoard", "color": [0.88, 0.76, 0.34], "roughness": 0.55},
        {"name": "DarkTimberFrame", "color": [0.22, 0.14, 0.09], "roughness": 0.84},
    ]
    p_awn, p_sgn, p_frm = _new_prim(0), _new_prim(1), _new_prim(2)
    _add_box(p_awn, 0.0, 2.55, 0.62, 3.4, 0.14, 1.25)
    _add_box(p_frm, 0.0, 2.98, 0.12, 3.1, 0.52, 0.10)
    _add_box(p_sgn, 0.0, 2.98, 0.16, 2.95, 0.40, 0.06)
    _pack_glb([{"name": "ShopAwning", "primitives": [p_awn, p_sgn, p_frm]}], shop_mats, out_dir / "shop_awning.glb")

    p_s1 = _new_prim(0)
    _add_box(p_s1, 0.0, 2.65, 0.60, 3.4, 0.30, 1.20)
    _pack_glb([{"name": "ShopAwning_LOD1", "primitives": [p_s1]}], shop_mats[:1], out_dir / "shop_awning_lod1.glb")

    # 4. Rooftop Water Tank
    tank_mats = [
        {"name": "TankBlack", "color": [0.11, 0.13, 0.15], "roughness": 0.48, "metallic": 0.12},
        {"name": "SteelFrame", "color": [0.38, 0.40, 0.42], "roughness": 0.52, "metallic": 0.75},
    ]
    p_t, p_st = _new_prim(0), _new_prim(1)
    _add_box(p_st, 0.0, 0.25, 0.0, 1.1, 0.5, 1.1)
    _add_box(p_t, 0.0, 1.10, 0.0, 0.96, 1.2, 0.96)
    _pack_glb([{"name": "RoofWaterTank", "primitives": [p_t, p_st]}], tank_mats, out_dir / "roof_water_tank.glb")
    print(f"Generated 7 architectural PBR .glb files in {out_dir}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--standalone", action="store_true")
    ap.add_argument("--out-dir", default="game/assets/models/buildings")
    args, _ = ap.parse_known_args()
    generate_standalone(Path(args.out_dir))
