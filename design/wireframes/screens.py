"""The screens to draw. Edit this file and run wire.py again; each screen is a list of zones, top to bottom."""
from wire import area, bar, group, keys, knobs, send, sheet, stack, tabs, text, tiles

COLUMNS = 4
TABS = ["Create", "Library", "Live", "Settings"]
LAYERS = [("2  TEXT  “HI”", "on top"), ("1  PATTERN  Plasma", "")]
PRESET = dict(zone="preset", widths={"◀": "0 0 36px", "▶": "0 0 36px", "RANDOM": "0 0 64px", "UNDO": "0 0 50px"})

# Each kind of layer is its own instrument, laid out its own way. These are today's panels.
PATTERN = [
    area("SCOPE: picture of the pattern, draw the curve", 200, zone="instrument"),
    keys(["∿", "△", "◿", "⊓", "⊔", "⦧", "SMOOTH"], picked="∿"),
    knobs(["SHAPE", "SIZE", "AMOUNT", "SPEED", "ANGLE"], zone=""),
    keys(["MIRROR", "TWIST", "RIPPLE", "PULSE", "INVERT", "OUTPUT", "SHADES"], height=40),
    keys(["◀", "Plasma", "▶", "RANDOM", "UNDO"], **PRESET),
]
SOLID = [
    area("3D VIEW: drag to turn the shape", 200, zone="instrument"),
    keys(["SPIN", "SWING", "TUMBLE", "WOBBLE", "BREATHE", "→"], picked="SPIN"),
    knobs(["SHAPE", "SIZE", "COPIES", "SPEED", "ROLL"], zone=""),
    keys(["MIRROR", "TWIST", "RIPPLE", "PULSE", "INVERT", "OUTPUT"], height=40),
    keys(["◀", "Cube", "▶", "RANDOM", "UNDO"], **PRESET),
]
WORDS = [
    area("TEXT: type here, see the frame the badge shows", 200, zone="instrument"),
    keys(["STILL", "SCROLL", "WORDS", "ROLL UP", "TYPE", "→"], picked="SCROLL"),
    knobs(["FONT", "LAYOUT", "SPACING", "SPEED"], zone=""),
    keys(["INVERT", "ALL FONTS"], height=40),
    keys(["◀", "Headline", "▶", "RANDOM", "UNDO"], **PRESET),
]


def badge(note=""):
    return area("BADGE: the result, all layers", 96, zone="badge", note=note)


SCREENS = [
    ("Main", "A. Today's panel, one LAYERS key", [
        badge(), *PATTERN,
        send("Plasma · 6.7 s loop · 5% lit", beside=["LAYERS  2"]),
        tabs(TABS, "Create"),
    ]),
    ("Solid", "A. LAYERS opens the pile", [
        badge(),
        area("instrument of the selected layer, dimmed", 120, zone="instrument"),
        sheet("LAYERS", [
            stack(LAYERS, picked="1  PATTERN  Plasma", zone=""),
            text("Front layer on top. Tap a layer to play its instrument. Drag ≡ to reorder, eye hides it, swipe to delete. Tap the blend word to change it."),
            keys(["PATTERN", "3D", "TEXT"], zone="", height=54),
            text("ADD LAYER asks only this: which instrument."),
        ]),
    ]),
    ("Text", "B. The pile is always under the badge", [
        badge(),
        stack(LAYERS, picked="1  PATTERN  Plasma", height=34, add=False),
        *[p.replace("height: 200px", "height: 124px") for p in PATTERN],
        send("Plasma · 6.7 s loop · 5% lit", beside=["+ LAYER"]),
        tabs(TABS, "Create"),
    ]),
    ("Detail", "C. Tap the badge and it fans out into its layers", [
        badge(note="tap to close"),
        stack(LAYERS, picked="1  PATTERN  Plasma"),
        area("the instrument stays below, dimmed", 150, zone="instrument"),
        text("Closed, the screen is exactly today's panel. The badge carries a small “2 layers” mark."),
        send("Plasma · 6.7 s loop · 5% lit"),
        tabs(TABS, "Create"),
    ]),
    ("Look", "Pattern layer: its own instrument", [
        badge(), *PATTERN, send("Layer 1 of 2 · Plasma", beside=["LAYERS  2"]), tabs(TABS, "Create")]),
    ("Mix", "3D layer: its own instrument", [
        badge(), *SOLID, send("Layer 2 of 2 · Cube", beside=["LAYERS  2"]), tabs(TABS, "Create")]),
    ("Browse", "Text layer: its own instrument", [
        badge(), *WORDS, send("Layer 2 of 2 · Headline", beside=["LAYERS  2"]), tabs(TABS, "Create")]),
]
