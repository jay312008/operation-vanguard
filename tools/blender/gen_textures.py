#!/usr/bin/env python3
"""Generate realistic seamless PBR textures (albedo, normal, roughness) and alpha-cutout
grass/foliage cards for Blender modeling and Godot 3D terrain/props."""
import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = "assets/blender_studio/textures"
os.makedirs(OUT, exist_ok=True)


def tileable_fbm(size: int, octaves: int = 6, base_freq: int = 4, seed: int = 0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 0.5
    freq = base_freq
    for _ in range(octaves):
        grid = rng.random((freq, freq), dtype=np.float32)
        # Periodic bilinear/bicubic upsampling via PIL on padded tile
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


def height_to_normal(h: np.ndarray, strength: float = 3.0) -> Image.Image:
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nz = np.ones_like(h)
    nx = -dx
    ny = -dy
    ln = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    rgb = np.stack([(nx / ln) * 0.5 + 0.5, (ny / ln) * 0.5 + 0.5, (nz / ln) * 0.5 + 0.5], axis=-1)
    return Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def save_pbr(name: str, rgb: np.ndarray, height: np.ndarray, rough: np.ndarray, normal_strength: float = 3.5):
    Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB").save(
        os.path.join(OUT, f"{name}_diff.jpg"), quality=88
    )
    height_to_normal(height, normal_strength).save(
        os.path.join(OUT, f"{name}_nor.jpg"), quality=86
    )
    Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L").save(
        os.path.join(OUT, f"{name}_rough.jpg"), quality=84
    )


def gen_real_grass_ground(size: int = 512):
    n1 = tileable_fbm(size, 6, 4, seed=11)
    n2 = tileable_fbm(size, 5, 16, seed=23)
    blades = tileable_fbm(size, 4, 64, seed=37)
    # Multi-tone natural meadow grass: deep green, olive, sunlit yellow-green, soil flecks
    c_deep = np.array([0.13, 0.24, 0.08])
    c_mid = np.array([0.23, 0.36, 0.13])
    c_dry = np.array([0.42, 0.40, 0.19])
    c_soil = np.array([0.24, 0.19, 0.13])

    rgb = (
        c_deep[None, None, :] * (1.0 - n1[:, :, None])
        + c_mid[None, None, :] * n1[:, :, None]
    )
    dry_mask = np.clip((n2 - 0.55) * 2.2, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - dry_mask * 0.55) + c_dry[None, None, :] * (dry_mask * 0.55)
    soil_mask = np.clip((0.28 - n1) * 3.5, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - soil_mask * 0.5) + c_soil[None, None, :] * (soil_mask * 0.5)
    # Crisp micro blade texture
    rgb *= (0.78 + 0.42 * blades[:, :, None])
    h = 0.35 * n1 + 0.25 * n2 + 0.40 * blades
    rough = np.clip(0.78 + 0.18 * (1.0 - blades), 0.65, 0.98)
    save_pbr("grass_ground", rgb, h, rough, normal_strength=4.5)


def gen_alpha_grass_blades(size: int = 512):
    """Real alpha-cutout grass blade tuft texture for 3D grass clumps."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(101)
    # Draw 58 overlapping organic tapered blades from bottom to top
    for i in range(58):
        bx = rng.uniform(size * 0.08, size * 0.92)
        bw = rng.uniform(5.0, 13.0)
        bh = rng.uniform(size * 0.42, size * 0.94)
        lean = rng.uniform(-size * 0.18, size * 0.18)
        curve = rng.uniform(-size * 0.08, size * 0.08)
        # Blade color variation: darker earthy green at base, bright olive/sunlit at tip
        tint = rng.uniform(-0.08, 0.10)
        dry = rng.random() < 0.18
        segs = 10
        for s in range(segs):
            t0 = s / segs
            t1 = (s + 1) / segs
            y0 = size - t0 * bh
            y1 = size - t1 * bh
            x0 = bx + lean * (t0 ** 1.4) + curve * math.sin(t0 * math.pi)
            x1 = bx + lean * (t1 ** 1.4) + curve * math.sin(t1 * math.pi)
            w0 = bw * (1.0 - t0 * 0.92)
            w1 = bw * (1.0 - t1 * 0.92)
            if dry:
                r = int(np.clip((0.36 + 0.30 * t0 + tint) * 255, 20, 240))
                g = int(np.clip((0.33 + 0.27 * t0 + tint) * 255, 20, 240))
                b = int(np.clip((0.14 + 0.10 * t0) * 255, 10, 180))
            else:
                r = int(np.clip((0.10 + 0.22 * t0 + tint) * 255, 15, 220))
                g = int(np.clip((0.20 + 0.34 * t0 + tint) * 255, 30, 240))
                b = int(np.clip((0.06 + 0.09 * t0) * 255, 10, 140))
            poly = [(x0 - w0, y0), (x0 + w0, y0), (x1 + w1, y1), (x1 - w1, y1)]
            draw.polygon(poly, fill=(r, g, b, 255))
    img.save(os.path.join(OUT, "grass_blades_albedo.png"))


def gen_foliage_leaves(size: int = 512):
    """Alpha-cutout tree branch & leaf cluster card for realistic 3D trees."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rng = np.random.default_rng(202)
    # Central woody stem + sub-twigs
    cx = size // 2
    draw.line([(cx, size - 8), (cx, int(size * 0.15))], fill=(72, 52, 34, 255), width=10)
    for k in range(6):
        sy = int(size * (0.25 + k * 0.11))
        side = -1 if k % 2 == 0 else 1
        ex = int(cx + side * size * rng.uniform(0.24, 0.42))
        ey = int(sy - size * rng.uniform(0.08, 0.18))
        draw.line([(cx, sy), (ex, ey)], fill=(78, 56, 36, 255), width=6)
    # Dense overlapping leaf clusters
    for _ in range(180):
        lx = rng.uniform(size * 0.12, size * 0.88)
        ly = rng.uniform(size * 0.08, size * 0.86)
        dist = math.hypot((lx - cx) / (size * 0.45), (ly - size * 0.48) / (size * 0.45))
        if dist > 1.05:
            continue
        ang = rng.uniform(0, math.tau)
        rx = rng.uniform(16, 34)
        ry = rng.uniform(9, 18)
        pts = []
        for a in range(8):
            th = a * math.tau / 8.0
            px = rx * math.cos(th)
            py = ry * math.sin(th)
            pts.append((lx + px * math.cos(ang) - py * math.sin(ang), ly + px * math.sin(ang) + py * math.cos(ang)))
        shade = rng.uniform(0.65, 1.15)
        col = (
            int(np.clip(58 * shade, 20, 180)),
            int(np.clip(102 * shade, 35, 210)),
            int(np.clip(42 * shade, 15, 140)),
            255,
        )
        draw.polygon(pts, fill=col)
    img.save(os.path.join(OUT, "foliage_leaves.png"))


def gen_concrete_wall(size: int = 512):
    n1 = tileable_fbm(size, 6, 4, seed=41)
    n2 = tileable_fbm(size, 5, 16, seed=42)
    # Concrete architectural panels + horizontal seam lines + vertical rain grime
    yy, xx = np.mgrid[0:size, 0:size]
    seam = ((yy % 128 < 3) | (xx % 256 < 3)).astype(np.float32)
    grime = tileable_fbm(size, 4, 8, seed=43)
    base = np.array([0.58, 0.55, 0.50])
    rgb = base[None, None, :] * (0.78 + 0.30 * n1[:, :, None] + 0.14 * n2[:, :, None])
    rgb *= (1.0 - 0.38 * seam[:, :, None])
    rgb *= (1.0 - 0.18 * grime[:, :, None])
    h = 0.5 * n1 + 0.35 * n2 - 0.35 * seam
    rough = np.clip(0.75 + 0.2 * n2, 0.6, 0.96)
    save_pbr("wall_concrete", rgb, h, rough, normal_strength=4.0)


def gen_armor_metal(size: int = 512):
    n1 = tileable_fbm(size, 5, 8, seed=51)
    n2 = tileable_fbm(size, 4, 32, seed=52)
    yy, xx = np.mgrid[0:size, 0:size]
    panel = ((yy % 128 < 2) | (xx % 128 < 2)).astype(np.float32)
    # Military desert-olive tactical paint
    base = np.array([0.36, 0.35, 0.27])
    rgb = base[None, None, :] * (0.82 + 0.28 * n1[:, :, None])
    scratches = np.clip((n2 - 0.72) * 3.5, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - scratches * 0.4) + np.array([0.62, 0.63, 0.65])[None, None, :] * (scratches * 0.4)
    rgb *= (1.0 - 0.30 * panel[:, :, None])
    h = 0.4 * n1 + 0.3 * n2 - 0.3 * panel
    rough = np.clip(0.55 - 0.25 * scratches[:, :, 0] + 0.15 * n1, 0.22, 0.85)
    save_pbr("armor_metal", rgb, h, rough, normal_strength=3.0)


def gen_asphalt_road(size: int = 512):
    n1 = tileable_fbm(size, 6, 8, seed=61)
    grit = tileable_fbm(size, 4, 64, seed=62)
    base = np.array([0.16, 0.165, 0.17])
    rgb = base[None, None, :] * (0.75 + 0.45 * n1[:, :, None] + 0.25 * grit[:, :, None])
    h = 0.4 * n1 + 0.6 * grit
    rough = np.clip(0.80 + 0.15 * grit, 0.65, 0.96)
    save_pbr("road_asphalt", rgb, h, rough, normal_strength=4.0)


def gen_bark(size: int = 512):
    # Vertically stretched noise for realistic tree bark furrows
    n = tileable_fbm(size, 6, 8, seed=71)
    yy, xx = np.mgrid[0:size, 0:size]
    furrow = 0.5 + 0.5 * np.sin((xx / size) * math.tau * 14.0 + n * 5.0)
    h = 0.55 * furrow + 0.45 * n
    c_dark = np.array([0.18, 0.13, 0.09])
    c_light = np.array([0.34, 0.27, 0.20])
    rgb = c_dark[None, None, :] * (1.0 - h[:, :, None]) + c_light[None, None, :] * h[:, :, None]
    rough = np.clip(0.85 + 0.12 * (1.0 - h), 0.72, 0.98)
    save_pbr("tree_bark", rgb, h, rough, normal_strength=5.5)


def gen_alpine_snow(size: int = 512):
    n1 = tileable_fbm(size, 6, 4, seed=81)
    n2 = tileable_fbm(size, 5, 24, seed=82)
    c_snow = np.array([0.88, 0.92, 0.97])
    c_ice = np.array([0.66, 0.75, 0.86])
    rgb = c_ice[None, None, :] * (1.0 - n1[:, :, None]) + c_snow[None, None, :] * n1[:, :, None]
    rgb *= (0.92 + 0.12 * n2[:, :, None])
    h = 0.65 * n1 + 0.35 * n2
    rough = np.clip(0.55 + 0.35 * n2, 0.35, 0.92)
    save_pbr("alpine_snow", rgb, h, rough, normal_strength=3.0)


def gen_cliff_rock(size: int = 512):
    n1 = tileable_fbm(size, 6, 6, seed=91)
    n2 = tileable_fbm(size, 5, 20, seed=92)
    h = 0.6 * n1 + 0.4 * n2
    c0 = np.array([0.24, 0.22, 0.20])
    c1 = np.array([0.46, 0.43, 0.38])
    rgb = c0[None, None, :] * (1.0 - h[:, :, None]) + c1[None, None, :] * h[:, :, None]
    rough = np.clip(0.82 + 0.14 * (1.0 - n2), 0.68, 0.98)
    save_pbr("cliff_rock", rgb, h, rough, normal_strength=5.5)


if __name__ == "__main__":
    gen_real_grass_ground()
    gen_alpha_grass_blades()
    gen_foliage_leaves()
    gen_concrete_wall()
    gen_armor_metal()
    gen_asphalt_road()
    gen_bark()
    gen_alpine_snow()
    gen_cliff_rock()
    print("Generated all PBR textures in", OUT)
