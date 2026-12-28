#!/usr/bin/env python3
"""Draws the app icon: a black badge with a red LED wave on orange. Needs Pillow."""
import math
from pathlib import Path

from PIL import Image, ImageDraw

SIZE, SCALE = 1024, 3
COLS, ROWS = 15, 9
OUT = Path(__file__).resolve().parent.parent / "App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

s = SIZE * SCALE
img = Image.new("RGB", (s, s), "#ff6a2b")
d = ImageDraw.Draw(img)
x0, y0, x1, y1 = 92, 232, 932, 792
d.rounded_rectangle([v * SCALE for v in (x0, y0, x1, y1)], radius=84 * SCALE, fill="#121212")
pitch = 52
left = (SIZE - (COLS - 1) * pitch) / 2
top = (y0 + y1) / 2 - (ROWS - 1) * pitch / 2
for c in range(COLS):
    wave = (ROWS - 1) / 2 - 3.3 * math.sin(2 * math.pi * c / (COLS - 1))
    for r in range(ROWS):
        on = abs(r - wave) < 1.05
        radius = 22 if on else 13
        cx, cy = left + c * pitch, top + r * pitch
        d.ellipse([v * SCALE for v in (cx - radius, cy - radius, cx + radius, cy + radius)],
                  fill="#ff3b30" if on else "#2b2b2b")
img.resize((SIZE, SIZE), Image.LANCZOS).save(OUT)
print("Wrote", OUT)
