#!/usr/bin/env python3
# Makes the macOS icon of the flasher from the iOS icon: a rounded tile of 824 pixels in a canvas
# of 1024, with a soft shadow below, in the ten sizes macOS asks for. Needs Pillow. No arguments.
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
ICONSET = ROOT / "Mac/Assets.xcassets/AppIcon.appiconset"

CANVAS, TILE, RADIUS = 1024, 824, 185
SHADOW_OFFSET, SHADOW_BLUR, SHADOW_ALPHA = 10, 20, 0.30
POINTS = [16, 32, 128, 256, 512]
SCALE = 4  # The outline is drawn four times larger and scaled down, which smooths its edge.


def tile_mask():
    """The tile as a mask. Its corners are superellipses, which bend in gradually as Apple's corners do
    and pass through the same point on the diagonal as a circle of RADIUS."""
    side = TILE * SCALE
    reach = RADIUS * 1.28 * SCALE  # how far along each edge the corner extends
    power = 2.667
    steps = 96
    quarter = []
    for i in range(steps + 1):
        t = i / steps
        # Along the top right corner, from the top edge to the right edge.
        x = t ** (1 / power)
        y = (1 - t) ** (1 / power)
        quarter.append((side - reach + reach * x, reach - reach * y))
    outline = list(quarter)
    outline += [(x, side - y) for x, y in reversed(quarter)]
    outline += [(side - x, side - y) for x, y in quarter]
    outline += [(side - x, y) for x, y in reversed(quarter)]
    big = Image.new("L", (side, side), 0)
    ImageDraw.Draw(big).polygon(outline, fill=255)
    return big.resize((TILE, TILE), Image.LANCZOS)


def master():
    mask = tile_mask()
    inset = (CANVAS - TILE) // 2
    art = Image.open(SOURCE).convert("RGB").resize((TILE, TILE), Image.LANCZOS)

    shadow_shape = Image.new("L", (CANVAS, CANVAS), 0)
    shadow_shape.paste(mask, (inset, inset + SHADOW_OFFSET))
    shadow_shape = shadow_shape.filter(ImageFilter.GaussianBlur(SHADOW_BLUR / 2))
    shadow = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    shadow.putalpha(shadow_shape.point(lambda v: round(v * SHADOW_ALPHA)))

    tile = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    tile.paste(art, (inset, inset))
    placed = Image.new("L", (CANVAS, CANVAS), 0)
    placed.paste(mask, (inset, inset))
    tile.putalpha(placed)
    return Image.alpha_composite(shadow, tile)


def main():
    ICONSET.mkdir(parents=True, exist_ok=True)
    for old in ICONSET.glob("icon_*.png"):
        old.unlink()
    icon = master()
    images = []
    for points in POINTS:
        for scale in (1, 2):
            pixels = points * scale
            name = f"icon_{points}x{points}" + ("@2x" if scale == 2 else "") + ".png"
            picture = icon if pixels == CANVAS else icon.resize((pixels, pixels), Image.LANCZOS)
            picture.save(ICONSET / name, optimize=True)
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{points}x{points}"})
    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    (ICONSET / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    print(f"Wrote {len(images)} pictures to {ICONSET.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
