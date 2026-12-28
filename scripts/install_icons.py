#!/usr/bin/env python3
"""Puts the six app icons and their small pictures for the settings into the asset catalog. Needs Pillow.

Usage: scripts/install_icons.py yellow.png red.png green.png blue.png purple.png white.png
Each file is 1024 x 1024 pixels, RGB without transparency. Yellow is the main icon.
The names belong to App/Sources/Model/AppIconChoice.swift.
"""
import json
import shutil
import sys
from pathlib import Path

from PIL import Image

NAMES = ["Yellow", "Red", "Green", "Blue", "Purple", "White"]
SIZE, PREVIEW = 1024, 180
ASSETS = Path(__file__).resolve().parent.parent / "App/Assets.xcassets"


def make_set(folder, image):
    folder.mkdir(exist_ok=True)
    contents = {"images": [image], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


if len(sys.argv) != len(NAMES) + 1:
    sys.exit(__doc__)
files = [Path(name) for name in sys.argv[1:]]

# Check all of them first, so that a bad file does not leave half of the icons replaced.
for file in files:
    with Image.open(file) as img:
        img.load()
        if img.format != "PNG" or img.size != (SIZE, SIZE) or img.mode != "RGB" or "transparency" in img.info:
            sys.exit(f"{file} must be a PNG of {SIZE} x {SIZE} pixels, RGB without transparency."
                     f" It is {img.format}, {img.size[0]} x {img.size[1]}, {img.mode}.")

for name, file in zip(NAMES, files):
    icon = ASSETS / ("AppIcon.appiconset" if name == "Yellow" else f"AppIcon-{name}.appiconset")
    make_set(icon, {"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": f"{SIZE}x{SIZE}"})
    if file.resolve() != (icon / "icon-1024.png").resolve():
        shutil.copyfile(file, icon / "icon-1024.png")

    preview = ASSETS / f"IconPreview-{name}.imageset"
    make_set(preview, {"filename": "preview.png", "idiom": "universal"})
    with Image.open(file) as img:
        small = img.resize((PREVIEW, PREVIEW), Image.LANCZOS)
        small.save(preview / "preview.png", optimize=True, icc_profile=img.info.get("icc_profile"))
    print(f"{name}: {icon.name}, {preview.name}")
