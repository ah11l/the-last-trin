"""Generate original, tileable stylized surface textures used by THE LAST TRAIN."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1] / "assets" / "generated"
ROOT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(314159)


def tile_noise(size: int, coarse: int = 48) -> np.ndarray:
    small = rng.normal(0, 1, (coarse, coarse)).astype(np.float32)
    small_img = Image.fromarray(
        np.uint8(np.clip(small * 32 + 128, 0, 255)), "L"
    ).resize((size, size), Image.Resampling.BICUBIC)
    large = np.asarray(small_img).astype(np.float32)
    micro = rng.normal(0, 1, (size, size)).astype(np.float32) * 8.0
    return (large - 128.0) / 32.0 + micro / 8.0


def save_normal_from_image(image: Image.Image, out_path: Path, strength: float = 5.5) -> None:
    gray = np.asarray(image.convert("L")).astype(np.float32) / 255.0
    dx = (np.roll(gray, -1, axis=1) - np.roll(gray, 1, axis=1)) * strength
    dy = (np.roll(gray, -1, axis=0) - np.roll(gray, 1, axis=0)) * strength
    nx, ny, nz = -dx, -dy, np.ones_like(gray)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack(
        ((nx / norm + 1.0) * 127.5, (ny / norm + 1.0) * 127.5, (nz / norm + 1.0) * 127.5),
        axis=-1,
    )
    Image.fromarray(np.uint8(np.clip(normal, 0, 255)), "RGB").save(out_path, optimize=True)


def make_surface(
    name: str,
    base: tuple[int, int, int],
    size: int = 1024,
    coarse: int = 50,
    fine_strength: float = 8.0,
    scratches: bool = False,
    bands: bool = False,
    vertical_grooves: bool = False,
    tile_grid: int = 0,
    panel_seams: bool = False,
    skip_if_exists: bool = False,
) -> None:
    albedo_path = ROOT / f"{name}.png"
    normal_path = ROOT / f"{name}_normal.png"
    if skip_if_exists and albedo_path.is_file() and normal_path.is_file():
        return

    n = tile_noise(size, coarse)
    yy, xx = np.mgrid[0:size, 0:size]
    detail = rng.normal(0, fine_strength, (size, size)).astype(np.float32)
    if bands:
        detail += np.sin(yy * 0.20 + np.sin(yy * 0.017) * 3.0) * 5.0
    if vertical_grooves:
        detail += np.sin(xx * 0.24 + np.sin(yy * 0.03) * 2.5) * 9.0
    h = n * 7.0 + detail
    rgb = np.zeros((size, size, 3), dtype=np.float32)
    for c, b in enumerate(base):
        rgb[:, :, c] = b + h * (0.85 if c == 0 else 1.0) + rng.normal(0, 1.7, (size, size))
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    image = Image.fromarray(rgb, "RGB")
    draw = ImageDraw.Draw(image, "RGBA")

    if tile_grid > 0:
        step = size // tile_grid
        for g in range(0, size, step):
            draw.line((0, g, size, g), fill=(8, 12, 20, 145), width=3)
            draw.line((g, 0, g, size), fill=(8, 12, 20, 145), width=3)
            draw.line((0, (g + 2) % size, size, (g + 2) % size), fill=(90, 130, 165, 38), width=1)

    if panel_seams:
        for step_y in range(0, size, size // 4):
            draw.line((0, step_y, size, step_y), fill=(20, 12, 6, 150), width=3)
        for step_x in range(0, size, size // 4):
            draw.line((step_x, 0, step_x, size), fill=(20, 12, 6, 125), width=2)
            for step_y in range(0, size, size // 4):
                for ox, oy in [(10, 10), (size // 4 - 10, 10), (10, size // 4 - 10), (size // 4 - 10, size // 4 - 10)]:
                    rx, ry = (step_x + ox) % size, (step_y + oy) % size
                    draw.ellipse((rx - 3, ry - 3, rx + 3, ry + 3), fill=(165, 118, 65, 130))

    if scratches:
        count = 280 if size >= 1024 else 140
        for _ in range(count):
            x = int(rng.integers(0, size))
            y = int(rng.integers(0, size))
            length = int(rng.integers(4, 64 if size >= 1024 else 40))
            shade = int(rng.integers(80, 180))
            alpha = int(rng.integers(12, 42))
            draw.line((x, y, (x + length) % size, y + int(rng.integers(-2, 3))), fill=(shade, shade, shade + 12, alpha), width=1)

    image.save(albedo_path, optimize=True)
    save_normal_from_image(image, normal_path)


if __name__ == "__main__":
    make_surface("platform_stone", (22, 30, 48), size=1024, coarse=44, fine_strength=5, scratches=True, skip_if_exists=True)
    make_surface("train_enamel", (16, 24, 44), size=1024, coarse=64, fine_strength=3, scratches=True, bands=True, skip_if_exists=True)
    make_surface("weathered_steel", (42, 51, 70), size=1024, coarse=58, fine_strength=7, scratches=True, bands=True, skip_if_exists=True)
    make_surface("sleeper_wood", (38, 31, 35), size=1024, coarse=24, fine_strength=10, scratches=False, bands=True, skip_if_exists=True)
    make_surface("signal_bronze", (91, 49, 27), size=1024, coarse=36, fine_strength=8, scratches=True, skip_if_exists=True)

    make_surface("forest_bark", (20, 34, 38), size=512, coarse=28, fine_strength=9, vertical_grooves=True)
    make_surface("drowned_tile", (22, 44, 62), size=512, coarse=36, fine_strength=4, scratches=True, tile_grid=8)
    make_surface("clockwork_brass", (104, 64, 30), size=512, coarse=40, fine_strength=5, scratches=True, panel_seams=True)
    make_surface("mirror_slate", (22, 24, 42), size=512, coarse=32, fine_strength=3, scratches=True, bands=True)
    print(f"Texture suite ready in {ROOT}")
