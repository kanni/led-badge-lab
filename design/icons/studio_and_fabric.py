#!/usr/bin/env python3
"""LED Lab app icon, colour-first version: slim black badge, plexiglass, tilted SMD LEDs, saturated woven ground.
Path traced with Blender (bpy), graded in numpy. Everything is generated here, fixed seed.
Rebuild: python3 studio_and_fabric.py                       -> final.png (yellow)
         python3 studio_and_fabric.py led=red out=final-red.png    (yellow red green blue purple white, or any hex such as led=FF7A00)
Neutral set:  add bg=grey (also greylight, greydark; graphite = the same sweep, darker, on woven nylon), e.g. bg=grey led=red out=grey-red.png
Straight view: add square=1, e.g. bg=grey square=1 out=grey-square.png
Icon as badge: add full=11 (the number of LEDs each way): the case fills the icon, its corners are the icon's own. See badge.py.
Needs Python 3.13 and: pip install bpy pillow numpy.  key=value pairs override P, e.g. res=400 ss=1 spp=24 bg=coral"""
import sys, math, os, tempfile, colorsys
import numpy as np
P = dict(res=1024, ss=1.25, spp=48, seed=7, out='final.png', led='yellow', bg='auto', corner='tl', rot=12.0, chip=47.0,
         view=8.6, cx=.42, cy=1.72, tiltx=-5.0, tilty=7.0, exposure=1.0, bloom=1.0, phase=0.0, gloss=1.3, amb=.16, spill=2.0, back=6.5, tint=.54, key=1.0, square=0, R=1.95)
if 'square=1' in sys.argv: P.update(rot=0.0, tiltx=0.0, tilty=0.0, view=8.65, cx=.78, cy=.78, R=1.35)      # frame parallel to the icon, seen straight on
FULL = next((int(a[5:]) for a in sys.argv[1:] if a.startswith('full=')), 0)      # the icon is the badge: this many LEDs each way
SIDE = 2*1.76 + FULL - 1                                                            # its case, from the LED pitch
if FULL: P.update(full=0, rot=0.0, tiltx=0.0, tilty=0.0, clear=.42, lo=.34, view=SIDE*1.0039 - .09, cx=-.045, cy=-.045, R=.2237*SIDE, bg='graphite', square=1)
for a in sys.argv[1:]:
    k, v = a.split('=', 1); P[k] = type(P[k])(v)
import bpy
from mathutils import Vector, Matrix

def lin(h):
    c = np.array([int(h[i:i+2], 16) / 255 for i in (0, 2, 4)])
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)

BGS = dict(cobalt='1C56FF', coral='FF5548', turquoise='00B4AE', magenta='D90F4F', ultramarine='2A1FC8', orange='FF6A13', marigold='FFB200')
# ---- the one LED colour parameter: hue when dim, hue when bright, saturation, matching ground
LEDS = dict(yellow=(15, 47, 1.0, 'cobalt'), red=(-14, 7, 1.0, 'turquoise'), green=(158, 100, .98, 'magenta'), blue=(232, 196, .98, 'orange'), purple=(258, 273, .88, 'marigold'), white=(24, 40, .0, 'coral'))
if P['led'] in LEDS: H0, H1, SAT, GROUND = LEDS[P['led']]
else:
    h_, s_, _ = colorsys.rgb_to_hsv(*[int(P['led'][i:i+2], 16)/255 for i in (0, 2, 4)]); H0, H1, SAT, GROUND = h_*360 - 18, h_*360 + 8, s_, 'cobalt'
BG = GROUND if P['bg'] == 'auto' else P['bg']
# neutral studio sweeps: (top left, bottom right) as sRGB grey levels; the lamp's slight warmth is balanced out below
GREYS = dict(grey=(158, 106), greylight=(200, 58), greydark=(92, 24), graphite=(103, 53), graphiteA=(130, 70), graphiteC=(92, 46))
WOVEN = BG.startswith('graphite')      # neutral, but on the nylon weave
NEUTRAL = BG in GREYS
def hsv(h, s_, v): return lin(''.join('%02X' % round(255*q) for q in colorsys.hsv_to_rgb((h % 360)/360, s_, v)))

bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
rng = np.random.default_rng(P['seed'])

# ---------------------------------------------------------------- materials
def principled(name, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for k, v in kw.items(): b.inputs[k.replace('_', ' ')].default_value = v
    return m, m.node_tree, b
def rgba(c): return (float(c[0]), float(c[1]), float(c[2]), 1.0)
def grain(nt, b, scale, strength, dist=.01):
    t = nt.nodes.new('ShaderNodeTexCoord'); n = nt.nodes.new('ShaderNodeTexNoise'); u = nt.nodes.new('ShaderNodeBump')
    n.inputs['Scale'].default_value = scale; n.inputs['Detail'].default_value = 3
    u.inputs['Strength'].default_value = strength; u.inputs['Distance'].default_value = dist
    nt.links.new(t.outputs['Object'], n.inputs['Vector']); nt.links.new(n.outputs['Fac'], u.inputs['Height'])
    nt.links.new(u.outputs['Normal'], b.inputs['Normal'])


m_case, nt, b = principled('case', Base_Color=(.008, .0072, .0066, 1), Roughness=.36, Coat_Weight=.18, Coat_Roughness=.10)
grain(nt, b, 62, .22, .007)
m_border, nt, b = principled('border', Base_Color=(.010, .009, .008, 1), Roughness=.38)
m_pcb, nt, b = principled('pcb', Base_Color=(.004, .022, .011, 1), Roughness=.32, Coat_Weight=.5, Coat_Roughness=.12)
grain(nt, b, 22, .15, .008)
m_trace, nt, b = principled('trace', Base_Color=(.012, .045, .024, 1), Roughness=.30, Coat_Weight=.4)
m_via, nt, b = principled('via', Base_Color=(.62, .40, .16, 1), Roughness=.28, Metallic=1.0)
m_solder, nt, b = principled('solder', Base_Color=(.92, .68, .46, 1) if SAT else (.85, .82, .78, 1), Roughness=.30, Metallic=.75)
grain(nt, b, 9, .42, .05)
m_foot, nt, b = principled('foot', Base_Color=(.17, .165, .16, 1), Roughness=.3)
m_mark, nt, b = principled('mark', Base_Color=(.16, .055, .025, 1), Roughness=.35)
# plexiglass: glass-like reflection, everything else passes straight through; the cut edge scatters and carries a little LED light
def clear(name, haze=0., glow=0.):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); N = nt.nodes; L = nt.links
    tr = N.new('ShaderNodeBsdfTransparent'); gl = N.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value = .03 if not haze else .10
    tr.inputs[0].default_value = (P['tint'],)*3 + (1,)      # lightly smoked sheet: room light crosses it twice, LED light once
    fr = N.new('ShaderNodeFresnel'); fr.inputs['IOR'].default_value = 1.5; mi = N.new('ShaderNodeMixShader'); mo = N.new('ShaderNodeOutputMaterial'); base = tr
    if haze:
        df = N.new('ShaderNodeBsdfDiffuse'); df.inputs[0].default_value = (.75, .76, .78, 1); m1 = N.new('ShaderNodeMixShader'); m1.inputs[0].default_value = haze
        L.new(tr.outputs[0], m1.inputs[1]); L.new(df.outputs[0], m1.inputs[2]); ad = N.new('ShaderNodeAddShader'); em = N.new('ShaderNodeEmission')
        em.inputs[0].default_value = rgba(hsv(H0*.4 + H1*.6, SAT, 1)); em.inputs[1].default_value = glow; L.new(m1.outputs[0], ad.inputs[0]); L.new(em.outputs[0], ad.inputs[1]); base = ad
    ge = N.new('ShaderNodeNewGeometry'); io = N.new('ShaderNodeMapRange'); io.inputs['To Min'].default_value = 1.5; io.inputs['To Max'].default_value = 1/1.5
    L.new(ge.outputs['Backfacing'], io.inputs['Value']); L.new(io.outputs[0], fr.inputs['IOR'])      # a thin sheet: no total reflection from below
    L.new(fr.outputs[0], mi.inputs[0]); L.new(base.outputs[0], mi.inputs[1]); L.new(gl.outputs[0], mi.inputs[2]); L.new(mi.outputs[0], mo.inputs[0]); return m
m_glass = clear('plexi'); m_edge = clear('plexi edge', .38, .10)

def weave(n=8, px=96):
    """tileable plain weave (heavy nylon): returns height and tone maps"""
    N = n * px; y, x = (np.mgrid[0:N, 0:N] + .5) / px; ix, iy = x.astype(int), y.astype(int); fx, fy = x - ix - .5, y - iy - .5
    par = (ix + iy) % 2; tone = rng.uniform(.90, 1.08, (2, n))
    up_w = np.sqrt(np.clip(1 - (fx / .49) ** 2, 0, 1)); up_f = np.sqrt(np.clip(1 - (fy / .49) ** 2, 0, 1))
    hw = up_w * (.50 + .50 * np.cos(math.pi * fy) * np.where(par == 0, 1, -1)); hf = up_f * (.50 + .50 * np.cos(math.pi * fx) * np.where(par == 1, 1, -1))
    fib_w = np.sin(2*math.pi*(7*fx + 1.0*fy)); fib_f = np.sin(2*math.pi*(7*fy + 1.0*fx))
    top = hw > hf; h = np.where(top, hw + .035*fib_w, hf + .035*fib_f)
    t = np.where(top, tone[0][ix], tone[1][iy]) * (.42 + .58 * np.clip(h, 0, 1)) * (1 + .10*np.where(top, fib_w, fib_f)); return h, t
def image(name, a):
    N = a.shape[0]; im = bpy.data.images.new(name, N, N, float_buffer=True, is_data=True); q = np.ones((N, N, 4), np.float32); q[..., :3] = a[..., None]
    im.pixels.foreach_set(q.ravel()); im.update(); return im
m_bg, nt, b = principled('bg', Roughness=.62, Sheen_Weight=.20, Sheen_Roughness=.4)
b.inputs['Specular IOR Level'].default_value = .30
hh, tt = weave(); tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1/1.85,)*3; mp.inputs['Rotation'].default_value = (0, 0, math.radians(-24))
i1 = nt.nodes.new('ShaderNodeTexImage'); i1.image = image('h', hh); i1.interpolation = 'Cubic'; i2 = nt.nodes.new('ShaderNodeTexImage'); i2.image = image('t', tt)
mxx = nt.nodes.new('ShaderNodeVectorMath'); mxx.operation = 'SCALE'; mxx.inputs[0].default_value = tuple(lin('808080' if NEUTRAL else BGS.get(BG, BG))); bu = nt.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = .9; bu.inputs['Distance'].default_value = .07
for q in (i1, i2): nt.links.new(mp.outputs[0], q.inputs[0])
nt.links.new(tc.outputs['Object'], mp.inputs[0]); nt.links.new(i2.outputs[0], mxx.inputs['Scale']); nt.links.new(mxx.outputs[0], b.inputs['Base Color'])
nt.links.new(i1.outputs[0], bu.inputs['Height']); nt.links.new(bu.outputs[0], b.inputs['Normal'])
if NEUTRAL:
    m_bg, nt, b = principled('sweep', Roughness=.55); b.inputs['Specular IOR Level'].default_value = .25
    ge = nt.nodes.new('ShaderNodeNewGeometry'); dt = nt.nodes.new('ShaderNodeVectorMath'); dt.operation = 'DOT_PRODUCT'; dt.inputs[1].default_value = (-.30, .954, 0)
    mr = nt.nodes.new('ShaderNodeMapRange'); mr.interpolation_type = 'SMOOTHSTEP'
    for k, val in (('From Min', -4.6), ('From Max', 5.4)): mr.inputs[k].default_value = val
    cr = nt.nodes.new('ShaderNodeMix'); cr.data_type = 'RGBA'; g1, g0 = [rgba(lin(('%02X' % q) * 3) * (.967, 1, 1.037)) for q in GREYS[BG]]
    ca = [q for q in cr.inputs if q.type == 'RGBA']; ca[0].default_value = g0; ca[1].default_value = g1
    nt.links.new(ge.outputs['Position'], dt.inputs[0]); nt.links.new(dt.outputs['Value'], mr.inputs['Value']); nt.links.new(mr.outputs[0], cr.inputs[0])
    out = next(q for q in cr.outputs if q.type == 'RGBA')
    if WOVEN:
        b.inputs['Roughness'].default_value = .62; b.inputs['Sheen Weight'].default_value = .10; b.inputs['Sheen Roughness'].default_value = .4
        tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (1/1.85,)*3; mp.inputs['Rotation'].default_value = (0, 0, math.radians(-24))
        i1 = nt.nodes.new('ShaderNodeTexImage'); i1.image = image('h2', hh); i1.interpolation = 'Cubic'; i2 = nt.nodes.new('ShaderNodeTexImage'); i2.image = image('t2', 1 + .68*(tt / tt.mean() - 1))      # quieter weave than the coloured set
        vm = nt.nodes.new('ShaderNodeVectorMath'); vm.operation = 'MULTIPLY'; bu = nt.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = .65; bu.inputs['Distance'].default_value = .07
        for q in (i1, i2): nt.links.new(mp.outputs[0], q.inputs[0])
        nt.links.new(tc.outputs['Object'], mp.inputs[0]); nt.links.new(out, vm.inputs[0]); nt.links.new(i2.outputs[0], vm.inputs[1]); out = vm.outputs[0]
        nt.links.new(i1.outputs[0], bu.inputs['Height']); nt.links.new(bu.outputs[0], b.inputs['Normal'])
    nt.links.new(out, b.inputs['Base Color'])

# ---------------------------------------------------------------- meshes
def mesh(name, v, f, mat, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, p)) for p in v], [], f); me.update()
    if smooth: me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.materials.append(mat); o = bpy.data.objects.new(name, me); S.collection.objects.link(o); return o
W = H = SIDE if FULL else 28.0; R = P['R']
SQ = np.array([(0, 1.52866498), (0, 1.08849296), (0, .86840694), (.07491139, .63149379), (.16905956, .37282383), (.37282383, .16905956),
               (.63149379, .07491139), (.86840694, 0), (1.08849296, 0), (1.52866498, 0)])      # the system's icon corner: distances from its two edges, in radii
def corner(d, N):
    """the icon's own corner, d further in: the same curve with a radius that is d smaller, so every rim keeps its width around it"""
    t = np.linspace(0, 1, N//3 + 1)[:, None]; q = SQ * max(P['R'] - d, .01)
    return d + np.concatenate([(q[k]*(1-t)**3 + 3*q[k+1]*t*(1-t)**2 + 3*q[k+2]*t*t*(1-t) + q[k+3]*t**3)[(k > 0):] for k in (0, 3, 6)])
def within(x, y, d):
    """is this point of the badge inside the icon's outline, d further in?"""
    u, v = sorted((min(x, W - x), min(y, H - y))); c = corner(d, 48); return u > d and v > np.interp(u, c[:, 0], c[:, 1], right=d)
def loop(d, z, N=48):
    if FULL:
        u, v = corner(d, N).T; return [(x, y, z) for q in ((W - u, H - v), (v, H - u), (u, v), (W - v, u)) for x, y in zip(*q)]
    R = max(P['R'], d + .01); r = R - d; pts = []      # insets deeper than the corner radius stay square
    for (cx, cy, a0) in ((W - R, H - R, 0), (R, H - R, 90), (R, R, 180), (W - R, R, 270)):
        for i in range(N + 1):
            a = math.radians(a0 + 90 * i / N); pts.append((cx + r * math.cos(a), cy + r * math.sin(a), z))
    return pts
def lathe(name, prof, mat, cap=False):
    v = []; f = []
    for d, z in prof: v += loop(d, z)
    n = len(v) // len(prof)
    for j in range(len(prof) - 1):
        for i in range(n):
            k = (i + 1) % n; f.append((j*n+i, j*n+k, (j+1)*n+k, (j+1)*n+i))
    if cap: f.append(tuple(range((len(prof)-1)*n, len(prof)*n)))
    return mesh(name, v, f, mat)

def fillet(pts, n=12):
    """polyline (d, z, radius) -> rounded profile"""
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
sx = 1 if P['corner'][1] == 'l' else -1; sy = -1 if P['corner'][0] == 't' else 1
ox = 0 if sx > 0 else W; oy = 0 if sy > 0 else H
Z1, Z2 = 1.22, 1.36               # outer rim and inner rim heights
GZ, BD, PZ = 1.36, 1.14, .90      # plexiglass top, printed border under it, circuit board
FR, OPEN, FIRST = .70, 1.18, 1.76 # frame width, inset where the LED field opens, first LED centre
case = fillet([(.28, 0, 0), (0, .20, .15), (0, .56, .02), (.045, .59, .015), (.045, .64, .015), (0, .67, .02), (0, Z1, .22), (.33, Z1, .04),
               (.36, Z1 - .06, .015), (.41, Z1 - .06, .015), (.45, Z2, .06), (FR - .03, Z2, .06), (FR, BD - .05, 0)])
parts = [lathe('case', case, m_case)]
parts.append(lathe('border', fillet([(FR - .02, BD, 0), (OPEN, BD, .03), (OPEN + .03, PZ - .02, 0)], 6), m_border))
parts.append(lathe('pcb', [(1.2, PZ), (1.6, PZ)], m_pcb, True))
parts.append(lathe('plexi edge', fillet([(FR + .015, BD + .02, 0), (FR + .015, GZ - .055, .008), (FR + .075, GZ, .010), (FR + .095, GZ, 0)], 5), m_edge))
parts.append(lathe('plexi foot', [(FR + .150, BD + .006), (FR + .172, BD + .006)], m_foot))      # lower edge of the sheet, seen through it
parts.append(lathe('plexi', [(FR + .095, GZ), (1.5, GZ)], m_glass, True))

def slab(name, Lx, Wy, r, prof, mat, warp=0):
    """rounded-rectangle block centred on the origin from an (inset, z) profile"""
    v = []; f = []; m = 10
    for d, z in prof:
        for (cx, cy, a0) in ((Lx/2 - r, Wy/2 - r, 0), (-Lx/2 + r, Wy/2 - r, 90), (-Lx/2 + r, -Wy/2 + r, 180), (Lx/2 - r, -Wy/2 + r, 270)):
            for i in range(m):
                a = math.radians(a0 + 90*i/(m-1)); q = max(r - d, .002); e = min(0, r - d)
                v.append((cx + math.copysign(1, cx)*e + q*math.cos(a), cy + math.copysign(1, cy)*e + q*math.sin(a), z))
    n = 4*m
    for j in range(len(prof) - 1):
        for i in range(n): f.append((j*n+i, j*n+(i+1) % n, (j+1)*n+(i+1) % n, (j+1)*n+i))
    f.append(tuple(range((len(prof)-1)*n, len(prof)*n))); return mesh(name, v, f, mat)

# ---------------------------------------------------------------- plasma
ON = .20                                       # below this value the lamp is off and only shows its neighbours' light
def heat(v):
    """value -> body colour (linear), camera strength; all derived from the LED colour"""
    v = min(max(v, 0), 1); t = max(0, (v - ON) / (1 - ON))
    if SAT == 0: c = lin('FFB98A')*(1-t)**1.5 + lin('F4F6FF')*(1 - (1-t)**1.5)
    else: c = hsv(H0 + (H1 - H0) * t**.62, SAT, .86 + .14*min(1, t*2))
    return c, 0 if v < ON else .60 + 4.6 * t
def field(i, j):
    """LED index from the visible corner. One spiral arm: it follows the case corner, then curls into the hot core."""
    x, y = (i - (FULL - 1)/2, j - (FULL - 1)/2) if FULL else (i - 3.5, j - 3.1); r = math.hypot(x, y); a = math.atan2(y, x) + 1.0*r - 1.6 + P['phase']
    if FULL:      # no arm here but a soft plasma: a hot cloud near the middle, a second one at the lower left edge, many levels between
        x += .7; y -= .5; q = (math.sin(x/1.6) + math.sin(y/1.9 + 1) + math.sin((x + y)/2.2 + 2) + math.sin(math.hypot(x - 2, y + 3)/1.2 + P['phase'])) / 8 + .5
        return min(max((q - P['lo']) / (.85 - P['lo']), 0), 1) ** 1.3
    v = (.5 + .5*math.cos(a)) ** 2.4; core = math.exp(-(r / 1.15) ** 2); v = v*(1 - core) + core
    return min(max(v * (1 - .05*r) + .06*core, 0), 1)
UNLIT = lin('F0A070')*.62 if P['led'] == 'yellow' else lin('D9A58C')*.45 + hsv((H0+H1)/2, SAT*.75, .85)*.35
def led_mat(v):
    c, s = heat(v); on = min(1, s / 1.2)
    m, nt, b = principled('led', Base_Color=rgba(UNLIT*(1-on) + c*.45*on), Roughness=.30, Coat_Weight=.8, Coat_Roughness=.10)
    if s <= 0: return m
    N = nt.nodes; L = nt.links; tc = N.new('ShaderNodeTexCoord'); ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (1/.42, 1/.30, 0)
    ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(tc.outputs['Object'], ml.inputs[0]); L.new(ml.outputs[0], ln.inputs[0])
    R1 = N.new('ShaderNodeValToRGB'); e = R1.color_ramp; e.interpolation = 'EASE'
    for p, k in ((.26, 1.6), (.46, .80), (.72, .46)): e.elements.new(p).color = (k, k, k, 1)
    e.elements[0].color = (2.2, 2.2, 2.2, 1); e.elements[-1].color = (.36, .36, .36, 1)
    w_ = max(0, (v - .40) / .60) ** .7; hotc = (c*.12 + .88*lin('FFFFFF')) * w_ + c * (1 - w_)
    R2 = N.new('ShaderNodeValToRGB'); q = R2.color_ramp; q.interpolation = 'EASE'; q.elements[0].position = .22; q.elements[0].color = rgba(hotc); q.elements[1].color = rgba(c); q.elements[1].position = .52
    L.new(ln.outputs['Value'], R1.inputs[0]); L.new(ln.outputs['Value'], R2.inputs[0])
    lp = N.new('ShaderNodeLightPath'); mr = N.new('ShaderNodeMapRange'); mr.inputs['To Min'].default_value = P['spill'] * s; mr.inputs['To Max'].default_value = s
    m2 = N.new('ShaderNodeMath'); m2.operation = 'MULTIPLY'; L.new(lp.outputs['Is Camera Ray'], mr.inputs['Value']); L.new(R1.outputs[0], m2.inputs[0]); L.new(mr.outputs[0], m2.inputs[1])
    L.new(R2.outputs[0], b.inputs['Emission Color']); L.new(m2.outputs[0], b.inputs['Emission Strength'])
    if s < 1: m.cycles.emission_sampling = 'NONE'
    return m

root = bpy.data.objects.new('badge', None); S.collection.objects.link(root)
bodyp = fillet([(0, 0, 0), (0, .17, .03), (.035, .205, .03), (.06, .205, 0)], 6)
endp = [(0, 0), (.0, .05)] + [(.10*(1 - math.cos(math.pi/2*k/8)), .05 + .105*math.sin(math.pi/2*k/8)) for k in range(1, 9)] + [(.13, .157)]
P_body = slab('body', .66, .46, .055, bodyp, m_pcb); P_end = slab('end', .30, .45, .11, endp, m_solder)
P_pad = slab('pad', 1.10, .50, .12, [(0, 0), (0, .012), (.01, .016)], m_solder); P_dot = slab('dot', .075, .075, .022, [(0, 0), (0, .006), (.012, .010)], m_mark)
P_bar = slab('bar', .035, .30, .015, [(0, 0), (0, .006), (.01, .009)], m_mark)
def ringmesh(R0, r0, mat, nu=28, nv=8):
    v = [((R0 + r0*math.cos(2*math.pi*j/nv))*math.cos(2*math.pi*i/nu), (R0 + r0*math.cos(2*math.pi*j/nv))*math.sin(2*math.pi*i/nu), .5*r0*math.sin(2*math.pi*j/nv)) for i in range(nu) for j in range(nv)]
    return mesh('ring', v, [(i*nv+j, ((i+1) % nu)*nv+j, ((i+1) % nu)*nv+(j+1) % nv, i*nv+(j+1) % nv) for i in range(nu) for j in range(nv)], mat)
P_ring = ringmesh(.052, .020, m_via)
P_tr = slab('trace', 1.0, .05, .02, [(0, 0), (0, .006), (.008, .009)], m_trace)
protos = [P_body, P_end, P_pad, P_dot, P_bar, P_ring, P_tr]
def put(proto, x, y, z, ang, dx=0, dy=0, mat=None, sc=1):
    me = proto.data.copy() if mat else proto.data
    if mat: me.materials.clear(); me.materials.append(mat)
    o = bpy.data.objects.new(proto.name, me); S.collection.objects.link(o); c_, s_ = math.cos(ang), math.sin(ang)
    o.location = (x + dx*c_ - dy*s_, y + dx*s_ + dy*c_, z); o.rotation_euler = (0, 0, ang); o.scale = (sc,)*3; parts.append(o); return o
A = math.radians(P['chip'])
for i in range(FULL or 10):
    for j in range(FULL or 10):
        x, y = ox + sx*(FIRST + i), oy + sy*(FIRST + j)
        if FULL and not within(x, y, OPEN + P['clear']): continue      # no LED where the rounded window leaves no room for one
        v = field(i, j); m = led_mat(v); a = A + rng.normal(0, .012); CH = .90
        put(P_pad, x, y, PZ, a, sc=CH); put(P_body, x, y, PZ + .01, a, mat=m, sc=CH)
        for d in (-.385, .385): put(P_end, x, y, PZ + .01, a + (math.pi if d < 0 else 0), dx=abs(d)*CH, sc=CH)
        c_, s_ = heat(v)
        if s_ > 1:      # light scattered back down by the sheet: it gilds the neighbours, the board and the border
            l = bpy.data.lights.new('back', 'POINT'); l.energy = P['back'] * s_; l.color = tuple(map(float, c_)); l.shadow_soft_size = .12
            o = bpy.data.objects.new('back', l); S.collection.objects.link(o); o.location = (x, y, GZ - .06)
            o.visible_camera = o.visible_glossy = False; parts.append(o)
        if heat(v)[1] <= .5:
            put(P_dot, x, y, PZ + .192, a, sc=.9)
            for d in (-.17, .17): put(P_dot, x, y, PZ + .192, a, dx=d*CH, sc=.58)
        for d in (-.265, .265): put(P_bar, x, y, PZ + .191, a, dx=d*CH, sc=CH)
        put(P_ring, x, y, PZ + .004, A, dy=-.46, dx=.12)
        put(P_tr, x, y, PZ + .001, A, dy=-.34); put(P_tr, x, y, PZ + .001, A, dy=.36)
for o in protos: o.hide_render = True
for o in parts: o.parent = root
V = P['view']
corner_at = Vector((-V/2 + P['cx'] if sx > 0 else V/2 - P['cx'], V/2 - P['cy'] if sy < 0 else -V/2 + P['cy'], .0))
root.matrix_world = Matrix.Translation(corner_at) @ Matrix.Rotation(math.radians(P['rot']), 4, 'Z') @ Matrix.Translation((-ox, -oy, 0))
mesh('ground', [(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [(0, 1, 2, 3)], principled('none', Base_Color=(0, 0, 0, 1), Roughness=1.0)[0] if FULL else m_bg)      # nothing lies under the icon

# ---------------------------------------------------------------- light and camera
def area(loc, target, sx_, sy_, power, col=(1, 1, 1)):
    l = bpy.data.lights.new('a', 'AREA'); l.shape = 'RECTANGLE'; l.size = sx_; l.size_y = sy_; l.energy = power; l.color = col
    o = bpy.data.objects.new('a', l); S.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o
area((6, 12, 14), (0, 0, 0), 5, 5, 3800*P['key'], (1, .97, .93))                 # key: high, from the top right
area((-14, 3, 6), (-3, 0, 1), 1.6, 9, 520 * (2.6 if WOVEN else 1), (1, .95, .92))                 # strip: rim along the left wall
# gloss: a slanted card pair seen only in reflections, its edge crosses the window
def band(px, py, w_, ang=62, l=16):
    q = np.array([math.cos(math.radians(ang)), math.sin(math.radians(ang))]); n = np.array([q[1], -q[0]]); c0 = np.array([px, py])*2.15 + (np.zeros(2) if P['square'] else np.array([-2.6 if sx < 0 else 2.6, -3.7]))
    return [tuple(c0 + q*l*a_ + n*w_*b_) + (30,) for a_, b_ in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
m_card = bpy.data.materials.new('card'); m_card.use_nodes = True; nt = m_card.node_tree; nt.nodes.clear()
em = nt.nodes.new('ShaderNodeEmission'); em.inputs[1].default_value = P['gloss']; mo = nt.nodes.new('ShaderNodeOutputMaterial'); nt.links.new(em.outputs[0], mo.inputs[0])
tc = nt.nodes.new('ShaderNodeTexCoord'); sp = nt.nodes.new('ShaderNodeSeparateXYZ'); fd_ = nt.nodes.new('ShaderNodeMapRange')      # fades towards the bottom
for k, val in (('From Min', -7), ('From Max', 6), ('To Min', 0), ('To Max', P['gloss'])): fd_.inputs[k].default_value = val
nt.links.new(tc.outputs['Object'], sp.inputs[0]); nt.links.new(sp.outputs['Y'], fd_.inputs['Value']); nt.links.new(fd_.outputs[0], em.inputs[1])
card = mesh('card', band(.2, .8, 1.5) + band(1.45, .8, .28), [(0, 1, 2, 3), (4, 5, 6, 7)], m_card, False)
card.visible_camera = card.visible_diffuse = card.visible_shadow = card.visible_transmission = False
w = bpy.data.worlds.new('w'); S.world = w; w.use_nodes = True
bgn = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bgn.inputs[0].default_value = (1, .98, .96, 1); bgn.inputs[1].default_value = P['amb']

cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); S.collection.objects.link(co); S.camera = co
D = 26.0; tx, ty = math.radians(P['tiltx']), math.radians(P['tilty'])
aim = Vector((0, 0, .9)); co.location = aim + Vector((math.tan(tx), math.tan(ty), 1)).normalized() * D
zc = (co.location - aim).normalized(); xc = Vector((0, 1, 0)).cross(zc).normalized(); yc = zc.cross(xc)
co.matrix_world = Matrix(((xc.x, yc.x, zc.x, co.location.x), (xc.y, yc.y, zc.y, co.location.y), (xc.z, yc.z, zc.z, co.location.z), (0, 0, 0, 1)))
cam.sensor_width = 36; cam.lens = 36 * D / V

# ---------------------------------------------------------------- render
S.render.engine = 'CYCLES'; c = S.cycles; c.device = 'CPU'; c.samples = P['spp']; c.seed = P['seed']; c.use_adaptive_sampling = True
c.adaptive_threshold = .012; c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.max_bounces = 4; c.sample_clamp_indirect = 4
rr = int(P['res'] * P['ss']) // 2 * 2; S.render.resolution_x = S.render.resolution_y = rr; S.render.resolution_percentage = 100
S.view_settings.view_transform = 'Raw' if 'Raw' in [i.identifier for i in S.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Standard'
fd, exr = tempfile.mkstemp(suffix='.exr', dir=os.path.dirname(os.path.abspath(__file__))); os.close(fd)
S.render.image_settings.file_format = 'OPEN_EXR'; S.render.image_settings.color_depth = '32'; S.render.filepath = exr
bpy.ops.render.render(write_still=True)
im = bpy.data.images.load(exr); im.colorspace_settings.name = 'Non-Color'
a = np.empty(rr * rr * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(rr, rr, 4)[::-1, :, :3].astype(np.float64); os.remove(exr)

# ---------------------------------------------------------------- grade (linear light)
from PIL import Image
def blur(x, s):
    n = x.shape[0]; p = int(min(3*s, n//2)); y = np.pad(x, ((p, p), (p, p), (0, 0)), mode='edge'); m = y.shape[0]
    fx = np.fft.rfftfreq(m)[None, :]; fy = np.fft.fftfreq(m)[:, None]; g = np.exp(-2 * (math.pi * s) ** 2 * (fx*fx + fy*fy))
    return np.stack([np.fft.irfft2(np.fft.rfft2(y[..., k]) * g, s=(m, m))[p:-p, p:-p] for k in range(3)], -1)
u = rr / 1024
a *= P['exposure']
# lamps only: strongly saturated and bright, on the badge
mx, mn = a.max(-1, keepdims=True), a.min(-1, keepdims=True)
sat = (mx - mn) / (mx + 1e-6); warm = np.clip((a[..., :1] - a[..., 2:]) / (mx + 1e-6), 0, 1)
yy, xx = np.mgrid[0:rr, 0:rr] / rr
# badge mask from geometry: project panel outline approximately by local coordinates
from bpy_extras.object_utils import world_to_camera_view
def proj(px, py, pz):
    r = world_to_camera_view(S, co, root.matrix_world @ Vector((px, py, pz))); return np.array([r.x, 1 - r.y])
p0 = proj(ox + sx*OPEN, oy + sy*OPEN, PZ); px_ = proj(ox + sx*8.0, oy + sy*OPEN, PZ); py_ = proj(ox + sx*OPEN, oy + sy*8.0, PZ)
inside = np.ones((rr, rr), bool)
for e, other in ((px_ - p0, py_ - p0), (py_ - p0, px_ - p0)):
    nrm = np.array([-e[1], e[0]]); nrm = nrm * np.sign(nrm @ other); inside &= ((xx - p0[0]) * nrm[0] + (yy - p0[1]) * nrm[1]) > 0
src = a * np.clip((mx - .35) / .5, 0, 1) * (np.clip(sat * 2 - .3, 0, 1) if SAT else np.clip((mx - .7) / .5, 0, 1) * .8) * inside[..., None]
src = np.minimum(src, 3)
glow = .17 * blur(src, 7*u) + .60 * blur(src, 24*u) + .17 * blur(src, 55*u)
if NEUTRAL and P['led'] == 'red': glow -= .8 * glow.min(-1, keepdims=True)      # keep the red halo red, not pink
a = a + P['bloom'] * glow
def shoulder(x, k=.62): return np.where(x < k, x, k + (1-k) * (1 - np.exp(-(np.maximum(x, k) - k) / (1-k))))
Y = (a * [.2126, .7152, .0722]).sum(-1, keepdims=True); a = np.maximum(Y + (a - Y) * 1.14, 0)      # a little more saturation
a = shoulder(a)
# downsample in linear light, then sRGB + triangular dither
n = P['res']
if rr != n: a = np.stack([np.asarray(Image.fromarray(a[..., k].astype(np.float32), 'F').resize((n, n), Image.LANCZOS)) for k in range(3)], -1)
a = np.clip(a, 0, 1); s = np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1/2.4) - .055)
rng = np.random.default_rng(P['seed']); s = s * 255 + rng.random(s.shape) - rng.random(s.shape)
Image.fromarray(np.clip(np.round(s), 0, 255).astype(np.uint8), 'RGB').save(P['out'])
print('wrote', P['out'])
