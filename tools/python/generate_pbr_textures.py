#!/usr/bin/env python3
"""Generate seamless, tileable original PBR textures for DARJEELING 3D.

Produces compact 512x512 albedo, normal, roughness, and emission maps under
game/assets/textures/ so the world has realistic asphalt, Himalayan slate stone
retaining walls, weathered colonial stucco with window grids, corrugated GI tin
roofs, lush mountain turf, and Mall Road flagstones — with zero external
copyrighted imagery.
"""
from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "assets" / "textures"
SIZE = 512


def tileable_noise(seed: int, scale: int = 8) -> np.ndarray:
    """Generate smooth tileable 2D value noise in [0, 1]."""
    rng = np.random.default_rng(seed)
    grid = rng.random((scale, scale), dtype=np.float32)
    # Periodic upsampling via FFT-free bilinear wrap
    y = np.linspace(0, scale, SIZE, endpoint=False)
    x = np.linspace(0, scale, SIZE, endpoint=False)
    yi = np.floor(y).astype(int) % scale
    xi = np.floor(x).astype(int) % scale
    yf = (y - np.floor(y)).reshape(-1, 1)
    xf = (x - np.floor(x)).reshape(1, -1)
    # Smoothstep
    yf = yf * yf * (3.0 - 2.0 * yf)
    xf = xf * xf * (3.0 - 2.0 * xf)
    y1 = (yi + 1) % scale
    x1 = (xi + 1) % scale
    c00 = grid[np.ix_(yi, xi)]
    c10 = grid[np.ix_(yi, x1)]
    c01 = grid[np.ix_(y1, xi)]
    c11 = grid[np.ix_(y1, x1)]
    top = c00 * (1.0 - xf) + c10 * xf
    bot = c01 * (1.0 - xf) + c11 * xf
    return top * (1.0 - yf) + bot * yf


def fbm(seed: int, octaves=(4, 8, 16, 32, 64)) -> np.ndarray:
    acc = np.zeros((SIZE, SIZE), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    for i, sc in enumerate(octaves):
        acc += tileable_noise(seed + i * 17, sc) * amp
        norm += amp
        amp *= 0.5
    return acc / norm


def height_to_normal(height: np.ndarray, strength: float = 2.6) -> Image.Image:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    rgb = np.stack([(nx / length * 0.5 + 0.5), (ny / length * 0.5 + 0.5), (nz / length * 0.5 + 0.5)], axis=-1)
    return Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def save_rgb(arr: np.ndarray, name: str) -> None:
    Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="RGB").save(OUT / name, optimize=True)


def make_asphalt() -> None:
    n_macro = fbm(101, (4, 8, 16))
    n_grit = fbm(202, (32, 64, 128))
    rng = np.random.default_rng(303)
    speck = rng.normal(0.0, 0.045, (SIZE, SIZE)).astype(np.float32)

    # Tire track wear along U (center of 2-lane ribbon is 0.5, tracks at ~0.22, 0.36, 0.64, 0.78)
    u = np.linspace(0.0, 1.0, SIZE, endpoint=False).reshape(1, -1)
    wear = (
        np.exp(-((u - 0.24) / 0.07) ** 2)
        + np.exp(-((u - 0.38) / 0.06) ** 2)
        + np.exp(-((u - 0.62) / 0.06) ** 2)
        + np.exp(-((u - 0.76) / 0.07) ** 2)
    ) * 0.055
    edge_dirt = (np.exp(-((u - 0.0) / 0.06) ** 2) + np.exp(-((u - 1.0) / 0.06) ** 2)) * 0.14

    base = 0.165 + (n_macro - 0.5) * 0.06 + (n_grit - 0.5) * 0.08 + speck - wear
    r = base + edge_dirt * 0.55
    g = base + edge_dirt * 0.48
    b = base * 1.04 + edge_dirt * 0.32
    save_rgb(np.stack([r, g, b], axis=-1), "asphalt_albedo.png")

    h = n_grit * 0.7 + n_macro * 0.3 + speck * 0.5
    height_to_normal(h, 3.0).save(OUT / "asphalt_normal.png", optimize=True)


def make_stone_wall() -> None:
    """Himalayan gneiss/slate coursed retaining wall masonry with mossy joints."""
    h_img = Image.new("L", (SIZE, SIZE), 40)
    a_img = Image.new("RGB", (SIZE, SIZE), (58, 56, 52))
    dh = ImageDraw.Draw(h_img)
    da = ImageDraw.Draw(a_img)
    rng = np.random.default_rng(404)

    rows = 8
    rh = SIZE // rows
    for row in range(rows):
        y0 = row * rh + 3
        y1 = (row + 1) * rh - 3
        x = -(row % 2) * 38
        while x < SIZE:
            bw = int(rng.integers(64, 118))
            shade = int(rng.integers(108, 178))
            warm = int(rng.integers(-10, 14))
            moss = rng.random() < 0.25
            col = (
                int(np.clip(shade + warm - (18 if moss else 0), 50, 210)),
                int(np.clip(shade + (10 if moss else 0), 55, 215)),
                int(np.clip(shade - 6 - (20 if moss else 0), 48, 200)),
            )
            hval = int(rng.integers(150, 235))
            for ox in (0, SIZE):
                if x + ox + bw >= 0 and x + ox < SIZE:
                    da.rounded_rectangle([x + ox + 2, y0, x + ox + bw - 2, y1], radius=5, fill=col)
                    dh.rounded_rectangle([x + ox + 2, y0, x + ox + bw - 2, y1], radius=5, fill=hval)
            x += bw

    h_arr = np.asarray(h_img.filter(ImageFilter.GaussianBlur(1.4)), dtype=np.float32) / 255.0
    a_arr = np.asarray(a_img, dtype=np.float32) / 255.0
    n = fbm(405, (8, 16, 32, 64))
    a_arr = a_arr * (0.82 + 0.36 * n[:, :, None])
    # Subtle moss band near lower section
    v = np.linspace(0.0, 1.0, SIZE).reshape(-1, 1)
    moss_mask = np.clip((v - 0.55) * 1.4, 0.0, 0.5) * np.clip((n - 0.38) * 2.2, 0.0, 1.0)
    a_arr[:, :, 0] *= (1.0 - moss_mask * 0.45)
    a_arr[:, :, 1] = np.clip(a_arr[:, :, 1] + moss_mask * 0.14, 0.0, 1.0)
    a_arr[:, :, 2] *= (1.0 - moss_mask * 0.50)

    save_rgb(a_arr, "stone_wall_albedo.png")
    height_to_normal(h_arr + (n - 0.5) * 0.25, 4.5).save(OUT / "stone_wall_normal.png", optimize=True)


def make_facade_windows() -> None:
    """Neutral stucco plaster with multi-story Himalayan wooden-framed windows & night emission."""
    n = fbm(505, (4, 8, 16, 32))
    # White-neutral albedo so material vertex/albedo tint produces all 6 Darjeeling paint colors!
    base = 0.86 + (n - 0.5) * 0.14
    albedo = np.stack([base, base * 0.99, base * 0.97], axis=-1)
    height = 0.65 + (n - 0.5) * 0.12
    emission = np.zeros((SIZE, SIZE, 3), dtype=np.float32)

    a_img = Image.fromarray(np.clip(albedo * 255.0, 0, 255).astype(np.uint8))
    h_img = Image.fromarray(np.clip(height * 255.0, 0, 255).astype(np.uint8))
    e_img = Image.fromarray(np.zeros((SIZE, SIZE, 3), dtype=np.uint8))
    da = ImageDraw.Draw(a_img)
    dh = ImageDraw.Draw(h_img)
    de = ImageDraw.Draw(e_img)
    rng = np.random.default_rng(606)

    # 2 stories tall x 3 windows wide per tile (~6m x 6m)
    stories = 2
    cols = 3
    sh = SIZE // stories
    cw = SIZE // cols
    for s in range(stories):
        y_band = s * sh
        # Concrete floor cornice ledge
        da.rectangle([0, y_band + sh - 16, SIZE, y_band + sh - 4], fill=(178, 174, 166))
        dh.rectangle([0, y_band + sh - 16, SIZE, y_band + sh - 4], fill=228)
        for c in range(cols):
            cx = c * cw + cw // 2
            cy = y_band + sh // 2 - 10
            ww, wh = 68, 92
            x0, y0, x1, y1 = cx - ww // 2, cy - wh // 2, cx + ww // 2, cy + wh // 2
            # Outer timber frame
            da.rectangle([x0 - 8, y0 - 8, x1 + 8, y1 + 8], fill=(92, 64, 46))
            dh.rectangle([x0 - 8, y0 - 8, x1 + 8, y1 + 8], fill=215)
            # Dark recessed glass panes
            da.rectangle([x0, y0, x1, y1], fill=(38, 52, 64))
            dh.rectangle([x0, y0, x1, y1], fill=70)
            # Window mullion crossbars
            da.rectangle([cx - 3, y0, cx + 3, y1], fill=(225, 220, 208))
            da.rectangle([x0, cy - 3, x1, cy + 3], fill=(225, 220, 208))
            # Warm lit interior window mask (night mode!)
            if rng.random() < 0.62:
                glow = int(rng.integers(190, 255))
                de.rectangle([x0 + 3, y0 + 3, x1 - 3, y1 - 3], fill=(glow, int(glow * 0.78), int(glow * 0.44)))
                de.rectangle([cx - 3, y0, cx + 3, y1], fill=(0, 0, 0))
                de.rectangle([x0, cy - 3, x1, cy + 3], fill=(0, 0, 0))
            # Subtle sill
            da.rectangle([x0 - 12, y1 + 6, x1 + 12, y1 + 16], fill=(165, 160, 152))
            dh.rectangle([x0 - 12, y1 + 6, x1 + 12, y1 + 16], fill=242)

    a_img.save(OUT / "facade_windows_albedo.png", optimize=True)
    h_arr = np.asarray(h_img.filter(ImageFilter.GaussianBlur(1.0)), dtype=np.float32) / 255.0
    height_to_normal(h_arr, 3.6).save(OUT / "facade_windows_normal.png", optimize=True)
    e_img.save(OUT / "facade_windows_emission.png", optimize=True)


def make_tin_roof() -> None:
    """Corrugated galvanized iron sheet roof texture (neutral albedo tinted per roof)."""
    u = np.linspace(0.0, 1.0, SIZE, endpoint=False).reshape(1, -1)
    v = np.linspace(0.0, 1.0, SIZE, endpoint=False).reshape(-1, 1)
    ribs = np.sin(u * 2.0 * np.pi * 24.0) * 0.5 + 0.5
    seams = ((np.abs(v - 0.5) < 0.012) | (v < 0.012)).astype(np.float32)
    n = fbm(707, (8, 16, 32))
    val = 0.74 + ribs * 0.16 + (n - 0.5) * 0.12 - seams * 0.15
    save_rgb(np.stack([val, val, val * 1.01], axis=-1), "tin_roof_albedo.png")
    height_to_normal(ribs * 0.7 + n * 0.2 - seams * 0.3, 4.2).save(OUT / "tin_roof_normal.png", optimize=True)


def make_terrain_grass() -> None:
    """Himalayan mossy grass & pine soil detail (blended with slope vertex colors)."""
    n1 = fbm(808, (8, 16, 32, 64))
    n2 = fbm(809, (32, 64, 128))
    val = 0.78 + (n1 - 0.5) * 0.22 + (n2 - 0.5) * 0.16
    save_rgb(np.stack([val * 0.96, val * 1.02, val * 0.90], axis=-1), "terrain_detail_albedo.png")
    height_to_normal(n1 * 0.55 + n2 * 0.45, 2.8).save(OUT / "terrain_detail_normal.png", optimize=True)


def make_cobble() -> None:
    """Mall Road / Chowrasta pedestrian stone flagstones."""
    a_img = Image.new("RGB", (SIZE, SIZE), (105, 100, 92))
    h_img = Image.new("L", (SIZE, SIZE), 60)
    da = ImageDraw.Draw(a_img)
    dh = ImageDraw.Draw(h_img)
    rng = np.random.default_rng(909)
    rows = 8
    cols = 6
    rh = SIZE // rows
    cw = SIZE // cols
    for r in range(rows):
        off = (r % 2) * (cw // 2)
        for c in range(-1, cols + 1):
            x0 = c * cw + off + 3
            y0 = r * rh + 3
            x1 = x0 + cw - 6
            y1 = y0 + rh - 6
            sh = int(rng.integers(135, 192))
            col = (sh + 6, sh + 2, sh - 6)
            da.rounded_rectangle([x0, y0, x1, y1], radius=4, fill=col)
            dh.rounded_rectangle([x0, y0, x1, y1], radius=4, fill=int(rng.integers(170, 235)))
    n = fbm(910, (8, 16, 32))
    a_arr = np.asarray(a_img, dtype=np.float32) / 255.0 * (0.85 + 0.30 * n[:, :, None])
    save_rgb(a_arr, "cobble_albedo.png")
    h_arr = np.asarray(h_img.filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float32) / 255.0
    height_to_normal(h_arr, 3.8).save(OUT / "cobble_normal.png", optimize=True)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    make_asphalt()
    make_stone_wall()
    make_facade_windows()
    make_tin_roof()
    make_terrain_grass()
    make_cobble()
    total = sum(f.stat().st_size for f in OUT.glob("*.png"))
    print(f"Generated {len(list(OUT.glob('*.png')))} PBR textures in {OUT} ({total / 1e6:.2f} MB)")


if __name__ == "__main__":
    main()
