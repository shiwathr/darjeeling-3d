#!/usr/bin/env python3
"""Procedural GLB generator for St. Joseph's School, Singamari (North Point), Darjeeling.

Generates a multi-material, watertight-mesh GLB matching the Gothic Revival
stone quadrangle, blue-slate arched trims, silver-grey pitched roofs with
pointed Gothic dormers, central gable with cross & rose window, inner cloister
courtyard with 4 lawn quadrants, and adjacent sports courts.
"""

import json
import math
import os
import struct


class MeshBuilder:
    def __init__(self):
        self.materials = []
        self.mat_index = {}
        self.primitives = {}  # mat_idx -> {"pos": [], "norm": [], "uv": [], "idx": []}

    def add_material(self, name, base_color, metallic=0.0, roughness=0.8):
        if name in self.mat_index:
            return self.mat_index[name]
        idx = len(self.materials)
        self.mat_index[name] = idx
        self.materials.append({
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": [float(c) for c in base_color],
                "metallicFactor": float(metallic),
                "roughnessFactor": float(roughness),
            },
            "doubleSided": True,
        })
        self.primitives[idx] = {"pos": [], "norm": [], "uv": [], "idx": []}
        return idx

    def _get_prim(self, mat_idx):
        return self.primitives[mat_idx]

    def add_quad(self, mat_idx, p0, p1, p2, p3, uv_scale=0.25):
        """Add a quad (p0, p1, p2, p3) in CCW order."""
        prim = self._get_prim(mat_idx)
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

        pts = [p0, p1, p2, p3]
        uvs = [(0.0, 0.0), (u_len, 0.0), (u_len, v_len), (0.0, v_len)]
        for p, uv in zip(pts, uvs):
            prim["pos"].extend(p)
            prim["norm"].extend((nx, ny, nz))
            prim["uv"].extend(uv)

        prim["idx"].extend([base, base + 1, base + 2, base, base + 2, base + 3])

    def add_tri(self, mat_idx, p0, p1, p2, uv_scale=0.25):
        prim = self._get_prim(mat_idx)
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

        # 8 corners
        p000 = xf(-hx, -hy, -hz)
        p100 = xf(hx, -hy, -hz)
        p110 = xf(hx, hy, -hz)
        p010 = xf(-hx, hy, -hz)
        p001 = xf(-hx, -hy, hz)
        p101 = xf(hx, -hy, hz)
        p111 = xf(hx, hy, hz)
        p011 = xf(-hx, hy, hz)

        self.add_quad(mat_idx, p001, p101, p111, p011)  # +Z
        self.add_quad(mat_idx, p100, p000, p010, p110)  # -Z
        self.add_quad(mat_idx, p101, p100, p110, p111)  # +X
        self.add_quad(mat_idx, p000, p001, p011, p010)  # -X
        self.add_quad(mat_idx, p011, p111, p110, p010)  # +Y
        self.add_quad(mat_idx, p000, p100, p101, p001)  # -Y

    def add_pitched_roof(self, mat_roof, mat_gable, cx, base_y, cz, length, width, height, rot_y=0.0, overhang=0.45):
        """Add a pitched gable roof along local X (length) with ridge parallel to X."""
        hl = length * 0.5 + overhang
        hw = width * 0.5 + overhang
        c, s = math.cos(rot_y), math.sin(rot_y)

        def xf(x, y, z):
            return (cx + x * c + z * s, base_y + y, cz - x * s + z * c)

        fl = xf(-hl, 0.0, hw)
        fr = xf(hl, 0.0, hw)
        bl = xf(-hl, 0.0, -hw)
        br = xf(hl, 0.0, -hw)
        rl = xf(-hl, height, 0.0)
        rr = xf(hl, height, 0.0)

        # Two roof slopes
        self.add_quad(mat_roof, fl, fr, rr, rl, uv_scale=0.35)
        self.add_quad(mat_roof, br, bl, rl, rr, uv_scale=0.35)
        # Underside soffit
        self.add_quad(mat_gable, bl, br, fr, fl, uv_scale=0.25)
        # Two gable end triangles
        self.add_tri(mat_gable, bl, fl, rl)
        self.add_tri(mat_gable, fr, br, rr)

    def add_dormer(self, mat_wall, mat_roof, mat_glass, cx, base_y, cz, rot_y=0.0):
        """Add a pointed Gothic roof dormer facing +Z in its local frame."""
        self.add_box(mat_wall, cx, base_y + 0.55, cz, 1.1, 1.1, 1.3, rot_y=rot_y)
        c, s = math.cos(rot_y), math.sin(rot_y)
        wx = cx + 0.68 * s
        wz = cz + 0.68 * c
        self.add_box(mat_glass, wx, base_y + 0.55, wz, 0.55, 0.72, 0.12, rot_y=rot_y)
        # Pointed dormer rooflet (rotated 90 deg so ridge points forward)
        self.add_pitched_roof(mat_roof, mat_wall, cx, base_y + 1.1, cz, 1.4, 1.2, 0.85, rot_y=rot_y + math.pi * 0.5, overhang=0.15)

    def export_glb(self, out_path, node_name="StJosephsSchool"):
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

            # Positions
            pos_bytes = struct.pack(f"<{len(prim['pos'])}f", *prim["pos"])
            pos_offset = len(bin_chunks)
            bin_chunks.extend(pos_bytes)
            align4(bin_chunks)
            bv_pos = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": pos_offset, "byteLength": len(pos_bytes), "target": 34962})

            xs = prim["pos"][0::3]
            ys = prim["pos"][1::3]
            zs = prim["pos"][2::3]
            acc_pos = len(accessors)
            accessors.append({
                "bufferView": bv_pos,
                "componentType": 5126,
                "count": len(xs),
                "type": "VEC3",
                "min": [min(xs), min(ys), min(zs)],
                "max": [max(xs), max(ys), max(zs)],
            })

            # Normals
            norm_bytes = struct.pack(f"<{len(prim['norm'])}f", *prim["norm"])
            norm_offset = len(bin_chunks)
            bin_chunks.extend(norm_bytes)
            align4(bin_chunks)
            bv_norm = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": norm_offset, "byteLength": len(norm_bytes), "target": 34962})
            acc_norm = len(accessors)
            accessors.append({
                "bufferView": bv_norm,
                "componentType": 5126,
                "count": len(xs),
                "type": "VEC3",
            })

            # UVs
            uv_bytes = struct.pack(f"<{len(prim['uv'])}f", *prim["uv"])
            uv_offset = len(bin_chunks)
            bin_chunks.extend(uv_bytes)
            align4(bin_chunks)
            bv_uv = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": uv_offset, "byteLength": len(uv_bytes), "target": 34962})
            acc_uv = len(accessors)
            accessors.append({
                "bufferView": bv_uv,
                "componentType": 5126,
                "count": len(xs),
                "type": "VEC2",
            })

            # Indices (UNSIGNED_INT)
            idx_bytes = struct.pack(f"<{len(prim['idx'])}I", *prim["idx"])
            idx_offset = len(bin_chunks)
            bin_chunks.extend(idx_bytes)
            align4(bin_chunks)
            bv_idx = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": idx_offset, "byteLength": len(idx_bytes), "target": 34963})
            acc_idx = len(accessors)
            accessors.append({
                "bufferView": bv_idx,
                "componentType": 5125,
                "count": len(prim["idx"]),
                "type": "SCALAR",
            })

            mesh_primitives.append({
                "attributes": {"POSITION": acc_pos, "NORMAL": acc_norm, "TEXCOORD_0": acc_uv},
                "indices": acc_idx,
                "material": mat_idx,
            })

        gltf = {
            "asset": {"version": "2.0", "generator": "DARJEELING 3D StJosephs Generator"},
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


def build_st_josephs(out_path):
    mb = MeshBuilder()

    # Materials matched to reference photos (pale grey-stone walls, dusty blue-slate arches,
    # corrugated silver-grey roofs, dark Gothic windows, courtyard paving & lawns, sports turf)
    mat_stone = mb.add_material("stone_wall_mat", [0.85, 0.87, 0.90, 1.0], roughness=0.88)
    mat_slate = mb.add_material("slate_trim_mat", [0.30, 0.48, 0.60, 1.0], roughness=0.72)
    mat_roof = mb.add_material("corrugated_roof_mat", [0.76, 0.80, 0.85, 1.0], metallic=0.35, roughness=0.45)
    mat_glass = mb.add_material("window_glass_mat", [0.14, 0.20, 0.26, 1.0], metallic=0.25, roughness=0.18)
    mat_paving = mb.add_material("stone_paving_mat", [0.64, 0.66, 0.68, 1.0], roughness=0.92)
    mat_lawn = mb.add_material("lawn_green_mat", [0.24, 0.48, 0.22, 1.0], roughness=0.90)
    mat_pitch = mb.add_material("sports_pitch_mat", [0.20, 0.45, 0.19, 1.0], roughness=0.88)
    mat_court = mb.add_material("court_blue_mat", [0.22, 0.40, 0.64, 1.0], roughness=0.82)

    # 1. Deep retaining plinth & campus terrace (ground at y = 0.0 down to y = -16.0)
    # Compacted to 42m x 34m so it sits cleanly inside the Singamari road loop without overlap
    mb.add_box(mat_paving, 0.0, -8.0, 0.0, 42.0, 16.0, 34.0)
    mb.add_box(mat_paving, 0.0, 0.15, 0.0, 42.4, 0.30, 34.4)

    # 2. Main Gothic Revival Quadrangle (outer 36m x 26m, 4 wings around inner cloister)
    # South (Front) Wing: z = +10.2, x in [-18, +18], width 5.6m, height 7.4m
    wing_h = 7.4
    wing_w = 5.6
    mb.add_box(mat_stone, 0.0, wing_h * 0.5, 10.2, 36.0, wing_h, wing_w)
    mb.add_pitched_roof(mat_roof, mat_stone, 0.0, wing_h, 10.2, 36.0, wing_w, 3.0)

    # North (Rear) Wing: z = -10.2
    mb.add_box(mat_stone, 0.0, wing_h * 0.5, -10.2, 36.0, wing_h, wing_w)
    mb.add_pitched_roof(mat_roof, mat_stone, 0.0, wing_h, -10.2, 36.0, wing_w, 3.0)

    # West Wing: x = -15.2, z in [-7.4, +7.4]
    mb.add_box(mat_stone, -15.2, wing_h * 0.5, 0.0, wing_w, wing_h, 15.2)
    mb.add_pitched_roof(mat_roof, mat_stone, -15.2, wing_h, 0.0, 15.2, wing_w, 3.0, rot_y=math.pi * 0.5)

    # East Wing: x = +15.2
    mb.add_box(mat_stone, 15.2, wing_h * 0.5, 0.0, wing_w, wing_h, 15.2)
    mb.add_pitched_roof(mat_roof, mat_stone, 15.2, wing_h, 0.0, 15.2, wing_w, 3.0, rot_y=math.pi * 0.5)

    # Corner Turret Towers (4 corners of the quadrangle)
    for sx in (-17.5, 17.5):
        for sz in (-12.5, 12.5):
            mb.add_box(mat_stone, sx, 4.4, sz, 3.2, 8.8, 3.2)
            mb.add_box(mat_slate, sx, 4.4, sz, 3.35, 0.45, 3.35)
            mb.add_pitched_roof(mat_roof, mat_stone, sx, 8.8, sz, 3.2, 3.2, 2.2)

    # 3. Front Facade Central Gable, Cross Finial, Rose Window & 3 Gothic Entrance Arches
    mb.add_box(mat_stone, 0.0, 5.2, 13.1, 7.6, 10.4, 2.0)
    mb.add_pitched_roof(mat_roof, mat_stone, 0.0, 10.4, 13.1, 2.0, 7.6, 3.4, rot_y=math.pi * 0.5)
    # Cross finial on front gable
    mb.add_box(mat_slate, 0.0, 14.3, 14.0, 0.22, 1.4, 0.22)
    mb.add_box(mat_slate, 0.0, 14.6, 14.0, 0.85, 0.20, 0.22)
    # Rose window & banner sign
    mb.add_box(mat_glass, 0.0, 8.6, 14.15, 1.9, 1.9, 0.18)
    mb.add_box(mat_slate, 0.0, 6.2, 14.18, 5.6, 0.85, 0.14)  # Blue North Point sign band
    # Three pointed entrance arches & stone steps
    for ax in (-2.0, 0.0, 2.0):
        mb.add_box(mat_slate, ax, 2.1, 14.15, 1.5, 4.0, 0.28)
        mb.add_box(mat_glass, ax, 1.9, 14.22, 1.05, 3.4, 0.18)
    mb.add_box(mat_paving, 0.0, 0.35, 15.0, 7.2, 0.70, 2.0)

    # 4. Windows, Blue-Slate Stringcourses & Roof Dormers along Front & Rear Wings
    for z_face, rot in ((13.05, 0.0), (-13.05, math.pi)):
        mb.add_box(mat_slate, 0.0, 3.85, z_face, 34.5, 0.28, 0.16)
        mb.add_box(mat_slate, 0.0, 7.25, z_face, 34.5, 0.30, 0.18)
        for wx in (-15.0, -12.0, -9.0, -6.0, 6.0, 9.0, 12.0, 15.0):
            # Ground & upper Gothic windows
            mb.add_box(mat_slate, wx, 2.0, z_face, 1.25, 2.3, 0.14)
            mb.add_box(mat_glass, wx, 2.0, z_face + (0.06 if rot == 0 else -0.06), 0.9, 1.9, 0.10)
            mb.add_box(mat_slate, wx, 5.4, z_face, 1.25, 2.3, 0.14)
            mb.add_box(mat_glass, wx, 5.4, z_face + (0.06 if rot == 0 else -0.06), 0.9, 1.9, 0.10)
            # Roof dormers
            dz = 11.4 if rot == 0 else -11.4
            mb.add_dormer(mat_stone, mat_roof, mat_glass, wx, wing_h + 0.3, dz, rot_y=rot)

    # 5. Inner Quadrangle Cloister Lawns (4 symmetrical green quadrants + cross walkways)
    for lx in (-5.5, 5.5):
        for lz in (-3.6, 3.6):
            mb.add_box(mat_lawn, lx, 0.34, lz, 8.8, 0.10, 5.2)

    # Interior cloister colonnade arches facing courtyard
    for wx in (-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0):
        for cz_inner in (-7.35, 7.35):
            mb.add_box(mat_slate, wx, 2.0, cz_inner, 1.3, 2.4, 0.16)
            mb.add_box(mat_glass, wx, 2.0, cz_inner, 0.9, 2.0, 0.20)

    # 6. Sports Grounds on Terrace (West side mini pitch & basketball court inside plinth)
    mb.add_box(mat_pitch, -14.5, 0.33, 14.8, 9.5, 0.08, 4.2)
    mb.add_box(mat_court, 14.5, 0.33, 14.8, 8.5, 0.08, 4.0)

    mb.export_glb(out_path)


if __name__ == "__main__":
    out = os.path.join("game", "assets", "models", "landmarks", "st_josephs_school.glb")
    build_st_josephs(out)
    print("Exported:", out, "size:", os.path.getsize(out))
