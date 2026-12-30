"""The screens to draw. Edit this file and run wire.py again; each screen is a list of zones, top to bottom."""
from wire import area, bar, group, keys, knobs, send, sheet, tabs, text, tiles

COLUMNS = 4
TABS = ["Create", "My Designs", "Live", "Settings"]
PAGES = ["MAIN", "DETAIL", "LOOK", "MIX", "TIME"]
CREATE_BAR = dict(left=["undo", "redo"], right=["keep", "share"])


def create(title, layers, picked_layer, preset, display, page, controls, status):
    """The Create screen. Every kind of layer uses these zones in this order."""
    return [
        bar(title, **CREATE_BAR),
        area("BADGE: the result, all layers", 96, zone="badge"),
        keys(layers + ["+"], picked=picked_layer, zone="layers", widths={"+": "0 0 40px"}),
        keys(["◀", preset, "▶", "BROWSE"], zone="preset", widths={"◀": "0 0 36px", "▶": "0 0 36px", "BROWSE": "0 0 72px"}),
        area(display, 150 if page == "MAIN" else 84, zone="display", note="of the selected layer"),
        keys(PAGES, picked=page, zone="pages"),
        *controls,
        send(status),
        tabs(TABS, "Create"),
    ]


SCREENS = [
    ("Main", "Create, pattern layer", create(
        "Vortex", ["1 PATTERN"], "1 PATTERN", "Vortex 12/37", "SCOPE: draw the curve", "MAIN",
        [keys(["SINE", "TRI", "RAMP", "SQUARE", "PULSE", "STEPS"], picked="SINE", zone="mode keys"),
         knobs(["SHAPE", "SIZE", "AMOUNT", "SPEED", "ANGLE"])],
        "Vortex · 8.0 s loop · 39% lit")),
    ("Solid", "Create, 3D layer over a pattern", create(
        "Cube in plasma", ["1 PATTERN", "2 3D"], "2 3D", "Cube 01/23", "3D VIEW: drag to turn", "MAIN",
        [keys(["SPIN", "SWING", "TUMBLE", "WOBBLE", "BREATHE"], picked="SPIN", zone="mode keys"),
         knobs(["SHAPE", "SIZE", "COPIES", "SPEED", "ROLL"])],
        "Cube in plasma · 2 layers · 6.7 s loop")),
    ("Text", "Create, text layer", create(
        "Hello", ["1 TEXT"], "1 TEXT", "Headline 01/16", "TEXT VIEW: type and see the frame", "MAIN",
        [keys(["STILL", "SCROLL", "WORDS", "ROLL UP", "TYPE"], picked="SCROLL", zone="mode keys"),
         knobs(["FONT", "LAYOUT", "SPACING", "SPEED"])],
        "Headline · 35 columns")),
    ("Detail", "DETAIL page (pattern: its functions)", create(
        "Vortex", ["1 PATTERN"], "1 PATTERN", "Vortex 12/37", "SCOPE", "DETAIL",
        [group("Functions", [
            keys(["1 RAYS", "2 SINE", "3 NOISE", "+"], picked="2 SINE", widths={"+": "0 0 40px"}),
            knobs(["TYPE", "LENGTH", "ANGLE", "CYCLES", "PHASE"], zone=""),
            keys(["ADD", "MULTIPLY", "MAX", "MIN", "REMOVE"], picked="ADD", height=30)], zone="controls")],
        "Function 2 of 3 · sine wave")),
    ("Look", "LOOK page (how it lights the LEDs)", create(
        "Vortex", ["1 PATTERN"], "1 PATTERN", "Vortex 12/37", "SCOPE", "LOOK",
        [group("Light an LED when", [
            keys(["ABOVE", "OUTLINE", "BANDS", "SHADES"], picked="ABOVE"),
            knobs(["LEVEL", "CONTRAST", "TWIST", "RIPPLE", "PULSE"], zone=""),
            keys(["MIRROR off", "INVERT off"], height=30)], zone="controls")],
        "Vortex · 8.0 s loop · 39% lit")),
    ("Mix", "MIX page (the layer among the others)", create(
        "Cube in plasma", ["1 PATTERN", "2 3D"], "2 3D", "Cube 01/23", "3D VIEW", "MIX",
        [group("Blend", [
            keys(["ON TOP", "ADD", "CUT", "INVERT"], picked="ON TOP"),
            keys(["DIM off", "HIDE off", "◀ TO BACK", "TO FRONT ▶"]),
            keys(["DUPLICATE", "DELETE LAYER"])], zone="controls")],
        "Layer 2 of 2 · on top of the pattern")),
    ("Browse", "BROWSE: the one chooser sheet", [
        bar("Vortex", **CREATE_BAR),
        area("BADGE: previews the tile you tap", 96, zone="badge"),
        sheet("PATTERNS", [
            keys(["PRESETS", "MY DESIGNS"], picked="PRESETS"),
            tiles(15, picked=4, zone=""),
            text("Same tiles for patterns, 3D shapes, fonts and your own designs. The sheet opens on the kind of the selected layer.")]),
    ]),
    ("Designs", "My Designs tab", [
        bar("My Designs"),
        area("BADGE: the selected design", 96, zone="badge"),
        keys(["KEEP CURRENT", "IMPORT", "EDIT"], zone="actions", widths={"EDIT": "0 0 64px"}),
        tiles(6, picked=0),
        text("Tap to preview on the badge, tap again to open in Create with all its layers. EDIT: rename, share, delete."),
        "<!--push-->" + send("Cube and hello · 3 layers · 6.7 s loop"),
        tabs(TABS, "My Designs").replace("<!--push-->", ""),
    ]),
]
