#!/usr/bin/env python3
"""Procedural GLB generator for Capital Clock Tower (Capital Hall · Darjeeling Municipality).

Matches the Gothic-colonial stone hall, double-arch portico, terracotta awning,
crenellated bay-window wing, Gandhi Road parapet with vintage lamps, and iconic
square Clock Tower with 4 illuminated clock faces, corner pinnacles, and spire.
"""

import json
import math
import os
import struct


class MeshBuilder:
    def __init__(self):
        self.materials = []
        self.mat_index = {}
        self.primitives = {}

    def add_material(self, name, base_color, metallic=0.0, roughness=0.8, emissive=None):
        if name in self.mat_index:
            return self.mat_index[name]
        idx = len(self.materials)
        self.mat_index[name] = idx
        mat = {
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": [float(c) for c in base_color],
                "metallicFactor": float(metallic),
                "roughnessFactor": float(roughness),
            },
            "doubleSided": True,
        }
        if emissive is not None:
            mat["emissiveFactor"] = [float(e) for e in emissive]
        self.materials.append(mat)
        self.primitives[idx] = {"pos": [], "norm": [], "uv": [], "idx": []}
        return idx

    def add_quad(self, mat_idx, p0, p1, p2, p3, uv_scale=0.25):
        prim = self.primitives[mat_idx]
        base = len(prim["pos"]) // 3
        ux, uy, uz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
        vx, vy, vz = p3[0] - p0[0], p3[1] - p0[1], p3[2] - p0[2]
        nx = uy * vz - uz * vy
        ny = uz * vx - ux * vz
        nz = ux * vy - uy * vx
        length = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
        nx, ny, nz = nx / length, ny / length, nz / length
        u_len = math.sqrt(ux * ux + uy * uy + uz * uz) * uv_scale
        v_len = math.sqrt(vx * vx + vy * vy + vz * vz) * uv_scale
        for p, uv in zip((p0, p1, p2, p3), ((0.0, 0.0), (u_len, 0.0), (u_len, v_len), (0.0, v_len))):
            prim["pos"].extend(p)
            prim["norm"].extend((nx, ny, nz))
            prim["uv"].extend(uv)
        prim["idx"].extend([base, base + 1, base + 2, base, base + 2, base + 3])

    def add_tri(self, mat_idx, p0, p1, p2, uv_scale=0.25):
        prim = self.primitives[mat_idx]
        base = len(prim["pos"]) // 3
        ux, uy, uz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
        vx, vy, vz = p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]
        nx = uy * vz - uz * vy
        ny = uz * vx - ux * vz
        nz = ux * vy - uy * vx
        length = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
        nx, ny, nz = nx / length, ny / length, nz / length
        for i, p in enumerate((p0, p1, p2)):
            prim["pos"].extend(p)
            prim["norm"].extend((nx, ny, nz))
            prim["uv"].extend((0.0 if i == 0 else uv_scale, 0.0 if i < 2 else uv_scale))
        prim["idx"].extend([base, base + 1, base + 2])

    def add_box(self, mat_idx, cx, cy, cz, sx, sy, sz, rot_y=0.0):
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        c, s = math.cos(rot_y), math.sin(rot_y)

        def xf(x, y, z):
            return (cx + x * c + z * s, cy + y, cz - x * s + z * c)

        p000 = xf(-hx, -hy, -hz); p100 = xf(hx, -hy, -hz)
        p110 = xf(hx, hy, -hz);  p010 = xf(-hx, hy, -hz)
        p001 = xf(-hx, -hy, hz); p101 = xf(hx, -hy, hz)
        p111 = xf(hx, hy, hz);   p011 = xf(-hx, hy, hz)

        self.add_quad(mat_idx, p001, p101, p111, p011)
        self.add_quad(mat_idx, p100, p000, p010, p110)
        self.add_quad(mat_idx, p101, p100, p110, p111)
        self.add_quad(mat_idx, p000, p001, p011, p010)
        self.add_quad(mat_idx, p011, p111, p110, p010)
        self.add_quad(mat_idx, p000, p100, p101, p001)

    def add_pitched_roof(self, mat_roof, mat_gable, cx, base_y, cz, length, width, height, rot_y=0.0, overhang=0.4):
        hl = length * 0.5 + overhang
        hw = width * 0.5 + overhang
        c, s = math.cos(rot_y), math.sin(rot_y)

        def xf(x, y, z):
            return (cx + x * c + z * s, base_y + y, cz - x * s + z * c)

        fl = xf(-hl, 0.0, hw); fr = xf(hl, 0.0, hw)
        bl = xf(-hl, 0.0, -hw); br = xf(hl, 0.0, -hw)
        rl = xf(-hl, height, 0.0); rr = xf(hl, height, 0.0)
        self.add_quad(mat_roof, fl, fr, rr, rl, uv_scale=0.35)
        self.add_quad(mat_roof, br, bl, rl, rr, uv_scale=0.35)
        self.add_quad(mat_gable, bl, br, fr, fl, uv_scale=0.25)
        self.add_tri(mat_gable, bl, fl, rl)
        self.add_tri(mat_gable, fr, br, rr)

    def add_pyramid(self, mat_idx, cx, base_y, cz, sx, sy, sz):
        hx, hz = sx * 0.5, sz * 0.5
        p0 = (cx - hx, base_y, cz + hz)
        p1 = (cx + hx, base_y, cz + hz)
        p2 = (cx + hx, base_y, cz - hz)
        p3 = (cx - hx, base_y, cz - hz)
        top = (cx, base_y + sy, cz)
        self.add_tri(mat_idx, p0, p1, top)
        self.add_tri(mat_idx, p1, p2, top)
        self.add_tri(mat_idx, p2, p3, top)
        self.add_tri(mat_idx, p3, p0, top)
        self.add_quad(mat_idx, p3, p2, p1, p0)

    def export_glb(self, out_path, node_name="CapitalClockTower"):
        bin_chunks = bytearray()
        buffer_views = []
        accessors = []
        mesh_primitives = []

        def align4(data):
            rem = len(data) % 4
            if rem:
                data.extend(b"\x00" * (4 - rem))

        for mat_idx, prim in self.primitives.items():
            if not prim["idx"]:
                continue
            pos_bytes = struct.pack(f"<{len(prim['pos'])}f", *prim["pos"])
            pos_offset = len(bin_chunks)
            bin_chunks.extend(pos_bytes); align4(bin_chunks)
            bv_pos = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": pos_offset, "byteLength": len(pos_bytes), "target": 34962})
            xs, ys, zs = prim["pos"][0::3], prim["pos"][1::3], prim["pos"][2::3]
            acc_pos = len(accessors)
            accessors.append({"bufferView": bv_pos, "componentType": 5126, "count": len(xs), "type": "VEC3",
                              "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)]})

            norm_bytes = struct.pack(f"<{len(prim['norm'])}f", *prim["norm"])
            norm_offset = len(bin_chunks)
            bin_chunks.extend(norm_bytes); align4(bin_chunks)
            bv_norm = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": norm_offset, "byteLength": len(norm_bytes), "target": 34962})
            acc_norm = len(accessors)
            accessors.append({"bufferView": bv_norm, "componentType": 5126, "count": len(xs), "type": "VEC3"})

            uv_bytes = struct.pack(f"<{len(prim['uv'])}f", *prim["uv"])
            uv_offset = len(bin_chunks)
            bin_chunks.extend(uv_bytes); align4(bin_chunks)
            bv_uv = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": uv_offset, "byteLength": len(uv_bytes), "target": 34962})
            acc_uv = len(accessors)
            accessors.append({"bufferView": bv_uv, "componentType": 5126, "count": len(xs), "type": "VEC2"})

            idx_bytes = struct.pack(f"<{len(prim['idx'])}I", *prim["idx"])
            idx_offset = len(bin_chunks)
            bin_chunks.extend(idx_bytes); align4(bin_chunks)
            bv_idx = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": idx_offset, "byteLength": len(idx_bytes), "target": 34963})
            acc_idx = len(accessors)
            accessors.append({"bufferView": bv_idx, "componentType": 5125, "count": len(prim["idx"]), "type": "SCALAR"})

            mesh_primitives.append({"attributes": {"POSITION": acc_pos, "NORMAL": acc_norm, "TEXCOORD_0": acc_uv},
                                    "indices": acc_idx, "material": mat_idx})

        gltf = {
            "asset": {"version": "2.0", "generator": "DARJEELING 3D CapitalClockTower Generator"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"name": node_name, "mesh": 0}],
            "meshes": [{"name": node_name + "_Mesh", "primitives": mesh_primitives}],
            "materials": self.materials,
            "bufferViews": buffer_views,
            "accessors": accessors,
            "buffers": [{"byteLength": len(bin_chunks)}],
        }
        json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(json_bytes) % 4:
            json_bytes += b" "
        total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_chunks)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total_len))
            f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
            f.write(json_bytes)
            f.write(struct.pack("<II", len(bin_chunks), 0x004E4942))
            f.write(bin_chunks)


def build_capital_clock_tower(out_path):
    mb = MeshBuilder()

    # Materials matched to Capital Clock Tower reference photos
    mat_stone = mb.add_material("stone_wall_mat", [0.58, 0.60, 0.63, 1.0], roughness=0.88)
    mat_dark_stone = mb.add_material("dark_stone_mat", [0.34, 0.36, 0.39, 1.0], roughness=0.90)
    mat_slate_roof = mb.add_material("corrugated_roof_mat", [0.32, 0.33, 0.35, 1.0], metallic=0.25, roughness=0.60)
    mat_copper = mb.add_material("terracotta_roof_mat", [0.64, 0.25, 0.18, 1.0], metallic=0.15, roughness=0.52)
    mat_trim = mb.add_material("white_trim_mat", [0.92, 0.92, 0.90, 1.0], roughness=0.65)
    mat_glass = mb.add_material("window_glass_mat", [0.16, 0.22, 0.28, 1.0], metallic=0.2, roughness=0.20)
    mat_clock = mb.add_material("clock_face_mat", [0.96, 0.92, 0.80, 1.0], roughness=0.38, emissive=[0.42, 0.36, 0.20])
    mat_paving = mb.add_material("stone_paving_mat", [0.52, 0.54, 0.56, 1.0], roughness=0.92)
    mat_lamp = mb.add_material("lamp_glow_mat", [0.98, 0.88, 0.62, 1.0], roughness=0.30, emissive=[0.75, 0.58, 0.25])

    # 1. Retaining stone terrace plinth & paved plaza (anchored deep into hillside)
    mb.add_box(mat_dark_stone, 0.0, -6.5, 0.5, 24.5, 17.0, 17.5)
    mb.add_box(mat_paving, 0.0, 2.05, 0.5, 24.7, 0.18, 17.7)
    mb.add_box(mat_paving, 0.4, 1.89, 10.0, 7.6, 0.5, 2.1)

    # Low stone parapet wall & vintage street lamps along Gandhi Road front
    mb.add_box(mat_dark_stone, -11.2, 3.2, 0.5, 2.0, 2.4, 14.5)
    mb.add_box(mat_dark_stone, 10.6, 2.7, 7.8, 3.4, 1.3, 0.55)
    mb.add_box(mat_dark_stone, 11.8, 2.7, 5.0, 0.55, 1.3, 5.8)
    for lx in (-9.6, 7.4, 11.0):
        mb.add_box(mat_dark_stone, lx, 3.6, 7.7, 0.32, 1.8, 0.32)
        mb.add_box(mat_lamp, lx, 4.75, 7.7, 0.38, 0.44, 0.38)
        mb.add_pyramid(mat_dark_stone, lx, 4.98, 7.7, 0.48, 0.25, 0.48)

    # 2. Main Hall Block + Hipped Slate Roof + Cupola
    mb.add_box(mat_stone, -0.6, 5.9, -1.6, 19.0, 7.6, 11.2)
    mb.add_pitched_roof(mat_slate_roof, mat_stone, -0.6, 9.7, -1.6, 19.6, 11.8, 3.8)
    mb.add_box(mat_slate_roof, -0.8, 13.7, -1.6, 1.2, 1.3, 1.2)
    mb.add_pyramid(mat_dark_stone, -0.8, 14.35, -1.6, 1.4, 0.5, 1.4)

    # 3. Left Gabled Wing & Crenellated Stone Bay Window
    mb.add_box(mat_stone, -6.6, 5.9, 4.6, 6.8, 7.6, 4.2)
    mb.add_pitched_roof(mat_slate_roof, mat_stone, -6.6, 9.7, 4.4, 4.8, 6.8, 3.4, rot_y=math.pi * 0.5)
    mb.add_box(mat_stone, -6.6, 6.2, 7.2, 3.8, 3.1, 1.35)
    for bx in (-8.1, -7.1, -6.1, -5.1):
        mb.add_box(mat_stone, bx, 8.0, 7.65, 0.65, 0.55, 0.45)
    mb.add_box(mat_glass, -6.6, 6.3, 7.90, 3.1, 1.85, 0.14)
    for mx in (-7.6, -6.6, -5.6):
        mb.add_box(mat_trim, mx, 6.3, 7.94, 0.10, 1.9, 0.14)

    # 4. Central Recessed Facade & Terracotta-Red Awning Roof with White Valence Trim
    mb.add_box(mat_stone, 0.4, 5.7, 3.5, 7.4, 7.2, 2.6)
    mb.add_box(mat_glass, 0.4, 6.6, 4.82, 4.6, 2.5, 0.14)
    for wx in (-1.4, -0.2, 1.0, 2.2):
        mb.add_box(mat_trim, wx, 6.6, 4.86, 0.10, 2.55, 0.14)
    mb.add_box(mat_copper, 0.4, 8.2, 5.15, 7.6, 0.28, 3.2)
    mb.add_box(mat_trim, 0.4, 7.9, 6.65, 7.6, 0.24, 0.12)

    # 5. Gothic Double-Arch Stone Portico (front entrance porch)
    mb.add_box(mat_dark_stone, 0.4, 1.94, 6.7, 7.6, 0.45, 3.6)
    for px in (-3.05, 0.4, 3.85):
        mb.add_box(mat_dark_stone, px, 4.2, 6.7, 0.78, 3.7, 3.4)
    mb.add_box(mat_dark_stone, 0.4, 5.75, 6.7, 7.6, 1.15, 3.6)
    for ax in (-1.32, 2.12):
        mb.add_box(mat_glass, ax, 3.4, 5.05, 1.6, 2.4, 0.2)
        mb.add_box(mat_lamp, ax, 4.85, 6.2, 0.35, 0.35, 0.35)
    for bx in (-2.95, -1.6, -0.25, 1.1, 2.45, 3.8):
        mb.add_box(mat_dark_stone, bx, 6.62, 8.24, 0.72, 0.62, 0.52)

    # 6. Iconic Square Clock Tower (North-East / Right side, rising to 28.5 m spire)
    mb.add_box(mat_dark_stone, 6.6, 3.9, 4.8, 6.2, 3.6, 6.2)
    mb.add_box(mat_stone, 6.6, 11.4, 4.8, 5.6, 13.8, 5.6)
    for gx in (5.95, 7.25):
        mb.add_box(mat_glass, gx, 3.6, 7.92, 0.85, 1.45, 0.14)
        mb.add_box(mat_glass, gx, 7.2, 7.62, 0.92, 2.35, 0.16)
        mb.add_box(mat_trim, gx, 7.1, 7.66, 1.02, 0.10, 0.16)
        mb.add_box(mat_dark_stone, gx, 10.6, 7.62, 0.32, 0.95, 0.14)

    # Corbelled cornice + Belfry Stage + 4 Corner Pinnacles
    mb.add_box(mat_dark_stone, 6.6, 18.4, 4.8, 6.4, 0.58, 6.4)
    mb.add_box(mat_stone, 6.6, 20.3, 4.8, 5.3, 3.3, 5.3)
    for cx in (4.0, 9.2):
        for cz in (2.2, 7.4):
            mb.add_box(mat_stone, cx, 20.8, cz, 0.58, 2.5, 0.58)
            mb.add_pyramid(mat_dark_stone, cx, 22.05, cz, 0.64, 1.15, 0.64)

    # 4 Illuminated Clock Faces + Gabled Red Rooflets + Spire
    mb.add_box(mat_clock, 6.6, 20.6, 7.50, 1.9, 1.9, 0.12)
    mb.add_box(mat_clock, 6.6, 20.6, 2.10, 1.9, 1.9, 0.12)
    mb.add_box(mat_clock, 9.30, 20.6, 4.8, 0.12, 1.9, 1.9)
    mb.add_box(mat_clock, 3.90, 20.6, 4.8, 0.12, 1.9, 1.9)

    # Terracotta clock tower roof & tall spire
    mb.add_pyramid(mat_copper, 6.6, 21.95, 4.8, 5.2, 3.6, 5.2)
    mb.add_box(mat_trim, 6.6, 25.55, 4.8, 1.5, 0.45, 1.5)
    mb.add_box(mat_dark_stone, 6.6, 27.2, 4.8, 0.16, 3.0, 0.16)

    mb.export_glb(out_path)


if __name__ == "__main__":
    out = os.path.join("game", "assets", "models", "landmarks", "capital_clock_tower.glb")
    build_capital_clock_tower(out)
    print("Exported:", out, "size:", os.path.getsize(out))
