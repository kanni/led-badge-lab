"""The screens to draw. Edit this file and run wire.py again; each screen is a list of zones, top to bottom."""
from wire import area, drawer, keys, knobs, send, tabbar, text, tiles

COLUMNS = 3
TABS = ["Create", "Library", "Live", "Settings"]
LAYERS = [("2  3D  Cube", "on top"), ("1  PATTERN  Plasma", "")]
PRESET = dict(zone="preset", widths={"◀": "0 0 36px", "▶": "0 0 36px", "RANDOM": "0 0 64px", "UNDO": "0 0 50px"})
BADGE = area("BADGE: the result, all layers", 96, zone="badge")


def pattern(display):
    return [
        area("SCOPE: picture of the pattern, draw the curve", display, zone="instrument"),
        keys(["∿", "△", "◿", "⊓", "⊔", "⦧", "SMOOTH"], picked="∿"),
        knobs(["SHAPE", "SIZE", "AMOUNT", "SPEED", "ANGLE"], zone=""),
        keys(["MIRROR", "TWIST", "RIPPLE", "PULSE", "INVERT", "OUTPUT", "SHADES"], height=40),
        keys(["◀", "Plasma", "▶", "RANDOM", "UNDO"], **PRESET),
    ]


def solid(display):
    return [
        area("3D VIEW: drag to turn the shape", display, zone="instrument"),
        keys(["SPIN", "SWING", "TUMBLE", "WOBBLE", "BREATHE", "→"], picked="SPIN"),
        knobs(["SHAPE", "SIZE", "COPIES", "SPEED", "ROLL"], zone=""),
        keys(["MIRROR", "TWIST", "RIPPLE", "PULSE", "INVERT", "OUTPUT"], height=40),
        keys(["◀", "Cube", "▶", "RANDOM", "UNDO"], **PRESET),
    ]


SCREENS = [
    ("Main", "Drawer closed: its tab sticks out under the badge", [
        BADGE, drawer(LAYERS, is_open=False), *pattern(230),
        text("Plasma · 6.7 s loop · 5% lit"),
        tabbar(TABS, "Create", centre="SEND"),
    ]),
    ("Solid", "Drawer open (the default): pattern layer picked", [
        BADGE, drawer(LAYERS, picked="1  PATTERN  Plasma"), *pattern(150),
        text("Layer 1 of 2 · Plasma · 6.7 s loop"),
        tabbar(TABS, "Create", centre="SEND"),
    ]),
    ("Text", "Pick the other layer: its instrument takes over", [
        BADGE, drawer(LAYERS, picked="2  3D  Cube"), *solid(150),
        text("Layer 2 of 2 · Cube · 6.7 s loop"),
        tabbar(TABS, "Create", centre="SEND"),
    ]),
    ("Detail", "For comparison: SEND as its own row, plain tab bar", [
        BADGE, drawer(LAYERS, picked="1  PATTERN  Plasma"), *pattern(96),
        send("Layer 1 of 2 · Plasma · 6.7 s loop"),
        tabbar(TABS, "Create"),
    ]),
    ("Look", "Library tab: SEND sends what the badge shows", [
        area("BADGE: the design you tapped", 96, zone="badge"),
        keys(["MY DESIGNS", "PATTERN", "3D", "TEXT"], picked="MY DESIGNS", zone="lists"),
        tiles(12, picked=1),
        text("Cube and hello · 3 layers · 6.7 s loop"),
        tabbar(TABS, "Library", centre="SEND"),
    ]),
    ("Mix", "Live tab: the middle key becomes START / STOP", [
        area("BADGE: what the badge shows right now", 96, zone="badge"),
        area("CAMERA: drag to move, pinch to zoom", 230, zone="instrument"),
        keys(["CAMERA", "SUBTITLES", "DOOM", "FLIP", "FREEZE"], picked="CAMERA"),
        knobs(["ZOOM", "BRIGHT", "CONTRAST", "SHADES"], zone=""),
        keys(["AUTO", "DITHER", "INVERT", "MIRROR"], height=40),
        text("Press the badge's Bluetooth button, then START."),
        tabbar(TABS, "Live", centre="START"),
    ]),
]
