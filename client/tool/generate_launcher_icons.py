"""Generate ThemeShift Android launcher icons (dev tool, requires Pillow).

Run from the client directory: python tool/generate_launcher_icons.py
The generated PNGs are checked in; this script only exists for reproducibility.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "android" / "app" / "src" / "main" / "res"
SCALE = 4

LEGACY_SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
FOREGROUND_SIZES = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}


def draw_arrows(image: Image.Image) -> None:
    draw = ImageDraw.Draw(image)
    size = image.width
    width = max(2, round(size * 0.082))
    radius = width / 2
    strokes = [
        [(0.29, 0.40), (0.69, 0.40)],
        [(0.59, 0.30), (0.69, 0.40), (0.59, 0.50)],
        [(0.71, 0.60), (0.31, 0.60)],
        [(0.41, 0.50), (0.31, 0.60), (0.41, 0.70)],
    ]
    for stroke in strokes:
        points = [(round(x * size), round(y * size)) for x, y in stroke]
        draw.line(points, fill=(255, 255, 255, 255), width=width, joint="curve")
        for px, py in (points[0], points[-1]):
            draw.ellipse((px - radius, py - radius, px + radius, py + radius), fill=(255, 255, 255, 255))


def gradient(size: int) -> Image.Image:
    top = (27, 140, 255)
    bottom = (7, 91, 209)
    image = Image.new("RGBA", (size, size))
    pixels = image.load()
    for y in range(size):
        t = y / max(1, size - 1)
        color = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(size):
            pixels[x, y] = color
    return image


def legacy_icon(target: int) -> Image.Image:
    size = target * SCALE
    background = gradient(size)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=round(size * 0.23), fill=255
    )
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    icon.paste(background, (0, 0), mask)
    draw_arrows(icon)
    return icon.resize((target, target), Image.Resampling.LANCZOS)


def foreground_icon(target: int) -> Image.Image:
    size = target * SCALE
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw_arrows(icon)
    return icon.resize((target, target), Image.Resampling.LANCZOS)


def main() -> None:
    for density, size in LEGACY_SIZES.items():
        directory = RES / f"mipmap-{density}"
        directory.mkdir(parents=True, exist_ok=True)
        legacy_icon(size).save(directory / "ic_launcher.png", optimize=True)
    for density, size in FOREGROUND_SIZES.items():
        directory = RES / f"mipmap-{density}"
        directory.mkdir(parents=True, exist_ok=True)
        foreground_icon(size).save(directory / "ic_launcher_foreground.png", optimize=True)
    print("Generated ThemeShift launcher icons.")


if __name__ == "__main__":
    main()
