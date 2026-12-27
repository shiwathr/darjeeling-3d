#!/usr/bin/env python3
"""Generate seamless, tileable original PBR textures for DARJEELING 3D.

Produces compact albedo, normal and emission maps, clouds and the snow mountains under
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


def noise(seed: int, beta: float, size: int = SIZE) -> np.ndarray:
    """Tileable natural noise from 0 to 1. A larger beta gives broader, softer shapes."""
    rng = np.random.default_rng(seed)
    f = np.sqrt(np.fft.fftfreq(size)[:, None] ** 2 + np.fft.fftfreq(size)[None, :] ** 2)
    f[0, 0] = 1.0
    spectrum = np.fft.fft2(rng.normal(size=(size, size))) / f ** (beta / 2)
    spectrum[0, 0] = 0
    n = np.fft.ifft2(spectrum).real
    lo, hi = np.percentile(n, [1, 99])
    return np.clip((n - lo) / (hi - lo), 0, 1).astype(np.float32)


def stones(seed: int, rows: int, cols: int, squash: float) -> tuple[np.ndarray, np.ndarray]:
    """Irregular fitted stones that tile: the distance to the nearest joint, and a number for each stone."""
    rng = np.random.default_rng(seed)
    pts = []
    for r in range(rows):
        for c in range(cols):
            pts.append([(c + 0.5 * (r % 2) + rng.uniform(0.2, 0.8)) / cols, (r + rng.uniform(0.3, 0.7)) / rows])
    pts = np.array(pts)
    v, u = np.mgrid[0:SIZE, 0:SIZE] / SIZE
    wob = 0.012
    u = u + (noise(seed + 1, 2.4) - 0.5) * wob
    v = v + (noise(seed + 2, 2.4) - 0.5) * wob
    best = np.full((SIZE, SIZE), 9.0)
    second = best.copy()
    who = np.zeros((SIZE, SIZE), int)
    for i, (x, y) in enumerate(pts):
        dx = (u - x + 0.5) % 1.0 - 0.5
        dy = ((v - y + 0.5) % 1.0 - 0.5) * squash
        d = np.hypot(dx, dy)
        near = d < best
        second = np.where(near, best, np.minimum(second, d))
        who = np.where(near, i, who)
        best = np.where(near, d, best)
    return (second - best).astype(np.float32), who


def make_asphalt() -> None:
    grit = noise(11, 0.3)
    wear = noise(12, 2.6)
    u = np.linspace(0, 1, SIZE, endpoint=False)[None, :]
    tracks = np.exp(-((u - 0.27) / 0.09) ** 2) + np.exp(-((u - 0.73) / 0.09) ** 2)
    grey = 0.40 + (grit - 0.5) * 0.10 + (wear - 0.5) * 0.08 + tracks * 0.025
    crack = np.abs(noise(13, 2.2) - 0.5)
    cracks = np.clip(1 - crack / 0.006, 0, 1) * (noise(14, 3.0) > 0.62)
    grey = grey - cracks * 0.10
    save_rgb(np.dstack([grey * 1.01, grey, grey * 0.985]), "asphalt_albedo.png")
    height_to_normal(grit * 0.25 - cracks * 0.3, 1.2).save(OUT / "asphalt_normal.png", optimize=True)


def make_stone_wall() -> None:
    joint, who = stones(21, 9, 6, 1.7)
    rng = np.random.default_rng(22)
    tone = rng.uniform(0.40, 0.60, who.max() + 1)[who]
    warm = rng.uniform(-0.02, 0.05, who.max() + 1)[who]
    face = tone + (noise(23, 1.8) - 0.5) * 0.16
    edge = np.clip(joint / 0.022, 0, 1)
    base = face * (0.45 + 0.55 * edge)
    rgb = np.dstack([base + warm, base + warm * 0.45, base - warm * 0.4])
    moss = np.clip((noise(24, 2.8) - 0.66) * 3.0, 0, 0.55)[..., None] * (1.15 - 0.5 * edge[..., None])
    rgb = rgb * (1 - moss) + np.array([0.24, 0.29, 0.16]) * moss
    save_rgb(rgb, "stone_wall_albedo.png")
    height_to_normal(np.sqrt(edge) * 0.8 + noise(25, 1.6) * 0.2, 2.6).save(OUT / "stone_wall_normal.png", optimize=True)


def make_cobble() -> None:
    joint, who = stones(31, 10, 8, 1.0)
    tone = np.random.default_rng(32).uniform(0.50, 0.64, who.max() + 1)[who]
    edge = np.clip(joint / 0.014, 0, 1)
    base = (tone + (noise(33, 1.6) - 0.5) * 0.12) * (0.62 + 0.38 * edge)
    save_rgb(np.dstack([base * 1.03, base, base * 0.95]), "cobble_albedo.png")
    height_to_normal(edge * 0.7 + noise(34, 1.4) * 0.2, 1.8).save(OUT / "cobble_normal.png", optimize=True)


def make_gravel() -> None:
    fine = noise(41, 0.8)
    broad = noise(42, 2.6)
    base = 0.62 + (fine - 0.5) * 0.30 + (broad - 0.5) * 0.14
    save_rgb(np.dstack([base * 1.04, base, base * 0.92]), "gravel_albedo.png")


def make_terrain_grass() -> None:
    """Brightness only, around 0.75. The ground's own colour comes from its slope, height and roads."""
    blades = noise(51, 1.0)
    clumps = noise(52, 2.2)
    broad = noise(53, 3.0)
    base = 0.75 + (blades - 0.5) * 0.34 + (clumps - 0.5) * 0.30 + (broad - 0.5) * 0.12
    dry = (clumps - 0.5) * 0.04
    save_rgb(np.dstack([base + dry, base, base - dry - 0.02]), "terrain_detail_albedo.png")


def make_facade_windows() -> None:
    """Four storeys and six windows across, all a little different, so walls do not look stamped."""
    big = SIZE * 2
    rng = np.random.default_rng(61)
    wall = 0.88 + (noise(62, 2.6, big) - 0.5) * 0.10 + (noise(63, 0.8, big) - 0.5) * 0.04
    streaks = np.tile(noise(64, 1.4, big).mean(axis=0) * 0 + noise(65, 2.0, big)[7], (big, 1))
    fall = (np.arange(big)[:, None] % (big // 4)) / (big // 4)
    wall = wall - np.clip(streaks - 0.55, 0, 1) * 0.22 * (1 - fall)
    a = Image.fromarray(np.uint8(np.clip(np.dstack([wall, wall * 0.99, wall * 0.965]), 0, 1) * 255))
    h = Image.new("L", (big, big), 200)
    e = Image.new("RGB", (big, big))
    da, dh, de = ImageDraw.Draw(a), ImageDraw.Draw(h), ImageDraw.Draw(e)
    sh, cw = big // 4, big // 6
    frames = [(236, 232, 222), (112, 82, 60), (92, 116, 104), (236, 232, 222)]
    for r in range(4):
        y = r * sh
        da.rectangle([0, y + sh - 14, big, y + sh - 5], fill=(196, 192, 184))
        da.rectangle([0, y + sh - 5, big, y + sh - 3], fill=(138, 134, 128))
        dh.rectangle([0, y + sh - 14, big, y + sh - 5], fill=232)
        for c in range(6):
            w = int(cw * (0.50 if (r + c) % 5 else 0.62))
            x0 = c * cw + (cw - w) // 2
            y0, y1 = y + int(sh * 0.22), y + int(sh * 0.74)
            frame = frames[(c // 2 + r) % 4]
            da.rectangle([x0 - 7, y0 - 7, x0 + w + 7, y1 + 7], fill=tuple(int(v * 0.72) for v in frame))
            da.rectangle([x0 - 5, y0 - 5, x0 + w + 5, y1 + 5], fill=frame)
            dh.rectangle([x0 - 7, y0 - 7, x0 + w + 7, y1 + 7], fill=222)
            dh.rectangle([x0, y0, x0 + w, y1], fill=120)
            for yy in range(y0, y1 + 1):  # The glass is darker at the top, under the lintel, and shows some sky lower down
                t = (yy - y0) / (y1 - y0)
                k = 0.55 + 0.45 * t if t > 0.10 else 0.35
                da.line([x0, yy, x0 + w, yy], fill=(int(62 * k), int(76 * k), int(88 * k)))
            look = rng.random()
            if look < 0.45:  # Curtains
                cloth = [(176, 160, 138), (150, 84, 74), (120, 140, 150), (196, 188, 172)][rng.integers(4)]
                side = int(w * rng.uniform(0.18, 0.36))
                da.rectangle([x0, y0 + 6, x0 + side, y1], fill=tuple(int(v * 0.62) for v in cloth))
                da.rectangle([x0 + w - side, y0 + 6, x0 + w, y1], fill=tuple(int(v * 0.55) for v in cloth))
            elif look < 0.58:
                da.rectangle([x0, y0 + 4, x0 + w, y0 + int((y1 - y0) * 0.55)], fill=(150, 142, 126))
            if rng.random() < 0.46:
                glow = rng.uniform(0.55, 1.0)
                de.rectangle([x0, y0, x0 + w, y1], fill=(int(255 * glow), int(226 * glow), int(176 * glow)))
            for d, col in ((da, frame), (de, (0, 0, 0))):
                d.rectangle([x0 + w // 2 - 2, y0, x0 + w // 2 + 2, y1], fill=col)
                d.rectangle([x0, y0 + (y1 - y0) // 3 - 2, x0 + w, y0 + (y1 - y0) // 3 + 2], fill=col)
            da.rectangle([x0 - 11, y1 + 7, x0 + w + 11, y1 + 14], fill=(206, 202, 194))
            da.rectangle([x0 - 9, y1 + 15, x0 + w + 9, y1 + 19], fill=(150, 146, 140))
            dh.rectangle([x0 - 11, y1 + 7, x0 + w + 11, y1 + 14], fill=250)
    a.save(OUT / "facade_windows_albedo.png", optimize=True)
    e.save(OUT / "facade_windows_emission.png", optimize=True)
    height_to_normal(np.asarray(h, np.float32) / 255, 2.2).save(OUT / "facade_windows_normal.png", optimize=True)


def make_clouds() -> None:
    """Soft high cloud, seen on a flat layer above the town. Red is how much cloud, green how bright its top is."""
    puffs = noise(71, 3.1) * 0.75 + noise(72, 2.0) * 0.25
    cover = np.clip((puffs - 0.50) / 0.30, 0, 1)
    cover = cover * cover * (3 - 2 * cover)
    light = np.clip(1.0 - (np.roll(puffs, -10, 0) - puffs) * -2.2 - cover * 0.22, 0, 1)
    save_rgb(np.dstack([cover, light, cover]), "clouds.png")


def make_snow_range() -> None:
    """Kanchenjunga and its neighbours as seen from Darjeeling: 120 degrees across and 13 degrees high.
    Red is sunlight on the slope, green is snow (dark rock without it) and blue is where the mountains are."""
    wide, high = 2048, 256
    az = np.radians(np.linspace(-60, 60, wide))
    rng = np.random.default_rng(81)

    def ridged(x: np.ndarray, y: np.ndarray) -> np.ndarray:
        total, amp, freq, prev = 0.0, 0.55, 0.055, 1.0
        for i in range(8):
            n = value_noise(x * freq + i * 17.3, y * freq + i * 9.1, i)
            r = (1.0 - np.abs(n * 2 - 1)) ** 2
            total = total + r * amp * prev
            prev = np.clip(r * 1.6, 0, 1)
            amp, freq = amp * 0.52, freq * 2.07
        return total

    lattice = rng.random((8, 256, 256)).astype(np.float32)

    def value_noise(x: np.ndarray, y: np.ndarray, layer: int) -> np.ndarray:
        xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
        fx, fy = x - xi, y - yi
        fx, fy = fx * fx * fx * (fx * (fx * 6 - 15) + 10), fy * fy * fy * (fy * (fy * 6 - 15) + 10)
        t = lattice[layer]
        g = lambda a, b: t[(yi + b) % 256, (xi + a) % 256]
        return (g(0, 0) * (1 - fx) + g(1, 0) * fx) * (1 - fy) + (g(0, 1) * (1 - fx) + g(1, 1) * fx) * fy

    # Distance in kilometres. Peaks: how far to the side, how far away, height above the town, width
    peaks = [(-34, 78, 3.6, 9), (-19, 74, 5.0, 8), (-9, 73, 5.4, 6), (0, 74, 7.4, 8), (7, 76, 6.6, 6), (19, 74, 5.3, 7), (31, 70, 4.6, 7), (50, 74, 3.7, 10), (-56, 78, 3.0, 11), (74, 80, 3.0, 12), (-80, 82, 2.8, 12)]

    def height(x: np.ndarray, y: np.ndarray) -> np.ndarray:
        h = np.full_like(x, 0.5)
        for px, py, ph, pw in peaks:
            d = np.hypot((x - px), (y - py) * 1.2) / pw
            h = np.maximum(h, ph * np.exp(-(d ** 1.25) * 0.85))
        return h * (0.50 + 0.72 * ridged(x + 90, y + 40)) + 0.5 * ridged(x * 3 + 300, y * 3 + 200)

    best = np.full(wide, -1.0)
    light = np.zeros((high, wide), np.float32)
    snow = np.zeros((high, wide), np.float32)
    mask = np.zeros((high, wide), np.float32)
    top = 0.118  # Tangent of the highest angle in the picture
    for dist in np.arange(58, 92, 0.07):
        x, y = np.sin(az) * dist, np.cos(az) * dist
        h = height(x, y)
        e = 0.05
        nx, ny = (height(x + e, y) - h) / e, (height(x, y + e) - h) / e
        length = np.sqrt(nx * nx + ny * ny + 1)
        lit = np.clip((-nx * 0.62 + ny * 0.45 + 0.62) / length / 0.9, 0, 1)
        steep = np.hypot(nx, ny)
        white = np.clip((h - 1.2) / 1.2, 0, 1) * np.clip(1.9 - steep * 0.62, 0.15, 1)
        angle = h / dist / top
        seen = angle > best
        rows = np.clip((1 - angle) * high, 0, high - 1)
        prev = np.clip((1 - np.maximum(best, 0)) * high, 0, high)
        for c in np.nonzero(seen)[0]:
            a, b = int(rows[c]), int(np.ceil(prev[c]))
            light[a:b, c], snow[a:b, c], mask[a:b, c] = lit[c], white[c], 1
        best = np.maximum(best, angle)
    out = np.dstack([light, snow, mask])
    Image.fromarray(np.uint8(out * 255)).filter(ImageFilter.GaussianBlur(0.6)).save(OUT / "snow_range.png", optimize=True)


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


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    make_asphalt()
    make_stone_wall()
    make_facade_windows()
    make_tin_roof()
    make_terrain_grass()
    make_cobble()
    make_gravel()
    make_clouds()
    make_snow_range()
    total = sum(f.stat().st_size for f in OUT.glob("*.png"))
    print(f"Generated {len(list(OUT.glob('*.png')))} PBR textures in {OUT} ({total / 1e6:.2f} MB)")


if __name__ == "__main__":
    main()
