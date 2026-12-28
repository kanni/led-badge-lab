#!/usr/bin/env python3
"""LED Lab, skeuomorphic concept C: "Moulded gadget".
A signal-yellow injection-moulded handheld with black rubber, black glass and a cobalt SEND key.
The whole front is ONE Blender scene (orthographic, straight on, light from the top left), path traced with Cycles;
pad-printed labels and the display contents are textures inside the scene, bloom and grading are done in numpy.
Everything is generated here, fixed seeds.
Rebuild:  python3 build.py                 -> main.png (1179 x 2556) and detail.png
          python3 build.py col=blue out=alt.png      (col = yellow red green blue purple white: ONE setting for light and body)
Preview:  python3 build.py k=1 spp=24 out=/tmp/p.png      (k = pixels per point)
All layout numbers are iPhone points, x right, y down, 393 x 852."""
import sys, math, os, tempfile, colorsys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
P = dict(k=3, spp=72, seed=11, out='main.png', detail=1, threads=2, hs=0.0, T=6, exposure=1.0, bloom=1.0, sun=4.2, amb=.08, box=1.7,
         crop='', col='yellow')
for a in sys.argv[1:]:
    k_, v_ = a.split('=', 1); P[k_] = type(P[k_])(v_)
HERE = os.path.dirname(os.path.abspath(__file__))
if not os.path.isabs(P['out']): P['out'] = os.path.join(HERE, P['out'])
K = P['k']; T = P['T']; HS = P['hs'] or (3.0 if K >= 3 else 1.5)
SW, SH = 393, 852
rng = np.random.default_rng(P['seed'])
def lin(h):
    c = np.array([int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]); return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def hsv_raw(h, s_, v): return lin(''.join('%02X' % round(255*q) for q in colorsys.hsv_to_rgb((h % 360)/360, s_, v)))
# ---- the ONE colour setting: it sets every light (LEDs, display, light pipes, lamp) and the colourway of the moulded body
LEDS = dict(yellow=(15, 47, 1.0), red=(-14, 7, 1.0), green=(158, 100, .98), blue=(232, 196, .98), purple=(258, 273, .88), white=(24, 40, .0))      # hue dim, hue bright, saturation (as the app icon)
BODY = dict(yellow='F7B500', red='D62A1C', green='10A050', blue='1650F0', purple='6C38D6', white='E6E2D8')
COL = P['col']; H0, H1, SAT = LEDS[COL]; DARK = COL in ('red', 'green', 'blue', 'purple')      # dark bodies take white print
def hsv(h, s_, v):
    """all light colours are written as if yellow (hue 15 dim .. 47 bright) and mapped onto the chosen colour here"""
    return hsv_raw(H0 + (H1 - H0)*(h - 15)/32, s_*SAT, v)
def smooth(t): t = np.clip(t, 0, 1); return t*t*(3 - 2*t)

# ================================================================ layout (points)
PITCH = 7.9                                   # LED pitch; a field cell is half of it
FX0 = SW/2 - 22*PITCH                         # left edge of the LED field = left edge of the FIELD on the display
BADGE = (12, 60, 381, 168)
DISP = (9.5, 176, 383.5, 424); DB = 12        # display bezel, bezel width
GLASS = (DISP[0]+DB, DISP[1]+DB, DISP[2]-DB, DISP[3]-DB)
FIELD_Y = 193.0; CELL = PITCH/2
CURVE = (FX0, 300.0, FX0 + 44*PITCH, 407.0)   # curve area on the glass
LEVEL = .50
ROW_A = (431, 469); ROW_P = (475, 513)
KEYS = {}                                     # name -> (x0, y0, x1, y1, r)
KEYS['UNDO'] = (12, 431, 56, 469, 9); KEYS['REDO'] = (62, 431, 106, 469, 9)
MODEPAN = (114, 430, 382, 470, 11)
_w = (MODEPAN[2] - MODEPAN[0] - 6 - 6) / 3
MODES = ['PATTERN', '3D', 'TEXT']
for i, n_ in enumerate(MODES): KEYS[n_] = (MODEPAN[0] + 3 + i*(_w + 3), 433, MODEPAN[0] + 3 + i*(_w + 3) + _w, 467, 8)
KEYS['PREV'] = (12, 475, 56, 513, 9); KEYS['NEXT'] = (268, 475, 312, 513, 9); KEYS['RANDOM'] = (318, 475, 381, 513, 9)
LCD = (62, 475, 262, 513); LB = 6
LCDG = (LCD[0]+LB, LCD[1]+LB, LCD[2]-LB, LCD[3]-LB)
DECK = (8, 519, 385, 703, 20)
KNOBS = dict(SHAPE=(110, 612, 50, 0.0), SIZE=(260, 558, 30, -48.0), AMOUNT=(340, 558, 30, 78.0), SPEED=(260, 652, 30, -104.0), ANGLE=(340, 652, 30, 32.0))
SHAPES = ['LINES', 'RINGS', 'RAYS', 'SPIRAL', 'CHECKS', 'PLASMA', 'CELLS']
MAT = (10, 707, 246, 757, 11)
MODS = ['MIRROR', 'TWIST', 'RIPPLE', 'PULSE', 'INVERT']; MOD_ON = dict(MIRROR=1, TWIST=0, RIPPLE=1, PULSE=0, INVERT=0)
_w = (MAT[2] - MAT[0] - 8 - 4*3.5) / 5
for i, n_ in enumerate(MODS): KEYS[n_] = (MAT[0] + 4 + i*(_w + 3.5), 711.5, MAT[0] + 4 + i*(_w + 3.5) + _w, 752.5, 7.5)
OUTS = ['SOLID', 'OUTLINE', 'BANDS', 'DITHER']; OUT_X = [273, 303, 333, 363]; OUT_SEL = 0
SLOT = (259, 723, 377, 741, 9)
KEYS['DESIGNS'] = (12, 762, 72, 812, 10); KEYS['MORE'] = (78, 762, 138, 812, 10)
COLLAR = (146, 761, 382, 813, 14)
SEND = (150.5, 765.5, 337, 808.5, 11)
LAMP = (359.5, 779, 4.6)
SCREWS = [(25, 31), (368, 31), (25, 838), (368, 838)]
CAL = .78                                     # exposure: set so the lit yellow face sits just under clipping
KEYTOP = 2.4                                  # rubber keys stand this far above the face

# ================================================================ the pattern: curve -> field -> LEDs
def curve(t):
    t = np.asarray(t) % 1
    return np.clip(.05 + .93*np.exp(-((t - .33)/.185)**2) + .40*np.exp(-((t - .745)/.075)**2), 0, 1)
def phase(u, v):
    u = np.abs(u)                                                   # MIRROR
    dx, dy = u - 1.0, v + .04; r = np.hypot(dx, dy); a = np.arctan2(dy, dx)
    p = 2*a/(2*math.pi) + 2.6*r + .12*np.sin(3.3*u + 1.2)*np.cos(5.2*v + .4)      # SPIRAL + PLASMA
    return p + .03*np.sin(2*math.pi*3.2*r) + .58                   # RIPPLE
ci, cj = np.meshgrid(np.arange(88), np.arange(22))
FIELDV = curve(phase((ci + .5)/88*4 - 2, (cj + .5)/22 - .5))       # 22 x 88
LEDV = FIELDV.reshape(11, 2, 44, 2).mean((1, 3))
LEDB = np.where(LEDV > LEVEL, .34 + .66*np.clip((LEDV - LEVEL)/(1 - LEVEL), 0, 1)**.8, 0.0)      # 11 x 44 brightness

# ================================================================ textures drawn with Pillow (T pixels per point)
TW, TH = SW*T, SH*T
F_B = '/usr/share/fonts/opentype/inter/Inter-Bold.otf'; F_XB = '/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf'
F_M = '/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Bold.ttf'
_fc = {}
def font(path, size):
    key = (path, round(size*T)); _fc.setdefault(key, ImageFont.truetype(path, key[1])); return _fc[key]
def text(im, x, y, s, size=9.5, path=F_B, track=.06, anchor='m', fill=255):
    """caps centred vertically on y; anchor l / m / r horizontally"""
    f = font(path, size); d = ImageDraw.Draw(im); adv = [f.getlength(ch) + track*size*T for ch in s]; w = sum(adv) - track*size*T
    x0 = x*T - (w/2 if anchor == 'm' else w if anchor == 'r' else 0); cap = f.getbbox('H')[3] - f.getbbox('H')[1]; top = f.getbbox('H')[1]
    for ch, a_ in zip(s, adv):
        d.text((x0, y*T - cap/2 - top), ch, font=f, fill=fill); x0 += a_
    return w / T
white = Image.new('L', (TW, TH), 0); black = Image.new('L', (TW, TH), 0); liner = Image.new('L', (TW, TH), 0)
dw, dk, dl = ImageDraw.Draw(white), ImageDraw.Draw(black), ImageDraw.Draw(liner)
def pt(*a): return [q*T for q in a]
def polar(cx, cy, r, deg): a = math.radians(deg); return cx + r*math.sin(a), cy - r*math.cos(a)      # clockwise from 12 o'clock
def seg(d, x0, y0, x1, y1, w, fill=255):
    d.line(pt(x0, y0, x1, y1), fill=fill, width=max(1, round(w*T))); r = w/2
    for (x, y) in ((x0, y0), (x1, y1)): d.ellipse(pt(x - r, y - r, x + r, y + r), fill=fill)
def kc(n): x0, y0, x1, y1, r = KEYS[n]; return (x0 + x1)/2, (y0 + y1)/2
# --- small keys: icon above the word
def arrow_icon(cx, cy, flip):
    r = 5.2; s = -1 if flip else 1
    dw.arc(pt(cx - r, cy - r, cx + r, cy + r), 200 if not flip else 250, 110 if not flip else 340 + 360, fill=255, width=round(1.7*T)) if False else None
    for a in np.linspace(-150, 60, 40):           # arc drawn as dots: round ends, any width
        x, y = cx + s*r*math.sin(math.radians(a)), cy - r*math.cos(math.radians(a)) + 1.5
        dw.ellipse(pt(x - .85, y - .85, x + .85, y + .85), fill=255)
    x, y = cx + s*r*math.sin(math.radians(-150)), cy - r*math.cos(math.radians(-150)) + 1.5
    dw.polygon(pt(x - s*4.4, y - 1.0, x + s*.6, y - 5.0, x + s*1.6, y + 1.6), fill=255)
for n_, fl in (('UNDO', False), ('REDO', True)):
    cx, cy = kc(n_); arrow_icon(cx, cy - 6.5, fl); text(white, cx, cy + 9, n_, 9)
cx, cy = kc('PREV'); dw.polygon(pt(cx - 6.5, cy, cx + 4.5, cy - 7.5, cx + 4.5, cy + 7.5), fill=255)
cx, cy = kc('NEXT'); dw.polygon(pt(cx + 6.5, cy, cx - 4.5, cy - 7.5, cx - 4.5, cy + 7.5), fill=255)
cx, cy = kc('RANDOM'); text(white, cx, cy + 9, 'RANDOM', 9)
dw.rounded_rectangle(pt(cx - 6.5, cy - 13, cx + 6.5, cy), radius=2.6*T, outline=255, width=round(1.5*T))
for ox_, oy_ in ((-3.1, -3.1), (3.1, 3.1), (0, 0), (-3.1, 3.1), (3.1, -3.1)): dw.ellipse(pt(cx + ox_ - 1.15, cy - 6.5 + oy_ - 1.15, cx + ox_ + 1.15, cy - 6.5 + oy_ + 1.15), fill=255)
for n_ in MODES: cx, cy = kc(n_); text(white, cx, cy + 4.5, n_, 11, F_XB, .07)
for n_ in MODS: cx, cy = kc(n_); text(white, cx, cy + 7.5, n_, 9, F_B, .03)
cx, cy = kc('DESIGNS'); text(white, cx, cy + 13, 'DESIGNS', 9, F_B, .04)
for ix in (-1, 0, 1):
    for iy in (-1, 0):
        on = (ix + iy) % 2 == 0; b = (cx + ix*7.4 - 3, cy - 7 + iy*7.4 - 3 + 3.7, cx + ix*7.4 + 3, cy - 7 + iy*7.4 + 3 + 3.7)
        dw.rounded_rectangle(pt(*b), radius=1.2*T, fill=255 if on else None, outline=255, width=round(1.2*T))
cx, cy = kc('MORE'); text(white, cx, cy + 13, 'MORE', 9, F_B, .06)
for ix in (-1, 0, 1): dw.ellipse(pt(cx + ix*8 - 2.4, cy - 7 - 2.4, cx + ix*8 + 2.4, cy - 7 + 2.4), fill=255)
# --- SEND
cx, cy = (SEND[0] + SEND[2])/2, (SEND[1] + SEND[3])/2
w_ = text(liner, cx + 13, cy, 'SEND', 21, F_XB, .12)
ax = cx + 13 - w_/2 - 19
for i, r in enumerate((4.5, 9, 13.5)):
    for a in np.linspace(-38, 38, 50):
        x, y = ax - 6 + r*math.cos(math.radians(a)), cy + r*math.sin(math.radians(a)); dl.ellipse(pt(x - 1.1, y - 1.1, x + 1.1, y + 1.1), fill=255)
dl.ellipse(pt(ax - 8.4, cy - 2.4, ax - 3.6, cy + 2.4), fill=255)
text(white, LAMP[0], LAMP[1] + 16, 'LINK', 9, F_B, .06)
# --- knobs: pointer on the rubber rim, scales and names on the body
for n_, (cx, cy, R, ang) in KNOBS.items():
    big = n_ == 'SHAPE'
    x0, y0 = polar(cx, cy, R - 7.6, ang); x1, y1 = polar(cx, cy, R - 1.6, ang); seg(dw, x0, y0, x1, y1, 3.4 if big else 2.8)
    if big:
        for i, s in enumerate(SHAPES):
            a = -135 + 45*i; x, y = polar(cx, cy, R + 16, a)
            if i == 3: text(black, x, y - 3.5, s, 9.5, F_B, .05)
            else: text(black, x + (0 if abs(a) > 100 else -1.5*np.sign(a))*0, y + (2 if abs(a) > 100 else 0), s, 9.5, F_B, .05, 'r' if a < 0 else 'l')
        text(black, cx, cy + R + 19.5, 'SHAPE', 11, F_XB, .12)
    else:
        full = n_ == 'ANGLE'; r0 = R + 6.8
        if full:
            for i in range(24):
                a = i*15; L_ = 3.6 if i % 6 == 0 else 1.8; x0, y0 = polar(cx, cy, r0, a); x1, y1 = polar(cx, cy, r0 + L_, a)
                if abs(a - 180) < 40: continue
                seg(dk, x0, y0, x1, y1, 1.5 if i % 6 == 0 else 1.0)
        else:
            for i in range(11):
                a = -135 + 27*i; L_ = 3.6 if i % 5 == 0 else 1.8; x0, y0 = polar(cx, cy, r0, a); x1, y1 = polar(cx, cy, r0 + L_, a); seg(dk, x0, y0, x1, y1, 1.5 if i % 5 == 0 else 1.0)
        text(black, cx, cy + R + 14.5, n_, 9.5, F_XB, .09)
# --- output slider
for i, (s, x) in enumerate(zip(OUTS, OUT_X)):
    up = i % 2 == 0; text(black, x, 714.5 if up else 750.5, s, 9, F_B, .04)
    seg(dk, x, 719.6 if up else 743.2, x, 721.4 if up else 745.2, 1.2)
# --- black liners (floors of pans and wells)
dl.rounded_rectangle(pt(MODEPAN[0] + 1.5, MODEPAN[1] + 1.5, MODEPAN[2] - 1.5, MODEPAN[3] - 1.5), radius=9.5*T, fill=255)
dl.rounded_rectangle(pt(SLOT[0] + 1.2, SLOT[1] + 1.2, SLOT[2] - 1.2, SLOT[3] - 1.2), radius=8*T, fill=255)
for n_, (cx, cy, R, ang) in KNOBS.items(): dl.ellipse(pt(cx - R - 1.0, cy - R - 1.0, cx + R + 1.0, cy + R + 1.0), fill=255)
for (x, y) in SCREWS: dl.ellipse(pt(x - 4.4, y - 4.4, x + 4.4, y + 4.4), fill=255)
INK = np.stack([np.asarray(q, np.float32)/255 for q in (white, black, liner)], -1)

# --- emission: display and preset window, linear light
def heatc(v):
    """field value -> linear colour; below LEVEL embers, above it LED yellow going white hot"""
    v = np.asarray(v)[..., None]; t = np.clip((v - LEVEL)/(1 - LEVEL), 0, 1); u = np.clip(v/LEVEL, 0, 1)
    lo = hsv(14, 1, 1)*(.012 + .085*u**1.6); hi = (hsv(30, 1, 1)*(1 - t**.7) + hsv(47, .92, 1)*t**.7)*(.42 + .58*t) + lin('FFFFFF')*.30*t**3
    return np.where(v > LEVEL, hi, lo)
emit = np.zeros((TH, TW, 3), np.float32)
AMB = hsv(40, 1, 1); AMB2 = hsv(46, .85, 1)
def fblur(a, s):
    im = Image.fromarray(np.clip(a*255, 0, 255).astype(np.uint8), 'L').filter(ImageFilter.GaussianBlur(s*T)); return np.asarray(im, np.float32)/255
def box(x0, y0, x1, y1): return slice(round(y0*T), round(y1*T)), slice(round(x0*T), round(x1*T))
# field cells
cs = round(CELL*T*1000)/1000
for j in range(22):
    for i in range(88):
        x0, y0 = FX0 + i*CELL, FIELD_Y + j*CELL; g = .36
        emit[box(x0 + g, y0 + g, x0 + CELL - g, y0 + CELL - g)] = heatc(FIELDV[j, i])
# curve area
x0c, y0c, x1c, y1c = CURVE; Wc, Hc = x1c - x0c, y1c - y0c
def ycurve(v): return y1c - 6 - v*(Hc - 14)
g = Image.new('L', (TW, TH), 0); dg = ImageDraw.Draw(g)
for i in range(9):
    x = x0c + Wc*i/8; dg.line(pt(x, y0c, x, y1c), fill=255 if i % 4 == 0 else 120, width=max(1, round(.35*T)))
for i in range(5):
    y = ycurve(i/4); dg.line(pt(x0c, y, x1c, y), fill=255 if i % 4 == 0 else 120, width=max(1, round(.35*T)))
for i in range(41):                              # fine ticks on the centre axes
    x = x0c + Wc*i/40; dg.line(pt(x, ycurve(0) - 1.6, x, ycurve(0)), fill=200, width=max(1, round(.3*T)))
emit += (np.asarray(g, np.float32)/255)[..., None] * hsv(38, .9, 1) * .055
ts = np.linspace(0, 1, 1400); xs = x0c + Wc*ts; ys = ycurve(curve(ts)); lit = curve(ts) > LEVEL
tr_hi = Image.new('L', (TW, TH), 0); tr_lo = Image.new('L', (TW, TH), 0); fill_ = Image.new('L', (TW, TH), 0)
dh, dlo, df = ImageDraw.Draw(tr_hi), ImageDraw.Draw(tr_lo), ImageDraw.Draw(fill_)
for i in range(len(ts) - 1):
    d_, w_ = (dh, 2.3) if lit[i] else (dlo, 1.25); r = w_/2
    d_.ellipse(pt(xs[i] - r, ys[i] - r, xs[i] + r, ys[i] + r), fill=255)
yl = ycurve(LEVEL)
df.polygon([(xs[i]*T, min(ys[i], yl)*T) for i in range(len(ts))] + [(x1c*T, yl*T), (x0c*T, yl*T)], fill=255)
fa = np.asarray(fill_, np.float32)/255
yy = (np.arange(TH)/T)[:, None]
hatch = .55 + .45*((np.arange(TW)[None, :] // max(1, round(.5*T))) % 4 < 2)            # fine vertical hatch = the lit part
emit += (fa * hatch * np.clip(.20 + .5*(yl - yy)/(Hc*.5), 0, 1))[..., None] * hsv(38, 1, 1) * .50
hi = np.asarray(tr_hi, np.float32)/255; lo = np.asarray(tr_lo, np.float32)/255
emit += lo[..., None]*hsv(24, 1, 1)*.34 + fblur(lo, 1.2)[..., None]*hsv(20, 1, 1)*.10
emit += hi[..., None]*(hsv(47, .55, 1)*1.5) + fblur(hi, .9)[..., None]*AMB*.9 + fblur(hi, 3.2)[..., None]*hsv(34, 1, 1)*.42 + fblur(hi, 9)[..., None]*hsv(28, 1, 1)*.16
# level line, dashed, with its tag
lv = Image.new('L', (TW, TH), 0); dv = ImageDraw.Draw(lv)
x = x0c
while x < x1c - 38:
    dv.line(pt(x, yl, min(x + 5.2, x1c - 38), yl), fill=255, width=max(1, round(.9*T))); x += 8.6
dv.rounded_rectangle(pt(x1c - 36, yl - 6.2, x1c - .5, yl + 6.2), radius=2*T, fill=255)
text(lv, x1c - 18.2, yl, 'LEVEL', 8.4, F_M, .02, fill=0)
la = np.asarray(lv, np.float32)/255
emit += la[..., None]*hsv(44, .30, 1)*.60 + fblur(la, 1.6)[..., None]*hsv(40, .8, 1)*.16
# captions on the glass
cap = Image.new('L', (TW, TH), 0)
ystrip = FIELD_Y + 22*CELL + 8.6
text(cap, x0c + 1, ystrip, 'FIELD 88×22', 8.6, F_M, .04, 'l'); text(cap, x1c - 1, ystrip, 'CURVE · 1 PERIOD', 8.6, F_M, .04, 'r')
dc = ImageDraw.Draw(cap)
xm = (x0c + x1c)/2
for dx_ in (-12, 0, 12): dc.polygon(pt(xm + dx_ - 3.4, ystrip + 2.4, xm + dx_ + 3.4, ystrip + 2.4, xm + dx_, ystrip - 3.0), fill=255)      # curve feeds the field above
ca = np.asarray(cap, np.float32)/255
emit += ca[..., None]*hsv(40, .9, 1)*.42 + fblur(ca, 1.2)[..., None]*hsv(34, 1, 1)*.08
# preset window: 5x7 dot matrix, unlit dots faintly visible
GLY = dict(S='01110 10001 10000 01110 00001 10001 01110', P='11110 10001 10001 11110 10000 10000 10000', I='01110 00100 00100 00100 00100 00100 01110',
           R='11110 10001 10001 11110 10100 10010 10001', A='01110 10001 10001 11111 10001 10001 10001', L='10000 10000 10000 10000 10000 10000 11111',
           M='10001 11011 10101 10101 10001 10001 10001')
GLY[' '] = ' '.join(['00000']*7)
NAME = 'SPIRAL PLASMA'; NC = 15; DP = 2.02
lx0 = (LCDG[0] + LCDG[2])/2 - (NC*6 - 1)*DP/2; ly0 = (LCDG[1] + LCDG[3])/2 - 7*DP/2
sname = NAME.center(NC)
for c, ch in enumerate(sname):
    rows = GLY[ch].split()
    for r_ in range(7):
        for q in range(5):
            x, y = lx0 + (c*6 + q)*DP, ly0 + r_*DP; on = rows[r_][q] == '1'
            emit[box(x + .22, y + .22, x + DP - .22, y + DP - .22)] = hsv(44, .78, 1)*1.25 if on else hsv(30, .9, 1)*.028
lm = np.zeros((TH, TW), np.float32); sl = box(LCDG[0], LCDG[1], LCDG[2], LCDG[3]); lm[sl] = (emit[sl].max(-1) > .5)
emit += fblur(lm, 1.6)[..., None]*hsv(34, 1, 1)*.30
gm = np.zeros((TH, TW), np.float32); gm[box(*GLASS)] = 1; gm[box(*LCDG)] = 1; emit *= gm[..., None]

# ================================================================ Blender scene
import bpy
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
def rgba(c): return (float(c[0]), float(c[1]), float(c[2]), 1.0)
def image(name, a, data=True):
    h, w = a.shape[:2]; im = bpy.data.images.new(name, w, h, float_buffer=True, is_data=data); q = np.ones((h, w, 4), np.float32); q[..., :a.shape[2]] = a[::-1]
    im.pixels.foreach_set(q.ravel()); im.update(); im.pack(); return im
IM_INK = image('ink', INK); IM_EMIT = image('emit', emit)
pat = np.zeros((11, 44, 3), np.float32); pat[...] = LEDB[..., None]; IM_PAT = image('pattern', pat)

def screen_tex(nt, img, interp='Linear'):
    """image laid over the screen: looked up by world position"""
    N = nt.nodes; g = N.new('ShaderNodeNewGeometry'); mp = N.new('ShaderNodeMapping'); mp.inputs['Location'].default_value = (.5, .5, 0); mp.inputs['Scale'].default_value = (1/SW, 1/SH, 1)
    t = N.new('ShaderNodeTexImage'); t.image = img; t.extension = 'EXTEND'; t.interpolation = interp
    nt.links.new(g.outputs['Position'], mp.inputs[0]); nt.links.new(mp.outputs[0], t.inputs[0]); return t
def mixc(nt, fac, a, b):
    m = nt.nodes.new('ShaderNodeMix'); m.data_type = 'RGBA'; ci_ = [q for q in m.inputs if q.type == 'RGBA']; out = next(q for q in m.outputs if q.type == 'RGBA')
    for sock, v in ((m.inputs[0], fac), (ci_[0], a), (ci_[1], b)):
        if hasattr(v, 'links'): nt.links.new(v, sock)
        else: sock.default_value = v
    return out
INK_W = rgba(lin('F6F3EA')); INK_K = rgba(lin('F6F3EA' if DARK else '17150F')); LINER = rgba(lin('0E0E0E'))
def principled(name, ink=True, grain=None, liner=None, **kw):
    """grain = (scale, strength, distance): fine mould texture; ink: the pad print lies on this material"""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    for k_, v in kw.items(): b.inputs[k_.replace('_', ' ')].default_value = v
    if ink:
        t = screen_tex(nt, IM_INK); sp = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(t.outputs['Color'], sp.inputs[0])
        c = mixc(nt, sp.outputs[2], b.inputs['Base Color'].default_value[:], liner or LINER); c = mixc(nt, sp.outputs[0], c, INK_W); c = mixc(nt, sp.outputs[1], c, INK_K)
        nt.links.new(c, b.inputs['Base Color'])
    if grain:
        tc = nt.nodes.new('ShaderNodeNewGeometry'); n = nt.nodes.new('ShaderNodeTexNoise'); u = nt.nodes.new('ShaderNodeBump')
        n.inputs['Scale'].default_value = grain[0]; n.inputs['Detail'].default_value = 2.5; u.inputs['Strength'].default_value = grain[1]; u.inputs['Distance'].default_value = grain[2]
        nt.links.new(tc.outputs['Position'], n.inputs['Vector']); nt.links.new(n.outputs['Fac'], u.inputs['Height']); nt.links.new(u.outputs['Normal'], b.inputs['Normal'])
    return m
YEL = lin(BODY[COL]); SENDC = lin('2A2A2D' if COL == 'white' else 'ECE8DE')      # SEND: bone-white rubber (graphite on the white body)
m_body = principled('body', Base_Color=rgba(YEL), Roughness=.44, grain=(1.15, 1.0, .22))
m_cap = principled('cap', ink=False, Base_Color=rgba(YEL*.97), Roughness=.24, Coat_Weight=.25, Coat_Roughness=.12)
m_rub = principled('rubber', Base_Color=(.0085, .0085, .009, 1), Roughness=.58, Sheen_Weight=.25, Sheen_Roughness=.45, grain=(1.6, .8, .16))
m_blue = principled('send rubber', Base_Color=rgba(SENDC), Roughness=.50, Sheen_Weight=.25, grain=(3.2, .30, .10), liner=INK_W if COL == 'white' else rgba(lin('17150F')))
m_blk = principled('black plastic', Base_Color=(.007, .007, .008, 1), Roughness=.42, grain=(2.6, .22, .08))
m_case = principled('badge case', ink=False, Base_Color=(.010, .0095, .009, 1), Roughness=.36, Coat_Weight=.18, Coat_Roughness=.10, grain=(4.0, .2, .06))
m_pcb = principled('pcb', ink=False, Base_Color=(.004, .016, .009, 1), Roughness=.45)
m_solder = principled('solder', ink=False, Base_Color=(.50, .38, .27, 1), Roughness=.30, Metallic=.75)
m_zinc = principled('screw', ink=False, Base_Color=(.42, .43, .45, 1), Roughness=.32, Metallic=1.0, grain=(5, .25, .05))
m_edge = principled('plexi edge', ink=False, Base_Color=(.62, .63, .64, 1), Roughness=.2, Emission_Color=rgba(hsv(40, .8, 1)), Emission_Strength=.10)
def fake_normal(nt, cx, cy, kx, ky):
    """flat glass seen straight on reflects one point of the room; bend the normal a little so a soft window reflection sweeps across it"""
    N = nt.nodes; L = nt.links; g = N.new('ShaderNodeNewGeometry'); sp = N.new('ShaderNodeSeparateXYZ'); L.new(g.outputs['Position'], sp.inputs[0]); cb = N.new('ShaderNodeCombineXYZ'); cb.inputs['Z'].default_value = 1
    for ax, c, k_ in (('X', cx - SW/2, kx), ('Y', SH/2 - cy, ky)):
        m = N.new('ShaderNodeMath'); m.operation = 'MULTIPLY_ADD'; m.inputs[1].default_value = k_; m.inputs[2].default_value = -c*k_; L.new(sp.outputs[ax], m.inputs[0]); L.new(m.outputs[0], cb.inputs[ax])
    nm = N.new('ShaderNodeVectorMath'); nm.operation = 'NORMALIZE'; L.new(cb.outputs[0], nm.inputs[0]); return nm.outputs[0]
def glass(name, rect, strength, tilt=.24):
    m = principled(name, ink=False, Base_Color=(.0015, .0015, .002, 1), Roughness=.045); nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    t = screen_tex(nt, IM_EMIT, 'Cubic'); nt.links.new(t.outputs['Color'], b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value = strength
    cx, cy = (rect[0] + rect[2])/2, (rect[1] + rect[3])/2
    nt.links.new(fake_normal(nt, cx, cy, tilt/((rect[2] - rect[0])/2), tilt/((rect[3] - rect[1])/2)), b.inputs['Normal']); return m
EMS = 1.5
m_glass = glass('display glass', GLASS, EMS, .20); m_lcd = glass('lcd glass', LCDG, EMS, .17)
def plexi():
    m = bpy.data.materials.new('plexi'); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); N = nt.nodes; L = nt.links
    tr = N.new('ShaderNodeBsdfTransparent'); tr.inputs[0].default_value = (.60, .60, .60, 1); gl = N.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value = .04
    nrm = fake_normal(nt, (BADGE[0] + BADGE[2])/2, (BADGE[1] + BADGE[3])/2, .21/180, .19/54); L.new(nrm, gl.inputs['Normal'])
    mi = N.new('ShaderNodeMixShader'); mi.inputs[0].default_value = .05; mo = N.new('ShaderNodeOutputMaterial')
    L.new(tr.outputs[0], mi.inputs[1]); L.new(gl.outputs[0], mi.inputs[2]); L.new(mi.outputs[0], mo.inputs[0]); return m
m_plexi = plexi()
def lens(name, col, on):
    return principled(name, ink=False, Base_Color=rgba(col*.5 if on else col*.05 + .012), Roughness=.16, Coat_Weight=.6, Coat_Roughness=.05,
                      Emission_Color=rgba(col), Emission_Strength=2.6 if on else 0.0)
C_AMB = hsv(35, .96, 1); C_GRN = hsv(40, .92, 1)
m_on = lens('pipe on', C_AMB, True); m_off = lens('pipe off', C_AMB, False); m_link = lens('link', C_GRN, True)
# one LED material: brightness is read from the 44 x 11 pattern by the chip's position
ON = .2
def led_material():
    m = principled('led', ink=False, Roughness=.30, Coat_Weight=.8, Coat_Roughness=.10); nt = m.node_tree; N = nt.nodes; L = nt.links
    b = next(n for n in N if n.type == 'BSDF_PRINCIPLED')
    oi = N.new('ShaderNodeObjectInfo'); mp = N.new('ShaderNodeMapping'); mp.inputs['Location'].default_value = (.5, (SH/2 - BADGE[1] - (BADGE[3] - BADGE[1])/2)/(-11*PITCH) + .5, 0)
    mp.inputs['Scale'].default_value = (1/(44*PITCH), 1/(11*PITCH), 1)
    # v = (Y - Yc)/(11p) + .5 ; with Yc the field centre in world Y
    yc = SH/2 - (BADGE[1] + BADGE[3])/2; mp.inputs['Location'].default_value = (.5, .5 - yc/(11*PITCH), 0)
    t = N.new('ShaderNodeTexImage'); t.image = IM_PAT; t.interpolation = 'Closest'; t.extension = 'EXTEND'; L.new(oi.outputs['Location'], mp.inputs[0]); L.new(mp.outputs[0], t.inputs[0])
    tt = N.new('ShaderNodeMapRange'); tt.inputs['From Min'].default_value = ON; L.new(t.outputs['Color'], tt.inputs['Value'])          # 0..1 above the threshold
    on = N.new('ShaderNodeMath'); on.operation = 'GREATER_THAN'; on.inputs[1].default_value = ON*.5; L.new(t.outputs['Color'], on.inputs[0])
    hue = N.new('ShaderNodeValToRGB'); e = hue.color_ramp; e.elements[0].color = rgba(hsv(24, 1, .92)); e.elements[1].color = rgba(hsv(48, 1, 1)); e.elements[1].position = .75; L.new(tt.outputs[0], hue.inputs[0])
    tc = N.new('ShaderNodeTexCoord'); ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (1/3.6, 1/2.7, 0)
    ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(tc.outputs['Object'], ml.inputs[0]); L.new(ml.outputs[0], ln.inputs[0])
    R1 = N.new('ShaderNodeValToRGB'); e = R1.color_ramp; e.interpolation = 'EASE'
    for p_, k_ in ((.26, 1.6), (.46, .80), (.72, .46)): e.elements.new(p_).color = (k_, k_, k_, 1)
    e.elements[0].color = (2.2, 2.2, 2.2, 1); e.elements[-1].color = (.36, .36, .36, 1); L.new(ln.outputs['Value'], R1.inputs[0])
    core = N.new('ShaderNodeMapRange'); core.inputs['From Min'].default_value = .62; core.inputs['From Max'].default_value = .18; core.inputs['To Max'].default_value = .85; L.new(ln.outputs['Value'], core.inputs['Value'])
    cw = N.new('ShaderNodeMath'); cw.operation = 'MULTIPLY'; L.new(core.outputs[0], cw.inputs[0]); L.new(tt.outputs[0], cw.inputs[1])
    col = mixc(nt, cw.outputs[0], hue.outputs['Color'], (1, .97, .88, 1)); L.new(col, b.inputs['Emission Color'])
    st = N.new('ShaderNodeMath'); st.operation = 'MULTIPLY_ADD'; st.inputs[1].default_value = 4.6; st.inputs[2].default_value = .7; L.new(tt.outputs[0], st.inputs[0])
    lp = N.new('ShaderNodeLightPath'); sp = N.new('ShaderNodeMapRange'); sp.inputs['To Min'].default_value = 2.2; sp.inputs['To Max'].default_value = 1.0; L.new(lp.outputs['Is Camera Ray'], sp.inputs['Value'])
    s2 = N.new('ShaderNodeMath'); s2.operation = 'MULTIPLY'; L.new(st.outputs[0], s2.inputs[0]); L.new(on.outputs[0], s2.inputs[1])
    s3 = N.new('ShaderNodeMath'); s3.operation = 'MULTIPLY'; L.new(s2.outputs[0], s3.inputs[0]); L.new(R1.outputs['Color'], s3.inputs[1])
    s4 = N.new('ShaderNodeMath'); s4.operation = 'MULTIPLY'; L.new(s3.outputs[0], s4.inputs[0]); L.new(sp.outputs[0], s4.inputs[1]); L.new(s4.outputs[0], b.inputs['Emission Strength'])
    dim = N.new('ShaderNodeVectorMath'); dim.operation = 'SCALE'; dim.inputs['Scale'].default_value = .45; L.new(hue.outputs['Color'], dim.inputs[0])
    L.new(mixc(nt, on.outputs[0], rgba(lin('F0A070')*.30 if COL == 'yellow' else lin('D9A58C')*.22 + hsv_raw((H0 + H1)/2, SAT*.75, .85)*.16), dim.outputs[0]), b.inputs['Base Color']); return m
m_led = led_material()

# ---------------------------------------------------------------- mesh helpers (layout coordinates in, world out)
def mesh(name, v, f, mat, world=True, smooth_=True):
    v = np.asarray(v, np.float64).copy()
    if world: v[:, 0] -= SW/2; v[:, 1] = SH/2 - v[:, 1]
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(p) for p in v], [], f); me.update()
    if smooth_: me.polygons.foreach_set('use_smooth', [True]*len(me.polygons))
    me.materials.append(mat); o = bpy.data.objects.new(name, me); S.collection.objects.link(o); return o
def fillet(pts, n=8):
    out = []
    for i, (x, y, r) in enumerate(pts):
        if r == 0 or i in (0, len(pts) - 1): out.append((x, y)); continue
        p = np.array([x, y]); a = np.array(pts[i-1][:2]) - p; c_ = np.array(pts[i+1][:2]) - p
        la, lc = np.linalg.norm(a), np.linalg.norm(c_); a /= la; c_ /= lc
        half = math.acos(np.clip(a @ c_, -1, 1)) / 2; t = min(r / math.tan(half), la*.49, lc*.49); r = t*math.tan(half)
        ctr = p + (a + c_)/np.linalg.norm(a + c_)*r/math.sin(half)
        v0, v1 = p + a*t - ctr, p + c_*t - ctr; a0 = math.atan2(v0[1], v0[0]); da = (math.atan2(v1[1], v1[0]) - a0 + math.pi) % (2*math.pi) - math.pi
        out += [(ctr[0] + r*math.cos(a0 + da*k_/n), ctr[1] + r*math.sin(a0 + da*k_/n)) for k_ in range(n + 1)]
    return out
def loft(name, rect, r, prof, mat, cap=True, n=12, world=True):
    """rounded rectangle swept along an (inset, z) profile"""
    x0, y0, x1, y1 = rect[:4]; v = []; f = []
    for d, z in prof:
        q = max(r - d, .02); e = max(r, d)
        e = min(e, (x1 - x0)/2 - .01, (y1 - y0)/2 - .01) if d > r else e
        for (cx, cy, a0) in ((x1 - e, y0 + e, -90), (x1 - e, y1 - e, 0), (x0 + e, y1 - e, 90), (x0 + e, y0 + e, 180)):
            for i in range(n):
                a = math.radians(a0 + 90*i/(n - 1)); v.append((cx + q*math.cos(a), cy + q*math.sin(a), z))
    m = 4*n
    for j in range(len(prof) - 1):
        for i in range(m): f.append((j*m + i, j*m + (i + 1) % m, (j + 1)*m + (i + 1) % m, (j + 1)*m + i))
    if cap: f.append(tuple(range((len(prof) - 1)*m, len(prof)*m)))
    return mesh(name, v, f, mat, world)
def key_prof(zb, zt, half, edge=2.1, dome=.5):
    p = fillet([(0, zb, 0), (0, zt, edge), (edge + .01, zt, 0)], 8)
    return p + [(s, zt + dome*math.sin(math.pi/2*(s - edge)/(half - edge))) for s in np.linspace(edge + .4, half - .05, 9)]
def key(name, mat=None, zt=KEYTOP, dome=.5):
    x0, y0, x1, y1, r = KEYS[name]; return loft(name, (x0, y0, x1, y1), r, key_prof(-3.2, zt, min(x1 - x0, y1 - y0)/2, dome=dome), mat or m_rub)
def lathe(name, cx, cy, prof, mat, nseg=96, rib=None):
    """prof: (r, z, rib weight); rib(theta) in 0..1 pulls the radius in"""
    v = []; f = []
    for (r, z, w) in prof:
        for i in range(nseg):
            a = 2*math.pi*i/nseg; rr = r - (w*rib(a) if rib and w else 0); v.append((cx + rr*math.cos(a), cy + rr*math.sin(a), z))
    for j in range(len(prof) - 1):
        for i in range(nseg): f.append((j*nseg + i, j*nseg + (i + 1) % nseg, (j + 1)*nseg + (i + 1) % nseg, (j + 1)*nseg + i))
    return mesh(name, v, f, mat)
def disc(name, cx, cy, R, zf, mat, nr=28, nseg=128):
    """disc whose height is a function of the local position"""
    v = []; f = []
    for j in range(nr, 0, -1):
        r = R*j/nr
        for i in range(nseg):
            a = 2*math.pi*i/nseg; x, y = r*math.cos(a), r*math.sin(a); v.append((cx + x, cy + y, zf(x, y)))
    for j in range(nr - 1):
        for i in range(nseg): f.append((j*nseg + i, j*nseg + (i + 1) % nseg, (j + 1)*nseg + (i + 1) % nseg, (j + 1)*nseg + i))
    v.append((cx, cy, zf(0, 0))); c = len(v) - 1
    for i in range(nseg): f.append(((nr - 1)*nseg + i, (nr - 1)*nseg + (i + 1) % nseg, c))
    return mesh(name, v, f, mat)

# ---------------------------------------------------------------- the moulded body: one height field
def sd_rr(X, Y, x0, y0, x1, y1, r):
    qx = np.abs(X - (x0 + x1)/2) - (x1 - x0)/2 + r; qy = np.abs(Y - (y0 + y1)/2) - (y1 - y0)/2 + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r
def grow(rc, g): return (rc[0] - g, rc[1] - g, rc[2] + g, rc[3] + g, (rc[4] if len(rc) > 4 else 0) + g)
def dent(sd, depth, wall): return -depth*smooth(-sd/wall)
MRG = 6
nx, ny = int((SW + 2*MRG)*HS) + 1, int((SH + 2*MRG)*HS) + 1
X, Y = np.meshgrid(-MRG + np.arange(nx)/HS, -MRG + np.arange(ny)/HS)
Hf = np.zeros_like(X)
d = -sd_rr(X, Y, 0, 0, SW, SH, 50); ER = 8.0                                   # the edge rolls off all round
Hf -= np.where(d < ER, ER - np.sqrt(np.clip(ER*ER - (ER - np.clip(d, 0, ER))**2, 0, None)), 0) + np.clip(-d, 0, 4)*2.5
for yy_ in np.arange(540, 690, 11.0):                                           # grip notches moulded into both long edges
    for xx_ in (-4, SW + 4): Hf += dent(sd_rr(X, Y, xx_ - 12.5, yy_ - 2.9, xx_ + 12.5, yy_ + 2.9, 2.9), 2.6, 2.2)
Hf += dent(sd_rr(X, Y, *grow(BADGE + (8.5,), 4.5)), .9, 3.4) + dent(sd_rr(X, Y, *grow(BADGE + (8.5,), 1.2)), 4.6, 1.5)
Hf += dent(sd_rr(X, Y, *grow(DISP + (14.5,), .7)), 4.5, 1.4)
Hf += dent(sd_rr(X, Y, *grow(LCD + (8,), .7)), 4.0, 1.4)
for n_, rc in KEYS.items():
    if n_ in MODES or n_ in MODS: continue
    Hf += dent(sd_rr(X, Y, *grow(rc, 3.2)), .7, 2.6) + dent(sd_rr(X, Y, *grow(rc, .75)), 3.4, 1.2)
Hf += dent(sd_rr(X, Y, *MODEPAN), 2.6, 1.4)
Hf += dent(sd_rr(X, Y, *DECK), 1.5, 3.2)                                        # the control deck is a shallow pan
for n_, (cx, cy, R, ang) in KNOBS.items():
    dd = np.hypot(X - cx, Y - cy); Hf += dent(dd - (R + 2.8), 5.0, 1.5) + .9*np.cos(np.clip((dd - (R + 4.7))/1.9, -1, 1)*math.pi/2)**2
    if n_ == 'SHAPE':                                                           # a moulded pip at each of the seven detents
        for i in range(7):
            px, py = polar(cx, cy, R + 9.6, -135 + 45*i); r2 = (X - px)**2 + (Y - py)**2; Hf += np.where(r2 < 1.9**2, .95*np.sqrt(np.clip(1 - r2/1.9**2, 0, 1)), 0)
Hf += dent(sd_rr(X, Y, *grow(MAT, .7)), 3.4, 1.3)
Hf += dent(sd_rr(X, Y, *grow(SLOT, 2.6)), .8, 2.2) + dent(sd_rr(X, Y, *SLOT), 3.6, 1.2)
Hf += dent(sd_rr(X, Y, *grow(COLLAR, .7)), 3.6, 1.3)
for (sx_, sy_) in SCREWS: Hf += dent(np.hypot(X - sx_, Y - sy_) - 5.6, 5.2, 1.1)
em_ = Image.new('L', (nx, ny), 0); f_ = ImageFont.truetype(F_XB, round(10.5*HS)); de = ImageDraw.Draw(em_); xx_ = (SW/2 - 34 + MRG)*HS    # raised moulded lettering
for ch in 'LED LAB':
    de.text((xx_, (827 + MRG)*HS), ch, font=f_, fill=255, anchor='lm'); xx_ += f_.getlength(ch) + 2.2*HS
Hf += .9*np.asarray(em_.filter(ImageFilter.GaussianBlur(.22*HS)), np.float64)/255
def grid_mesh(name, X, Y, Z, mat):
    ny_, nx_ = X.shape; co = np.stack([X - SW/2, SH/2 - Y, Z], -1).reshape(-1, 3).astype(np.float32)
    idx = np.arange(ny_*nx_).reshape(ny_, nx_); q = np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new(name); me.vertices.add(len(co)); me.vertices.foreach_set('co', co.ravel())
    me.loops.add(q.size); me.loops.foreach_set('vertex_index', q.ravel().astype(np.int32)); me.polygons.add(len(q)); me.polygons.foreach_set('loop_start', (np.arange(len(q))*4).astype(np.int32))
    me.update(calc_edges=True); me.validate(); me.polygons.foreach_set('use_smooth', np.ones(len(q), bool)); me.materials.append(mat)
    o = bpy.data.objects.new(name, me); S.collection.objects.link(o); return o
grid_mesh('body', X, Y, Hf, m_body)

# ---------------------------------------------------------------- the badge
bx0, by0, bx1, by1 = BADGE; ZB = -5.0; BT = -.7; FR = 6.0
case = fillet([(.9, ZB, 0), (0, ZB + .8, .5), (0, BT - .9, .8), (1.6, BT - .9, .2), (1.9, BT - .45, .15), (2.4, BT - .45, .15), (2.8, BT, .3), (FR - .3, BT, .3), (FR, BT - 1.4, 0)])
loft('case', BADGE, 8.5, case, m_case, cap=False)
loft('border', BADGE, 8.5, fillet([(FR - .2, BT - 1.5, 0), (9.2, BT - 1.5, .3), (9.5, ZB + 1.7, 0)], 4), m_case, cap=False)
ZP = ZB + 1.6
loft('pcb', BADGE, 8.5, [(9.0, ZP), (9.6, ZP)], m_pcb)
loft('plexi edge', BADGE, 8.5, [(FR + .05, BT - .5), (FR + .12, BT - .1), (FR + .55, BT - .02), (FR + .7, BT - .02)], m_edge, cap=False)
loft('plexi', BADGE, 8.5, [(FR + .7, BT - .02), (FR + .8, BT - .02)], m_plexi)
p_body = loft('led body', (-1.95, -1.45, 1.95, 1.45), .4, fillet([(0, 0, 0), (0, 1.15, .28), (.3, 1.42, .25), (.5, 1.42, 0)], 5), m_led, world=False)
p_end = loft('led end', (-.85, -1.4, .85, 1.4), .6, [(0, 0), (0, .35)] + [(.55*(1 - math.cos(math.pi/2*k_/6)), .35 + .7*math.sin(math.pi/2*k_/6)) for k_ in range(1, 7)], m_solder, world=False)
p_pad = loft('led pad', (-3.5, -1.6, 3.5, 1.6), .6, [(0, 0), (0, .08), (.1, .1)], m_solder, world=False)
ANG = math.radians(60)
for j in range(11):
    for i in range(44):
        wx = FX0 + (i + .5)*PITCH - SW/2; wy = SH/2 - ((by0 + by1)/2 + (j - 5)*PITCH); a = ANG + rng.normal(0, .012)
        for proto, dx, z in ((p_pad, 0, ZP), (p_body, 0, ZP + .06), (p_end, 2.35, ZP + .06), (p_end, -2.35, ZP + .06)):
            o = bpy.data.objects.new(proto.name, proto.data); S.collection.objects.link(o)
            o.location = (wx + dx*math.cos(a), wy + dx*math.sin(a), z); o.rotation_euler = (0, 0, a + (math.pi if dx < 0 else 0))
for o in (p_body, p_end, p_pad): o.hide_render = True

# ---------------------------------------------------------------- display and preset window
bez = fillet([(0, -4.6, 0), (0, 1.1, 1.3), (2.6, 1.3, 1.0), (DB - .7, -2.75, .25), (DB - .1, -2.75, 0)], 8)
loft('bezel', DISP, 14, bez, m_blk, cap=False); loft('glass', DISP, 14, [(DB - .1, -2.8), (DB + .5, -2.8)], m_glass)
bez = fillet([(0, -4.2, 0), (0, .5, .8), (1.4, .6, .6), (LB - .5, -2.0, .2), (LB - .1, -2.0, 0)], 6)
loft('lcd bezel', LCD, 7.4, bez, m_blk, cap=False); loft('lcd glass', LCD, 7.4, [(LB - .1, -2.05), (LB + .4, -2.05)], m_lcd)

# ---------------------------------------------------------------- keys, light pipes
def pipe(cx, cy, w, h, z, mat): loft('pipe', (cx - w/2, cy - h/2, cx + w/2, cy + h/2), h/2 - .01, fillet([(0, z - .6, 0), (0, z + .55, .5), (.55, z + .62, 0)], 5) + [(h/2 - .05, z + .8)], mat)
for n_ in ('UNDO', 'REDO', 'PREV', 'NEXT', 'RANDOM', 'DESIGNS', 'MORE'): key(n_)
for n_ in MODES:
    act = n_ == 'PATTERN'; key(n_, zt=1.1 if act else 1.9); x0, y0, x1, y1, r = KEYS[n_]
    pipe((x0 + x1)/2, y0 + 8.6, 22, 3.6, 1.2 if act else 2.0, m_on if act else m_off)
loft('mat', MAT, 11, fillet([(0, -3.6, 0), (0, -.7, .8), (1.2, -.6, 0)], 6) + [(6, -.6)], m_rub)
for n_ in MODS:
    key(n_, zt=1.6 if MOD_ON[n_] else 2.3); x0, y0, x1, y1, r = KEYS[n_]
    pipe((x0 + x1)/2, y0 + 10.2, 15, 3.8, 1.75 if MOD_ON[n_] else 2.45, m_on if MOD_ON[n_] else m_off)
loft('collar', COLLAR, 14, fillet([(0, -3.9, 0), (0, -.5, .9), (1.4, -.35, 0)], 6) + [(8, -.35)], m_blk)
loft('send', SEND, 11, fillet([(0, -1.0, 0), (0, 3.6, 2.6), (4.2, 3.9, 1.2), (6.4, 3.0, 1.5), (12, 2.75, 0)], 8) + [(21, 2.9)], m_blue)
lathe('lamp ring', LAMP[0], LAMP[1], [(LAMP[2] + 2.0, -.5, 0), (LAMP[2] + 1.9, .35, 0), (LAMP[2] + 1.3, .65, 0), (LAMP[2] + .2, .3, 0)], m_blk, 48)
disc('lamp', LAMP[0], LAMP[1], LAMP[2] + .2, lambda x, y: .25 + 1.3*math.sqrt(max(0, 1 - (x*x + y*y)/(LAMP[2] + .2)**2)), m_link, 10, 40)
# output slider thumb with moulded ribs
tx = OUT_X[OUT_SEL]; ty = (SLOT[1] + SLOT[3])/2
loft('thumb', (tx - 12.5, ty - 7.6, tx + 12.5, ty + 7.6), 4.5, key_prof(-3.4, 1.6, 7.6, edge=1.4, dome=.25), m_rub)
for dx in (-5.4, -2.7, 2.7, 5.4): loft('rib', (tx + dx - .85, ty - 5.4, tx + dx + .85, ty + 5.4), .84, [(0, 1.5), (0, 2.25), (.3, 2.6), (.8, 2.7)], m_rub)
loft('thumb mark', (tx - .75, ty - 5.6, tx + .75, ty + 5.6), .74, [(0, 1.5), (0, 2.3), (.3, 2.6), (.7, 2.7)],
     principled('white', ink=False, Base_Color=INK_W, Roughness=.4))

# ---------------------------------------------------------------- dials: ribbed rubber tyre, glossy hub with a finger dimple
def dial(name, cx, cy, R, ang):
    big = R > 40; nr = 34 if big else 22; amp = 1.9 if big else 1.6
    def rib(a): return amp*(.5 - .5*math.cos(nr*a))**1.6
    sh = 6.4 if big else 5.4; top = 8.6 if big else 7.6; lip = 2.4 if big else 2.0
    prof = [(R, -4.6, .9), (R - .3, top - sh*.9, 1.0)]
    for k_ in range(1, 9):
        t = k_/8*math.pi/2; prof.append((R - .3 - sh*(1 - math.cos(t)), top - sh*.9 + sh*.9*math.sin(t), max(0, 1 - k_/7.0)))
    r1 = R - .3 - sh; prof += [(r1 - lip*.6, top + .12, 0), (r1 - lip, top, 0), (r1 - lip - .5, top - .45, 0), (r1 - lip - .6, top - 1.5, 0)]
    lathe(name, cx, cy, prof, m_rub, 8*nr, rib)
    Rc = r1 - lip - .45; a = math.radians(ang); dc_ = Rc*.56; ddx, ddy = dc_*math.sin(a), -dc_*math.cos(a); rd = Rc*(.32 if big else .36); dep = 2.8 if big else 1.9
    def zf(x, y):
        r = math.hypot(x, y)/Rc; z = top - 1.15 + .9*(1 - r*r) - .5*max(0, (r - .86)/.14)**2 - .45*math.exp(-((r - .74)/.035)**2)
        q = math.hypot(x - ddx, y - ddy)/rd
        return z - (dep*(1 - q*q)**2 if q < 1 else 0)
    disc(name + ' hub', cx, cy, Rc, zf, m_cap, 34 if big else 26, 160 if big else 112)
for n_, (cx, cy, R, ang) in KNOBS.items(): dial(n_, cx, cy, R, ang)

# ---------------------------------------------------------------- screws
for i, (sx_, sy_) in enumerate(SCREWS):
    a = rng.uniform(0, math.pi); ca, sa = math.cos(a), math.sin(a)
    def zf(x, y, ca=ca, sa=sa):
        u, v = x*ca + y*sa, -x*sa + y*ca; r = math.hypot(x, y); z = -4.9 + 1.2*math.sqrt(max(0, 1 - (r/4.6)**2))*.9 + .2
        cr = max(float(smooth((.62 - abs(u))/.3))*float(smooth((2.7 - abs(v))/.4)), float(smooth((.62 - abs(v))/.3))*float(smooth((2.7 - abs(u))/.4)))
        return z - 1.0*cr
    disc('screw', sx_, sy_, 4.3, zf, m_zinc, 18, 72)

# ---------------------------------------------------------------- light: ONE direction, top left; a soft box in the same place for the speculars
Ldir = Vector((-.47, .50, .73)).normalized()
sun = bpy.data.lights.new('sun', 'SUN'); sun.energy = P['sun']; sun.angle = math.radians(6); sun.color = (1, .975, .94)
so = bpy.data.objects.new('sun', sun); S.collection.objects.link(so); so.rotation_euler = (-Ldir).to_track_quat('-Z', 'Y').to_euler()
w = bpy.data.worlds.new('w'); S.world = w; w.use_nodes = True; nt = w.node_tree; N = nt.nodes
bg = next(n for n in N if n.type == 'BACKGROUND'); tc = N.new('ShaderNodeTexCoord'); dt = N.new('ShaderNodeVectorMath'); dt.operation = 'DOT_PRODUCT'; dt.inputs[1].default_value = tuple(Ldir)
mr = N.new('ShaderNodeMapRange'); mr.interpolation_type = 'SMOOTHSTEP'; mr.inputs['From Min'].default_value = .80; mr.inputs['From Max'].default_value = .975
mr.inputs['To Min'].default_value = P['amb']; mr.inputs['To Max'].default_value = P['amb'] + P['box']
nt.links.new(tc.outputs['Generated'], dt.inputs[0]); nt.links.new(dt.outputs['Value'], mr.inputs['Value']); nt.links.new(mr.outputs[0], bg.inputs[1]); bg.inputs[0].default_value = (1, .985, .96, 1)
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = SH; cam.clip_end = 2000
co = bpy.data.objects.new('c', cam); S.collection.objects.link(co); S.camera = co; co.location = (0, 0, 400)

# ---------------------------------------------------------------- render
S.render.engine = 'CYCLES'; c = S.cycles; c.device = 'CPU'; c.samples = P['spp']; c.seed = P['seed']; c.use_adaptive_sampling = True; c.adaptive_threshold = .015
c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.max_bounces = 5; c.sample_clamp_indirect = 6; c.pixel_filter_type = 'BLACKMAN_HARRIS'; c.filter_width = 1.5
S.render.threads_mode = 'FIXED'; S.render.threads = P['threads']
RW, RH = SW*K, SH*K
S.render.resolution_x, S.render.resolution_y = RW, RH; S.render.resolution_percentage = 100
if P['crop']:      # crop=x0,y0,x1,y1 in points: render only that part (for close looks while iterating)
    q = [float(s) for s in P['crop'].split(',')]; S.render.use_border = True; S.render.use_crop_to_border = False
    S.render.border_min_x, S.render.border_max_x = q[0]/SW, q[2]/SW; S.render.border_min_y, S.render.border_max_y = 1 - q[3]/SH, 1 - q[1]/SH
S.view_settings.view_transform = 'Raw' if 'Raw' in [i.identifier for i in S.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Standard'
fd, exr = tempfile.mkstemp(suffix='.exr', dir=os.path.dirname(P['out'])); os.close(fd)
S.render.image_settings.file_format = 'OPEN_EXR'; S.render.image_settings.color_depth = '32'; S.render.filepath = exr
bpy.ops.render.render(write_still=True)
im = bpy.data.images.load(exr); im.colorspace_settings.name = 'Non-Color'
a = np.empty(RW*RH*4, np.float32); im.pixels.foreach_get(a); a = a.reshape(RH, RW, 4)[::-1, :, :3].astype(np.float64); os.remove(exr)

# ---------------------------------------------------------------- grade (linear light): bloom from everything that glows
def blur(x, s):
    hh, ww = x.shape[:2]; p = int(3*s) + 1; y = np.pad(x, ((p, p), (p, p), (0, 0)), mode='edge'); mh, mw = y.shape[:2]
    fx = np.fft.rfftfreq(mw)[None, :]; fy = np.fft.fftfreq(mh)[:, None]; g = np.exp(-2*(math.pi*s)**2*(fx*fx + fy*fy))
    return np.stack([np.fft.irfft2(np.fft.rfft2(y[..., k_])*g, s=(mh, mw))[p:-p, p:-p] for k_ in range(3)], -1)
src = np.asarray(Image.fromarray((np.clip(emit, 0, 4)*60).astype(np.uint8)).resize((RW, RH), Image.BOX), np.float64)/60*EMS*.55 if False else None
src = np.stack([np.asarray(Image.fromarray(emit[..., k_], 'F').resize((RW, RH), Image.BOX), np.float64) for k_ in range(3)], -1)*EMS*.5
yy, xx = np.mgrid[0:RH, 0:RW]; yy = (yy + .5)/K; xx = (xx + .5)/K
def blob(cx, cy, r, col, amp): src[...] += np.exp(-((xx - cx)**2 + (yy - cy)**2)/(2*r*r))[..., None]*col*amp
led = np.zeros((RH, RW, 3)); by_ = (by0 + by1)/2
ys_ = slice(int((by0 - 2)*K), int((by1 + 2)*K)); sx = xx[ys_]; sy = yy[ys_]
for j in range(11):
    for i in range(44):
        b = LEDB[j, i]
        if b <= 0: continue
        t = (b - ON)/(1 - ON); cxl, cyl = FX0 + (i + .5)*PITCH, by_ + (j - 5)*PITCH; x0_, x1_ = int((cxl - 6)*K), int((cxl + 6)*K) + 1
        led[ys_, x0_:x1_] += np.exp(-((sx[:, x0_:x1_] - cxl)**2 + (sy[:, x0_:x1_] - cyl)**2)/(2*1.5**2))[..., None]*hsv(30 + 14*t, 1, 1)*(.7 + 3.2*t)
src += led
for n_ in MODES + MODS:
    x0, y0, x1, y1, r = KEYS[n_]
    if n_ == 'PATTERN' or MOD_ON.get(n_): blob((x0 + x1)/2, y0 + (8.6 if n_ in MODES else 10.2), 3.6, C_AMB, 3.2)
blob(LAMP[0], LAMP[1], 3.4, C_GRN, 3.0)
glow = .22*blur(src, 1.6*K) + .34*blur(src, 5*K) + .20*blur(src, 14*K) + .10*blur(src, 34*K)
if not P['crop']: print('CAL face raw', a[int(22*K):int(50*K), int(60*K):int(120*K)].mean((0, 1)))
a = a*P['exposure']*CAL + P['bloom']*glow*.55
def shoulder(x, k_=.70): return np.where(x < k_, x, k_ + (1 - k_)*(1 - np.exp(-(np.maximum(x, k_) - k_)/(1 - k_))))
Yl = (a*[.2126, .7152, .0722]).sum(-1, keepdims=True); a = np.maximum(Yl + (a - Yl)*1.08, 0)
a = np.clip(shoulder(a), 0, 1); s = np.where(a <= .0031308, a*12.92, 1.055*a**(1/2.4) - .055)
r2 = np.random.default_rng(P['seed']); s = s*255 + r2.random(s.shape) - r2.random(s.shape)
out = Image.fromarray(np.clip(np.round(s), 0, 255).astype(np.uint8), 'RGB')
if P['crop']: q = [int(float(v)*K) for v in P['crop'].split(',')]; out = out.crop(q)
out.save(P['out']); print('wrote', P['out'], out.size)
if P['detail'] and K >= 3 and not P['crop'] and os.path.basename(P['out']) == 'main.png':
    out.crop((0, 500*K, SW*K, 820*K)).save(os.path.join(os.path.dirname(P['out']), 'detail.png'))
