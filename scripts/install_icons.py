#!/usr/bin/env python3
"""Puts the app icons and their small pictures for the settings into the asset catalog. Needs Pillow.

Usage: scripts/install_icons.py Studio=art/grey Fabric=art/fabric Denim=art/denim Olive=art/olive Badge=art/badge
Each design gets the start of its file names. "art/grey" stands for art/grey.png, which is yellow,
and art/grey-red.png, -green, -blue, -purple and -white. A design that is left out stays as it is.
Each file is a PNG of 1024 x 1024 pixels, RGB without transparency.
The names belong to App/Sources/Model/AppIconChoice.swift.
"""
import json
import shutil
import sys
from pathlib import Path

from PIL import Image

DESIGNS = ["Studio", "Fabric", "Denim", "Olive", "Badge"]
COLORS = ["Yellow", "Red", "Green", "Blue", "Purple", "White"]
MAIN = "Studio-Yellow"
SIZE, PREVIEW = 1024, 180
ASSETS = Path(__file__).resolve().parent.parent / "App/Assets.xcassets"


def make_set(folder, image):
    folder.mkdir(exist_ok=True)
    contents = {"images": [image], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def lighter(img):
    """About an eighth of the file size: half the detail and 256 colors, each pixel doubled.

    Alternate icons are only shown at up to about 180 pixels, where the difference can not be seen.
    """
    half = img.resize((SIZE // 2, SIZE // 2), Image.BOX)
    palette = half.quantize(256, method=Image.Quantize.MEDIANCUT, kmeans=3)
    return half.quantize(palette=palette, dither=Image.Dither.FLOYDSTEINBERG).resize((SIZE, SIZE), Image.NEAREST)


sources = dict(argument.partition("=")[::2] for argument in sys.argv[1:])
if not sources or not all(name in DESIGNS and start for name, start in sources.items()):
    sys.exit(__doc__)
files = {f"{design}-{color}": Path(start + ("" if color == "Yellow" else "-" + color.lower()) + ".png")
         for design, start in sources.items() for color in COLORS}

# Check all of them first, so that a bad file does not leave half of the icons replaced.
for file in files.values():
    if not file.is_file():
        sys.exit(f"{file} is missing.")
    with Image.open(file) as img:
        img.load()
        if img.format != "PNG" or img.size != (SIZE, SIZE) or img.mode != "RGB" or "transparency" in img.info:
            sys.exit(f"{file} must be a PNG of {SIZE} x {SIZE} pixels, RGB without transparency."
                     f" It is {img.format}, {img.size[0]} x {img.size[1]}, {img.mode}.")

for name, file in files.items():
    icon = ASSETS / ("AppIcon.appiconset" if name == MAIN else f"AppIcon-{name}.appiconset")
    make_set(icon, {"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": f"{SIZE}x{SIZE}"})
    preview = ASSETS / f"IconPreview-{name}.imageset"
    make_set(preview, {"filename": "preview.png", "idiom": "universal"})
    with Image.open(file) as img:
        profile = img.info.get("icc_profile")
        if name == MAIN:
            shutil.copyfile(file, icon / "icon-1024.png")
        else:
            lighter(img).save(icon / "icon-1024.png", optimize=True, icc_profile=profile)
        img.resize((PREVIEW, PREVIEW), Image.LANCZOS).save(preview / "preview.png", optimize=True, icc_profile=profile)

pictures = list(ASSETS.glob("AppIcon*/*.png")) + list(ASSETS.glob("IconPreview-*/*.png"))
print(f"Installed {len(files)} icons. All {len(pictures)} pictures now take {sum(p.stat().st_size for p in pictures) / 1e6:.1f} MB.")
