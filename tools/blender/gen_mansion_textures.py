#!/usr/bin/env python3
"""Generate rich, realistic PBR textures for the luxury enterable Mansion Estate:
  - Carrara veined marble tiles (foyer, kitchen, fountain)
  - Warm polished walnut hardwood parquet (living room, dining, bedrooms)
  - Luxury cream/ivory limestone stucco & wainscoted plaster walls
  - Rich dark mahogany furniture wood
  - Tufted cognac leather upholstery
  - Ornate crimson & gold woven Persian rug
  - Dressed courtyard limestone & dark slate roof tiles
  - Framed oil landscape artwork
"""
import os
import math
import numpy as np
from PIL import Image, ImageDraw

OUT = "assets/blender_studio/textures"
os.makedirs(OUT, exist_ok=True)


def tileable_fbm(size: int, octaves: int = 6, base_freq: int = 4, seed: int = 0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 0.5
    freq = base_freq
    for _ in range(octaves):
        grid = rng.random((freq, freq), dtype=np.float32)
        pad = np.pad(grid, 1, mode="wrap")
        im = Image.fromarray((pad * 255.0).astype(np.uint8), mode="L")
        up = im.resize((size + 2 * (size // freq), size + 2 * (size // freq)), Image.Resampling.BICUBIC)
        off = size // freq
        arr = np.asarray(up, dtype=np.float32)[off : off + size, off : off + size] / 255.0
        acc += arr * amp
        amp *= 0.5
        freq = min(size, freq * 2)
    acc -= acc.min()
    if acc.max() > 1e-5:
        acc /= acc.max()
    return acc


def height_to_normal(h: np.ndarray, strength: float = 3.5) -> Image.Image:
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nz = np.ones_like(h)
    nx, ny = -dx, -dy
    ln = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    rgb = np.stack([(nx / ln) * 0.5 + 0.5, (ny / ln) * 0.5 + 0.5, (nz / ln) * 0.5 + 0.5], axis=-1)
    return Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def save_pbr(name: str, rgb: np.ndarray, height: np.ndarray, rough: np.ndarray, strength: float = 3.5):
    Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB").save(
        os.path.join(OUT, f"{name}_diff.jpg"), quality=88
    )
    height_to_normal(height, strength).save(os.path.join(OUT, f"{name}_nor.jpg"), quality=86)
    Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L").save(
        os.path.join(OUT, f"{name}_rough.jpg"), quality=84
    )


def gen_marble_floor(size: int = 512):
    n1 = tileable_fbm(size, 6, 4, seed=201)
    n2 = tileable_fbm(size, 5, 12, seed=202)
    yy, xx = np.mgrid[0:size, 0:size]
    # Organic marble veins using domain-warped sine ridges
    vein = np.abs(np.sin((xx / size * 3.0 + yy / size * 2.0 + n1 * 2.8 + n2 * 0.9) * math.pi))
    vein_mask = np.clip(1.0 - vein * 4.2, 0.0, 1.0)
    grout = ((yy % 128 < 2) | (xx % 128 < 2)).astype(np.float32)
    c_marble = np.array([0.82, 0.80, 0.76])
    c_vein = np.array([0.46, 0.44, 0.42])
    c_grout = np.array([0.38, 0.36, 0.33])
    rgb = c_marble[None, None, :] * (0.92 + 0.12 * n1[:, :, None])
    rgb = rgb * (1.0 - vein_mask[:, :, None] * 0.65) + c_vein[None, None, :] * (vein_mask[:, :, None] * 0.65)
    rgb = rgb * (1.0 - grout[:, :, None]) + c_grout[None, None, :] * grout[:, :, None]
    h = 0.6 + 0.08 * n2 - 0.35 * grout
    rough = np.clip(0.18 + 0.14 * vein_mask + 0.55 * grout, 0.12, 0.85)
    save_pbr("mansion_marble", rgb, h, rough, 2.5)


def gen_hardwood_floor(size: int = 512):
    n1 = tileable_fbm(size, 6, 8, seed=211)
    yy, xx = np.mgrid[0:size, 0:size]
    plank_row = yy // 32
    plank_off = (plank_row % 3) * 170
    plank_id = ((xx + plank_off) // 256) + plank_row * 7
    # Subtle per-plank color variation
    rng = np.random.default_rng(212)
    lut = rng.uniform(0.84, 1.14, size=512).astype(np.float32)
    pvar = lut[plank_id % 512]
    seam = ((yy % 32 < 2) | (((xx + plank_off) % 256) < 2)).astype(np.float32)
    grain = 0.5 + 0.5 * np.sin((yy / size) * math.tau * 36.0 + n1 * 7.5)
    c_wood = np.array([0.39, 0.24, 0.13])
    rgb = c_wood[None, None, :] * pvar[:, :, None] * (0.78 + 0.32 * grain[:, :, None])
    rgb *= (1.0 - 0.55 * seam[:, :, None])
    h = 0.55 + 0.2 * grain - 0.45 * seam
    rough = np.clip(0.32 + 0.18 * (1.0 - grain) + 0.45 * seam, 0.22, 0.88)
    save_pbr("mansion_hardwood", rgb, h, rough, 3.5)


def gen_mahogany_wood(size: int = 512):
    n1 = tileable_fbm(size, 5, 6, seed=221)
    yy, xx = np.mgrid[0:size, 0:size]
    grain = 0.5 + 0.5 * np.sin((xx / size) * math.tau * 18.0 + n1 * 6.5)
    c0 = np.array([0.20, 0.10, 0.06])
    c1 = np.array([0.34, 0.18, 0.10])
    rgb = c0[None, None, :] * (1.0 - grain[:, :, None]) + c1[None, None, :] * grain[:, :, None]
    rough = np.clip(0.28 + 0.16 * (1.0 - grain), 0.20, 0.55)
    save_pbr("mansion_mahogany", rgb, 0.5 + 0.25 * grain, rough, 2.5)


def gen_tufted_leather(size: int = 512):
    n1 = tileable_fbm(size, 5, 16, seed=231)
    yy, xx = np.mgrid[0:size, 0:size]
    # Diamond tufting dimples
    u = ((xx + yy) % 64) / 64.0 - 0.5
    v = ((xx - yy) % 64) / 64.0 - 0.5
    pillow = np.clip(1.0 - (u * u + v * v) * 3.4, 0.0, 1.0)
    crease = (np.abs(u) > 0.45) | (np.abs(v) > 0.45)
    c_leather = np.array([0.34, 0.18, 0.10])
    rgb = c_leather[None, None, :] * (0.72 + 0.38 * pillow[:, :, None] + 0.12 * n1[:, :, None])
    rgb *= np.where(crease[:, :, None], 0.55, 1.0)
    h = 0.25 + 0.65 * pillow + 0.10 * n1
    rough = np.clip(0.36 + 0.22 * (1.0 - pillow) + 0.08 * n1, 0.25, 0.72)
    save_pbr("mansion_leather", rgb, h, rough, 4.5)


def gen_mansion_plaster(size: int = 512):
    n1 = tileable_fbm(size, 6, 4, seed=241)
    n2 = tileable_fbm(size, 4, 24, seed=242)
    yy, xx = np.mgrid[0:size, 0:size]
    # Architectural ashlar limestone courses
    course = ((yy % 128 < 2) | (((xx + (yy // 128) * 128) % 256) < 2)).astype(np.float32)
    c_cream = np.array([0.70, 0.66, 0.58])
    rgb = c_cream[None, None, :] * (0.88 + 0.18 * n1[:, :, None] + 0.08 * n2[:, :, None])
    rgb *= (1.0 - 0.22 * course[:, :, None])
    h = 0.55 + 0.25 * n1 + 0.15 * n2 - 0.28 * course
    rough = np.clip(0.76 + 0.14 * n2, 0.62, 0.94)
    save_pbr("mansion_plaster", rgb, h, rough, 3.2)


def gen_slate_roof(size: int = 512):
    n1 = tileable_fbm(size, 5, 10, seed=251)
    yy, xx = np.mgrid[0:size, 0:size]
    row = yy // 32
    off = (row % 2) * 32
    shingle = ((yy % 32 < 3) | (((xx + off) % 64) < 2)).astype(np.float32)
    grad = (yy % 32) / 32.0
    c_slate = np.array([0.16, 0.18, 0.21])
    rgb = c_slate[None, None, :] * (0.76 + 0.28 * grad[:, :, None] + 0.20 * n1[:, :, None])
    rgb *= (1.0 - 0.45 * shingle[:, :, None])
    h = 0.3 + 0.5 * grad - 0.25 * shingle
    rough = np.clip(0.68 + 0.18 * n1, 0.50, 0.92)
    save_pbr("mansion_roof", rgb, h, rough, 4.8)


def gen_persian_rug(size: int = 512):
    """Ornate crimson, navy, and gold woven Persian carpet."""
    img = Image.new("RGB", (size, size), (112, 24, 24))
    draw = ImageDraw.Draw(img)
    # Multi-layered decorative borders
    borders = [
        (10, (192, 154, 72)),
        (24, (24, 38, 66)),
        (46, (192, 154, 72)),
        (56, (124, 28, 28)),
        (78, (212, 174, 88)),
        (86, (108, 22, 24)),
    ]
    for pad, col in borders:
        draw.rectangle([pad, pad, size - pad, size - pad], fill=col)
    # Border motif medallions
    for i in range(16):
        t = int(34 + i * ((size - 68) / 15.0))
        for (cx, cy) in [(t, 35), (t, size - 35), (35, t), (size - 35, t)]:
            draw.polygon([(cx, cy - 8), (cx + 8, cy), (cx, cy + 8), (cx - 8, cy)], fill=(208, 168, 82))
    # Central ornate medallion
    cx, cy = size // 2, size // 2
    draw.polygon([(cx, cy - 115), (cx + 95, cy), (cx, cy + 115), (cx - 95, cy)], fill=(24, 38, 66), outline=(218, 178, 92))
    draw.polygon([(cx, cy - 82), (cx + 68, cy), (cx, cy + 82), (cx - 68, cy)], fill=(196, 156, 74))
    draw.polygon([(cx, cy - 52), (cx + 42, cy), (cx, cy + 52), (cx - 42, cy)], fill=(118, 26, 26))
    draw.ellipse([cx - 22, cy - 22, cx + 22, cy + 22], fill=(218, 182, 98))
    # Add woven fabric grain
    arr = np.asarray(img, dtype=np.float32) / 255.0
    weave = tileable_fbm(size, 4, 64, seed=261)
    arr = np.clip(arr * (0.82 + 0.30 * weave[:, :, None]), 0.0, 1.0)
    save_pbr("mansion_rug", arr, weave, np.full((size, size), 0.90, dtype=np.float32), 2.2)


def gen_painting(size: int = 256):
    """Framed classical sunset mountain & lake oil painting for mansion walls."""
    img = Image.new("RGB", (size, size), (42, 66, 98))
    draw = ImageDraw.Draw(img)
    for y in range(size):
        t = y / size
        if t < 0.55:
            r = int(52 + 170 * (t / 0.55))
            g = int(76 + 98 * (t / 0.55))
            b = int(124 - 24 * (t / 0.55))
        else:
            r = int(34 + 38 * ((1.0 - t) / 0.45))
            g = int(58 + 36 * ((1.0 - t) / 0.45))
            b = int(72 + 28 * ((1.0 - t) / 0.45))
        draw.line([(0, y), (size, y)], fill=(r, g, b))
    # Sun & mountain silhouettes
    draw.ellipse([155, 78, 195, 118], fill=(246, 218, 140))
    draw.polygon([(0, 145), (58, 86), (118, 134), (186, 94), (256, 140), (256, 160), (0, 160)], fill=(38, 48, 62))
    draw.polygon([(0, 165), (90, 138), (150, 162), (256, 146), (256, 256), (0, 256)], fill=(28, 52, 34))
    img.save(os.path.join(OUT, "mansion_painting_diff.jpg"), quality=90)


if __name__ == "__main__":
    gen_marble_floor()
    gen_hardwood_floor()
    gen_mahogany_wood()
    gen_tufted_leather()
    gen_mansion_plaster()
    gen_slate_roof()
    gen_persian_rug()
    gen_painting()
    print("Generated all luxury mansion PBR textures in", OUT)
