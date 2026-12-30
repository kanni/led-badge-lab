"""The screens to draw. Edit this file and run wire.py again; each screen is a list of zones, top to bottom."""
from wire import LINE, _box, _zone, area, drawer, keys, knobs, rail, tabbar, text

COLUMNS = 4
TABS = ["Create", "Library", "Live", "Settings"]
LAYERS = [("3D  Cube", "on top"), ("PATTERN  Plasma", "")]
BADGE = area("BADGE: the result, all layers", 96, zone="badge")
NARROW = {"◀": "0 0 34px", "▶": "0 0 34px", "RANDOM": "0 0 62px", "UNDO": "0 0 48px", "EDIT": "0 0 48px"}


def panel(top, display):
    """The Create screen with a pattern layer. `top` is the badge and whatever hangs under it."""
    return [
        *top,
        area("SCOPE: picture of the pattern, draw the curve", display, zone="instrument"),
        keys(["∿", "△", "◿", "⊓", "⊔", "⦧", "SMOOTH"], picked="∿"),
        knobs(["SHAPE", "SIZE", "AMOUNT", "SPEED", "ANGLE"], zone=""),
        keys(["MIRROR", "TWIST", "RIPPLE", "PULSE", "INVERT", "OUTPUT", "SHADES"], height=40),
        keys(["◀", "Plasma", "▶", "RANDOM", "UNDO", "EDIT"], zone="preset", widths=NARROW),
        text("Plasma · 6.7 s loop · 5% lit"),
        tabbar(TABS, "Create", centre="SEND"),
    ]


def badge_with_keys():
    """The badge with two small keys in the bottom corners of its frame."""
    corner = lambda label, side: (f'<div style="position: absolute; {side}: 6px; bottom: 6px; width: 46px">{_box(label, 24)}</div>')
    return _zone("badge", f'<div style="position: relative">{_box("BADGE: the result, all layers", 96, fill="#d9d9de")}'
                 f'{corner("KEEP", "left")}{corner("SHARE", "right")}</div>')


SCREENS = [
    ("Main", "A. A rail under the badge: KEEP, the drawer's pull, SHARE", panel([BADGE, rail(LAYERS)], 180)),
    ("Solid", "A. Open: the pile hangs below the rail", panel([BADGE, rail(LAYERS, picked="PATTERN  Plasma", is_open=True)], 70)),
    ("Text", "B. KEEP and SHARE in the badge's frame, pull between", panel([badge_with_keys(), drawer(LAYERS, is_open=False)], 196)),
    ("Detail", "B. Open: the pile comes out from behind the badge", panel([badge_with_keys(), drawer(LAYERS, picked="PATTERN  Plasma")], 110)),
]
