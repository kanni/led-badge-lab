#!/usr/bin/env python3
"""LED Lab, skeuomorphic concept A "Bench instrument": the main screen as the front panel of a piece of laboratory test gear.
One Blender scene (orthographic, straight on, one key light from the top left), path traced with Cycles; all printing and all
display contents are generated here with Pillow/numpy and fed in as two textures (print, emission), so they receive the real
light, shadows and glass reflections. Graded in numpy. Fixed seeds.
Rebuild:  python3 build.py                 -> main.png (1179 x 2556) and detail.png
Draft:    python3 build.py s=0.3333 spp=24 out=draft.png
Needs Python 3.13 and: pip install bpy pillow numpy. Fonts: Inter, JetBrains Mono."""
import sys, math, os, tempfile, colorsys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import pattern
P = dict(s=1.0, spp=60, seed=11, out='main.png', threads=2, exposure=1.0, bloom=1.0, detail=1, crop='', alt='blue', altout='alt.png')
for a in sys.argv[1:]:
    k, v = a.split('=', 1); P[k] = type(P[k])(v)
import bpy
from mathutils import Vector
Image.MAX_IMAGE_PIXELS = None
W, H = 393, 852                       # points; 1 Blender unit = 10 pt, origin bottom left, y up
K = 6 if P['s'] > .6 else 3           # texture pixels per point
SS = 2; KS = K * SS
rng = np.random.default_rng(P['seed'])
def lin(h):
    c = np.array([int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]); return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def hsv(h, s_, v): return lin(''.join('%02X' % round(255*q) for q in colorsys.hsv_to_rgb((h % 360)/360, s_, v)))
H0, H1 = 15, 47                       # the LED yellow: hue when dim, hue when bright (as in the app icon)
AMBER = hsv(36, 1, 1)                # every light on the panel is the LED colour; nothing else emits
def heatc(t): return hsv(H0 + (H1 - H0) * min(max(t, 0), 1) ** .62, 1, 1)

# ================================================================ layout (points, y from the top)
BADGE = (11.5, 62, 381.5, 173)        # pocket; the badge itself is 365 wide
SCOPE = (12, 181, 381, 399); SCI = 11.5                                  # bezel outline, inset of the glass
SX0, SY0, SX1, SY1 = SCOPE[0] + SCI, SCOPE[1] + SCI, SCOPE[2] - SCI, SCOPE[3] - SCI
PITCH = 7.8461; FX0 = 196.5 - 22 * PITCH                                  # LED pitch in points; the field's columns sit exactly under the LED columns
FLD = (FX0, SY0 + 3.5, FX0 + 44 * PITCH, SY0 + 3.5 + 11 * PITCH)             # 88 x 22 cells, two per LED
CRV = (FX0 + .4, FLD[3] + 5.5, FX0 + 44 * PITCH - .4, SY1 - 4)
MODES = [('PATTERN', 12, 78, True), ('3D', 82, 148, False), ('TEXT', 152, 218, False)]; ROW_A = (408, 452)
AUX = [('DESIGNS', 253, 315), ('MORE', 319, 381)]
ROW_B = (458, 502); PREV = (12, 56); DISP = (62, 271); NEXT = (277, 321); RND = (327, 381)
FR1 = (10, 508, 224, 684); FR2 = (229, 508, 383, 684)
SHAPE = (115, 601, 44); SHAPES = ['LINES', 'RINGS', 'RAYS', 'SPIRAL', 'CHECKS', 'PLASMA', 'CELLS']; SHAPE_SEL = 3
KNOBS = [('SIZE', 267.5, 564, .62), ('AMOUNT', 344.5, 564, .44), ('SPEED', 267.5, 649, .30), ('ANGLE', 344.5, 649, None)]; ANGLE = 30.0
FR3 = (10, 692, 246, 752); FR4 = (251, 692, 383, 752)
MODS = [('MIRROR', True), ('TWIST', True), ('RIPPLE', False), ('PULSE', True), ('INVERT', False)]
OUTK = (317, 728, 17); OUTS = [('SOLID', -112), ('OUTLINE', -42), ('BANDS', 42), ('DITHER', 112)]; OUT_SEL = 0
ROW_C = (760, 814); UNDO = (12, 58); REDO = (63, 109); SEND = (160, 381); LINK = (135, 793)
SCREWS = [(20, 51), (373, 51), (24, 834), (369, 834)]

# ================================================================ print and emission textures
FONTS = dict(semi='/usr/share/fonts/opentype/inter/Inter-SemiBold.otf', med='/usr/share/fonts/opentype/inter/Inter-Medium.otf',
             bold='/usr/share/fonts/opentype/inter/Inter-Bold.otf', reg='/usr/share/fonts/opentype/inter/Inter-Regular.otf',
             mono='/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Medium.ttf', monob='/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Bold.ttf')
_fc = {}
def font(f, pt):
    k = (f, round(pt * KS)); _fc.setdefault(k, ImageFont.truetype(FONTS[f], k[1])); return _fc[k]
masks = {}
def M(name):
    if name not in masks: masks[name] = Image.new('L', (W * KS, H * KS), 0)
    return masks[name]
def D(name): return ImageDraw.Draw(M(name))
def q(v): return v * KS
def txt(layer, x, y, s, pt=9.5, f='semi', anchor='m', track=.07, fill=255):
    """caps centred on y; anchor l/m/r"""
    fn = font(f, pt); tr = track * pt * KS; ws = [fn.getlength(c) for c in s]; tot = sum(ws) + tr * (len(s) - 1)
    x0 = q(x) - (0 if anchor == 'l' else tot / 2 if anchor == 'm' else tot); yb = q(y) + .364 * pt * KS; d = D(layer)
    for c, w_ in zip(s, ws): d.text((x0, yb), c, font=fn, fill=fill, anchor='ls'); x0 += w_ + tr
    return tot / KS
def rrect(layer, x0, y0, x1, y1, r, fill=255, outline=None, width=0):
    D(layer).rounded_rectangle([q(x0), q(y0), q(x1), q(y1)], radius=q(r), fill=fill, outline=outline, width=max(1, round(q(width))) if outline else 0)
def line(layer, pts, w, fill=255): D(layer).line([(q(x), q(y)) for x, y in pts], fill=fill, width=max(1, round(q(w))), joint='curve')
def polar(cx, cy, r, a): a = math.radians(a); return cx + r * math.sin(a), cy - r * math.cos(a)      # a clockwise from up
def tick(layer, cx, cy, r0, r1, a, w): line(layer, [polar(cx, cy, r0, a), polar(cx, cy, r1, a)], w)
def arc(layer, cx, cy, r, a0, a1, w): D(layer).arc([q(cx - r), q(cy - r), q(cx + r), q(cy + r)], a0 - 90, a1 - 90, fill=255, width=max(1, round(q(w))))
def frame(x0, y0, x1, y1, title, tx=None):
    rrect('white', x0, y0, x1, y1, 6, fill=None, outline=255, width=.55)
    tx = (x0 + x1) / 2 if tx is None else tx; w_ = len(title) * 7.4 + 12
    D('white').rectangle([q(tx - w_ / 2), q(y0 - 3), q(tx + w_ / 2), q(y0 + 3)], fill=0); txt('white', tx, y0, title, 9, 'semi', track=.16)

# ---- header
txt('white', 36, 51, 'LED LAB', 11, 'bold', 'l', .10); txt('grey', 98, 51.2, 'PATTERN GENERATOR', 9, 'med', 'l', .12)
txt('grey', 357, 51.2, '44 × 11', 9, 'med', 'r', .10)
# ---- keys
for name, x0, x1, on in MODES:
    txt('white', (x0 + x1) / 2, ROW_A[0] + 27.5, name, 9.5, 'semi', track=.09)
    rrect('dark', (x0 + x1) / 2 - 11, ROW_A[0] + 8, (x0 + x1) / 2 + 11, ROW_A[0] + 12, 2)
    if on: rrect('e_lamp', (x0 + x1) / 2 - 10.4, ROW_A[0] + 8.6, (x0 + x1) / 2 + 10.4, ROW_A[0] + 11.4, 1.4)
for name, x0, x1 in AUX: txt('white', (x0 + x1) / 2, sum(ROW_A) / 2, name, 9.5, 'semi', track=.09)
yb = sum(ROW_B) / 2
for (x0, x1), sgn in ((PREV, -1), (NEXT, 1)):
    xc = (x0 + x1) / 2; D('white').polygon([(q(xc + sgn * 5), q(yb)), (q(xc - sgn * 4), q(yb - 6)), (q(xc - sgn * 4), q(yb + 6))], fill=255)
txt('white', sum(RND) / 2, yb, 'RANDOM', 9, 'semi', track=.05)
yc = sum(ROW_C) / 2
txt('white', sum(UNDO) / 2, yc, 'UNDO', 9.5, 'semi', track=.08); txt('white', sum(REDO) / 2, yc, 'REDO', 9.5, 'semi', track=.08)
txt('white', LINK[0], LINK[1] + 13, 'LINK', 9, 'semi', track=.12)
# SEND: lit cap, dark legend
sx0, sx1 = SEND[0] + 4.5, SEND[1] - 4.5; sy0, sy1 = ROW_C[0] + 4.5, ROW_C[1] - 4.5
txt('legend', (sx0 + sx1) / 2 + 2.5, yc, 'SEND', 16, 'bold', track=.30)
for xs_ in (sx0 + 16, sx1 - 38):
    rrect('dark', xs_, yc - 2, xs_ + 22, yc + 2, 2); rrect('e_send', xs_ + .6, yc - 1.4, xs_ + 21.4, yc + 1.4, 1.4)
# ---- preset display: 16 characters of 5 x 7 dots
G57 = {'0': '01110 10001 10011 10101 11001 10001 01110', '7': '11111 00001 00010 00100 01000 01000 01000', 'S': '01111 10000 10000 01110 00001 00001 11110',
       'P': '11110 10001 10001 11110 10000 10000 10000', 'I': '01110 00100 00100 00100 00100 00100 01110', 'R': '11110 10001 10001 11110 10100 10010 10001',
       'A': '01110 10001 10001 11111 10001 10001 10001', 'L': '10000 10000 10000 10000 10000 10000 11111', 'M': '10001 11011 10101 10101 10001 10001 10001', ' ': ' '.join(['00000'] * 7)}
PRESET = '07 SPIRAL PLASMA'; dp = 1.93; dx0 = (DISP[0] + DISP[1]) / 2 - (len(PRESET) * 6 - 1) * dp / 2; dy0 = yb - 3 * dp
rrect('dark', DISP[0] + 3.5, ROW_B[0] + 3.5, DISP[1] - 3.5, ROW_B[1] - 3.5, 1.5)
for ci, ch in enumerate(PRESET):
    rows = G57[ch].split()
    for r_ in range(7):
        for c_ in range(5):
            x, y = dx0 + (ci * 6 + c_) * dp, dy0 + r_ * dp; lay = 'e_dot' if rows[r_][c_] == '1' else 'dot'
            D(lay).rounded_rectangle([q(x - .72), q(y - .72), q(x + .72), q(y + .72)], radius=q(.3), fill=255)
# ---- SHAPE selector
frame(*FR1, 'SHAPE', SHAPE[0]); frame(*FR2, 'PARAMETERS')
cx, cy, R = SHAPE
arc('white', cx, cy, R + 4.2, -135, 135, .55)
for i, name in enumerate(SHAPES):
    a = -135 + 45 * i; tick('white', cx, cy, R + 4.2, R + 7.5, a, .9); px, py = polar(cx, cy, R + 12.5, a)
    D('dark').ellipse([q(px - 2.3), q(py - 2.3), q(px + 2.3), q(py + 2.3)], fill=255)
    if a == 0: txt('white', px, py - 10, name, 9, 'semi', track=.05)
    else: txt('white', px + (5.5 if a > 0 else -5.5), py + (1.5 if abs(a) > 100 else 0), name, 9, 'semi', 'l' if a > 0 else 'r', track=.05)
# ---- four parameter knobs
for name, cx, cy, val in KNOBS:
    txt('white', cx, cy - 43.5, name, 9.5, 'semi', track=.10)
    if val is None:
        arc('e_arc', cx, cy, 31, 0, ANGLE, 1.5)
        for i in range(24): tick('white', cx, cy, 31, 35 if i % 6 == 0 else 33, 15 * i, .9 if i % 6 == 0 else .55)
    else:
        arc('grey', cx, cy, 31, -135, 135, .55); arc('e_arc', cx, cy, 31, -135, -135 + 270 * val, 1.5)
        for i in range(21): tick('white', cx, cy, 31, 36.5 if i % 10 == 0 else 34.5 if i % 2 == 0 else 33, -135 + 13.5 * i, .9 if i % 10 == 0 else .55)
# ---- modifiers and output
frame(*FR3, 'MODIFIERS'); frame(*FR4, 'OUTPUT')
TOG = [(36 + 46 * i, 736) for i in range(5)]
for (name, on), (cx, cy) in zip(MODS, TOG): txt('white', cx, 703.5, name, 9, 'semi', track=.03)
cx, cy, R = OUTK
for name, a in OUTS:
    tick('white', cx, cy, R + 3, R + 6.5, a, .9); px, py = polar(cx, cy, R + 9.5, a)
    txt('white', px + (2 if a > 0 else -2), py - (2 if abs(a) < 90 else -2), name, 9, 'semi', 'l' if a > 0 else 'r', track=.04)
# ---- scope screen: base, graticule, field, curve
rrect('screen', SX0 - 1, SY0 - 1, SX1 + 1, SY1 + 1, 0)
cx0, cy0, cx1, cy1 = CRV; cw, chh = cx1 - cx0, cy1 - cy0
for i in range(11): line('e_grat', [(cx0 + cw * i / 10, cy0), (cx0 + cw * i / 10, cy1)], .30 if i not in (0, 10) else .45)
for j in range(5): line('e_grat', [(cx0, cy0 + chh * j / 4), (cx1, cy0 + chh * j / 4)], .30 if j not in (0, 4) else .45)
for i in range(51): line('e_grat', [(cx0 + cw * i / 50, cy0 + chh / 2 - 1.5), (cx0 + cw * i / 50, cy0 + chh / 2 + 1.5)], .30)
for j in range(21): line('e_grat', [(cx0 + cw / 2 - 1.5, cy0 + chh * j / 20), (cx0 + cw / 2 + 1.5, cy0 + chh * j / 20)], .30)
LV = pattern.LEVEL
def vy(v): return cy1 - 6 - v * (chh - 12)
tt = np.linspace(0, 1, 700); cvv = pattern.curve(tt); pts = [(cx0 + cw * t, vy(v)) for t, v in zip(tt, cvv)]
line('e_trace', pts, 1.35); line('e_trace_thin', pts, .8)
D('e_fill').polygon([(q(cx0), q(vy(LV)))] + [(q(x), q(min(y, vy(LV)))) for x, y in pts] + [(q(cx1), q(vy(LV)))], fill=255)
x = cx0
while x < cx1 - 8: line('e_level', [(x, vy(LV)), (min(x + 5, cx1 - 8), vy(LV))], .6); x += 8.5
D('e_level').polygon([(q(cx1 - 6.5), q(vy(LV))), (q(cx1 - .5), q(vy(LV) - 3.6)), (q(cx1 - .5), q(vy(LV) + 3.6))], fill=255)
txt('e_text', cx0 + 5, cy0 + 8.5, 'CURVE', 9, 'mono', 'l', .08); txt('e_textdim', cx0 + 5, cy1 - 8, 'ONE PERIOD', 9, 'mono', 'l', .04)
txt('e_cyan', cx1 - 5, cy0 + 8.5, 'LEVEL %.2f' % LV, 9, 'mono', 'r', .04)
def down(name):
    m = masks.get(name)
    if m is None: return np.zeros((H * K, W * K), np.float32)
    return np.asarray(m.resize((W * K, H * K), Image.LANCZOS), np.float32) / 255
def gblur(a, r_pt):
    """gaussian blur of a sparse mask (radius in points), done on its bounding box"""
    s_ = r_pt * K; ys, xs = np.nonzero(a.max(1) > 0)[0], np.nonzero(a.max(0) > 0)[0]; out = np.zeros_like(a)
    if not len(ys): return out
    p = int(3.5 * s_) + 2; y0, y1, x0, x1 = max(ys[0] - p, 0), min(ys[-1] + p + 1, a.shape[0]), max(xs[0] - p, 0), min(xs[-1] + p + 1, a.shape[1])
    b = np.pad(a[y0:y1, x0:x1], p); fy = np.fft.fftfreq(b.shape[0])[:, None]; fx = np.fft.rfftfreq(b.shape[1])[None, :]
    out[y0:y1, x0:x1] = np.fft.irfft2(np.fft.rfft2(b) * np.exp(-2 * (math.pi * s_) ** 2 * (fx * fx + fy * fy)), s=b.shape)[p:-p, p:-p]; return out
# print: layers composited in order (linear colours)
PR = np.zeros((H * K, W * K, 3), np.float32); PA = np.zeros((H * K, W * K), np.float32)
for name, col in (('screen', (.010, .011, .0095)), ('dark', (.004, .004, .0045)), ('dot', (.014, .014, .014)), ('grey', (.30, .31, .32)), ('white', (.80, .80, .78)), ('legend', (.05, .05, .05))):
    m = down(name); PR = PR * (1 - m[..., None]) + np.array(col, np.float32) * m[..., None]; PA = PA * (1 - m) + m
fillc = np.stack([gblur(PR[..., k], 1.2) for k in range(3)], -1) / np.maximum(gblur(PA, 1.2), 1e-4)[..., None]
PRINT = np.concatenate([np.where(PA[..., None] > .02, PR / np.maximum(PA, 1e-4)[..., None], fillc), PA[..., None]], -1)
# emission
E = np.zeros((H * K, W * K, 3), np.float32)
def add(m, col, k=1.0):
    global E; E += m[..., None] * (np.array(col, np.float32) * k)
gcol = np.array([1.0, .74, .40])
add(down('e_grat'), gcol, .16)
tr = down('e_trace'); tr2 = down('e_trace_thin'); yy = (np.arange(H * K) + .5) / K
above = np.clip((vy(LV) - yy) / .6 + .5, 0, 1)[:, None]                                  # 1 above the level line
hot = hsv(46, .55, 1); amber = hsv(33, 1, 1); deep = hsv(24, 1, 1)
ta = tr * above; tb = tr2 * (1 - above)
add(ta, hot, 5.5); add(gblur(ta, 1.3), amber, 1.5); add(gblur(ta, 4.5), deep, .35); add(gblur(ta, 12), deep, .06)
add(tb, amber, 1.5); add(gblur(tb, 1.6), deep, .30)
fl = down('e_fill'); grad = np.clip((vy(LV) - yy) / (chh * .5), 0, 1)[:, None]
add(fl * (.10 + .30 * grad), amber, 1.0)
lv = down('e_level'); add(lv, hsv(47, .45, 1), 1.5); add(gblur(lv, 1.6), amber, .25)
add(down('e_text'), hsv(38, .85, 1), 1.9); add(down('e_textdim'), hsv(34, .9, 1), .9); add(down('e_cyan'), hsv(47, .45, 1), 1.9)
# field cells
F = pattern.field(); c = 4 * K; fx, fy = round(FLD[0] * K), round(FLD[1] * K)
cell = np.zeros((c, c), np.float32); g = max(1, round(.4 * K)); cell[g // 2 + (g % 2):c - g // 2, g // 2 + (g % 2):c - g // 2] = 1
fe = np.zeros((22, 88, 3), np.float32)
for j in range(22):
    for i in range(88):
        f = F[j, i]; t = max(0, (f - LV) / (1 - LV))
        fe[j, i] = heatc(.15 * f) * (.022 + .11 * (f / LV) ** 2) if f < LV else (heatc(t) * (1 - .35 * t ** 2) + .35 * t ** 2 * hsv(50, .35, 1)) * (.55 + 2.4 * t ** 1.15)
big = np.kron(fe, np.ones((c, c, 1), np.float32)) * np.tile(cell, (22, 88))[..., None]
big += .18 * np.stack([gblur(np.ascontiguousarray(big[..., k]), .9) for k in range(3)], -1)
fw, fh = round((FLD[2] - FLD[0]) * K), round((FLD[3] - FLD[1]) * K)
E[fy:fy + fh, fx:fx + fw] += np.stack([np.asarray(Image.fromarray(np.ascontiguousarray(big[..., k]), 'F').resize((fw, fh), Image.BILINEAR), np.float32) for k in range(3)], -1)
# dot matrix, lamps, SEND
dm = down('e_dot'); add(dm, hsv(40, .80, 1), 5.0); add(gblur(dm, 1.0), amber, .8)
lm = down('e_lamp'); add(lm, hsv(40, .75, 1), 7.0)
ar = down('e_arc'); add(ar, hsv(41, .85, 1), 3.0); add(gblur(ar, 1.6), amber, .5)
lg = down('legend'); add(lg, hsv(42, .80, 1), 4.2); add(gblur(lg, 1.5), amber, .9); add(gblur(lg, 7), deep, .16)
sb_ = down('e_send'); add(sb_, hsv(40, .75, 1), 6.0)

# ================================================================ Blender scene
bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
def bimage(name, a):
    h, w, ch = a.shape; im = bpy.data.images.new(name, w, h, alpha=True, float_buffer=True, is_data=True); b = np.ones((h, w, 4), np.float32); b[..., :ch] = a
    im.pixels.foreach_set(b[::-1].ravel()); im.update(); im.pack(); return im
IM_P = bimage('print', PRINT); IM_E = bimage('emis', E)
del PR, PA, fillc, masks
def X(pt): return pt / 10
def Y(pt): return (H - pt) / 10
def rgba(c): return (float(c[0]), float(c[1]), float(c[2]), 1.0)
def principled(name, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for k, v in kw.items(): b.inputs[k.replace('_', ' ')].default_value = v
    return m, m.node_tree, b
def bump(nt, b, scale, strength, dist=.01, kind='noise', detail=2):
    t = nt.nodes.new('ShaderNodeTexCoord'); u = nt.nodes.new('ShaderNodeBump'); u.inputs['Strength'].default_value = strength; u.inputs['Distance'].default_value = dist
    if kind == 'noise':
        n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = scale; n.inputs['Detail'].default_value = detail; out = n.outputs['Fac']
    else:
        n = nt.nodes.new('ShaderNodeTexVoronoi'); n.feature = 'SMOOTH_F1'; n.inputs['Scale'].default_value = scale; n.inputs['Smoothness'].default_value = .6; out = n.outputs['Distance']
    nt.links.new(t.outputs['Object'], n.inputs['Vector']); nt.links.new(out, u.inputs['Height']); nt.links.new(u.outputs['Normal'], b.inputs['Normal']); return u
def textures(nt):
    """the two panel-wide textures, looked up by world position"""
    N = nt.nodes; ge = N.new('ShaderNodeNewGeometry'); mp = N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (10 / W, 10 / H, 1)
    nt.links.new(ge.outputs['Position'], mp.inputs[0]); out = []
    for im in (IM_P, IM_E):
        t = N.new('ShaderNodeTexImage'); t.image = im; t.interpolation = 'Cubic'; t.extension = 'EXTEND'; nt.links.new(mp.outputs[0], t.inputs[0]); out.append(t)
    return out
def printed(nt, b, emis=0.0, base=None, rough_print=None):
    """base colour <- print over the material's colour; optional emission from the emission texture"""
    tp, te = textures(nt); mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; ca = [q_ for q_ in mx.inputs if q_.type == 'RGBA']
    ca[0].default_value = base if base else tuple(b.inputs['Base Color'].default_value); nt.links.new(tp.outputs['Color'], ca[1]); nt.links.new(tp.outputs['Alpha'], mx.inputs[0])
    nt.links.new(next(q_ for q_ in mx.outputs if q_.type == 'RGBA'), b.inputs['Base Color'])
    if emis: nt.links.new(te.outputs['Color'], b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value = emis
    return tp, te

# ---- materials
m_plate, nt, b = principled('plate', Base_Color=(.0065, .0068, .0078, 1), Roughness=.55); b.inputs['Specular IOR Level'].default_value = .16
u1 = bump(nt, b, 18, 1.0, .019, 'voronoi')                                              # powder coat: fine orange peel ...
n2 = nt.nodes.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value = 48; n2.inputs['Detail'].default_value = 2; u2 = nt.nodes.new('ShaderNodeBump'); u2.inputs['Strength'].default_value = .30; u2.inputs['Distance'].default_value = .006
tcn = nt.nodes.new('ShaderNodeTexCoord'); nt.links.new(tcn.outputs['Object'], n2.inputs['Vector']); nt.links.new(n2.outputs['Fac'], u2.inputs['Height']); nt.links.new(u1.outputs['Normal'], u2.inputs['Normal']); nt.links.new(u2.outputs['Normal'], b.inputs['Normal'])      # ... and grit
tp, te = printed(nt, b, emis=1.0)
mxp = next(n for n in nt.nodes if n.type == 'MIX'); sp_ = nt.nodes.new('ShaderNodeMapRange'); sp_.inputs['To Min'].default_value = .55; sp_.inputs['To Max'].default_value = 1.50
vm_ = nt.nodes.new('ShaderNodeVectorMath'); vm_.operation = 'SCALE'; vm_.inputs[0].default_value = (.0065, .0068, .0078); nt.links.new(n2.outputs['Fac'], sp_.inputs['Value']); nt.links.new(sp_.outputs[0], vm_.inputs['Scale'])
nt.links.new(vm_.outputs[0], [q_ for q_ in mxp.inputs if q_.type == 'RGBA'][0])      # speckle
mr = nt.nodes.new('ShaderNodeMapRange'); mr.inputs['To Min'].default_value = .50; mr.inputs['To Max'].default_value = .36; nt.links.new(tp.outputs['Alpha'], mr.inputs['Value']); nt.links.new(mr.outputs[0], b.inputs['Roughness'])
m_dark, nt, b = principled('dark', Base_Color=(.004, .004, .0045, 1), Roughness=.6)
m_wall, nt, b = principled('wall', Base_Color=(.012, .012, .013, 1), Roughness=.55)
m_bare, nt, b = principled('bare alu', Base_Color=(.86, .87, .88, 1), Roughness=.16, Metallic=1.0)
m_satin, nt, b = principled('dark anodised', Base_Color=(.085, .087, .095, 1), Roughness=.34, Metallic=1.0); bump(nt, b, 120, .08, .004)
m_chrome, nt, b = principled('chrome', Base_Color=(.92, .93, .95, 1), Roughness=.07, Metallic=1.0)
m_black, nt, b = principled('black anodised', Base_Color=(.030, .030, .033, 1), Roughness=.42, Metallic=.20); bump(nt, b, 150, .10, .003)
m_screw, nt, b = principled('screw', Base_Color=(.035, .035, .038, 1), Roughness=.30, Metallic=.9)
m_key, nt, b = principled('key', Base_Color=(.030, .031, .034, 1), Roughness=.40); bump(nt, b, 160, .12, .003)
m_sendside, nt, b = principled('send side', Base_Color=(.012, .012, .013, 1), Roughness=.25, Coat_Weight=.6, Coat_Roughness=.06)      # smoked cap
def top_mat(name, cx, cy, kx, ky, base, rough, coat=0.0):
    """top face of a key: print and lamp textures; the normal leans with the distance from the centre (k < 0: dished, k > 0: domed)"""
    m, nt, b = principled(name, Base_Color=base, Roughness=rough, Coat_Weight=coat, Coat_Roughness=.06); printed(nt, b, emis=1.0); N = nt.nodes; L = nt.links
    ge = N.new('ShaderNodeNewGeometry'); sb = N.new('ShaderNodeVectorMath'); sb.operation = 'SUBTRACT'; sb.inputs[1].default_value = (cx, cy, 0); L.new(ge.outputs['Position'], sb.inputs[0])
    ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (kx, ky, 0); L.new(sb.outputs[0], ml.inputs[0])
    ad = N.new('ShaderNodeVectorMath'); ad.operation = 'ADD'; ad.inputs[1].default_value = (0, 0, 1); L.new(ml.outputs[0], ad.inputs[0]); no = N.new('ShaderNodeVectorMath'); no.operation = 'NORMALIZE'; L.new(ad.outputs[0], no.inputs[0])
    L.new(no.outputs[0], b.inputs['Normal']); L.new(no.outputs[0], b.inputs['Coat Normal']); return m
m_screen, nt, b = principled('screen', Base_Color=(.004, .004, .004, 1), Roughness=.7); printed(nt, b, emis=1.0)
def alu_pointer(name, rough, aniso, w=.11, r_in=.8, base=(.11, .112, .12, 1)):
    """machined aluminium with a paint-filled indicator line along local +y"""
    m, nt, b = principled(name, Base_Color=base, Roughness=rough, Metallic=1.0); N = nt.nodes; L = nt.links
    if aniso:
        b.inputs['Anisotropic'].default_value = aniso; tg = N.new('ShaderNodeTangent'); tg.direction_type = 'RADIAL'; tg.axis = 'Z'; L.new(tg.outputs[0], b.inputs['Tangent'])
        tc = N.new('ShaderNodeTexCoord'); sp0 = N.new('ShaderNodeSeparateXYZ'); L.new(tc.outputs['Object'], sp0.inputs[0])      # turning marks: fine concentric rings
        ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(tc.outputs['Object'], ln.inputs[0]); cb = N.new('ShaderNodeCombineXYZ'); L.new(ln.outputs['Value'], cb.inputs[0])
        nz = N.new('ShaderNodeTexNoise'); nz.noise_dimensions = '1D'; nz.inputs['Scale'].default_value = 60; nz.inputs['Detail'].default_value = 3; L.new(ln.outputs['Value'], nz.inputs['W'])
        mr = N.new('ShaderNodeMapRange'); mr.inputs['To Min'].default_value = rough * .75; mr.inputs['To Max'].default_value = rough * 1.35; L.new(nz.outputs['Fac'], mr.inputs['Value'])
        rough_out = mr.outputs[0]
    else: rough_out = None
    tc = N.new('ShaderNodeTexCoord'); sp = N.new('ShaderNodeSeparateXYZ'); L.new(tc.outputs['Object'], sp.inputs[0])
    ab = N.new('ShaderNodeMath'); ab.operation = 'ABSOLUTE'; L.new(sp.outputs['X'], ab.inputs[0]); lt = N.new('ShaderNodeMath'); lt.operation = 'LESS_THAN'; lt.inputs[1].default_value = w; L.new(ab.outputs[0], lt.inputs[0])
    gt = N.new('ShaderNodeMath'); gt.operation = 'GREATER_THAN'; gt.inputs[1].default_value = r_in; L.new(sp.outputs['Y'], gt.inputs[0]); mu = N.new('ShaderNodeMath'); mu.operation = 'MULTIPLY'; L.new(lt.outputs[0], mu.inputs[0]); L.new(gt.outputs[0], mu.inputs[1])
    mx = N.new('ShaderNodeMix'); mx.data_type = 'RGBA'; ca = [q_ for q_ in mx.inputs if q_.type == 'RGBA']; ca[0].default_value = base; ca[1].default_value = (.03, .03, .03, 1)
    em_ = N.new('ShaderNodeMath'); em_.operation = 'MULTIPLY'; em_.inputs[1].default_value = 3.2; L.new(mu.outputs[0], em_.inputs[0]); L.new(em_.outputs[0], b.inputs['Emission Strength']); b.inputs['Emission Color'].default_value = rgba(hsv(41, .88, 1))      # the indicator is a light pipe
    L.new(mu.outputs[0], mx.inputs[0]); L.new(next(q_ for q_ in mx.outputs if q_.type == 'RGBA'), b.inputs['Base Color'])
    iv = N.new('ShaderNodeMath'); iv.operation = 'SUBTRACT'; iv.inputs[0].default_value = 1; L.new(mu.outputs[0], iv.inputs[1]); L.new(iv.outputs[0], b.inputs['Metallic'])
    r2 = N.new('ShaderNodeMix'); r2.data_type = 'FLOAT'; fa = [q_ for q_ in r2.inputs if q_.type == 'VALUE']      # [factor, A, B]
    fa[1].default_value = rough; fa[2].default_value = .30; L.new(mu.outputs[0], fa[0])
    if rough_out: L.new(rough_out, fa[1])
    L.new(next(q_ for q_ in r2.outputs if q_.type == 'VALUE'), b.inputs['Roughness']); return m
def clear(name, cx, cy, kx, ky, tint=.8, refl=1.0, rough=.02):
    """glass: reflection by Fresnel, everything else passes straight through. Seen straight on, a flat pane would mirror one single
    point of the room, so the normal leans outwards a little with the distance from (cx, cy), like a faintly domed pane."""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); N = nt.nodes; L = nt.links
    tr = N.new('ShaderNodeBsdfTransparent'); tr.inputs[0].default_value = (tint,) * 3 + (1,); gl = N.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value = rough; gl.inputs[0].default_value = (refl,) * 3 + (1,)
    ge = N.new('ShaderNodeNewGeometry'); sb = N.new('ShaderNodeVectorMath'); sb.operation = 'SUBTRACT'; sb.inputs[1].default_value = (cx, cy, 0); L.new(ge.outputs['Position'], sb.inputs[0])
    ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (kx, ky, 0); L.new(sb.outputs[0], ml.inputs[0])
    ad = N.new('ShaderNodeVectorMath'); ad.operation = 'ADD'; ad.inputs[1].default_value = (0, 0, 1); L.new(ml.outputs[0], ad.inputs[0]); no = N.new('ShaderNodeVectorMath'); no.operation = 'NORMALIZE'; L.new(ad.outputs[0], no.inputs[0])
    L.new(no.outputs[0], gl.inputs['Normal']); fr = N.new('ShaderNodeFresnel'); fr.inputs['IOR'].default_value = 1.5; L.new(no.outputs[0], fr.inputs['Normal'])
    mi = N.new('ShaderNodeMixShader'); mo = N.new('ShaderNodeOutputMaterial'); L.new(fr.outputs[0], mi.inputs[0]); L.new(tr.outputs[0], mi.inputs[1]); L.new(gl.outputs[0], mi.inputs[2]); L.new(mi.outputs[0], mo.inputs[0]); return m
def lamp_mat(name, col, on, k=9.0):
    col = np.array(col)
    if on:
        m, nt, b = principled(name, Base_Color=rgba(col * .5), Roughness=.25, Coat_Weight=.6, Coat_Roughness=.08, Emission_Color=rgba(col * .88 + .12 * col.max()), Emission_Strength=k)
        m['lit'] = 1
    else: m, nt, b = principled(name, Base_Color=(.030, .030, .032, 1), Roughness=.22, Coat_Weight=1.0, Coat_Roughness=.05)      # water-clear lens, unlit
    return m

# ---- meshes
def mesh(name, v, f, mat, smooth=True, parent=None):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, p)) for p in v], [], f); me.update()
    if smooth: me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.materials.append(mat); o = bpy.data.objects.new(name, me); S.collection.objects.link(o)
    if parent: o.parent = parent
    return o
def empty(name, loc, parent=None):
    o = bpy.data.objects.new(name, None); S.collection.objects.link(o); o.location = loc
    if parent: o.parent = parent
    return o
def rr_loop(cx, cy, w, h, r, d, z, m=10):
    rr = max(r - d, .004); pts = []
    for (sx_, sy_, a0) in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ox, oy = cx + sx_ * (w / 2 - d - rr), cy + sy_ * (h / 2 - d - rr)
        for i in range(m + 1):
            a = math.radians(a0 + 90 * i / m); pts.append((ox + rr * math.cos(a), oy + rr * math.sin(a), z))
    return pts
def strips(name, ring, parts, parent=None):
    """parts: (material, polyline, smooth). Each polyline runs along the visible surface from the outside towards the axis."""
    objs = []
    for mat, prof, smooth in parts:
        v = []; f = []
        for p in prof: v += ring(*p)
        n = len(v) // len(prof)
        for j in range(len(prof) - 1):
            for i in range(n):
                k = (i + 1) % n; f.append((j*n+i, j*n+k, (j+1)*n+k, (j+1)*n+i))
        objs.append(mesh(name, v, f, mat, smooth, parent))
    return objs
def sweep(name, rect, r, parts, parent=None, m=10):
    cx, cy, w, h = rect; return strips(name, lambda d, z: rr_loop(cx, cy, w, h, r, d, z, m), parts, parent)
def rrface(name, rect, r, d, z, mat, parent=None, m=10):
    cx, cy, w, h = rect; v = rr_loop(cx, cy, w, h, r, d, z, m); return mesh(name, v, [tuple(range(len(v)))], mat, False, parent)
def revolve(name, parts, n=96, parent=None, amp=.03):
    def ring(r, z, kind='c'):
        out = []
        for i in range(n):
            a = 2 * math.pi * i / n; rr = r
            if kind == 'h': rr = r * math.cos(math.pi / 6) / math.cos((a % (math.pi / 3)) - math.pi / 6)
            elif kind == 'k': rr = r + (amp if i % 2 else -amp)
            out.append((rr * math.cos(a), rr * math.sin(a), z))
        return out
    return strips(name, ring, parts, parent)
def hard(pts, mat, smooth=True): return [(mat, [a, b], smooth) for a, b in zip(pts[:-1], pts[1:])]
def fillet(pts, n=8):
    out = []
    for i, (x, y, r) in enumerate(pts):
        if r == 0 or i in (0, len(pts) - 1): out.append((x, y)); continue
        p = np.array([x, y]); a = np.array(pts[i-1][:2]) - p; c_ = np.array(pts[i+1][:2]) - p
        la, lc = np.linalg.norm(a), np.linalg.norm(c_); a /= la; c_ /= lc
        half = math.acos(np.clip(a @ c_, -1, 1)) / 2; t = r / math.tan(half)
        t = min(t, la * .49, lc * .49); r = t * math.tan(half)
        ctr = p + (a + c_) / np.linalg.norm(a + c_) * r / math.sin(half)
        v0, v1 = p + a * t - ctr, p + c_ * t - ctr; a0 = math.atan2(v0[1], v0[0]); da = (math.atan2(v1[1], v1[0]) - a0 + math.pi) % (2*math.pi) - math.pi
        out += [(ctr[0] + r*math.cos(a0 + da*k/n), ctr[1] + r*math.sin(a0 + da*k/n)) for k in range(n + 1)]
    return out
def rect(x0, y0, x1, y1): return ((X(x0) + X(x1)) / 2, (Y(y0) + Y(y1)) / 2, X(x1) - X(x0), Y(y0) - Y(y1))

# ---- front plate with its openings
p_ = .78461                                                    # LED pitch in units: the badge is 365 pt wide
BR = rect(*BADGE); SR = rect(*SCOPE); DR = rect(DISP[0], ROW_B[0], DISP[1], ROW_B[1])
cu = bpy.data.curves.new('plate', 'CURVE'); cu.dimensions = '2D'; cu.fill_mode = 'BOTH'
loops = [[(-1, -1), (X(W) + 1, -1), (X(W) + 1, Y(0) + 1), (-1, Y(0) + 1)], rr_loop(*BR, 1.31, 0, 0), rr_loop(*SR, 1.4, .3, 0), rr_loop(*DR, .3, .1, 0)]
for lp in loops:
    sp = cu.splines.new('POLY'); sp.points.add(len(lp) - 1); sp.use_cyclic_u = True
    for pnt, c_ in zip(sp.points, lp): pnt.co = (c_[0], c_[1], 0, 1)
cu.materials.append(m_plate); S.collection.objects.link(bpy.data.objects.new('plate', cu))
# badge pocket: bare machined chamfer, dark wall, floor
sweep('pocket', BR, 1.31, hard([(0, 0), (.075, -.075)], m_bare) + hard([(.075, -.075), (.075, -.96)], m_wall))
rrface('pocket floor', BR, 1.31, .07, -.96, m_dark)

# ---- the badge (ported from design/icons/studio_and_fabric.py; lengths in LED pitches)
def build_badge():
    Wb, Hb, Rb = 46.52, 13.52, 1.35; Z1, Z2 = 1.22, 1.36; GZ, BD, PZ = 1.36, 1.14, .90; FR, OPEN, FIRST = .70, 1.18, 1.76
    root = empty('badge', (BR[0] - Wb / 2 * p_, BR[1] - Hb / 2 * p_, .16 - Z2 * p_)); root.scale = (p_,) * 3
    full = (Wb / 2, Hb / 2, Wb, Hb)
    m_case, nt, b = principled('case', Base_Color=(.008, .0072, .0066, 1), Roughness=.36, Coat_Weight=.18, Coat_Roughness=.10); bump(nt, b, 62, .22, .007, detail=3)
    m_border, nt, b = principled('border', Base_Color=(.010, .009, .008, 1), Roughness=.38)
    m_pcb, nt, b = principled('pcb', Base_Color=(.004, .020, .011, 1), Roughness=.32, Coat_Weight=.5, Coat_Roughness=.12); bump(nt, b, 22, .15, .008, detail=3)
    m_trace, nt, b = principled('trace', Base_Color=(.010, .040, .022, 1), Roughness=.30, Coat_Weight=.4)
    m_solder, nt, b = principled('solder', Base_Color=(.40, .31, .22, 1), Roughness=.30, Metallic=.75); bump(nt, b, 9, .42, .05, detail=3)
    m_foot, nt, b = principled('foot', Base_Color=(.17, .165, .16, 1), Roughness=.3)
    m_edge, nt, b = principled('plexi edge', Base_Color=(.75, .76, .78, 1), Roughness=.12, Emission_Color=rgba(heatc(.6)), Emission_Strength=.06)
    b.inputs['Alpha'].default_value = .55
    m_glass = clear('plexi', BR[0] - 6.0, BR[1] + 1.0, .0115, .030, tint=.56, refl=.40, rough=.03)
    case = fillet([(.28, 0, 0), (0, .20, .15), (0, .56, .02), (.045, .59, .015), (.045, .64, .015), (0, .67, .02), (0, Z1, .22), (.33, Z1, .04),
                   (.36, Z1 - .06, .015), (.41, Z1 - .06, .015), (.45, Z2, .06), (FR - .03, Z2, .06), (FR, BD - .05, 0)])
    sweep('case', full, Rb, [(m_case, case, True)], root, 16)
    sweep('border', full, Rb, [(m_border, fillet([(FR - .02, BD, 0), (OPEN, BD, .03), (OPEN + .03, PZ - .02, 0)], 6), True)], root, 16)
    rrface('pcb', full, Rb, 1.15, PZ, m_pcb, root)
    sweep('plexi edge', full, Rb, [(m_edge, fillet([(FR + .015, BD + .02, 0), (FR + .015, GZ - .055, .008), (FR + .075, GZ, .010), (FR + .095, GZ, 0)], 5), True)], root, 16)
    sweep('plexi foot', full, Rb, [(m_foot, [(FR + .150, BD + .006), (FR + .172, BD + .006)], True)], root, 16)
    rrface('plexi', full, Rb, FR + .095, GZ, m_glass, root, 16)
    def slab(name, Lx, Wy, r, prof, mat):
        v = rr_loop(0, 0, Lx, Wy, r, prof[-1][0], prof[-1][1], 5)
        o = sweep(name, (0, 0, Lx, Wy), r, [(mat, prof, True)], None, 5)[0]; me = o.data
        # close the top
        import bmesh
        bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); n = len(v); top = [bm.verts[len(bm.verts) - n + i] for i in range(n)]
        fc = bm.faces.new(top); fc.smooth = True; fc.material_index = 0; bm.to_mesh(me); bm.free(); o.hide_render = True; return o
    bodyp = fillet([(0, 0, 0), (0, .17, .03), (.035, .205, .03), (.06, .205, 0)], 5)
    endp = [(0, 0), (.0, .05)] + [(.10*(1 - math.cos(math.pi/2*k/6)), .05 + .105*math.sin(math.pi/2*k/6)) for k in range(1, 7)] + [(.13, .157)]
    P_body = slab('body', .66, .46, .055, bodyp, m_pcb); P_end = slab('end', .30, .45, .11, endp, m_solder)
    P_pad = slab('pad', 1.10, .50, .12, [(0, 0), (0, .012), (.01, .016)], m_solder); P_tr = slab('trace', 1.0, .05, .02, [(0, 0), (0, .006), (.008, .009)], m_trace)
    ON = .20
    def heat(v):
        v = min(max(v, 0), 1); t = max(0, (v - ON) / (1 - ON)); c = hsv(H0 + (H1 - H0) * t**.62, 1, .86 + .14*min(1, t*2)); return c, 0 if v < ON else .60 + 4.6 * t
    UNLIT = lin('E0B49A') * .17
    def led_mat(v):
        c, s = heat(v); on = min(1, s / 1.2)
        m, nt, b = principled('led', Base_Color=rgba(UNLIT*(1-on) + c*.45*on), Roughness=.30, Coat_Weight=.8 if s > 0 else .35, Coat_Roughness=.10)
        if s <= 0: return m
        m['lit'] = 1
        N = nt.nodes; L = nt.links; tc = N.new('ShaderNodeTexCoord'); ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (1/.42, 1/.30, 0)
        ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(tc.outputs['Object'], ml.inputs[0]); L.new(ml.outputs[0], ln.inputs[0])
        R1 = N.new('ShaderNodeValToRGB'); e = R1.color_ramp; e.interpolation = 'EASE'
        for p, k in ((.26, 1.6), (.46, .80), (.72, .46)): e.elements.new(p).color = (k, k, k, 1)
        e.elements[0].color = (2.2, 2.2, 2.2, 1); e.elements[-1].color = (.36, .36, .36, 1)
        w_ = max(0, (v - .40) / .60) ** .7; hotc = (c*.12 + .88) * w_ + c * (1 - w_)
        R2 = N.new('ShaderNodeValToRGB'); q_ = R2.color_ramp; q_.interpolation = 'EASE'; q_.elements[0].position = .22; q_.elements[0].color = rgba(hotc); q_.elements[1].color = rgba(c); q_.elements[1].position = .52
        L.new(ln.outputs['Value'], R1.inputs[0]); L.new(ln.outputs['Value'], R2.inputs[0])
        lp = N.new('ShaderNodeLightPath'); mr = N.new('ShaderNodeMapRange'); mr.inputs['To Min'].default_value = 2.2 * s; mr.inputs['To Max'].default_value = s
        m2 = N.new('ShaderNodeMath'); m2.operation = 'MULTIPLY'; L.new(lp.outputs['Is Camera Ray'], mr.inputs['Value']); L.new(R1.outputs[0], m2.inputs[0]); L.new(mr.outputs[0], m2.inputs[1])
        L.new(R2.outputs[0], b.inputs['Emission Color']); L.new(m2.outputs[0], b.inputs['Emission Strength']); return m
    LEV = 7; mats = [led_mat(0)] + [led_mat(.42 + .58 * (k / (LEV - 1)) ** 1.1) for k in range(LEV)]
    def put(proto, x, y, z, ang, dx=0, dy=0, mat=None, sc=1):
        o = bpy.data.objects.new(proto.name, proto.data); S.collection.objects.link(o); c_, s_ = math.cos(ang), math.sin(ang)
        o.location = (x + dx*c_ - dy*s_, y + dx*s_ + dy*c_, z); o.rotation_euler = (0, 0, ang); o.scale = (sc,)*3; o.parent = root
        if mat: o.material_slots[0].link = 'OBJECT'; o.material_slots[0].material = mat
        return o
    Lg = pattern.leds(); A = math.radians(60); CH = .90                 # chips lean 30 degrees to the right
    for i in range(44):
        for j in range(11):
            x, y = FIRST + i, Hb - FIRST - j; l = Lg[j, i]; a = A + rng.normal(0, .012)
            k = 0 if l <= pattern.LEVEL else 1 + min(LEV - 1, int((l - pattern.LEVEL) / (1 - pattern.LEVEL) * LEV))
            put(P_pad, x, y, PZ, a, sc=CH); put(P_body, x, y, PZ + .01, a, mat=mats[k], sc=CH)
            for d in (-.385, .385): put(P_end, x, y, PZ + .01, a + (math.pi if d < 0 else 0), dx=abs(d)*CH, sc=CH)
            put(P_tr, x, y, PZ + .001, A, dy=-.34); put(P_tr, x, y, PZ + .001, A, dy=.36)
build_badge()

# ---- scope: chamfered bezel, deep-set glass, phosphor screen
m_sglass = clear('scope glass', SR[0] - 5.0, SR[1] + 3.0, .020, .034, tint=.80, refl=.40, rough=.02)
sweep('bezel', SR, 1.4, hard([(0, 0), (.0, .11), (.07, .18)], m_bare) + hard([(.07, .18), (.40, .18)], m_black) + hard([(.40, .18), (.46, .12)], m_bare)
      + hard([(.46, .12), (1.13, -.52), (1.15, -.60)], m_black), m=14)
rrface('scope glass', SR, 1.4, 1.13, -.52, m_sglass); rrface('scope screen', SR, 1.4, 1.13, -.59, m_screen)
# ---- preset display window
m_dglass = clear('display glass', DR[0] - 2, DR[1] + 1, .02, .06, tint=.62, refl=.20, rough=.03)
sweep('display bezel', DR, .3, hard([(0, 0), (0, .03), (.05, .08)], m_bare) + hard([(.05, .08), (.16, .08)], m_black) + hard([(.16, .08), (.34, -.10), (.35, -.16)], m_black))
rrface('display glass', DR, .3, .34, -.10, m_dglass); rrface('display screen', DR, .3, .34, -.155, m_screen)

# ---- keys
def key(x0, x1, row, mat=m_key, h=.26, r=.42):
    R_ = rect(x0, row[0], x1, row[1]); rrface('key gap', (R_[0], R_[1], R_[2] + .10, R_[3] + .10), r + .05, 0, .004, m_dark)
    prof = fillet([(.05, 0, 0), (.05, h - .10, .05), (.17, h, .10), (.30, h, 0)], 7); sweep('key', R_, r, [(mat, prof, True)])
    rrface('key top', R_, r, .30, h, top_mat('key top', R_[0], R_[1], -.16 / R_[2], -.16 / R_[3], (.030, .031, .034, 1), .40))
for name, x0, x1, on in MODES: key(x0, x1, ROW_A)
for name, x0, x1 in AUX: key(x0, x1, ROW_A)
for x0, x1 in (PREV, NEXT, RND): key(x0, x1, ROW_B)
for x0, x1 in (UNDO, REDO): key(x0, x1, ROW_C)
# SEND: aluminium bezel, lit cap
R_ = rect(SEND[0], ROW_C[0], SEND[1], ROW_C[1])
sweep('send bezel', R_, .7, hard([(0, 0), (0, .13), (.06, .19)], m_bare) + hard([(.06, .19), (.27, .19)], m_black) + hard([(.27, .19), (.33, .13)], m_bare) + hard([(.33, .13), (.33, 0)], m_dark), m=12)
sweep('send cap', R_, .7, [(m_sendside, fillet([(.37, 0, 0), (.37, .17, .05), (.47, .25, .07), (.56, .25, 0)], 6), True)], m=12)
rrface('send top', R_, .7, .56, .25, top_mat('send top', R_[0] - 6, R_[1] + 1.0, .016, .09, (.012, .012, .013, 1), .22, coat=.6))

# ---- knobs
def knob(cx, cy, R, h, ang, teeth, g=.42, pointer_in=.9, lw=.11):
    R = R / 10
    root = empty('knob', (X(cx), Y(cy), 0)); root.rotation_euler = (0, 0, -math.radians(ang))
    m_top = alu_pointer('knob top', .26, .85, lw, pointer_in); m_ch = alu_pointer('knob chamfer', .10, 0, lw, pointer_in, base=(.80, .81, .83, 1))
    hg = h - .20; r1 = R - g; r2 = r1 - .05; r3 = r2 - .20; rg = r3 * .58
    revolve('grip', [(m_satin, [(R + .02, .0, 'c'), (R, .05, 'k'), (r1, hg, 'k')], False)], teeth * 2, root, .034)
    revolve('knob', hard([(r1 + .034, hg), (r2, hg)], m_satin) + hard([(r2, hg), (r3, h)], m_ch) + hard([(r3, h), (rg + .035, h)], m_top)
            + hard([(rg + .035, h), (rg, h - .035), (rg - .035, h)], m_ch) + hard([(rg - .035, h), (.0004, h)], m_top), 128, root)
    return root
knob(*SHAPE, 1.7, -135 + 45 * SHAPE_SEL, 104, g=.44, pointer_in=1.1, lw=.13)
for name, cx, cy, val in KNOBS: knob(cx, cy, 28, 1.4, ANGLE if val is None else -135 + 270 * val, 64, g=.38, pointer_in=.7)
knob(*OUTK, 1.1, OUTS[OUT_SEL][1], 40, g=.30, pointer_in=.25, lw=.10)

# ---- lamps
AMB = hsv(36, 1, 1); m_la1 = lamp_mat('amber on', AMB, True, 3.2); m_la0 = lamp_mat('amber off', AMB, False); m_lc1 = m_la1
def lamp(cx, cy, r, mat, bezel=True, parent_z=0):
    root = empty('lamp', (X(cx), Y(cy), parent_z))
    if bezel: revolve('lamp bezel', hard([(r + .14, 0), (r + .14, .05), (r + .07, .12), (r, .05)], m_chrome), 40, root)
    revolve('lamp lens', [(mat, [(r * math.cos(math.pi / 2 * k / 8), .04 + .55 * r * math.sin(math.pi / 2 * k / 8)) for k in range(8)] + [(.0004, .04 + .55 * r)], True)], 40, root)
for i in range(7): lamp(*polar(SHAPE[0], SHAPE[1], SHAPE[2] + 12.5, -135 + 45 * i), .19, m_la1 if i == SHAPE_SEL else m_la0, bezel=False)
lamp(*LINK, .42, m_lc1)

# ---- toggle switches with their lamps
def toggle(cx, cy, on):
    root = empty('toggle', (X(cx), Y(cy), 0))
    revolve('washer', hard([(1.08, 0), (1.08, .04), (.90, .04)], m_satin), 48, root)
    nut = empty('nut', (0, 0, 0), root); nut.rotation_euler = (0, 0, math.radians(30))
    revolve('nut', hard([(.97, .04, 'h'), (.97, .25, 'h'), (.80, .33, 'c'), (.52, .33, 'c')], m_bare, False), 48, nut)
    revolve('bushing', hard([(.52, .33), (.52, .46), (.46, .52), (.34, .52)], m_satin) + hard([(.34, .52), (.28, .36), (.0004, .36)], m_dark), 48, root)
    piv = empty('lever', (0, 0, .36), root); th = math.radians(25); piv.rotation_euler = (-th if on else th, 0, 0)
    Lh = 2.0; prof = [(.21, 0), (.23, .5), (.34, Lh - .36)] + [(.34 * math.cos(math.pi / 2 * k / 8) + .03 * (1 - k / 8), Lh - .36 + .36 * math.sin(math.pi / 2 * k / 8)) for k in range(1, 8)] + [(.0004, Lh)]
    revolve('lever', [(m_chrome, prof, True)], 40, piv)
for (name, on), (cx, cy) in zip(MODS, TOG):
    toggle(cx, cy, on); lamp(cx, 716.5, .24, m_la1 if on else m_la0)

# ---- panel screws: black socket heads
for cx, cy in SCREWS:
    root = empty('screw', (X(cx), Y(cy), 0)); root.rotation_euler = (0, 0, rng.uniform(0, math.pi))
    revolve('screw', hard([(.52, 0), (.52, .10), (.45, .16), (.27, .16, 'h')], m_screw) + hard([(.27, .16, 'h'), (.25, -.05, 'h'), (.0004, -.05, 'h')], m_dark, False), 48, root)
    revolve('screw seat', hard([(.60, .002), (.52, .002)], m_dark), 48, root)

# ---- light: one key from the top left, a soft room in the reflections
sun = bpy.data.lights.new('key', 'SUN'); sun.energy = 5.2; sun.angle = math.radians(11); sun.color = (1, .975, .94)
so = bpy.data.objects.new('key', sun); S.collection.objects.link(so); so.rotation_euler = Vector((.52, -.56, -.66)).to_track_quat('-Z', 'Y').to_euler()
def room(w=1024, h=512):
    v, u = (np.mgrid[0:h, 0:w] + .5) / (h, w) if False else np.mgrid[0:h, 0:w]; u = (u + .5) / w; v = (v + .5) / h
    lon = (u - .5) * 2 * np.pi; lat = (v - .5) * np.pi; d = np.stack([np.cos(lat) * np.cos(lon), -np.cos(lat) * np.sin(lon), np.sin(lat)], -1)
    def nrm(a): a = np.array(a, float); return a / np.linalg.norm(a)
    def ss(e0, e1, x): t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)
    def box(ctr, uax, wu, wv, soft):
        c = nrm(ctr); ua = nrm(np.array(uax) - c * np.dot(uax, c)); va = np.cross(c, ua); w_ = d @ c
        uu = (d @ ua) / np.maximum(w_, 1e-3); vv = (d @ va) / np.maximum(w_, 1e-3); return (1 - ss(wu, wu + soft, abs(uu))) * (1 - ss(wv, wv + soft, abs(vv))) * (w_ > 0)
    e = np.zeros((h, w, 3)); e += (.14 + .12 * np.clip(d[..., 2:], 0, 1))
    e += 2.0 * box((-.34, .30, 1), (1, 1, 0), .36, .20, .14)[..., None] * (1, .98, .95)            # the window, up and to the left
    e += 2.4 * np.clip(d @ nrm((-1, 1, .30)), 0, 1)[..., None] ** 5 * (1, .97, .93)                # its wall
    e += .9 * np.clip(d @ nrm((1, -.5, .45)), 0, 1)[..., None] ** 9 * (.90, .95, 1)                # a cool rim from the other side
    return e.astype(np.float32)
w = bpy.data.worlds.new('w'); S.world = w; w.use_nodes = True; nt = w.node_tree
bgn = next(n for n in nt.nodes if n.type == 'BACKGROUND'); env = nt.nodes.new('ShaderNodeTexEnvironment'); env.image = bimage('room', room()[::-1]); env.image.colorspace_settings.name = 'Non-Color'
nt.links.new(env.outputs[0], bgn.inputs[0]); lpn = nt.nodes.new('ShaderNodeLightPath'); mrn = nt.nodes.new('ShaderNodeMapRange'); mrn.inputs['To Min'].default_value = 1.0; mrn.inputs['To Max'].default_value = .30
nt.links.new(lpn.outputs['Is Diffuse Ray'], mrn.inputs['Value']); nt.links.new(mrn.outputs[0], bgn.inputs[1])      # the room shows in reflections, the key light does the lighting
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; co = bpy.data.objects.new('c', cam); S.collection.objects.link(co); S.camera = co
rx, ry = round(W * 3 * P['s']), round(H * 3 * P['s']); cam.sensor_fit = 'VERTICAL'; cam.ortho_scale = H / 10; co.location = (W / 20, H / 20, 50); cam.clip_end = 200
if P['crop']:      # crop=x0,y0,x1,y1 in points: render only that window (for close looks while iterating)
    x0, y0, x1, y1 = map(float, P['crop'].split(',')); S.render.use_border = True; S.render.use_crop_to_border = True
    S.render.border_min_x = x0 / W; S.render.border_max_x = x1 / W; S.render.border_min_y = 1 - y1 / H; S.render.border_max_y = 1 - y0 / H

# ---- render
S.render.engine = 'CYCLES'; c = S.cycles; c.device = 'CPU'; c.samples = P['spp']; c.seed = P['seed']; c.use_adaptive_sampling = True; c.adaptive_threshold = .015
c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.max_bounces = 5; c.transparent_max_bounces = 8; c.sample_clamp_indirect = 4; c.sample_clamp_direct = 0
S.render.threads_mode = 'FIXED'; S.render.threads = P['threads']; S.render.resolution_x = rx; S.render.resolution_y = ry; S.render.resolution_percentage = 100
S.view_settings.view_transform = 'Raw' if 'Raw' in [i.identifier for i in S.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Standard'
def render():
    fd, exr = tempfile.mkstemp(suffix='.exr', dir=HERE); os.close(fd)
    S.render.image_settings.file_format = 'OPEN_EXR'; S.render.image_settings.color_depth = '32'; S.render.filepath = exr
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(exr); im.colorspace_settings.name = 'Non-Color'; iw, ih = im.size
    a = np.empty(iw * ih * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(ih, iw, 4)[::-1, :, :3].astype(np.float64); os.remove(exr); bpy.data.images.remove(im); return a
RAW = render()
ALTS = dict(red=(-14, 7, 1.0), green=(158, 100, .98), blue=(232, 196, .98), purple=(258, 273, .88), white=(24, 40, .0))      # as in the app icon
BASE = None
if P['alt'] in ALTS:
    # the same picture with every light switched off: full - dark = the emitted light and everything it lights, which can then take any colour
    for m in bpy.data.materials:
        if not m.node_tree: continue
        for n in m.node_tree.nodes:
            if n.type != 'BSDF_PRINCIPLED': continue
            for l in list(n.inputs['Emission Strength'].links): m.node_tree.links.remove(l)
            n.inputs['Emission Strength'].default_value = 0
            if m.get('lit'):
                for l in list(n.inputs['Base Color'].links): m.node_tree.links.remove(l)
                n.inputs['Base Color'].default_value = (.02, .02, .02, 1)
    BASE = render()

# ================================================================ grade (linear light)
def blur(x, s):
    hh, ww = x.shape[:2]; p = int(3 * s); y = np.pad(x, ((p, p), (p, p), (0, 0)), mode='edge'); mh, mw = y.shape[:2]
    fx = np.fft.rfftfreq(mw)[None, :]; fy = np.fft.fftfreq(mh)[:, None]; g = np.exp(-2 * (math.pi * s) ** 2 * (fx*fx + fy*fy))
    return np.stack([np.fft.irfft2(np.fft.rfft2(y[..., k]) * g, s=(mh, mw))[p:p+hh, p:p+ww] for k in range(3)], -1)
u = 3 * P['s']                                                 # pixels per point
def shoulder(x, k=.60): return np.where(x < k, x, k + (1-k) * (1 - np.exp(-(np.maximum(x, k) - k) / (1-k))))
def grade(a, name):
    a = a * P['exposure']
    yg, xg = np.mgrid[0:a.shape[0], 0:a.shape[1]]; a = a * ((1.16 - .36 * np.clip((xg / a.shape[1] * .32 + yg / a.shape[0] * .68), 0, 1))[..., None] if not P['crop'] else 1.0)      # the key falls off down the panel
    mx, mn = a.max(-1, keepdims=True), a.min(-1, keepdims=True); sat = (mx - mn) / (mx + 1e-6)
    src = np.minimum(a * np.clip((mx - .45) / .6, 0, 1) * np.clip(sat * 2 - .5, 0, 1), 6)         # lamps, trace, LEDs: bright and coloured
    glow = .22 * blur(src, 1.1 * u) + .14 * blur(src, 3.2 * u) + .07 * blur(src, 9 * u) + .02 * blur(src, 26 * u)
    a = a + P['bloom'] * glow
    Yl = (a * [.2126, .7152, .0722]).sum(-1, keepdims=True); a = np.maximum(Yl + (a - Yl) * 1.08, 0); a = shoulder(a)
    a = np.clip(a, 0, 1); s = np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1/2.4) - .055)
    r2 = np.random.default_rng(P['seed']); s = s * 255 + r2.random(s.shape) - r2.random(s.shape)
    out = Image.fromarray(np.clip(np.round(s), 0, 255).astype(np.uint8), 'RGB'); out.save(os.path.join(HERE, name)); print('wrote', name, out.size); return out
def retint(light, led):
    """the emitted light, moved from the yellow LED's hue range to another LED's (dim hue -> dim hue, bright hue -> bright hue)"""
    h0, h1, sa = ALTS[led]; mx = light.max(-1); mn = light.min(-1); c = mx - mn + 1e-9; r, g, b = light[..., 0], light[..., 1], light[..., 2]
    hue = np.where(mx == r, ((g - b) / c) % 6, np.where(mx == g, (b - r) / c + 2, (r - g) / c + 4)) * 60; hue = (hue + 180) % 360 - 180
    t = np.clip((hue - H0) / (H1 - H0), -.4, 1.4); h = ((h0 + (h1 - h0) * t) % 360) / 60; sat = c / (mx + 1e-9) * sa
    if sa == 0: return np.repeat((light * [.2126, .7152, .0722]).sum(-1, keepdims=True), 3, -1) * [1.0, .97, .93] * 1.15
    k = lambda n: mx * (1 - sat * np.clip(np.minimum((n + h) % 6, 4 - (n + h) % 6), 0, 1))
    o = np.stack([k(5), k(3), k(1)], -1); lum = lambda q_: (q_ * [.2126, .7152, .0722]).sum(-1, keepdims=True)
    return o * np.clip((lum(light) / (lum(o) + 1e-6)) ** .45, 1, 2.2)      # dark hues (blue) get some of their lost brightness back
out = grade(RAW, P['out'])
if BASE is not None:
    dlt = RAW - BASE; grade(BASE + retint(np.maximum(dlt, 0), P['alt']) + np.minimum(dlt, 0), P['altout'])
if P['detail'] and P['s'] == 1.0 and not P['crop']:
    out.crop((0, 1500, 1179, 2100)).save(os.path.join(HERE, 'detail.png'))
