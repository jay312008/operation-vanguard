#!/usr/bin/env python3
"""Generate rich, realistic, balanced-exposure PBR textures for scratch-built studio buildings
and terrain (no washed-out whites, natural earthy tones, crisp normal/roughness detail)."""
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


def save_pbr(name: str, rgb: np.ndarray, height: np.ndarray, rough: np.ndarray, strength: float = 4.0):
    Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB").save(
        os.path.join(OUT, f"{name}_diff.jpg"), quality=88
    )
    height_to_normal(height, strength).save(os.path.join(OUT, f"{name}_nor.jpg"), quality=86)
    Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L").save(
        os.path.join(OUT, f"{name}_rough.jpg"), quality=84
    )


def gen_brick_masonry(size: int = 512):
    """Weathered warm tactical brick / cinderblock masonry."""
    n1 = tileable_fbm(size, 5, 8, seed=111)
    n2 = tileable_fbm(size, 4, 32, seed=112)
    yy, xx = np.mgrid[0:size, 0:size]
    row = yy // 32
    offset = (row % 2) * 32
    mortar = ((yy % 32 < 3) | (((xx + offset) % 64) < 3)).astype(np.float32)
    brick_var = tileable_fbm(size, 3, 16, seed=113)
    c_brick = np.array([0.46, 0.31, 0.23])
    c_mortar = np.array([0.36, 0.34, 0.31])
    rgb = c_brick[None, None, :] * (0.76 + 0.36 * n1[:, :, None] + 0.16 * brick_var[:, :, None])
    rgb = rgb * (1.0 - mortar[:, :, None]) + c_mortar[None, None, :] * mortar[:, :, None]
    rgb *= (0.88 + 0.20 * n2[:, :, None])
    h = (1.0 - mortar) * (0.55 + 0.35 * n1 + 0.15 * n2) + mortar * 0.15
    rough = np.clip(0.80 + 0.16 * mortar + 0.08 * (1.0 - n2), 0.65, 0.98)
    save_pbr("brick_masonry", rgb, h, rough, 5.0)


def gen_corrugated_steel(size: int = 512):
    """Industrial olive-slate corrugated metal siding for military warehouses & barracks."""
    n1 = tileable_fbm(size, 5, 8, seed=121)
    n2 = tileable_fbm(size, 4, 32, seed=122)
    yy, xx = np.mgrid[0:size, 0:size]
    rib = 0.5 + 0.5 * np.sin((xx / size) * math.tau * 24.0)
    rust = np.clip((n1 - 0.66) * 3.0, 0.0, 1.0)[:, :, None]
    c_metal = np.array([0.23, 0.27, 0.24])
    c_rust = np.array([0.38, 0.20, 0.11])
    rgb = c_metal[None, None, :] * (0.75 + 0.32 * rib[:, :, None] + 0.15 * n2[:, :, None])
    rgb = rgb * (1.0 - rust * 0.65) + c_rust[None, None, :] * (rust * 0.65)
    h = 0.65 * rib + 0.25 * n1 + 0.10 * n2
    rough = np.clip(0.42 + 0.45 * rust[:, :, 0] + 0.14 * n2, 0.28, 0.95)
    save_pbr("corrugated_steel", rgb, h, rough, 5.5)


def gen_warm_stucco(size: int = 512):
    """Rich weathered sandstone/stucco plaster (natural mid-tone, never blown-out white)."""
    n1 = tileable_fbm(size, 6, 4, seed=131)
    n2 = tileable_fbm(size, 5, 24, seed=132)
    c_base = np.array([0.52, 0.45, 0.36])
    c_stain = np.array([0.32, 0.27, 0.21])
    stain = np.clip((0.40 - n1) * 2.2, 0.0, 1.0)[:, :, None]
    rgb = c_base[None, None, :] * (0.82 + 0.28 * n1[:, :, None] + 0.14 * n2[:, :, None])
    rgb = rgb * (1.0 - stain * 0.45) + c_stain[None, None, :] * (stain * 0.45)
    h = 0.45 * n1 + 0.55 * n2
    rough = np.clip(0.84 + 0.12 * n2, 0.72, 0.98)
    save_pbr("warm_stucco", rgb, h, rough, 4.0)


def gen_rich_meadow_grass(size: int = 512):
    """Lush, deeply detailed natural meadow grass ground PBR (rich emerald/olive, zero flat color)."""
    n1 = tileable_fbm(size, 6, 4, seed=141)
    n2 = tileable_fbm(size, 5, 16, seed=142)
    blades = tileable_fbm(size, 4, 64, seed=143)
    c_deep = np.array([0.09, 0.20, 0.06])
    c_lush = np.array([0.17, 0.31, 0.10])
    c_olive = np.array([0.28, 0.32, 0.13])
    c_earth = np.array([0.21, 0.16, 0.10])
    rgb = c_deep[None, None, :] * (1.0 - n1[:, :, None]) + c_lush[None, None, :] * n1[:, :, None]
    olive_m = np.clip((n2 - 0.52) * 2.2, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - olive_m * 0.5) + c_olive[None, None, :] * (olive_m * 0.5)
    earth_m = np.clip((0.24 - n1) * 4.0, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - earth_m * 0.55) + c_earth[None, None, :] * (earth_m * 0.55)
    rgb *= (0.76 + 0.46 * blades[:, :, None])
    h = 0.3 * n1 + 0.3 * n2 + 0.4 * blades
    rough = np.clip(0.80 + 0.16 * (1.0 - blades), 0.68, 0.98)
    save_pbr("grass_ground", rgb, h, rough, 4.5)


def gen_mountain_rock(size: int = 512):
    """Stratified dark-slate mountain cliff rock PBR (natural contrast, not beige)."""
    n1 = tileable_fbm(size, 6, 4, seed=151)
    n2 = tileable_fbm(size, 5, 20, seed=152)
    yy, xx = np.mgrid[0:size, 0:size]
    strata = 0.5 + 0.5 * np.sin((yy / size) * math.tau * 7.0 + n1 * 4.5)
    h = 0.45 * strata + 0.35 * n1 + 0.20 * n2
    c_dark = np.array([0.16, 0.17, 0.18])
    c_mid = np.array([0.32, 0.31, 0.29])
    c_moss = np.array([0.19, 0.25, 0.15])
    rgb = c_dark[None, None, :] * (1.0 - h[:, :, None]) + c_mid[None, None, :] * h[:, :, None]
    moss = np.clip((n2 - 0.65) * 2.5, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - moss * 0.35) + c_moss[None, None, :] * (moss * 0.35)
    rough = np.clip(0.82 + 0.15 * (1.0 - n2), 0.68, 0.98)
    save_pbr("cliff_rock", rgb, h, rough, 6.0)


if __name__ == "__main__":
    gen_brick_masonry()
    gen_corrugated_steel()
    gen_warm_stucco()
    gen_rich_meadow_grass()
    gen_mountain_rock()
    print("Studio architectural PBR textures generated.")
