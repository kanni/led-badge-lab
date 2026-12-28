#!/usr/bin/env python3
"""LED Lab icon, version 2: the real badge. Tilted SMD LEDs, slim black frame, plexiglass cover, olive nylon.
Usage: icon2.py [out.png] [colour] [supersample=3]     colour = yellow|red|green|blue|white or RRGGBB
LED is the only colour parameter: lit, core, halo, bounce and unlit tones are all derived from it.
Per-pixel shading in linear light, supersampled, bloomed, tone mapped, dithered, fixed seed.
Lengths are in 1024-px icon units. Needs only numpy + Pillow."""
import sys, numpy as np
from PIL import Image
OUT = sys.argv[1] if len(sys.argv) > 1 else 'final2.png'
LED = sys.argv[2] if len(sys.argv) > 2 else 'yellow'
LED = dict(yellow='FFD400', red='FF2814', green='14F03C', blue='1C5CFF', white='E2EAFF').get(LED, LED)
S = int(sys.argv[3]) if len(sys.argv) > 3 else 3
N = 1024 * S
rng = np.random.default_rng(5703)
f = np.float32
ax = (np.arange(N, dtype=f) + .5) / S
X, Y = np.meshgrid(ax, ax)

# ================================================================ helpers
def sm(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def aa(d): return np.clip(.5 + d * S, 0, 1)                     # coverage from signed distance (+ = inside)
def line(d, c, w): return np.exp(-((d - c) / w) ** 2)
def hexc(h):
    c = np.array([int(h[i:i+2], 16) for i in (0, 2, 4)], f) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4).astype(f)
def mix(a, b, t): return a + (b - a) * (t[..., None] if np.ndim(t) == 2 else t)
def curve(x, pts):                                              # smooth-stepped key points
    xs = np.array([p[0] for p in pts], f); ys = np.array([p[1] for p in pts], f)
    fx = np.linspace(xs[0], xs[-1], 2048); i = np.clip(np.searchsorted(xs, fx, 'right') - 1, 0, len(xs) - 2)
    t = (fx - xs[i]) / (xs[i + 1] - xs[i]); t = t * t * (3 - 2 * t)
    return np.interp(x, fx, ys[i] + (ys[i + 1] - ys[i]) * t).astype(f)
def blur(a, sig):
    if a.ndim == 3: return np.stack([blur(a[..., i], sig) for i in range(a.shape[2])], -1)
    s = sig * S; k = 1
    while s / (k * 2) >= 4 and N % (k * 2) == 0: k *= 2
    b = a.reshape(N // k, k, N // k, k).mean((1, 3)) if k > 1 else a
    sk = s / k; r = int(3.5 * sk) + 1
    g = np.exp(-.5 * (np.arange(-r, r + 1) / sk) ** 2).astype(f); g /= g.sum()
    for _ in range(2):
        p = np.pad(b, ((r, r), (0, 0)), mode='edge'); o = np.zeros_like(b)
        for i, w in enumerate(g): o += w * p[i:i + b.shape[0]]
        b = o.T
    return np.asarray(Image.fromarray(b.astype(f)).resize((N, N), Image.BICUBIC)) if k > 1 else b
def bilin(t, u, v):                                             # sample table t[v, u], clamped
    u = np.clip(u, 0, t.shape[1] - 1.001); v = np.clip(v, 0, t.shape[0] - 1.001)
    i, j = u.astype(int), v.astype(int); a, b = u - i, v - j
    return ((t[j, i] * (1 - a) + t[j, i + 1] * a) * (1 - b) + (t[j + 1, i] * (1 - a) + t[j + 1, i + 1] * a) * b).astype(f)
Ldir = np.array([-.40, -.72, .57], f); Ldir /= np.linalg.norm(Ldir)
CLOTH = ('454B2F', '868B5E')                                    # olive nylon: weft, warp
BAND = [(-90, 905), (560, 960), (170, 330), (880, 345)]          # Bezier path of the plasma
LX, LY = -.485, -.875                                           # the same light in the icon plane

# ================================================================ LED colour: everything from one value
L0 = hexc(LED); L0 = L0 / L0.max(); WHITE = float(L0.min())              # WHITE: 0 for pure hues, near 1 for white
def tone(p): return (L0 ** p).astype(f)                         # p > 1 deepens the hue (yellow turns amber)
LEAK = np.array([[0, .05, .01], [.05, 0, .05], [.01, .03, 0]], f) @ L0 + .010  # over-exposure bleeds into the other channels
HALO, AMB, DEEP, PALE = tone(1.42) * (1 - .45 * WHITE), tone(.45), tone(2.7) * (1 - .5 * WHITE), (L0 + 2) / 3
UNLIT = DEEP * .25 + np.array([.215, .120, .100], f)              # dull resin far from any light
def ramp(v):                                                    # film response: exposure and hue follow the drive level
    E = curve(v, [(0, 0), (.10, .03), (.25, .34), (.42, 1.2), (.58, 1.9), (.74, 2.9), (.88, 6), (1., 24), (1.15, 90)]) * (1 - .62 * WHITE * sm(1.05, .7, v))
    a = sm(.10, .62, v)[..., None]
    return 1 - np.exp(-E[..., None] * (tone(2.4) * (1 - a) + tone(1.) * a + LEAK * a))

# ================================================================ geometry
XR, YT, R = 934., 92., 200.                                     # outer case: right edge, top edge, corner radius
FACE0, FACE1, STEP, WLINE = 13., 41., 47., 62.                  # round-over, end of face, step, plexiglass edge
BEV = 19.                                                       # visible thickness of the plexiglass bevel
BORDER = 124.                                                   # case edge to LED field
P = 104.                                                        # LED pitch: just under 8 LEDs across the icon
TILT = np.deg2rad(57); CL, CW = .455 * P, .212 * P              # chip tilt, half length, half width
def sdf(xr, yt, r):                                             # corner that leaves the frame left and bottom
    qx, qy = X - (xr - r), (yt + r) - Y
    px, py = np.maximum(qx, 0), np.maximum(qy, 0); L = np.hypot(px, py)
    d = r - np.where((qx > 0) | (qy > 0), L, np.maximum(qx, qy))
    ox = np.where(L > 0, px / np.maximum(L, 1e-6), qx > qy); oy = np.where(L > 0, py / np.maximum(L, 1e-6), qx <= qy)
    return d.astype(f), ox.astype(f), (-oy).astype(f)           # + inside, outward direction
D, OX, OY = sdf(XR, YT, R)
DF = sdf(XR - BORDER, YT + BORDER, 14.)[0]                      # LED field opening
th = np.arctan2(np.maximum(X - (XR - R), 0), np.maximum((YT + R) - Y, 1e-6))
ARC = np.where(X < XR - R, X - (XR - R), np.where(Y > YT + R, R * np.pi / 2 + Y - (YT + R), th * R)).astype(f)
def rbox(p, q, a, b, r):                                        # rounded box, + inside
    u, v = np.abs(p) - a + r, np.abs(q) - b + r
    return r - np.hypot(np.maximum(u, 0), np.maximum(v, 0)) - np.minimum(np.maximum(u, v), 0)
def shade(h, k):                                                # light from a height field in px
    gy, gx = np.gradient(h, 1 / S); n = 1 / np.sqrt(1 + (k * gx) ** 2 + (k * gy) ** 2)
    nx, ny = -k * gx * n, -k * gy * n
    return nx, ny, np.clip(nx * Ldir[0] + ny * Ldir[1] + n * Ldir[2], 0, 1), 2 * n * (nx * LX + ny * LY)
def flat(c): return np.broadcast_to(np.asarray(c, f), X.shape + (3,))

# ================================================================ 1. olive nylon
ca, sa = np.cos(.42), np.sin(.42); C = 8.6
u, v = (X * ca + Y * sa) / C, (-X * sa + Y * ca) / C
iu, iv = np.floor(u), np.floor(v); fu, fv = u - iu, v - iv
wa = np.cos((iu - v + .5) * np.pi / 2); we = -np.cos((u - iv + .5) * np.pi / 2)
hw = np.sqrt(np.clip(1 - (2 * fu - 1) ** 2, 0, 1)) * .80 + wa * .36
hf = np.sqrt(np.clip(1 - (2 * fv - 1) ** 2, 0, 1)) * .80 + we * .36
H = np.maximum(hw, hf); isw = sm(-.08, .08, hw - hf)
fib = blur(rng.standard_normal((N, N)).astype(f), .7); fib /= fib.std()
_, _, tw, te = shade(blur(H + fib * .06, .6), 2.0 * S)
fold = 1 + .16 * np.sin((X * .55 - Y * .84) / 95 + 1.1)
img = mix(flat(hexc(CLOTH[0])), hexc(CLOTH[1]), isw) * ((.10 + 1.5 * tw ** 1.3 * sm(-.6, .9, H)) * fold)[..., None]
img += (sm(.35, 1.0, te) * .10 * fold)[..., None] * hexc('F4F6DC')
img *= (1.38 - .62 * sm(150, 1250, np.hypot(X - 250, Y + 50)))[..., None]
sh = lambda dx, dy, s: blur(aa(sdf(XR + dx, YT + dy, R)[0]), s)
img *= ((1 - .55 * sh(24, 44, 28)) * (1 - .65 * sh(8, 14, 8)) * (1 - .7 * sh(2, 3, 3)))[..., None]

# ================================================================ 2. plasma: one S-shaped band
GX, GY = XR - BORDER - P / 2, YT + BORDER + P / 2
tt = np.linspace(0, 1, 160)[:, None]; B = np.array(BAND, float)
bz = (1 - tt) ** 3 * B[0] + 3 * (1 - tt) ** 2 * tt * B[1] + 3 * (1 - tt) * tt ** 2 * B[2] + tt ** 3 * B[3]
def plasma1(x, y):
    d = np.hypot(bz[:, 0] - x, bz[:, 1] - y); i = d.argmin(); t = i / 159
    w = np.interp(t, [0, .45, .75, 1], [104, 134, 120, 108]); a = np.interp(t, [0, .25, .5, .8, 1], [.95, 1.06, 1.18, 1.08, 1.02])
    return a * np.exp(-(d[i] / w) ** 2)
ci = np.minimum(np.round((X - GX) / P), 0).astype(int); ri = np.maximum(np.round((Y - GY) / P), 0).astype(int)
tab = np.array([[plasma1(GX - i * P, GY + j * P) for i in range(12)] for j in range(12)], f)
V = tab[ri, -ci]
dx, dy = X - (GX + ci * P), Y - (GY + ri * P)
p = (dx * np.cos(TILT) - dy * np.sin(TILT)).astype(f)           # along the chip, + = upper right end
q = (dx * np.sin(TILT) + dy * np.cos(TILT)).astype(f)           # across the chip, + = lower right side
BL = CL * .66                                                   # half length of the resin body
sb = rbox(p, q, BL, CW, 5.); se = rbox(p, q, CL, CW * .97, 9.); sc = np.maximum(sb, se)
chip, bodym = aa(sc), aa(sb)
lensd = rbox(p, q, BL * .80, CW * .72, 5.)                      # moulded lens in the top of the body
core = np.exp(-(((p / (CL * .36)) ** 2 + (q / (CW * .62)) ** 2) / (.60 + .55 * sm(.6, 1.1, V))) ** 1.3)
I = V * (.56 + .56 * core * sm(.10, .6, V) + .09 * line(lensd, 0, 1.7) - .12 * sm(6, 0, sb))
I = np.where(sb > 0, I, V * .42).astype(f)
halo = (chip * sm(.08, .75, V) * (.35 + 2.0 * sm(.35, 1.05, V)))
h1, h2, h3 = blur(halo, 8), blur(halo, 28), blur(halo, 85)
g1, g2, g3 = (h[..., None] * HALO for h in (h1, h2, h3)); g3 = g3 * AMB   # the glow deepens with distance
G = g2 * .8 + g3 * .9; Gs = h2 * .8 + h3 * .9
gy, gx = np.gradient(blur(h2, 6), 1 / S); gl = np.hypot(gx, gy) + 1e-6; gx, gy = gx / gl, gy / gl  # direction of the glow

# ================================================================ 3. circuit board
fx, fy = (X - GX) / P, (Y - GY) / P
hx, hy = (fx - np.floor(fx) - .5) * P, (fy - np.floor(fy) - .5) * P   # cell centred between four chips
cu = aa(3.0 - np.abs(hy + np.clip(np.abs(hx) - .22 * P, 0, 14)))
cu = np.maximum(cu, aa(2.2 - np.abs(hx + 15)))
vd = np.hypot(hx + 15, hy - 21)                                 # plated via
cu = np.maximum(cu, aa(8.5 - vd)); cu = np.maximum(cu, aa(rbox(p, q, CL + 5, CW + 3.5, 7.)))
nx, ny, dif, e = shade(blur(cu, .9) * .8 + blur(fib, 1.2) * .10, 1.0)
board = mix(flat(hexc('0A140E')), hexc('14281A'), cu) * (.25 + 1.1 * dif)[..., None]
board += (sm(.25, .9, e) * .05)[..., None] + line(vd, 5.4, 1.3)[..., None] * hexc('8A6A34') * .5
board *= (1 - .9 * aa(3.4 - vd))[..., None]
board = board * (1 + G * 5) + G * (.08 + .55 * np.clip(nx * gx + ny * gy, 0, 1) + .05 * cu)[..., None]
board *= (1 - .78 * blur(np.roll(chip, (int(5 * S), int(3 * S)), (0, 1)), 3.5))[..., None]   # chip shadow
board *= (1 - .55 * sm(-5, 0, sc))[..., None]

# ================================================================ 4. the surface-mounted LEDs
ap = np.abs(p)                                                  # solder ends: two beads and a notch each
bead = lambda a, b, r: np.sqrt(np.clip(1 - ((ap - a) ** 2 + (q - b) ** 2) / r ** 2, 0, 1)) * r
he = np.minimum(np.clip(se, 0, 6) * .7, 3.6)
he = np.maximum(he, bead(CL * .85, CW * .50, 8.5) * .85); he = np.maximum(he, bead(CL * .83, -CW * .52, 7.5) * .85)
notch = aa(4.6 - np.hypot(ap - CL * .99, q))
he = he * (1 - notch) * (se > 0)
nx, ny, dif, e = shade(blur(he, .7), 1.1)
sv = curve(e, [(-1, .16), (-.55, .10), (-.2, .13), (.05, .26), (.3, .50), (.55, 1.25), (.85, 1.35), (1, .8)])
tin = mix(np.array([.95, .72, .52], f), np.array([1, .97, .90], f), sm(.3, 1.1, sv)) * sv[..., None] * .55
tin = tin * (1 + G * 3) + G * (.5 + 1.6 * np.clip(nx * gx + ny * gy, 0, 1) + .8 * sv)[..., None] * PALE
tin = tin * (1 - notch * .85)[..., None]
hb = 5.0 * sm(0, 6.5, sb) + .9 * sm(.5, 2.5, lensd)             # resin body
dots = np.zeros((N, N), f)
for k_ in (-.52, 0, .52): dots = np.maximum(dots, aa((4.4 if k_ == 0 else 3.0) - np.hypot(p - k_ * BL, q)))
nx, ny, dif, e = shade(blur(hb - 1.6 * blur(dots, .6), .6) + blur(fib, .9) * .05, .95)
near = sm(.002, .24, Gs)[..., None]                             # how much a lit neighbour reaches this chip
resin = mix(flat(UNLIT), DEEP * 1.0, near[..., 0]) * (.20 + .95 * dif)[..., None] * (.80 + 1.1 * near)
resin += (sm(.30, .85, e) * .22)[..., None] * hexc('FFEBD2')
resin += G * (.18 + 1.5 * np.clip(nx * gx + ny * gy, 0, 1))[..., None]
resin *= (1 - .55 * dots)[..., None]
resin += (aa(rbox(p, q, 3.0, 3.0, .8)) * .30)[..., None] * PALE * (.4 + near)
on = sm(.34, .70, V)
led = mix(tin, resin, bodym) * (1 - .80 * on)[..., None] + ramp(I)
led += (on * (sm(.35, .9, e) * .22 * bodym + sv * .42 * (1 - bodym)))[..., None] * PALE
led *= (1 - on * .30 * sm(.9, .5, V) * dots)[..., None] * (1 - .45 * line(sb, 0, 1.2) * (1 - .5 * on))[..., None]
field = mix(board, led, chip)
field *= (1 - .60 * sm(16, 0, DF) * (1 - .7 * on * chip))[..., None]  # the mask shades the board edge

# ================================================================ 5. black mask, then the plexiglass sheet
mask_ = flat(hexc('09080A')) * (1 + .10 * fib)[..., None] + (g2 * .20 + g3 * .17) * (1 + .10 * fib)[..., None]
mask_ = mask_ + line(DF, -2.2, 1.5)[..., None] * (g2 * 1.0 + g3 * .5 + .012)
win = mix(mask_, field, aa(DF))
DP = D - WLINE
ghost = np.roll(blur((sm(.45, 1.0, I) * chip).astype(f), 2.2), (int(-9 * S), int(7 * S)), (0, 1))  # second-surface image in the sheet
win += (ghost * .045 * (1 - .9 * chip * aa(DF)))[..., None] * HALO
gd = 1500 - np.hypot(X + 190, Y + 990)                          # one restrained curved reflection
win += (aa(gd) * (.010 * sm(560, 180, Y) + .007 * aa(-DF) * sm(330, 150, Y)) * (1 - .8 * chip * aa(DF)))[..., None] * hexc('EFF2FF')
win += (line(gd, 1.2, 1.2) * .035 * sm(520, 200, Y) * (1 - .8 * chip * aa(DF)))[..., None]
face_up = np.clip(OX * LX + OY * LY, -1, 1)                     # +1 where the bevel looks at the key light
t = np.clip(DP / BEV, 0, 1)
wl = curve(ARC, [(-900, .55), (-520, .75), (-330, 1.25), (-120, .70), (80, .85), (190, 1.55), (320, .75), (520, .50), (700, .85), (1100, .45)])
bevel = win * .6 + ((.026 + .12 * np.clip(face_up, 0, 1)) * wl * (1 - .80 * t) ** 1.4)[..., None] * hexc('E9F0F2')
bevel += (g2 * .55 + g3 * .75) * (.35 + .9 * t ** 2)[..., None]  # light piped to the edge of the sheet
bevel += line(DP, BEV * .62, .9)[..., None] * (g3 * .9 + .03 * wl[..., None])
win = mix(bevel, win, aa(DP - BEV))
win += line(DP, BEV, 1.1)[..., None] * (.20 * wl[..., None] * hexc('EDF2F0') + g3 * .9 + g2 * .5)
win += line(DP, 1.6, 1.5)[..., None] * (hexc('F2E9DD') * wl[..., None] * .85 + g3 * 1.4 + g2 * 1.0)   # polished arris

# ================================================================ 6. case: finely grained black plastic
grain = blur(rng.standard_normal((N, N)).astype(f), 1.1); grain /= grain.std()
hgt = 11 * np.sqrt(np.clip(1 - (1 - np.clip(D / FACE0, 0, 1)) ** 2, 0, 1)) + 1.3 * np.sin(np.pi * np.clip((D - FACE0) / (FACE1 - FACE0), 0, 1))
hgt -= 6.0 * np.clip((D - FACE1) / (STEP - FACE1), 0, 1)
hgt += 2.0 * np.sin(np.pi * np.clip((D - STEP - 2) / (WLINE - STEP - 3), 0, 1)).clip(0) ** .8 - 2.5 * sm(WLINE - 4, WLINE, D)
nx, ny, dif, e = shade(blur(hgt.astype(f), .9) + grain * .075, 1.0)
rough = curve(e, [(-1, .010), (-.3, .012), (0, .013), (.25, .030), (.55, .13), (.80, .46), (.95, .36), (1, .28)])
sweep = curve(ARC, [(-900, .8), (-560, .85), (-380, 1.25), (-150, .9), (60, 1.0), (190, 1.5), (330, .95), (560, .8), (760, 1.1), (1100, .7)])
case = hexc('1D1A18') * (.35 + 1.15 * dif)[..., None] + (rough * sweep)[..., None] * np.array([1, .955, .90], f)
case *= (1 - .62 * line(D, STEP + 1, 2.6))[..., None]
case += (line(D, FACE1 - 1.0, 1.4) * np.clip(.35 + .75 * face_up, .10, 1) * .34 * sweep)[..., None]    # crisp edge of the step
case += (line(D, 4.8, 2.2) * np.clip(face_up + .15, 0, 1) * .34 * sweep)[..., None]                    # shoulder highlight
case += (g3 + g2 * .8) * (sm(STEP, WLINE, D) * .9 + .22 * sm(FACE0, FACE1, D))[..., None]
case += line(D, 1.0, 1.1)[..., None] * hexc(CLOTH[1]) * .35
case *= (1 - .75 * line(D, WLINE - 2.0, 1.8))[..., None]
img = mix(img, mix(case, win, aa(DP)), aa(D))

# ================================================================ 7. bloom, tone curve, dither
img = img + g1 * .09 + g2 * .10 + g3 * .055
k = .82; img = np.where(img > k, k + (1 - k) * (1 - np.exp(-(img - k) / (1 - k))), img)
img = img.reshape(1024, S, 1024, S, 3).mean((1, 3))
o = np.where(img <= .0031308, img * 12.92, 1.055 * np.maximum(img, 1e-7) ** (1 / 2.4) - .055) * 255
o += rng.random(o.shape) - rng.random(o.shape)
Image.fromarray(np.clip(np.round(o), 0, 255).astype(np.uint8)).save(OUT)
