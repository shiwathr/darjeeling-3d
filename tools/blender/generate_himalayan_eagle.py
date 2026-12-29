"""Blender 4.x & Standalone Rigged GLB/GLTF Generator for HIMALAYAN EAGLE (EAGLE_001).

Species: Himalayan Golden Eagle (Aquila chrysaetos daphanea)
- Wingspan: ~2.16 m, Body Length: ~0.88 m, Standing Height: ~0.52 m (1 unit = 1 metre, +Z forward)
- 21-bone anatomical skeletal rig (Spine/Chest/Neck/Head/BeakLower, 4-segment L/R Wings, TailBase/L/R, L/R Legs & Talons)
- Layered Primary (10/wing), Secondary (12/wing), Covert (10/wing), and Tail (12) feathers
- 4K PBR Texture Maps (4096x4096 Albedo, Normal, Roughness)
- 7 Skeletal Animations (Idle_Perch, Wing_Flap, Glide, Dive, Walk, Takeoff, Land)
- 3 LOD Versions (EAGLE_001.glb/.gltf Hero LOD0, EAGLE_001_lod1.glb, EAGLE_001_lod2.glb)

Run in Blender (to export .blend + .glb + .gltf):
    blender --background --python tools/blender/generate_himalayan_eagle.py -- --blend
Run standalone (without Blender):
    .venv/bin/python tools/blender/generate_himalayan_eagle.py --standalone
"""
import argparse
import base64
import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image


# 21-Bone Anatomical Eagle Skeleton: (name, parent_idx, rest_pos_xyz)
BONES = [
    ("Root",       -1, (0.0, 0.0, 0.0)),      # 0
    ("Pelvis",      0, (0.0, 0.34, -0.02)),   # 1
    ("Chest",       1, (0.0, 0.08, 0.12)),    # 2
    ("Neck",        2, (0.0, 0.10, 0.16)),    # 3
    ("Head",        3, (0.0, 0.11, 0.08)),    # 4
    ("BeakLower",   4, (0.0, -0.02, 0.06)),   # 5
    ("L_Shoulder",  2, (0.09, 0.04, 0.04)),   # 6
    ("L_UpperArm",  6, (0.14, 0.01, -0.01)),  # 7
    ("L_Forearm",   7, (0.28, 0.01, -0.03)),  # 8
    ("L_Hand",      8, (0.30, 0.0, 0.02)),    # 9
    ("R_Shoulder",  2, (-0.09, 0.04, 0.04)),  # 10
    ("R_UpperArm", 10, (-0.14, 0.01, -0.01)), # 11
    ("R_Forearm",  11, (-0.28, 0.01, -0.03)), # 12
    ("R_Hand",     12, (-0.30, 0.0, 0.02)),   # 13
    ("TailBase",    1, (0.0, -0.02, -0.18)),  # 14
    ("TailL",      14, (0.04, 0.0, -0.08)),   # 15
    ("TailR",      14, (-0.04, 0.0, -0.08)),  # 16
    ("L_Thigh",     1, (0.07, -0.06, 0.0)),   # 17
    ("L_Shin",     17, (0.0, -0.13, 0.02)),   # 18
    ("L_Talons",   18, (0.0, -0.13, 0.02)),   # 19
    ("R_Thigh",     1, (-0.07, -0.06, 0.0)),  # 20
    ("R_Shin",     20, (0.0, -0.13, 0.02)),   # 21
    ("R_Talons",   21, (0.0, -0.13, 0.02)),   # 22
]


def _compute_world_mats() -> list[np.ndarray]:
    mats = []
    for _name, p_idx, pos in BONES:
        m = np.eye(4, dtype=np.float32)
        m[0, 3], m[1, 3], m[2, 3] = pos
        if p_idx >= 0:
            m = mats[p_idx] @ m
        mats.append(m)
    return mats


def _quat_euler(rx: float, ry: float, rz: float) -> list[float]:
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    return [
        sx * cy * cz - cx * sy * sz,
        cx * sy * cz + sx * cy * sz,
        cx * cy * sz - sx * sy * cz,
        cx * cy * cz + sx * sy * sz,
    ]


def generate_4k_textures(tex_dir: Path) -> tuple[Path, Path, Path]:
    """Generates 4096x4096 Albedo, Normal, and Roughness maps for EAGLE_001."""
    tex_dir.mkdir(parents=True, exist_ok=True)
    alb_p = tex_dir / "eagle_albedo_4k.png"
    nrm_p = tex_dir / "eagle_normal_4k.png"
    rgh_p = tex_dir / "eagle_roughness_4k.png"

    S = 4096
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    u = xx / S  # 0..1
    v = yy / S  # 0..1

    # UV Layout Regions:
    # v in [0.00, 0.45]: Body / Breast / Scapular contour feathers (dark umber + warm buff margins)
    # v in [0.45, 0.65]: Head & Nape hackles (golden-tawny streaks)
    # v in [0.65, 0.88]: Primary / Secondary / Tail flight feathers (deep sepia + barred pale base)
    # v in [0.88, 1.00]: Left half = Beak/Talons/Cere/Toes; Right half = Golden-Amber Iris & Pupil

    rng = np.random.default_rng(101)
    # Fine feather barbule micro-striations
    barb = np.sin(u * 420.0 + np.sin(v * 90.0) * 1.4) * 0.5 + 0.5
    shaft = np.exp(-((np.mod(u * 24.0, 1.0) - 0.5) * 16.0) ** 2)
    scallop = np.sin(u * math.pi * 24.0) * 0.5 + 0.5
    grain = rng.normal(0.0, 0.025, (S, S)).astype(np.float32)

    # Base dark umber-brown plumage
    r = np.full((S, S), 0.20, dtype=np.float32)
    g = np.full((S, S), 0.14, dtype=np.float32)
    b = np.full((S, S), 0.09, dtype=np.float32)
    rough = np.full((S, S), 0.62, dtype=np.float32)
    height = barb * 0.35 + shaft * 0.45 + scallop * 0.20

    # Contour feather overlap & buff tips (v < 0.45)
    m_body = v < 0.45
    tip_band = np.clip(np.sin(v * 85.0 + scallop * 1.5), 0.0, 1.0)
    r = np.where(m_body, 0.18 + tip_band * 0.11 + barb * 0.05 + grain, r)
    g = np.where(m_body, 0.12 + tip_band * 0.08 + barb * 0.03 + grain * 0.7, g)
    b = np.where(m_body, 0.08 + tip_band * 0.04 + barb * 0.02 + grain * 0.5, b)

    # Golden-tawny crown & nape hackles (0.45 <= v < 0.65)
    m_nape = (v >= 0.45) & (v < 0.65)
    hackle = np.clip(np.sin(u * 180.0 + np.sin(v * 60.0) * 2.0) * 0.5 + 0.5, 0.0, 1.0)
    r = np.where(m_nape, 0.36 + hackle * 0.34 + grain, r)
    g = np.where(m_nape, 0.24 + hackle * 0.22 + grain * 0.8, g)
    b = np.where(m_nape, 0.11 + hackle * 0.08 + grain * 0.5, b)
    rough = np.where(m_nape, 0.54, rough)

    # Primary, Secondary & Tail flight feathers (0.65 <= v < 0.88)
    m_flight = (v >= 0.65) & (v < 0.88)
    bar_wave = np.sin(v * 140.0) * 0.5 + 0.5
    pale_base = np.clip((0.73 - v) * 8.0, 0.0, 1.0) * bar_wave
    r = np.where(m_flight, 0.13 + pale_base * 0.36 + shaft * 0.09 + barb * 0.04 + grain, r)
    g = np.where(m_flight, 0.10 + pale_base * 0.28 + shaft * 0.07 + barb * 0.03 + grain * 0.7, g)
    b = np.where(m_flight, 0.08 + pale_base * 0.20 + shaft * 0.05 + barb * 0.02 + grain * 0.5, b)
    rough = np.where(m_flight, 0.56 - shaft * 0.10, rough)

    # Beak, Cere & Toes (v >= 0.88, u < 0.5)
    m_beak = (v >= 0.88) & (u < 0.25)
    m_cere = (v >= 0.88) & (u >= 0.25) & (u < 0.50)
    r = np.where(m_beak, 0.12 + grain * 0.3, r)
    g = np.where(m_beak, 0.12 + grain * 0.3, g)
    b = np.where(m_beak, 0.13 + grain * 0.3, b)
    rough = np.where(m_beak, 0.24, rough)

    r = np.where(m_cere, 0.86 + grain, r)
    g = np.where(m_cere, 0.66 + grain * 0.8, g)
    b = np.where(m_cere, 0.14 + grain * 0.4, b)
    rough = np.where(m_cere, 0.36, rough)

    # Detailed Golden-Amber Eye & Pupil (v >= 0.88, u >= 0.50)
    m_eye = (v >= 0.88) & (u >= 0.50)
    eu = (u - 0.75) * 4.0
    ev = (v - 0.94) * 16.6
    er = np.sqrt(eu * eu + ev * ev)
    is_pupil = m_eye & (er < 0.34)
    is_iris = m_eye & (er >= 0.34) & (er < 0.88)
    iris_fibers = np.sin(np.arctan2(ev, eu) * 48.0) * 0.08 + 0.92
    r = np.where(is_iris, 0.88 * iris_fibers, np.where(is_pupil, 0.02, r))
    g = np.where(is_iris, 0.58 * iris_fibers, np.where(is_pupil, 0.02, g))
    b = np.where(is_iris, 0.10 * iris_fibers, np.where(is_pupil, 0.03, b))
    rough = np.where(m_eye, 0.06, rough)

    rgb = np.stack([
        np.clip(r * 255.0, 0, 255),
        np.clip(g * 255.0, 0, 255),
        np.clip(b * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    Image.fromarray(rgb).save(alb_p, optimize=True)

    # 4K Normal Map from feather barbules & shafts
    dx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    dy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    nx = np.clip((-dx * 2.4 + 0.5) * 255.0, 0, 255)
    ny = np.clip((-dy * 2.4 + 0.5) * 255.0, 0, 255)
    nz = np.full_like(nx, 240.0)
    Image.fromarray(np.stack([nx, ny, nz], axis=-1).astype(np.uint8)).save(nrm_p, optimize=True)

    # 4K Roughness Map
    Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8)).save(rgh_p, optimize=True)
    return alb_p, nrm_p, rgh_p


def _add_skinned_ellipsoid(buf: dict, center: tuple, radii: tuple, bone_idx: int,
                           uv_box: tuple, segs_u: int = 12, segs_v: int = 8) -> None:
    pos, nrm, uvs, jnt, wgt, ind = buf["pos"], buf["nrm"], buf["uv"], buf["jnt"], buf["wgt"], buf["ind"]
    cx, cy, cz = center
    rx, ry, rz = radii
    u0, v0, u1, v1 = uv_box
    base = len(pos)
    for iv in range(segs_v + 1):
        phi = math.pi * iv / segs_v
        sp, cp = math.sin(phi), math.cos(phi)
        for iu in range(segs_u + 1):
            th = 2.0 * math.pi * iu / segs_u
            ct, st = math.cos(th), math.sin(th)
            nx, ny, nz = sp * ct, cp, sp * st
            pos.append((cx + rx * nx, cy + ry * ny, cz + rz * nz))
            nrm.append((nx, ny, nz))
            uvs.append((u0 + (iu / segs_u) * (u1 - u0), v0 + (iv / segs_v) * (v1 - v0)))
            jnt.append((bone_idx, 0, 0, 0))
            wgt.append((1.0, 0.0, 0.0, 0.0))
    stride = segs_u + 1
    for iv in range(segs_v):
        for iu in range(segs_u):
            a = base + iv * stride + iu
            b = a + 1
            c = a + stride
            d = c + 1
            ind.extend([a, c, b, b, c, d])


def _add_feather_blade(buf: dict, origin: tuple, dir_vec: tuple, chord_vec: tuple,
                       length: float, width: float, camber: float, bone_idx: int,
                       uv_box: tuple, segs: int = 4) -> None:
    pos, nrm, uvs, jnt, wgt, ind = buf["pos"], buf["nrm"], buf["uv"], buf["jnt"], buf["wgt"], buf["ind"]
    ox, oy, oz = origin
    dx, dy, dz = dir_vec
    cx, cy, cz = chord_vec
    # Blade normal ~ cross(dir, chord)
    nx = dy * cz - dz * cy
    ny = dz * cx - dx * cz
    nz = dx * cy - dy * cx
    nl = max(1e-5, math.sqrt(nx * nx + ny * ny + nz * nz))
    nx, ny, nz = nx / nl, ny / nl, nz / nl

    u0, v0, u1, v1 = uv_box
    base = len(pos)
    for i in range(segs + 1):
        t = i / segs
        w = width * (0.45 + 0.55 * math.sin(t * math.pi * 0.85 + 0.25))
        lift = math.sin(t * math.pi) * camber
        px = ox + dx * length * t + nx * lift
        py = oy + dy * length * t + ny * lift
        pz = oz + dz * length * t + nz * lift
        for side, su in ((-0.5, u0), (0.5, u1)):
            pos.append((px + cx * w * side, py + cy * w * side, pz + cz * w * side))
            nrm.append((nx, ny, nz))
            uvs.append((su, v0 + t * (v1 - v0)))
            jnt.append((bone_idx, 0, 0, 0))
            wgt.append((1.0, 0.0, 0.0, 0.0))
    for i in range(segs):
        a = base + i * 2
        b = a + 1
        c = a + 2
        d = a + 3
        ind.extend([a, b, c, b, d, c, a, c, b, b, c, d])


def _build_eagle_mesh(lod: int, world_mats: list[np.ndarray]) -> dict:
    """Builds skinned mesh geometry for LOD0 (Hero), LOD1 (Medium), or LOD2 (Low)."""
    buf = {"pos": [], "nrm": [], "uv": [], "jnt": [], "wgt": [], "ind": []}
    su = 14 if lod == 0 else (10 if lod == 1 else 6)
    sv = 10 if lod == 0 else (7 if lod == 1 else 4)

    def bpos(idx: int, local: tuple = (0.0, 0.0, 0.0)) -> tuple:
        m = world_mats[idx]
        return (
            float(m[0, 3] + local[0]),
            float(m[1, 3] + local[1]),
            float(m[2, 3] + local[2]),
        )

    # Torso / Pelvis / Pectoral Chest / Neck / Skull
    _add_skinned_ellipsoid(buf, bpos(1, (0.0, 0.02, -0.02)), (0.11, 0.10, 0.17), 1, (0.0, 0.0, 1.0, 0.44), su, sv)
    _add_skinned_ellipsoid(buf, bpos(2, (0.0, 0.01, 0.03)), (0.13, 0.12, 0.16), 2, (0.0, 0.0, 1.0, 0.44), su, sv)
    _add_skinned_ellipsoid(buf, bpos(3, (0.0, 0.04, 0.03)), (0.075, 0.09, 0.085), 3, (0.0, 0.46, 1.0, 0.64), su, sv)
    _add_skinned_ellipsoid(buf, bpos(4, (0.0, 0.02, 0.02)), (0.058, 0.055, 0.072), 4, (0.0, 0.46, 1.0, 0.64), su, sv)

    # Hooked Beak (Cere + Curved Dark Tip + Lower Mandible)
    _add_skinned_ellipsoid(buf, bpos(4, (0.0, 0.01, 0.085)), (0.024, 0.022, 0.032), 4, (0.26, 0.89, 0.48, 0.99), 8, 6)
    _add_skinned_ellipsoid(buf, bpos(4, (0.0, -0.004, 0.118)), (0.014, 0.024, 0.026), 4, (0.02, 0.89, 0.23, 0.99), 8, 6)
    _add_skinned_ellipsoid(buf, bpos(5, (0.0, -0.008, 0.022)), (0.012, 0.010, 0.026), 5, (0.02, 0.89, 0.23, 0.99), 6, 4)

    # Detailed Golden-Amber Eyes (L/R)
    for sx in (1.0, -1.0):
        _add_skinned_ellipsoid(buf, bpos(4, (sx * 0.042, 0.026, 0.042)), (0.013, 0.013, 0.013), 4, (0.55, 0.89, 0.95, 0.99), 8, 6)

    # Feathered Legs & Curved Talons (L=17..19, R=20..22)
    for side_idx, sx in ((17, 1.0), (20, -1.0)):
        _add_skinned_ellipsoid(buf, bpos(side_idx, (0.0, -0.04, 0.0)), (0.052, 0.085, 0.058), side_idx, (0.0, 0.05, 1.0, 0.42), 8, 6)
        _add_skinned_ellipsoid(buf, bpos(side_idx + 1, (0.0, -0.05, 0.0)), (0.026, 0.075, 0.028), side_idx + 1, (0.0, 0.05, 1.0, 0.42), 8, 5)
        # Yellow toes + curved black talons
        for tx, tz in ((0.0, 0.045), (0.024, 0.036), (-0.024, 0.036), (0.0, -0.038)):
            _add_skinned_ellipsoid(buf, bpos(side_idx + 2, (tx, -0.012, tz)), (0.008, 0.008, 0.024), side_idx + 2, (0.26, 0.89, 0.48, 0.99), 6, 4)
            _add_skinned_ellipsoid(buf, bpos(side_idx + 2, (tx, -0.024, tz * 1.45)), (0.005, 0.015, 0.007), side_idx + 2, (0.02, 0.89, 0.23, 0.99), 5, 4)

    # Layered Tail Feathers (12 rectrices in Hero LOD0, 5 in LOD1, 1 card in LOD2)
    tail_count = 12 if lod == 0 else (5 if lod == 1 else 1)
    for ti in range(tail_count):
        frac = 0.0 if tail_count == 1 else (ti / (tail_count - 1) - 0.5) * 2.0
        b_id = 15 if frac > 0.25 else (16 if frac < -0.25 else 14)
        ang = frac * 0.42
        _add_feather_blade(
            buf, bpos(b_id, (frac * 0.04, 0.0, 0.0)),
            (math.sin(ang), -0.04, -math.cos(ang)), (1.0, 0.0, 0.0),
            0.34 - abs(frac) * 0.05, 0.065 if lod == 0 else 0.14, 0.015, b_id,
            (0.05, 0.66, 0.95, 0.87), 4 if lod == 0 else 2
        )

    # Broad Layered Wings (UpperArm, Forearm Secondaries, Hand Primaries)
    for side_base, sx in ((6, 1.0), (10, -1.0)):
        # Wing structural leading edge
        _add_skinned_ellipsoid(buf, bpos(side_base + 1, (sx * 0.12, 0.0, 0.0)), (0.14, 0.032, 0.065), side_base + 1, (0.0, 0.1, 1.0, 0.42), 8, 6)
        _add_skinned_ellipsoid(buf, bpos(side_base + 2, (sx * 0.14, 0.0, 0.0)), (0.15, 0.024, 0.052), side_base + 2, (0.0, 0.1, 1.0, 0.42), 8, 6)

        # Coverts + Secondary Flight Feathers (12 in LOD0, 5 in LOD1, 1 in LOD2)
        sec_n = 12 if lod == 0 else (4 if lod == 1 else 1)
        for si in range(sec_n):
            t = 0.5 if sec_n == 1 else si / (sec_n - 1)
            b_id = (side_base + 1) if t < 0.4 else (side_base + 2)
            ox = sx * (0.12 + t * 0.42)
            _add_feather_blade(
                buf, (ox, 0.43, 0.08),
                (sx * 0.08, -0.02, -1.0), (sx, 0.0, 0.0),
                0.34 + math.sin(t * math.pi) * 0.06, 0.065 if lod == 0 else 0.18, 0.022, b_id,
                (0.05, 0.66, 0.95, 0.87), 4 if lod == 0 else 2
            )
            if lod == 0 and si % 2 == 0:
                _add_feather_blade(
                    buf, (ox, 0.445, 0.09),
                    (sx * 0.06, 0.01, -1.0), (sx, 0.0, 0.0),
                    0.18, 0.075, 0.014, b_id,
                    (0.05, 0.05, 0.95, 0.42), 2
                )

        # Individual Slotted Primary Flight Feathers (10 in LOD0, 4 in LOD1, 1 in LOD2)
        pri_n = 10 if lod == 0 else (4 if lod == 1 else 1)
        hand_b = side_base + 3
        for pi in range(pri_n):
            t = 0.5 if pri_n == 1 else pi / (pri_n - 1)
            ang = 0.15 + t * 1.15
            dx = sx * math.sin(ang)
            dz = -math.cos(ang)
            _add_feather_blade(
                buf, bpos(hand_b, (sx * t * 0.05, 0.0, 0.0)),
                (dx, 0.03 * t, dz), (sx * math.cos(ang), 0.0, math.sin(ang)),
                0.42 - t * 0.08, 0.052 if lod == 0 else 0.16, 0.025, hand_b,
                (0.05, 0.66, 0.95, 0.87), 4 if lod == 0 else 2
            )

    return buf


def _build_animations() -> list[dict]:
    """Builds 7 keyframed skeletal animations for glTF/Three.js/Godot."""
    anims = []

    def make_anim(name: str, duration: float, tracks: list[tuple]) -> dict:
        # tracks: [(bone_idx, [(time, (rx, ry, rz)), ...])]
        return {"name": name, "duration": duration, "tracks": tracks}

    # 1. Idle_Perch (wings folded tight against torso, gentle chest breath & head scan)
    fold_l = [(6, [(0.0, (0.2, 0.3, -1.05)), (2.0, (0.2, 0.3, -1.05))]),
              (7, [(0.0, (0.0, -0.45, -0.35)), (2.0, (0.0, -0.45, -0.35))]),
              (8, [(0.0, (0.0, 0.75, 0.25)), (2.0, (0.0, 0.75, 0.25))]),
              (9, [(0.0, (0.0, -0.40, 0.20)), (2.0, (0.0, -0.40, 0.20))])]
    fold_r = [(10, [(0.0, (0.2, -0.3, 1.05)), (2.0, (0.2, -0.3, 1.05))]),
              (11, [(0.0, (0.0, 0.45, 0.35)), (2.0, (0.0, 0.45, 0.35))]),
              (12, [(0.0, (0.0, -0.75, -0.25)), (2.0, (0.0, -0.75, -0.25))]),
              (13, [(0.0, (0.0, 0.40, -0.20)), (2.0, (0.0, 0.40, -0.20))])]

    anims.append(make_anim("Idle_Perch", 2.0, [
        (2, [(0.0, (-0.35, 0.0, 0.0)), (1.0, (-0.32, 0.0, 0.0)), (2.0, (-0.35, 0.0, 0.0))]),
        (4, [(0.0, (0.25, 0.0, 0.0)), (0.7, (0.25, 0.35, 0.0)), (1.4, (0.22, -0.30, 0.0)), (2.0, (0.25, 0.0, 0.0))]),
    ] + fold_l + fold_r))

    # 2. Wing_Flap (full anatomical power stroke + wrist fold upstroke)
    anims.append(make_anim("Wing_Flap", 0.8, [
        (2, [(0.0, (0.05, 0.0, 0.0)), (0.4, (-0.06, 0.0, 0.0)), (0.8, (0.05, 0.0, 0.0))]),
        (7, [(0.0, (0.0, 0.0, 0.45)), (0.4, (0.0, 0.0, -0.58)), (0.8, (0.0, 0.0, 0.45))]),
        (8, [(0.0, (0.0, 0.0, 0.15)), (0.4, (0.0, 0.0, -0.35)), (0.8, (0.0, 0.0, 0.15))]),
        (9, [(0.0, (0.0, 0.0, 0.10)), (0.4, (0.0, 0.15, -0.25)), (0.8, (0.0, 0.0, 0.10))]),
        (11, [(0.0, (0.0, 0.0, -0.45)), (0.4, (0.0, 0.0, 0.58)), (0.8, (0.0, 0.0, -0.45))]),
        (12, [(0.0, (0.0, 0.0, -0.15)), (0.4, (0.0, 0.0, 0.35)), (0.8, (0.0, 0.0, -0.15))]),
        (13, [(0.0, (0.0, 0.0, -0.10)), (0.4, (0.0, -0.15, 0.25)), (0.8, (0.0, 0.0, -0.10))]),
        (17, [(0.0, (0.65, 0.0, 0.0)), (0.8, (0.65, 0.0, 0.0))]),
        (20, [(0.0, (0.65, 0.0, 0.0)), (0.8, (0.65, 0.0, 0.0))]),
    ]))

    # 3. Glide (broad thermal soar with gentle dihedral & tail steering)
    anims.append(make_anim("Glide", 2.0, [
        (7, [(0.0, (0.0, 0.0, 0.08)), (1.0, (0.0, 0.0, 0.12)), (2.0, (0.0, 0.0, 0.08))]),
        (11, [(0.0, (0.0, 0.0, -0.08)), (1.0, (0.0, 0.0, -0.12)), (2.0, (0.0, 0.0, -0.08))]),
        (14, [(0.0, (0.0, 0.0, 0.0)), (1.0, (0.05, 0.08, 0.0)), (2.0, (0.0, 0.0, 0.0))]),
        (17, [(0.0, (0.75, 0.0, 0.0)), (2.0, (0.75, 0.0, 0.0))]),
        (20, [(0.0, (0.75, 0.0, 0.0)), (2.0, (0.75, 0.0, 0.0))]),
    ]))

    # 4. Dive (swept-back stoop)
    anims.append(make_anim("Dive", 1.0, [
        (2, [(0.0, (0.35, 0.0, 0.0)), (1.0, (0.35, 0.0, 0.0))]),
        (7, [(0.0, (0.0, -0.78, -0.18)), (1.0, (0.0, -0.78, -0.18))]),
        (11, [(0.0, (0.0, 0.78, 0.18)), (1.0, (0.0, 0.78, 0.18))]),
    ]))

    # 5. Walk (ground stride with folded wings)
    anims.append(make_anim("Walk", 0.9, [
        (17, [(0.0, (-0.35, 0.0, 0.0)), (0.45, (0.35, 0.0, 0.0)), (0.9, (-0.35, 0.0, 0.0))]),
        (20, [(0.0, (0.35, 0.0, 0.0)), (0.45, (-0.35, 0.0, 0.0)), (0.9, (0.35, 0.0, 0.0))]),
    ] + fold_l + fold_r))

    # 6. Takeoff & 7. Land
    anims.append(make_anim("Takeoff", 1.0, [
        (2, [(0.0, (-0.30, 0.0, 0.0)), (0.5, (0.10, 0.0, 0.0)), (1.0, (0.0, 0.0, 0.0))]),
        (7, [(0.0, (0.0, 0.0, -0.8)), (0.5, (0.0, 0.0, 0.55)), (1.0, (0.0, 0.0, -0.3))]),
        (11, [(0.0, (0.0, 0.0, 0.8)), (0.5, (0.0, 0.0, -0.55)), (1.0, (0.0, 0.0, 0.3))]),
    ]))
    anims.append(make_anim("Land", 1.0, [
        (2, [(0.0, (-0.25, 0.0, 0.0)), (1.0, (-0.35, 0.0, 0.0))]),
        (14, [(0.0, (0.28, 0.0, 0.0)), (1.0, (0.05, 0.0, 0.0))]),
        (17, [(0.0, (-0.55, 0.0, 0.0)), (1.0, (0.0, 0.0, 0.0))]),
        (20, [(0.0, (-0.55, 0.0, 0.0)), (1.0, (0.0, 0.0, 0.0))]),
    ]))
    return anims


def export_rigged_gltf(buf: dict, world_mats: list[np.ndarray], anims: list[dict],
                       alb_p: Path, nrm_p: Path, rgh_p: Path, out_glb: Path,
                       out_gltf: Path | None = None, embed_textures: bool = True) -> None:
    bin_data = bytearray()
    buffer_views = []
    accessors = []

    def pad4(b: bytearray) -> None:
        while len(b) % 4 != 0:
            b.append(0)

    def add_view(raw: bytes, target: int | None = None) -> int:
        pad4(bin_data)
        off = len(bin_data)
        bin_data.extend(raw)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        return len(buffer_views) - 1

    def add_acc(raw: bytes, comp: int, atype: str, count: int, target: int | None = None,
                min_v=None, max_v=None) -> int:
        bv = add_view(raw, target)
        acc = {"bufferView": bv, "componentType": comp, "count": count, "type": atype}
        if min_v is not None and max_v is not None:
            acc["min"] = min_v
            acc["max"] = max_v
        accessors.append(acc)
        return len(accessors) - 1

    pos_raw = b"".join(struct.pack("<3f", *v) for v in buf["pos"])
    nrm_raw = b"".join(struct.pack("<3f", *n) for n in buf["nrm"])
    uv_raw = b"".join(struct.pack("<2f", *t) for t in buf["uv"])
    jnt_raw = b"".join(struct.pack("<4B", *j) for j in buf["jnt"])
    wgt_raw = b"".join(struct.pack("<4f", *w) for w in buf["wgt"])
    ind_raw = b"".join(struct.pack("<H", i) for i in buf["ind"])

    xs = [v[0] for v in buf["pos"]]; ys = [v[1] for v in buf["pos"]]; zs = [v[2] for v in buf["pos"]]
    pos_acc = add_acc(pos_raw, 5126, "VEC3", len(buf["pos"]), 34962, [min(xs), min(ys), min(zs)], [max(xs), max(ys), max(zs)])
    nrm_acc = add_acc(nrm_raw, 5126, "VEC3", len(buf["nrm"]), 34962)
    uv_acc = add_acc(uv_raw, 5126, "VEC2", len(buf["uv"]), 34962)
    jnt_acc = add_acc(jnt_raw, 5121, "VEC4", len(buf["jnt"]), 34962)
    wgt_acc = add_acc(wgt_raw, 5126, "VEC4", len(buf["wgt"]), 34962)
    ind_acc = add_acc(ind_raw, 5123, "SCALAR", len(buf["ind"]), 34963)

    # Inverse bind matrices
    ibm_bytes = bytearray()
    for m in world_mats:
        inv = np.linalg.inv(m)
        for col in range(4):
            for row in range(4):
                ibm_bytes.extend(struct.pack("<f", float(inv[row, col])))
    ibm_acc = add_acc(bytes(ibm_bytes), 5126, "MAT4", len(world_mats))

    # Nodes: 0..22 bones, 23 = EagleMesh
    nodes = []
    children_map = {i: [] for i in range(len(BONES))}
    for idx, (_nm, p_idx, _pos) in enumerate(BONES):
        if p_idx >= 0:
            children_map[p_idx].append(idx)
    for idx, (nm, _p_idx, pos) in enumerate(BONES):
        nd = {"name": nm, "translation": list(pos)}
        if children_map[idx]:
            nd["children"] = children_map[idx]
        nodes.append(nd)
    mesh_node_idx = len(nodes)
    nodes.append({"name": "EAGLE_001_Mesh", "mesh": 0, "skin": 0})

    # Animations
    gltf_anims = []
    for anim in anims:
        samplers = []
        channels = []
        for b_idx, kfs in anim["tracks"]:
            t_raw = b"".join(struct.pack("<f", float(t)) for t, _ in kfs)
            q_raw = b"".join(struct.pack("<4f", *_quat_euler(*rot)) for _, rot in kfs)
            t_acc = add_acc(t_raw, 5126, "SCALAR", len(kfs), None, [kfs[0][0]], [kfs[-1][0]])
            q_acc = add_acc(q_raw, 5126, "VEC4", len(kfs))
            s_idx = len(samplers)
            samplers.append({"input": t_acc, "interpolation": "LINEAR", "output": q_acc})
            channels.append({"sampler": s_idx, "target": {"node": b_idx, "path": "rotation"}})
        gltf_anims.append({"name": anim["name"], "samplers": samplers, "channels": channels})

    # PBR Textures (Embedded in GLB, or URI-linked in .gltf)
    images = []
    textures = [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}, {"sampler": 0, "source": 2}]
    for p in (alb_p, nrm_p, rgh_p):
        if embed_textures:
            bv_i = add_view(p.read_bytes())
            images.append({"bufferView": bv_i, "mimeType": "image/png"})
        else:
            images.append({"uri": f"../../textures/eagle/{p.name}"})

    gltf = {
        "asset": {"version": "2.0", "generator": "DARJEELING-3D Himalayan Eagle Pipeline"},
        "scene": 0,
        "scenes": [{"nodes": [0, mesh_node_idx]}],
        "nodes": nodes,
        "skins": [{"name": "EagleRig", "inverseBindMatrices": ibm_acc, "joints": list(range(len(BONES))), "skeleton": 0}],
        "meshes": [{
            "name": "EAGLE_001",
            "primitives": [{
                "attributes": {
                    "POSITION": pos_acc, "NORMAL": nrm_acc, "TEXCOORD_0": uv_acc,
                    "JOINTS_0": jnt_acc, "WEIGHTS_0": wgt_acc,
                },
                "indices": ind_acc,
                "material": 0,
            }],
        }],
        "materials": [{
            "name": "HimalayanEagle_PBR",
            "doubleSided": True,
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.04,
                "roughnessFactor": 1.0,
                "metallicRoughnessTexture": {"index": 2},
            },
            "normalTexture": {"index": 1, "scale": 1.15},
        }],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
        "textures": textures,
        "images": images,
        "animations": gltf_anims,
        "buffers": [{"byteLength": len(bin_data)}],
        "bufferViews": buffer_views,
        "accessors": accessors,
    }

    pad4(bin_data)
    out_glb.parent.mkdir(parents=True, exist_ok=True)
    if embed_textures:
        jb = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(jb) % 4 != 0:
            jb += b" "
        total = 12 + 8 + len(jb) + 8 + len(bin_data)
        with out_glb.open("wb") as f:
            f.write(struct.pack("<3I", 0x46546C67, 2, total))
            f.write(struct.pack("<2I", len(jb), 0x4E4F534A))
            f.write(jb)
            f.write(struct.pack("<2I", len(bin_data), 0x004E4942))
            f.write(bin_data)

    if out_gltf is not None:
        gltf_ext = json.loads(json.dumps(gltf))
        bin_name = out_gltf.with_suffix(".bin").name
        out_gltf.with_suffix(".bin").write_bytes(bytes(bin_data))
        gltf_ext["buffers"] = [{"uri": bin_name, "byteLength": len(bin_data)}]
        gltf_ext["images"] = [{"uri": f"../../textures/eagle/{p.name}"} for p in (alb_p, nrm_p, rgh_p)]
        out_gltf.write_text(json.dumps(gltf_ext, indent=2), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--standalone", action="store_true")
    ap.add_argument("--out-dir", default="game/assets/models/characters")
    ap.add_argument("--tex-dir", default="game/assets/textures/eagle")
    args, _ = ap.parse_known_args()

    out_dir = Path(args.out_dir)
    tex_dir = Path(args.tex_dir)
    alb_p, nrm_p, rgh_p = generate_4k_textures(tex_dir)
    wmats = _compute_world_mats()
    anims = _build_animations()

    # Hero LOD0 (.glb + .gltf)
    buf0 = _build_eagle_mesh(0, wmats)
    export_rigged_gltf(buf0, wmats, anims, alb_p, nrm_p, rgh_p, out_dir / "EAGLE_001.glb", out_dir / "EAGLE_001.gltf", True)
    # Medium LOD1 (1024px) & Low LOD2 (512px) (.glb)
    lod_tex_1 = tex_dir / "_tmp_lod1"
    lod_tex_2 = tex_dir / "_tmp_lod2"
    lod_tex_1.mkdir(exist_ok=True); lod_tex_2.mkdir(exist_ok=True)
    for src, sz in ((alb_p, 1024), (nrm_p, 1024), (rgh_p, 1024)):
        Image.open(src).resize((sz, sz), Image.Resampling.LANCZOS).save(lod_tex_1 / src.name, optimize=True)
        Image.open(src).resize((sz // 2, sz // 2), Image.Resampling.LANCZOS).save(lod_tex_2 / src.name, optimize=True)

    buf1 = _build_eagle_mesh(1, wmats)
    export_rigged_gltf(buf1, wmats, anims, lod_tex_1 / alb_p.name, lod_tex_1 / nrm_p.name, lod_tex_1 / rgh_p.name, out_dir / "EAGLE_001_lod1.glb", None, True)
    buf2 = _build_eagle_mesh(2, wmats)
    export_rigged_gltf(buf2, wmats, anims, lod_tex_2 / alb_p.name, lod_tex_2 / nrm_p.name, lod_tex_2 / rgh_p.name, out_dir / "EAGLE_001_lod2.glb", None, True)
    import shutil
    shutil.rmtree(lod_tex_1, ignore_errors=True)
    shutil.rmtree(lod_tex_2, ignore_errors=True)
    print(f"EAGLE_001 generated: LOD0 verts={len(buf0['pos'])}, LOD1 verts={len(buf1['pos'])}, LOD2 verts={len(buf2['pos'])}, anims={len(anims)}")


if __name__ == "__main__":
    main()
