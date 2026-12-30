"""The screens to draw. Edit this file and run wire.py again; each screen is a list of zones, top to bottom."""
from wire import LINE, _box, _zone, area, drawer, keys, knobs, sheet, tabbar, text, tiles

COLUMNS = 4
TABS = ["Create", "Library", "Live", "Settings"]
LAYERS = [("2  3D  Cube", "on top"), ("1  PATTERN  Plasma", "")]
BADGE = area("BADGE: the result, all layers", 96, zone="badge")
NARROW = {"◀": "0 0 34px", "▶": "0 0 34px", "RANDOM": "0 0 62px", "UNDO": "0 0 48px", "MORE": "0 0 48px", "EDIT": "0 0 48px"}


def panel(preset_keys, badge=BADGE, display=190):
    """The Create screen with a pattern layer. Only the preset row and the badge differ between the options."""
    return [
        badge, drawer(LAYERS, is_open=False),
        area("SCOPE: picture of the pattern, draw the curve", display, zone="instrument"),
        keys(["∿", "△", "◿", "⊓", "⊔", "⦧", "SMOOTH"], picked="∿"),
        knobs(["SHAPE", "SIZE", "AMOUNT", "SPEED", "ANGLE"], zone=""),
        keys(["MIRROR", "TWIST", "RIPPLE", "PULSE", "INVERT", "OUTPUT", "SHADES"], height=40),
        keys(preset_keys, zone="preset", widths=NARROW),
        text("Plasma · 6.7 s loop · 5% lit"),
        tabbar(TABS, "Create", centre="SEND"),
    ]


def badge_with_keys():
    """The badge with two small keys in the corners of its frame."""
    corner = lambda label, side: (f'<div style="position: absolute; {side}: 6px; bottom: 6px; width: 46px">{_box(label, 26)}</div>')
    return _zone("badge", f'<div style="position: relative">{_box("BADGE: the result, all layers", 96, fill="#d9d9de")}'
                 f'{corner("KEEP", "left")}{corner("SHARE", "right")}</div>')


SCREENS = [
    ("Main", "Option 1: a MORE key, as in your screenshot", panel(["◀", "Plasma", "▶", "RANDOM", "UNDO", "MORE"])),
    ("Solid", "Option 1: MORE opens a panel sheet of big keys", [
        BADGE,
        area("instrument, dimmed", 150, zone="instrument"),
        sheet("MORE", [
            keys(["KEEP", "SHARE"], zone="", height=64),
            keys(["REDO", "ADVANCED"], zone="", height=64),
            text("KEEP puts the design in the Library. ADVANCED opens the back panel of this layer: functions, LED output, timing."),
        ]),
    ]),
    ("Text", "Option 2: EDIT on the panel, Keep and Share in the Library", panel(["◀", "Plasma", "▶", "RANDOM", "UNDO", "EDIT"])),
    ("Detail", "Option 2: the Library tab carries Keep and Share", [
        area("BADGE: the design you tapped", 96, zone="badge"),
        keys(["MY DESIGNS", "PATTERN", "3D", "TEXT"], picked="MY DESIGNS", zone="lists"),
        keys(["KEEP CURRENT", "SHARE CURRENT", "IMPORT"], zone="actions"),
        tiles(9, picked=1),
        text("EDIT on the panel opens the advanced settings. Redo: hold UNDO."),
        tabbar(TABS, "Library", centre="SEND"),
    ]),
    ("Look", "Option 3: Keep and Share sit on the badge", panel(["◀", "Plasma", "▶", "RANDOM", "UNDO", "EDIT"], badge=badge_with_keys())),
]
