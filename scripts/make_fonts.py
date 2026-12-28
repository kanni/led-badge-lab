#!/usr/bin/env python3
"""Turns open pixel fonts into the bitmaps in App/Sources/Engine/FontData.swift.

Only needed to add or change a font. Needs: pip install freetype-py fonttools brotli
Usage: scripts/make_fonts.py <folder>
The folder holds, unpacked:
  npm/<name>/package/...   the npm packages @fontsource/<name> (npm pack @fontsource/tiny5, ...)
  deb/usr/share/fonts/X11  the Debian packages xfonts-base, xfonts-75dpi and xfonts-terminus (dpkg-deb -x)

Each glyph becomes "code:advance:left:columns" in hex, code and columns, and decimal, advance and left.
A column has four hex digits. Bit 0 is four rows below the baseline, bit 4 the row on it.
"""
import io
import pathlib
import sys

import freetype
from fontTools.ttLib import TTFont

BELOW = 4
MONO = freetype.FT_LOAD_RENDER | freetype.FT_LOAD_TARGET_MONO | freetype.FT_LOAD_MONOCHROME

# key, source, size in pixels per em, options
FONTS = [
    ("tiny", "tiny5", 8, {}),
    ("micro", "micro-5", 11, {}),
    ("fixed4", "misc/4x6", 0, {}),
    ("caps", "silkscreen", 8, {}),
    ("sans", "75dpi/helvR08", 0, {}),
    ("sansbold", "75dpi/helvB08", 0, {}),
    ("fixed5", "misc/5x7", 0, {}),
    ("fixed6", "misc/6x10", 0, {}),
    ("console", "misc/ter-u12n_unicode", 0, {}),
    ("dots", "bitcount-single", 10, {}),
    ("arcade", "press-start-2p", 8, {"drop": 1}),
    ("serif", "75dpi/timR10", 0, {}),
    ("serifbold", "75dpi/timB10", 0, {}),
    ("italic", "75dpi/timBI10", 0, {}),
    ("slab", "75dpi/ncenB10", 0, {}),
    ("headline", "75dpi/helvB10", 0, {}),
    ("fixedbold", "misc/7x13B", 0, {}),
    ("poster", "jersey-10", 1400 / 75, {"squash": True}),
]
CODES = [*range(0x20, 0x7F), *range(0xA1, 0xAD), *range(0xAE, 0x180), 0x218, 0x219, 0x21A, 0x21B, 0x1E9E,
         0x2013, 0x2014, 0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2022, 0x2026, 0x20AC, 0x2122]


def faces(root, source, size):
    if "/" in source:
        face = freetype.Face(str(root / "deb/usr/share/fonts/X11" / (source + ".pcf.gz")))
        face.select_size(0)
        return [face]
    result = []
    for part in ("latin", "latin-ext"):
        path = root / "npm" / source / "package/files" / f"{source}-{part}-400-normal.woff2"
        if not path.exists():
            continue
        font = TTFont(path)
        font.flavor = None
        data = io.BytesIO()
        font.save(data)
        data.seek(0)
        face = freetype.Face(data)
        face.set_char_size(round(size * 64), 0, 72, 72)
        result.append(face)
    return result


def glyph(face, code, options):
    face.load_char(chr(code), MONO | (freetype.FT_LOAD_NO_HINTING if face.is_scalable else 0))
    slot, bitmap = face.glyph, face.glyph.bitmap
    dots = set()
    for y in range(bitmap.rows):
        for x in range(bitmap.width):
            if bitmap.buffer[y * bitmap.pitch + x // 8] >> (7 - x % 8) & 1:
                dots.add((x + slot.bitmap_left, slot.bitmap_top - 1 - y - options.get("drop", 0)))
    # A tail of two rows does not fit under capitals of ten rows. Leave out the row between.
    if options.get("squash") and any(y <= -2 for _, y in dots):
        dots = {(x, y + 1 if y <= -2 else y) for x, y in dots if y != -1}
    return round(slot.linearHoriAdvance / 65536) if face.is_scalable else round(slot.advance.x / 64), dots


def main():
    root = pathlib.Path(sys.argv[1])
    out = ["// Made by scripts/make_fonts.py. Do not edit. The fonts and their licences are listed in App/FontLicenses.txt.",
           "", "enum FontData {", "    static let glyphs: [String: String] = ["]
    for key, source, size, options in FONTS:
        parts = []
        for code in CODES:
            for face in faces_of(root, source, size):
                if face.get_char_index(code):
                    advance, dots = glyph(face, code, options)
                    left = min((x for x, _ in dots), default=0)
                    columns = [0] * (max((x for x, _ in dots), default=-1) - left + 1 if dots else 0)
                    for x, y in dots:
                        if -BELOW <= y < 16 - BELOW:
                            columns[x - left] |= 1 << (y + BELOW)
                    parts.append(f"{code:x}:{advance}:{left}:" + "".join(f"{c:04x}" for c in columns))
                    break
        print(key, len(parts))
        out.append(f'        "{key}": "{" ".join(parts)}",')
    out += ["    ]", "}", ""]
    (pathlib.Path(__file__).parent.parent / "App/Sources/Engine/FontData.swift").write_text("\n".join(out))


CACHE = {}


def faces_of(root, source, size):
    if source not in CACHE:
        CACHE[source] = faces(root, source, size)
    return CACHE[source]


main()
