#!/usr/bin/env python3
"""Concept B, "Studio synthesizer": second step. Takes the path-traced panel (render.py -> panel_lit_s<N>.npy, and panel_off_s<N>.npy from lamps=0; linear light)
and adds what the app would draw or print: engraved scales and labels, key legends, the scope display (curve, level,
field), the dot-matrix preset name, glass reflections and the glow of everything that is lit.
  python3 compose.py s=3 out=main.png        (s must match the render; detail=1 also writes detail.png)
  python3 compose.py s=3 colour=blue out=alt.png   (the one colour setting: yellow red green blue purple white)"""
import sys, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from layout import *
P = dict(s=3.0, out='main.png', detail=0, seed=7, exposure=1.0, colour='yellow')
for a in sys.argv[1:]:
    k, v = a.split('=', 1); P[k] = type(P[k])(v)
s = P['s']; SS = 2; q = s * SS                    # masks are drawn at twice the size, then reduced
img = np.load(os.path.join(HERE, 'panel_lit_s%g.npy' % s)).astype(np.float64)
if P['colour'] != 'yellow':
    # the render is yellow. Everything the lamps add (lit minus unlit render, spill included) is given the new colour:
    # dim-to-bright hue from the green/red ratio, whiteness from blue/red.
    off = np.load(os.path.join(HERE, 'panel_off_s%g.npy' % s)).astype(np.float64); D = np.clip(img - off, 0, None)
    r_ = D[..., 0] + 1e-6; u = np.clip(D[..., 1] / r_ / .62, 0, 1); wh = np.clip((D[..., 2] / r_ - .03) * .75, 0, 1)[..., None]
    yb, xb = np.mgrid[0:img.shape[0], 0:img.shape[1]] / s; inb = ((xb > B_X0) & (xb < B_X0 + B_W) & (yb > B_Y0) & (yb < B_Y0 + B_H))[..., None]
    set_colour(P['colour']); img = off / (1 + np.where(inb, 90, 4) * r_[..., None]) + r_[..., None] * (tone(u) * (1 - wh) + wh)      # a lit lens hides its own body colour
img = img * P['exposure']
hh, ww = img.shape[:2]
FONT = '/usr/share/fonts/opentype/inter/Inter-%s.otf'; MONO = '/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-%s.ttf'
_fc = {}
def font(path, size):
    k = (path, round(size * q)); _fc[k] = _fc.get(k) or ImageFont.truetype(path, k[1]); return _fc[k]

class Mask:
    """a coverage layer drawn in points"""
    def __init__(self): self.im = Image.new('L', (ww * SS, hh * SS), 0); self.d = ImageDraw.Draw(self.im)
    def text(self, x, y, t, size=9.0, weight='SemiBold', track=.7, anchor='m', mono=False, v=255):
        f = font((MONO if mono else FONT) % weight, size); ws = [f.getlength(c) for c in t]; tot = sum(ws) + track * q * (len(t) - 1)
        x0 = x * q - (tot / 2 if anchor == 'm' else tot if anchor == 'r' else 0)
        for c, w_ in zip(t, ws):
            self.d.text((x0, y * q), c, font=f, fill=v, anchor='lm'); x0 += w_ + track * q
        return tot / q
    def line(self, x0, y0, x1, y1, w, v=255): self.d.line([(x0 * q, y0 * q), (x1 * q, y1 * q)], fill=v, width=max(1, round(w * q)))
    def poly(self, pts, v=255): self.d.polygon([(x * q, y * q) for x, y in pts], fill=v)
    def rect(self, x0, y0, x1, y1, r=0, v=255): self.d.rounded_rectangle([x0 * q, y0 * q, x1 * q, y1 * q], radius=r * q, fill=v)
    def ray(self, cx, cy, ang, r0, r1, w, v=255):
        a = math.radians(ang); dx, dy = math.sin(a), -math.cos(a); nx, ny = -dy, dx; h = w / 2
        self.poly([(cx + dx*r0 + nx*h, cy + dy*r0 + ny*h), (cx + dx*r1 + nx*h, cy + dy*r1 + ny*h), (cx + dx*r1 - nx*h, cy + dy*r1 - ny*h), (cx + dx*r0 - nx*h, cy + dy*r0 - ny*h)], v)
    def arc(self, cx, cy, r, a0, a1, w, v=255):      # angles as on the knobs: 0 = up, clockwise
        self.d.arc([(cx - r) * q, (cy - r) * q, (cx + r) * q, (cy + r) * q], a0 - 90, a1 - 90, fill=v, width=max(1, round(w * q)))
    def get(self, blur=0.0):
        a = np.asarray(self.im.resize((ww, hh), Image.LANCZOS), np.float64) / 255
        return gblur(a, blur) if blur else a
def gblur(a, sig):
    """Gaussian blur, sigma in points (FFT, edges repeated)"""
    sg = sig * s; p = int(3 * sg) + 1; y = np.pad(a, ((p, p), (p, p)) + ((0, 0),) * (a.ndim - 2), mode='edge'); m0, m1 = y.shape[:2]
    g = np.exp(-2 * (math.pi * sg) ** 2 * (np.fft.fftfreq(m0)[:, None] ** 2 + np.fft.rfftfreq(m1)[None, :] ** 2))
    f = lambda z: np.fft.irfft2(np.fft.rfft2(z) * g, s=(m0, m1))[p:-p, p:-p]
    return f(y) if a.ndim == 2 else np.stack([f(y[..., k]) for k in range(a.shape[-1])], -1)
def shift(a, d):
    n = max(1, round(d * s)); o = np.zeros_like(a); o[n:, n:] = a[:-n, :-n]; return o
def polar(cx, cy, ang, r): a = math.radians(ang); return cx + r * math.sin(a), cy - r * math.cos(a)

# ================================================================ 1. engraving, filled black, on the champagne plate
E = Mask()
E.text(W / 2 - 52, 51.5, 'LED LAB', 9.5, 'Bold', 2.6, 'r'); E.text(W / 2 - 41, 51.5, 'PATTERN SYNTHESIZER', 9.0, 'Medium', 1.5, 'l')
E.rect(W / 2 - 47.1, 47.2, W / 2 - 46.1, 55.8)
for n_, kx, ky, R, ang in KNOBS:
    if n_ == 'SHAPE':
        for a_, lab in zip(SHAPE_ANG, SHAPES):
            E.ray(kx, ky, a_, R + 3.2, R + 8.0, 1.3)
            lx, ly = polar(kx, ky, a_, R + 11.5)
            if a_ == 0: E.text(lx, ly - 3.5, lab)
            else: E.text(lx, ly + (3.2 if abs(a_) == 135 else -2.2 if abs(a_) == 45 else 0), lab, anchor='l' if a_ > 0 else 'r')
        E.text(kx, ky + R + 20, n_, 10.5, 'Bold', 2.2)
    else:
        E.arc(kx, ky, R + 3.6, -135, 135, .7)
        for k in range(21):
            a_ = -135 + 13.5 * k; E.ray(kx, ky, a_, R + 3.3, R + (8.2 if k % 2 == 0 else 6.2), 1.1 if k % 2 == 0 else .75)
        E.text(kx, ky + R + 11.5, n_, 10.5, 'Bold', 2.2)
ox_, oy_, orr = OUT
for a_, lab in zip(OUT_ANG, OUTS):
    E.ray(ox_, oy_, a_, orr + 5.5, orr + 9.5, 1.3); lx, ly = polar(ox_, oy_, a_, orr + 13)
    if abs(a_) == 90: E.text(lx, ly, lab, anchor='l' if a_ > 0 else 'r')
    else: E.text(lx + (10 if a_ > 0 else -12), ly - 3.5, lab)
E.text(ox_, oy_ + orr + 19, 'OUTPUT', 10.5, 'Bold', 2.2)
# a fine engraved line fences the selectors from the four continuous controls
e = E.get()
lip = np.clip(shift(e, .45) - e, 0, 1)                     # the far wall of each groove catches the light
img = img * (1 - e[..., None] * .93) + img * lip[..., None] * .55

# ================================================================ 2. legends on the keys, print on the black pockets
def centre(rc): return (rc[1] + rc[3]) / 2, (rc[2] + rc[4]) / 2
dark = Mask(); cream = Mask(); eng = Mask(); white = Mask()
for rc in MODS: (dark if rc[0] in MOD_ON else cream).text(*centre(rc), rc[0], 9.5, 'Bold', 1.1)
for rc in MODES: (dark if rc[0] == 'PATTERN' else cream).text(*centre(rc), rc[0], 9.5, 'Bold', 1.1)
for rc in SMALL: eng.text(*centre(rc), rc[0], 9.0, 'Bold', .7)
for rc in PRE_KEYS:
    cx, cy = centre(rc)
    if rc[0] == 'RANDOM': eng.text(cx, cy, rc[0], 9.0, 'Bold', .9)
    else:
        d = -1 if rc[0] == 'prev' else 1; eng.poly([(cx + d * 5.5, cy), (cx - d * 4, cy - 6.5), (cx - d * 4, cy + 6.5)])
dark.text((SEND[0] + SEND[2]) / 2 + 2, (SEND[1] + SEND[3]) / 2, 'SEND', 19, 'Bold', 5.0)
white.text(LAMP[0] + 11, LAMP[1], 'BADGE LINKED', 9.0, 'SemiBold', 1.3, 'l')
m = eng.get(); lip = np.clip(shift(m, .4) - m, 0, 1); img = img * (1 - m[..., None] * .92) + img * lip[..., None] * .5
m = cream.get()[..., None]; img = img * (1 - m) + m * np.array([.62, .60, .56])
m = white.get()[..., None]; img = img * (1 - m) + m * np.array([.60, .58, .54])

# ================================================================ 3. what the glass shows (added light)
lit = np.zeros_like(img)
YEL = tone(.80); HOT = tone(1.0) * .55 + .45; DIMC = tone(.30)
def add(mask, col, k=1.0): lit[...] += mask[..., None] * np.asarray(col) * k
# --- graticule: faint, like unlit print behind the glass
g = Mask(); x0, y0, x1, y1 = CV
for k in range(9): g.line(x0 + (x1 - x0) * k / 8, y0, x0 + (x1 - x0) * k / 8, y1, .34)
for k in range(5): g.line(x0, y0 + (y1 - y0) * k / 4, x1, y0 + (y1 - y0) * k / 4, .34)
for k in range(41): g.line(x0 + (x1 - x0) * k / 40, (y0 + y1) / 2 - 1.3, x0 + (x1 - x0) * k / 40, (y0 + y1) / 2 + 1.3, .3)
for k in range(21): g.line((x0 + x1) / 2 - 1.3, y0 + (y1 - y0) * k / 20, (x0 + x1) / 2 + 1.3, y0 + (y1 - y0) * k / 20, .3)
add(g.get(), DIMC, .085)
# --- curve: dim everywhere, bright with a filled glow where it is above the level
n = 700; pp = np.linspace(0, 1, n); cvv = curve(pp); xs = x0 + pp * (x1 - x0); ys = y1 - 3 - cvv * (y1 - y0 - 6); ylev = y1 - 3 - LEVEL * (y1 - y0 - 6)
thin = Mask(); thick = Mask(); fill = Mask()
thin.d.line([(x * q, y * q) for x, y in zip(xs, ys)], fill=255, width=round(1.2 * q), joint='curve')
thick.d.line([(x * q, y * q) for x, y in zip(xs, ys)], fill=255, width=round(2.3 * q), joint='curve')
fill.poly([(xs[0], ylev)] + list(zip(xs, np.minimum(ys, ylev))) + [(xs[-1], ylev)])
rowy = (np.arange(hh) + .5) / s; above = np.clip((ylev - rowy) * s + .5, 0, 1)[:, None]
fade = np.clip((ylev - rowy) / (ylev - y0), 0, 1)[:, None]
add(thin.get(), DIMC, .50); tk = thick.get() * above
add(tk, YEL, 1.5); add(thick.get(.5) * above * tk, HOT, 1.3)
add(fill.get() * (.10 + .30 * (1 - fade)), YEL, .55)
# --- level: dashed line with its tag
lv = Mask(); xx = x0
while xx < x1 - 34: lv.line(xx, ylev, min(xx + 5, x1), ylev, .9); xx += 8
lv.text(x1 - 1, ylev - 6.5, 'LEVEL', 9, 'Bold', .6, 'r', mono=True)
add(lv.get(), HOT, .75)
# --- one period as a row of cells: the link between the curve and the field
def cells(vals, cx0, cy0, cw, chh, gap=.55):
    out = np.zeros_like(img); ny, nx = vals.shape[:2]; mk = Mask()
    for j in range(ny):
        for i in range(nx): mk.rect(cx0 + i * cw + gap / 2, cy0 + j * chh + gap / 2, cx0 + (i + 1) * cw - gap / 2, cy0 + (j + 1) * chh - gap / 2, r=.5)
    mm = mk.get(); yy, xx = np.mgrid[0:hh, 0:ww]
    jj = np.clip(((yy + .5) / s - cy0) / chh, 0, ny - 1).astype(int); ii = np.clip(((xx + .5) / s - cx0) / cw, 0, nx - 1).astype(int)
    return mm[..., None] * vals[jj, ii]
fl = field(); per = curve((np.arange(88) + .5) / 88)[None, :]
lit += cells(heat(per), FX0, STRIP_Y[0], CELL, STRIP_Y[1] - STRIP_Y[0]) * 1.25
lit += cells(heat(fl), FX0, FY0, CELL, CELL) * 1.35
# --- annunciators: lit ones bright, the rest are the "unlit segments" one can just make out
an = Mask(); gh = Mask(); xx = FX0 + 1
xx += an.text(xx, ANN_Y, 'CURVE', 9, 'Bold', .8, 'l', mono=True) + 12
for n_ in ('MIRROR', 'TWIST', 'RIPPLE', 'PULSE', 'INVERT'): xx += (an if n_ in MOD_ON else gh).text(xx, ANN_Y, n_, 9, 'Bold', .8, 'l', mono=True) + 9
an.text(FX0 + 88 * CELL - 1, ANN_Y, 'FIELD 88×22', 9, 'Bold', .8, 'r', mono=True)
add(an.get(), YEL, .95); add(gh.get(), DIMC, .075)
# --- preset name, dot matrix
dm = Mask(); du = Mask(); cols = len(PRESET) * 6 - 1; dx0 = (PRE_WIN[0] + PRE_WIN[2]) / 2 - cols * DOT / 2; dy0 = (PRE_WIN[1] + PRE_WIN[3]) / 2 - 3.5 * DOT
for ci, ch in enumerate(PRESET):
    rows_ = GLYPH[ch].split()
    for r_ in range(7):
        for c_ in range(5):
            x_, y_ = dx0 + (ci * 6 + c_ + .5) * DOT, dy0 + (r_ + .5) * DOT
            (dm if rows_[r_][c_] == '1' else du).d.ellipse([(x_ - .98) * q, (y_ - .98) * q, (x_ + .98) * q, (y_ + .98) * q], fill=255)
add(dm.get(), YEL, 1.5); add(du.get(), DIMC, .05)
# the lit print glows a little inside the glass
lit = lit + .35 * gblur(lit, 1.1) + .22 * gblur(lit, 4.0)
gm = Mask(); gm.rect(*GL, r=2.4); gm.rect(*PRE_WIN, r=1.6); glass = gm.get()
img = img + lit * glass[..., None]

# ================================================================ 4. reflections in the panes: a soft window from the top left
yy, xx = np.mgrid[0:hh, 0:ww]; xp = (xx + .5) / s; yp = (yy + .5) / s
def sheen(rc, k, slope=.36, pos=.30, width=.16):
    x0, y0, x1, y1 = rc; u = (xp - x0) / (x1 - x0) + slope * (yp - y0) / (x1 - x0)      # slanted bands
    band = np.exp(-((u - pos) / width) ** 2) + .55 * np.exp(-((u - pos - .30) / .05) ** 2)
    top = np.clip(1.25 - 1.0 * (yp - y0) / (y1 - y0), 0, 1)
    mk = Mask(); mk.rect(x0, y0, x1, y1, r=2); return (mk.get() * band * top * k)[..., None] * np.array([.92, .96, 1.0])
img = img + sheen(GL, .030) + sheen(PRE_WIN, .028, slope=.2)
bi = (B_X0 + B_FR + .9, B_Y0 + B_FR + .9, B_X0 + B_W - B_FR - .9, B_Y0 + B_H - B_FR - .9)
img = img + sheen(bi, .085, slope=.5, pos=.22, width=.12)

# ================================================================ 5. glow of everything brighter than paper white, then the grade
src = np.clip(img - .95, 0, 5.0)
bm = Mask(); bm.rect(B_X0, B_Y0, B_X0 + B_W, B_Y0 + B_H, r=7); src = src * (1 + 1.6 * bm.get()[..., None])      # the small lamps of the badge flare most
bloom = .30 * gblur(src, 1.4) + .20 * gblur(src, 4.5) + .10 * gblur(src, 13)
img = img + bloom
m = dark.get()[..., None]; img = img * (1 - m) + m * np.array([.022, .020, .018])      # legends of the lit keys stay dark inside the glow
def shoulder(x, k=.60): return np.where(x < k, x, k + (1 - k) * (1 - np.exp(-(np.maximum(x, k) - k) / (1 - k))))
Yl = (img * [.2126, .7152, .0722]).sum(-1, keepdims=True); img = np.maximum(Yl + (img - Yl) * 1.10, 0)
img = shoulder(img)
rng = np.random.default_rng(P['seed']); o = srgb(img) * 255 + rng.random(img.shape) - rng.random(img.shape)
out = Image.fromarray(np.clip(np.round(o), 0, 255).astype(np.uint8), 'RGB'); out.save(os.path.join(HERE, P['out'])); print('wrote', P['out'], out.size)
if P['detail']:
    out.crop((round(150 * s), round(395 * s), round(393 * s), round(725 * s))).save(os.path.join(HERE, 'detail.png'))
