"""Concept B, "Studio synthesizer": every position on the panel, in iPhone points (393 x 852, y down),
and the pattern (curve -> field -> LEDs). Shared by render.py (Blender) and compose.py (labels, display, glow)."""
import math, colorsys
import numpy as np

W, H = 393, 852
ZP = 5.0                                    # top of the faceplate above the wooden case
PLATE = (4, 40, 389, 832)                   # x0, y0, x1, y1
SCREWS = [(17.5, 52), (375.5, 52), (17.5, 820.5), (375.5, 820.5)]

# ---- badge (the real thing, lying on the plate)
PITCH = 7.8
B_FIRST, B_OPEN, B_FR = 1.76 * PITCH, 1.18 * PITCH, .70 * PITCH
B_W, B_H = (43 + 3.52) * PITCH, (10 + 3.52) * PITCH
B_X0, B_Y0 = (W - B_W) / 2, 62.5
def led_xy(i, j): return B_X0 + B_FIRST + i * PITCH, B_Y0 + B_FIRST + j * PITCH

# ---- display
DISP = (12, 173, 381, 393); DFR = 7.0       # outer frame, frame width
GL = (DISP[0] + DFR, DISP[1] + DFR, DISP[2] - DFR, DISP[3] - DFR)
CELL = 4.0
FX0 = (W - 88 * CELL) / 2; FY0 = GL[3] - 4.5 - 22 * CELL      # field 88 x 22 cells
CV = (FX0, 199.0, FX0 + 88 * CELL, 279.0)   # curve plot
STRIP_Y = (282.5, 288.5)                    # one period as a row of cells, between curve and field
ANN_Y = 190.0                               # annunciator row

# ---- preset bar (dark inset)
PRE = (12, 399, 381, 443)
PRE_WIN = (60, 405.5, 264, 436.5)
PRE_KEYS = [('prev', 18, 404, 54, 438), ('next', 270, 404, 306, 438), ('RANDOM', 312, 404, 375, 438)]
DOT = 2.5

# ---- knobs: name, x, y, skirt radius, pointer angle (degrees, 0 = up, clockwise)
KNOBS = [('SHAPE', 92, 507, 40, 0.0), ('SIZE', 238, 500, 34, -62.0), ('AMOUNT', 329, 500, 34, 78.0),
         ('SPEED', 238, 600, 34, -24.0), ('ANGLE', 329, 600, 34, 118.0)]
SHAPES = ['LINES', 'RINGS', 'RAYS', 'SPIRAL', 'CHECKS', 'PLASMA', 'CELLS']
SHAPE_ANG = [-135 + 45 * k for k in range(7)]
OUT = (92, 614, 15)                         # output selector (pointer knob)
OUTS = ['SOLID', 'OUTLINE', 'BANDS', 'DITHER']; OUT_ANG = [-90, -30, 30, 90]; OUT_SEL = 2

# ---- lower dark inset: modifiers, mode, small keys, SEND
LOW = (12, 664, 381, 811)
def row(names, x0, x1, y0, y1, gap=4.0):
    w = (x1 - x0 - gap * (len(names) - 1)) / len(names)
    return [(n, x0 + k * (w + gap), y0, x0 + k * (w + gap) + w, y1) for k, n in enumerate(names)]
MODS = row(['MIRROR', 'TWIST', 'RIPPLE', 'PULSE', 'INVERT'], 18, 375, 670, 712)
MOD_ON = {'MIRROR', 'RIPPLE'}
MODES = row(['PATTERN', '3D', 'TEXT'], 18, 244, 718, 760, gap=1.2)
SMALL = row(['UNDO', 'REDO', 'DESIGNS', 'MORE'], 18, 244, 765, 805)
SEND = (250, 742, 375, 805)
LAMP = (262, 729.5, 5.2)                    # status lamp (x, y, radius)

# ---- pattern --------------------------------------------------------------------------------
LEVEL = .40
H0, H1 = 15.0, 47.0                         # LED yellow: hue when dim, hue when bright (as in the icon)
def lin(c):
    c = np.asarray(c, float); return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def srgb(a):
    a = np.clip(a, 0, None); return np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055)
def curve(p):
    """one period of the waveform the user drew, 0..1"""
    p = np.asarray(p, float) % 1.0; v = np.zeros_like(p)
    for d in (-1, 0, 1):
        q = p + d
        v = v + .93 * np.exp(-((q - .31) / .105) ** 2) + .50 * np.exp(-((q - .665) / .062) ** 2) + .16 * np.exp(-((q - .90) / .05) ** 2)
    return np.clip(v + .05, 0, 1)
def phase(nx=88, ny=22):
    """SPIRAL + PLASMA, MIRROR and RIPPLE on: phase of every field cell"""
    y, x = (np.mgrid[0:ny, 0:nx] + .5); x = x / nx * 4; y = y / ny
    xm = np.abs(x - 2)                                   # mirror
    dx, dy = xm - 1.02, y - .52; r = np.hypot(dx, dy); a = np.arctan2(dy, dx)
    pl = .13 * np.sin(3.3 * xm + 1.2) * np.cos(5.1 * y - .6) + .07 * np.sin(4.2 * (xm + y) + 2.0)
    rp = .035 * np.sin(17 * r)                           # ripple
    return (a / (2 * math.pi) + 1.02 * r + pl + rp + .27) % 1.0
def field(): return curve(phase())
def leds():
    f = field(); return f.reshape(11, 2, 44, 2).mean((1, 3))
LEDS = dict(yellow=(15, 47, 1.0), red=(-14, 7, 1.0), green=(158, 100, .98), blue=(232, 196, .98), purple=(258, 273, .88), white=(24, 40, .0))
SAT = 1.0
def set_colour(name):
    """the ONE colour setting of the app: LEDs, display, lamps, lit keys, pointers (same table as the app icon)"""
    global H0, H1, SAT; H0, H1, SAT = LEDS[name]
def tone(t):
    """0..1 -> linear RGB of the light colour: its dim hue to its bright hue, a little paler at the very top"""
    t = np.clip(np.asarray(t, float), 0, 1); h = ((H0 + (H1 - H0) * t ** .62) / 360) % 1.0; sa = SAT * (1 - .30 * t ** 4)
    ch = []
    for n in (5, 3, 1):
        k = (n + h * 6) % 6; ch.append(1 - sa * np.clip(np.minimum(k, 4 - k), 0, 1))
    return lin(np.stack(ch, -1))
def heat(v, level=LEVEL):
    """value 0..1 -> linear RGB in the light colour: below the level only embers"""
    v = np.clip(np.asarray(v, float), 0, 1); t = np.clip((v - level) / (1 - level), 0, 1)
    lum = np.where(v > level, .30 + .70 * t ** 1.1, .028 + .11 * (v / level) ** 1.5)
    return tone(t) * lum[..., None]

GLYPH = {'S': '01111 10000 10000 01110 00001 00001 11110', 'P': '11110 10001 10001 11110 10000 10000 10000',
         'I': '01110 00100 00100 00100 00100 00100 01110', 'R': '11110 10001 10001 11110 10100 10010 10001',
         'A': '01110 10001 10001 11111 10001 10001 10001', 'L': '10000 10000 10000 10000 10000 10000 11111',
         'M': '10001 11011 10101 10101 10001 10001 10001', ' ': '00000 00000 00000 00000 00000 00000 00000'}
PRESET = 'SPIRAL PLASMA'
