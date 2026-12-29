#!/usr/bin/env python3
"""Concept B, "Studio synthesizer": the whole front panel as one Blender scene, orthographic and straight on.
Brushed champagne aluminium on a walnut case, black glass display, skirted knobs, lit keys. Path traced (Cycles, CPU).
  python3 render.py s=1 spp=40      -> panel_s1.npy  (linear float, s = pixels per point; the final uses s=3)
compose.py then adds engraving, legends, the display contents and the glow. Fixed seed; all textures are procedural."""
import sys, math, os, tempfile
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from layout import *
P = dict(s=1.0, spp=40, seed=7, threads=2, only='', sun=5.0, card=.85, amb=1.0, strip=1.6, lamps=1.0)      # lamps=0: everything unlit (the fixed layer; compose.py re-tints the difference)
for a in sys.argv[1:]:
    k, v = a.split('=', 1); P[k] = type(P[k])(v)
LK = P['lamps']
import bpy
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
rng = np.random.default_rng(P['seed'])
def X(px): return px - W / 2
def Y(py): return H / 2 - py

# ================================================================ materials
def principled(name, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for k, v in kw.items(): b.inputs[k.replace('_', ' ')].default_value = v
    return m, m.node_tree, b
def rgba(c, k=1.0): return (float(c[0]) * k, float(c[1]) * k, float(c[2]) * k, 1.0)
def hexl(h): return lin([int(h[i:i+2], 16) / 255 for i in (0, 2, 4)])

def brushed(nt, b, base, rough, radial=False, dc=.16, dr=.10, fine=3.2, long=.012, bump=.0, aniso=.82):
    """anisotropic brushing: streak noise drives tone and roughness; tangent along x, or around the axis for turned parts"""
    N, L = nt.nodes, nt.links
    b.inputs['Anisotropic'].default_value = aniso
    tc = N.new('ShaderNodeTexCoord'); no = N.new('ShaderNodeTexNoise'); no.inputs['Detail'].default_value = 5; no.inputs['Roughness'].default_value = .62
    no.inputs['Scale'].default_value = 1.0
    if radial:
        sp = N.new('ShaderNodeSeparateXYZ'); L.new(tc.outputs['Object'], sp.inputs[0])
        cb = N.new('ShaderNodeCombineXYZ'); cb.inputs[2].default_value = 0
        tg = N.new('ShaderNodeVectorMath'); tg.operation = 'NORMALIZE'; L.new(cb.outputs[0], tg.inputs[0])
        tr_ = N.new('ShaderNodeVectorTransform'); tr_.vector_type = 'VECTOR'; tr_.convert_from = 'OBJECT'; tr_.convert_to = 'WORLD'; L.new(tg.outputs[0], tr_.inputs[0]); L.new(tr_.outputs[0], b.inputs['Tangent'])      # Cycles stretches the highlight along the tangent: across the grooves
        ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(cb.outputs[0], ln.inputs[0])
        L.new(sp.outputs['X'], cb.inputs[0]); L.new(sp.outputs['Y'], cb.inputs[1])
        at = N.new('ShaderNodeMath'); at.operation = 'ARCTAN2'; L.new(sp.outputs['Y'], at.inputs[0]); L.new(sp.outputs['X'], at.inputs[1])
        c2 = N.new('ShaderNodeCombineXYZ'); m1 = N.new('ShaderNodeMath'); m1.operation = 'MULTIPLY'; m1.inputs[1].default_value = fine
        m2 = N.new('ShaderNodeMath'); m2.operation = 'MULTIPLY'; m2.inputs[1].default_value = .35
        L.new(ln.outputs['Value'], m1.inputs[0]); L.new(at.outputs[0], m2.inputs[0]); L.new(m1.outputs[0], c2.inputs[0]); L.new(m2.outputs[0], c2.inputs[1]); L.new(c2.outputs[0], no.inputs['Vector'])
    else:
        tg = N.new('ShaderNodeCombineXYZ'); tg.inputs[1].default_value = 1; L.new(tg.outputs[0], b.inputs['Tangent'])
        mp = N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (long, fine, fine); L.new(tc.outputs['Object'], mp.inputs[0]); L.new(mp.outputs[0], no.inputs['Vector'])
    mr = N.new('ShaderNodeMapRange'); mr.inputs['From Min'].default_value = .25; mr.inputs['From Max'].default_value = .75
    mr.inputs['To Min'].default_value = 1 - dc; mr.inputs['To Max'].default_value = 1 + dc; L.new(no.outputs['Fac'], mr.inputs['Value'])
    vm = N.new('ShaderNodeVectorMath'); vm.operation = 'SCALE'; vm.inputs[0].default_value = tuple(base[:3]); L.new(mr.outputs[0], vm.inputs['Scale']); L.new(vm.outputs[0], b.inputs['Base Color'])
    m3 = N.new('ShaderNodeMapRange'); m3.inputs['From Min'].default_value = .25; m3.inputs['From Max'].default_value = .75
    m3.inputs['To Min'].default_value = rough - dr; m3.inputs['To Max'].default_value = rough + dr; L.new(no.outputs['Fac'], m3.inputs['Value']); L.new(m3.outputs[0], b.inputs['Roughness'])
    if bump:
        bu = N.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = bump; bu.inputs['Distance'].default_value = .05
        L.new(no.outputs['Fac'], bu.inputs['Height']); L.new(bu.outputs[0], b.inputs['Normal'])

CHAMP = hexl('D2BC94')                       # champagne anodising
m_plate, nt, b = principled('plate', Metallic=.74, Roughness=.34); brushed(nt, b, CHAMP * .90, .34, dc=.30, dr=.12, bump=.06, aniso=.95)
m_cut, nt, b = principled('diamond cut', Base_Color=rgba(hexl('F4EBDD')), Metallic=1.0, Roughness=.16)      # bare metal where the cutter went
m_black, nt, b = principled('black anodised', Metallic=.55, Roughness=.42); brushed(nt, b, np.array([.022, .021, .021]), .42, dc=.30, dr=.10)
m_chrome, nt, b = principled('polished frame', Base_Color=rgba(hexl('EFE9E0')), Metallic=1.0, Roughness=.07)
m_glass, nt, b = principled('black glass', Base_Color=(.004, .004, .005, 1), Roughness=.035, Coat_Weight=.0)
b.inputs['Specular IOR Level'].default_value = .10
m_knob, nt, b = principled('knob black', Base_Color=(.014, .014, .015, 1), Metallic=.35, Roughness=.30)
m_ring, nt, b = principled('turned ring', Metallic=1.0, Roughness=.14); brushed(nt, b, hexl('F2ECE2'), .14, radial=True, dc=.05, dr=.04, fine=5)
m_cap, nt, b = principled('spun cap', Metallic=1.0, Roughness=.30); brushed(nt, b, hexl('E6E0D6') * .95, .30, radial=True, dc=.16, dr=.10, fine=4.2, aniso=.93)
m_key, nt, b = principled('metal key', Metallic=.85, Roughness=.34); brushed(nt, b, hexl('DCD2C2') * .9, .34, dc=.12, dr=.08, fine=3.6, long=.02)
m_slot, nt, b = principled('slot', Base_Color=(.006, .006, .007, 1), Roughness=.35)
m_white, nt, b = principled('white paint', Base_Color=rgba(hexl('F2EEE6')), Roughness=.5)
m_steel, nt, b = principled('screw', Metallic=1.0, Roughness=.22); brushed(nt, b, hexl('C9C6C2') * .8, .22, radial=True, dc=.10, dr=.06, fine=6)
m_socket, nt, b = principled('socket', Base_Color=(.03, .03, .03, 1), Metallic=1.0, Roughness=.45)
m_case, nt, b = principled('badge case', Base_Color=(.010, .0092, .0086, 1), Roughness=.40, Coat_Weight=.15, Coat_Roughness=.12)
m_border, nt, b = principled('badge border', Base_Color=(.008, .0075, .007, 1), Roughness=.42)
m_pcb, nt, b = principled('pcb', Base_Color=(.0015, .005, .003, 1), Roughness=.34, Coat_Weight=.5, Coat_Roughness=.14)
m_solder, nt, b = principled('solder', Base_Color=(.035, .030, .026, 1), Roughness=.32, Metallic=.75)
m_edge, nt, b = principled('plexi edge', Base_Color=(.75, .76, .78, 1), Roughness=.18, Emission_Color=rgba(tone(.8)), Emission_Strength=.10 * LK)

def emitter(name, col, strength, base=None, rough=.22, falloff=None, coat=.6, edge=.22):
    """lit translucent cap: glows from inside, brighter in the middle (falloff = half sizes of the cap)"""
    strength *= LK; m, nt, b = principled(name, Base_Color=SMOKE, Roughness=rough, Coat_Weight=coat, Coat_Roughness=.06)
    N, L = nt.nodes, nt.links; b.inputs['Emission Color'].default_value = rgba(col)
    if falloff:
        tc = N.new('ShaderNodeTexCoord'); ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (1 / falloff[0], 1 / falloff[1], 0)
        ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(tc.outputs['Object'], ml.inputs[0]); L.new(ml.outputs[0], ln.inputs[0])
        mr = N.new('ShaderNodeMapRange'); mr.interpolation_type = 'SMOOTHSTEP'; mr.inputs['From Min'].default_value = .15; mr.inputs['From Max'].default_value = 1.25
        mr.inputs['To Min'].default_value = strength; mr.inputs['To Max'].default_value = strength * edge
        L.new(ln.outputs['Value'], mr.inputs['Value']); L.new(mr.outputs[0], b.inputs['Emission Strength'])
    else: b.inputs['Emission Strength'].default_value = strength
    return m
SMOKE = (.011, .011, .012, 1)                # every lamp cap is neutral smoked plastic until it is lit
AMBER = tone(.74); SENDC = tone(.66); RED = tone(.7)      # one light colour for everything (yellow here)
m_ivory, nt, b = principled('unlit cap', Base_Color=SMOKE, Roughness=.22, Coat_Weight=.6, Coat_Roughness=.06)
b.inputs['Subsurface Weight'].default_value = .0
m_pointer = emitter('pointer', RED, 4.5, coat=0)
m_lamp = emitter('lamp', AMBER, 4.5, falloff=(5, 5))

# walnut: long grain along x, darker pores, oiled sheen
m_wood, nt, b = principled('walnut', Roughness=.36, Coat_Weight=.25, Coat_Roughness=.15)
N, L = nt.nodes, nt.links; tc = N.new('ShaderNodeTexCoord'); mp = N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (.0035, .045, .045)
n1 = N.new('ShaderNodeTexNoise'); n1.inputs['Scale'].default_value = 1; n1.inputs['Detail'].default_value = 6; n1.inputs['Distortion'].default_value = 1.4
wv = N.new('ShaderNodeTexWave'); wv.bands_direction = 'Y'; wv.inputs['Scale'].default_value = 2.2; wv.inputs['Distortion'].default_value = 9; wv.inputs['Detail'].default_value = 3; wv.inputs['Detail Scale'].default_value = 1.2
mp2 = N.new('ShaderNodeMapping'); mp2.inputs['Scale'].default_value = (.006, 1.8, 1.8); n2 = N.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value = 1; n2.inputs['Detail'].default_value = 4
for q, t in ((mp, n1), (mp, wv), (mp2, n2)): L.new(q.outputs[0], t.inputs['Vector'])
L.new(tc.outputs['Object'], mp.inputs[0]); L.new(tc.outputs['Object'], mp2.inputs[0])
mx = N.new('ShaderNodeMath'); mx.operation = 'MULTIPLY_ADD'; mx.inputs[1].default_value = .55; L.new(wv.outputs['Fac'], mx.inputs[0]); L.new(n1.outputs['Fac'], mx.inputs[2])
cr = N.new('ShaderNodeValToRGB'); e = cr.color_ramp; e.elements[0].position = .30; e.elements[0].color = rgba(hexl('2A160C')); e.elements[1].position = 1.0; e.elements[1].color = rgba(hexl('7E4A26'))
e.elements.new(.62).color = rgba(hexl('55301A')); L.new(mx.outputs[0], cr.inputs[0])
pr = N.new('ShaderNodeMapRange'); pr.inputs['From Min'].default_value = .40; pr.inputs['From Max'].default_value = .62; pr.inputs['To Min'].default_value = .55; pr.inputs['To Max'].default_value = 1.0
L.new(n2.outputs['Fac'], pr.inputs['Value']); vm = N.new('ShaderNodeVectorMath'); vm.operation = 'SCALE'; L.new(cr.outputs[0], vm.inputs[0]); L.new(pr.outputs[0], vm.inputs['Scale']); L.new(vm.outputs[0], b.inputs['Base Color'])
bu = N.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = .35; bu.inputs['Distance'].default_value = .4; L.new(n2.outputs['Fac'], bu.inputs['Height']); L.new(bu.outputs[0], b.inputs['Normal'])

# ================================================================ meshes
def mesh(name, v, f, mats, smooth=True, midx=None, sharp=35):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, p)) for p in v], [], f); me.update()
    for m in (mats if isinstance(mats, (list, tuple)) else [mats]): me.materials.append(m)
    if midx is not None: me.polygons.foreach_set('material_index', midx)
    if smooth:
        me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
        try: me.set_sharp_from_angle(angle=math.radians(sharp))
        except Exception: pass
    o = bpy.data.objects.new(name, me); S.collection.objects.link(o); return o

def fillet(pts, n=6):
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

def slab(name, rect, r, prof, mats, cap=True, bottom=False, m=10, seg=None, smooth=True, at_origin=True):
    """rounded rectangle (x0, y0, x1, y1 in points) swept along an (inset, z) profile; seg = material index per profile step"""
    x0, y0, x1, y1 = rect; Lx, Wy = x1 - x0, y1 - y0; v = []; f = []; mi = []
    for d, z in prof:
        for (cx, cy, a0) in ((Lx/2 - r, Wy/2 - r, 0), (-Lx/2 + r, Wy/2 - r, 90), (-Lx/2 + r, -Wy/2 + r, 180), (Lx/2 - r, -Wy/2 + r, 270)):
            for i in range(m):
                a = math.radians(a0 + 90*i/(m-1)); q = max(r - d, .002); e = min(0, r - d)
                v.append((cx + math.copysign(1, cx)*e + q*math.cos(a), cy + math.copysign(1, cy)*e + q*math.sin(a), z))
    n = 4*m
    for j in range(len(prof) - 1):
        for i in range(n): f.append((j*n+i, j*n+(i+1) % n, (j+1)*n+(i+1) % n, (j+1)*n+i)); mi.append(seg[j] if seg else 0)
    if cap: f.append(tuple(range((len(prof)-1)*n, len(prof)*n))); mi.append(seg[-1] if seg else 0)
    if bottom: f.append(tuple(range(n))[::-1]); mi.append(0)
    o = mesh(name, v, f, mats, smooth, mi); o.location = (X((x0 + x1) / 2), Y((y0 + y1) / 2), 0); return o

def revolve(name, prof, mats, n=96, seg=None, cap=True, bottom=False, flute=None, smooth=True, sharp=35):
    """(r, z) profile around z. flute = (count, depth, first step, last step): scalloped grip"""
    v = []; f = []; mi = []
    for j, (r, z) in enumerate(prof):
        for i in range(n):
            a = 2*math.pi*i/n; rr = r
            if flute and flute[2] <= j <= flute[3]: rr = r - flute[1] * (.5 + .5*math.cos(flute[0]*a)) ** 1.6
            v.append((rr*math.cos(a), rr*math.sin(a), z))
    for j in range(len(prof) - 1):
        for i in range(n): f.append((j*n+i, j*n+(i+1) % n, (j+1)*n+(i+1) % n, (j+1)*n+i)); mi.append(seg[j] if seg else 0)
    if cap: f.append(tuple(range((len(prof)-1)*n, len(prof)*n))); mi.append(seg[-1] if seg else 0)
    if bottom: f.append(tuple(range(n))[::-1]); mi.append(0)
    return mesh(name, v, f, mats, smooth, mi, sharp)

def ribbon(name, prof, half, mat, lift=.12):
    """a painted or inlaid line following an (r, z) profile, pointing along +y"""
    v = []; f = []
    for r, z in prof: v += [(-half, r, z + lift), (half, r, z + lift)]
    for j in range(len(prof) - 1): f.append((2*j, 2*j+1, 2*j+3, 2*j+2))
    return mesh(name, v, f, mat, False)
def at(o, px, py, z=0.0, ang=0.0):
    o.location = (X(px), Y(py), z); o.rotation_euler = (0, 0, -math.radians(ang)); return o

# ---------------------------------------------------------------- case, faceplate with milled pockets
mesh('walnut', [(-400, -600, 0), (400, -600, 0), (400, 600, 0), (-400, 600, 0)], [(0, 1, 2, 3)], m_wood, False)
plate = slab('plate', PLATE, 7.5, [(0, .05), (0, ZP - 1.3), (1.3, ZP)], [m_plate, m_cut], seg=[1, 1, 0], smooth=False, bottom=True)
cutters = []
FLOOR = ZP - 1.7
for rc in (PRE, LOW):
    cutters.append(slab('pocket', rc, 5.0, [(.9, FLOOR - .4), (.9, ZP - .8), (0, ZP + .01), (0, ZP + 3)], m_cut, smooth=False, bottom=True))
for (sx_, sy_) in SCREWS:
    cutters.append(at(revolve('countersink', [(1.6, ZP - 4.2), (1.6, ZP - 3.2), (5.7, ZP + .01), (5.7, ZP + 2)], m_cut, n=40, bottom=True, smooth=False), sx_, sy_))
bpy.context.view_layer.objects.active = cutters[0]
for o in S.objects: o.select_set(o in cutters)
bpy.ops.object.join(); cut = bpy.context.view_layer.objects.active
bo = plate.modifiers.new('pockets', 'BOOLEAN'); bo.operation = 'DIFFERENCE'; bo.object = cut; bo.solver = 'EXACT'
try: bo.material_mode = 'TRANSFER'
except Exception: pass
bpy.context.view_layer.objects.active = plate; bpy.ops.object.modifier_apply(modifier='pockets'); bpy.data.objects.remove(cut)
def inset(rc): return (rc[0] + .7, rc[1] + .7, rc[2] - .7, rc[3] - .7)
for rc in (PRE, LOW): slab('floor', inset(rc), 4.3, [(0, FLOOR - .3), (0, FLOOR)], m_black, smooth=False)

# ---------------------------------------------------------------- screws: countersunk, hex socket
def screw(px, py, turn):
    n = 48; v = []; f = []; z = ZP - .35; a_hex = 2.1
    def ring(rf, zz):
        for i in range(n):
            a = 2*math.pi*i/n; v.append((rf(a)*math.cos(a), rf(a)*math.sin(a), zz))
    hexr = lambda a: a_hex / math.cos((a % (math.pi/3)) - math.pi/6)
    ring(lambda a: 5.0, z - .4); ring(lambda a: 4.6, z); ring(lambda a: hexr(a) + .25, z); ring(hexr, z - .25); ring(hexr, z - 2.2)
    for j in range(4):
        for i in range(n): f.append((j*n+i, j*n+(i+1) % n, (j+1)*n+(i+1) % n, (j+1)*n+i))
    f.append(tuple(range(4*n, 5*n))); mi = [0]*(2*n) + [0]*n + [1]*n + [1]
    o = mesh('screw', v, f, [m_steel, m_socket], True, mi, sharp=25); at(o, px, py, 0, turn)
for k, (sx_, sy_) in enumerate(SCREWS): screw(sx_, sy_, [17, 41, 8, 52][k])

# ---------------------------------------------------------------- display: polished frame, flush black glass
def frame(name, rc, w, r, z0, zt, zg, mat=m_chrome):
    prof = fillet([(0, z0, 0), (.0, zt - .9, .25), (.9, zt, .35), (w - 1.6, zt, .35), (w - .15, zg + .25, .2), (w, zg - .3, 0)], 5)
    return slab(name, rc, r, prof, mat, cap=False)
frame('display frame', DISP, DFR, 9.0, ZP, ZP + 2.6, ZP + 1.1)
slab('display glass', (GL[0] - .3, GL[1] - .3, GL[2] + .3, GL[3] + .3), 2.6, [(0, ZP + .5), (0, ZP + 1.1)], m_glass, smooth=False)
wr = (PRE_WIN[0] - 2.4, PRE_WIN[1] - 2.4, PRE_WIN[2] + 2.4, PRE_WIN[3] + 2.4)
frame('preset frame', wr, 2.4, 4.0, FLOOR, ZP + .9, ZP + .1)
slab('preset glass', (PRE_WIN[0] - .2, PRE_WIN[1] - .2, PRE_WIN[2] + .2, PRE_WIN[3] + .2), 1.8, [(0, FLOOR), (0, ZP + .1)], m_glass, smooth=False)

# ---------------------------------------------------------------- keys
def key(name, rc, mat, top=ZP + 2.0, r=3.2, bezel=True, dome=.0):
    x0, y0, x1, y1 = rc; g = 1.3      # gap to the neighbours, taken by a slim black collar
    k = (x0 + g, y0 + g, x1 - g, y1 - g)
    if bezel: slab(name + ' collar', (x0 + .2, y0 + .2, x1 - .2, y1 - .2), r + 1.0, fillet([(0, FLOOR, 0), (0, FLOOR + 1.3, .3), (1.0, FLOOR + 1.3, 0)], 3), m_knob, cap=True)
    prof = fillet([(0, FLOOR, 0), (0, top - .9, .7), (1.5, top, 1.2), (3.2, top + dome, 0)], 6)
    return slab(name, k, r, prof, mat)
for n_, x0, y0, x1, y1 in PRE_KEYS: key(n_, (x0, y0, x1, y1), m_key)
for n_, x0, y0, x1, y1 in SMALL: key(n_, (x0, y0, x1, y1), m_key)
for n_, x0, y0, x1, y1 in MODS:
    w2, h2 = (x1 - x0) / 2, (y1 - y0) / 2
    key(n_, (x0, y0, x1, y1), emitter('lit ' + n_, AMBER, 2.7, base=None, falloff=(w2, h2)) if n_ in MOD_ON else m_ivory)
for n_, x0, y0, x1, y1 in MODES:
    w2, h2 = (x1 - x0) / 2, (y1 - y0) / 2
    key(n_, (x0, y0, x1, y1), emitter('lit ' + n_, AMBER, 2.7, base=None, falloff=(w2, h2)) if n_ == 'PATTERN' else m_ivory, bezel=True)
# SEND: a big lit cap in a polished bezel
frame('send bezel', (SEND[0] - 1, SEND[1] - 1, SEND[2] + 1, SEND[3] + 1), 4.2, 8.5, FLOOR, ZP + 1.6, ZP + .4)
slab('send', (SEND[0] + 3.6, SEND[1] + 3.6, SEND[2] - 3.6, SEND[3] - 3.6), 5.2, fillet([(0, FLOOR, 0), (0, ZP + 1.8, 1.2), (2.6, ZP + 3.4, 2.4), (10, ZP + 4.1, 3), (22, ZP + 4.3, 0)], 7),
     emitter('send lit', SENDC, 3.0, falloff=((SEND[2] - SEND[0]) / 2 * .9, (SEND[3] - SEND[1]) / 2 * .9), edge=.20))
# status lamp: jewel in a chrome bezel
lx, ly, lr = LAMP
at(revolve('lamp bezel', fillet([(lr + 2.6, FLOOR, 0), (lr + 2.6, ZP + .4, .5), (lr + 1.2, ZP + 1.4, .4), (lr + .2, ZP + .9, 0)], 4), m_chrome, n=48, cap=False), lx, ly)
at(revolve('lamp', [(lr + .2, FLOOR)] + [(lr * math.cos(t), ZP + .3 + 2.6 * math.sin(t)) for t in np.linspace(0, math.pi/2 - .08, 9)], m_lamp, n=48), lx, ly)

# ---------------------------------------------------------------- knobs
def knob(px, py, R, ang, big=False):
    hs = 5.2; hg = 21.0 if not big else 23.0; z = ZP
    rg = .735 * R; rc = rg - 3.4
    skirt = fillet([(R, z, 0), (R, z + 1.1, .5), (R - 1.2, z + 1.5, .3), (rg + 3.6, z + hs, .6), (rg + 2.4, z + hs + .9, 0)], 4)
    o1 = at(revolve('skirt', skirt, m_knob, cap=False), px, py, 0, ang)
    grip = fillet([(rg + 2.6, z + hs + .2, 0), (rg + 2.6, z + hs + 1.4, .5), (rg - .1, z + hg - .6, .5), (rg - .9, z + hg, 0)], 3)
    o2 = at(revolve('grip', grip, m_knob, n=240, cap=False, flute=(36 if big else 30, 1.3, 2, len(grip) - 3), sharp=50), px, py, 0, ang)
    ring_ = fillet([(rg - .7, z + hg - .2, 0), (rg - .7, z + hg + .5, .3), (rc + .5, z + hg + 3.2, .5), (rc, z + hg + 3.2, 0)], 4)
    o3 = at(revolve('ring', ring_, m_ring, cap=False), px, py, 0, ang)
    cap_ = [(rc + .1, z + hg + 2.2), (rc - .35, z + hg + 2.8), (rc - .6, z + hg + 2.85), (0.01, z + hg + 3.25)]      # very shallow cone
    o4 = at(revolve('cap', cap_, m_cap, cap=False, sharp=20), px, py, 0, ang)
    # pointer: glowing inlay across cap and ring, white index down the skirt
    pp = [(rc * .30, z + hg + 3.15)] + [(rc - .6, z + hg + 2.85), (rc + .5, z + hg + 3.2), (rg - .7, z + hg + .5)]
    at(ribbon('slot', pp, 2.3 if not big else 2.7, m_slot, lift=.10), px, py, 0, ang)      # black inlay, so the line reads in any light colour
    at(ribbon('pointer', [(rc * .30 + .9, pp[0][1])] + pp[1:-1] + [(rg - 1.4, z + hg + 1.2)], .95 if not big else 1.15, m_pointer, lift=.22), px, py, 0, ang)
    at(ribbon('index', [(rg + 4.0, z + hs - .2), (R - 1.4, z + 1.5)], .9, m_white), px, py, 0, ang)
for n_, kx, ky, R, ang in KNOBS: knob(kx, ky, R, ang, big=(n_ == 'SHAPE'))
# output selector: pointer ("chicken head") knob
ox_, oy_, orr = OUT; z = ZP
at(revolve('sel base', fillet([(orr, z, 0), (orr, z + 2.0, .5), (orr - 2.2, z + 3.4, .5), (orr - 3, z + 3.4, 0)], 4), m_knob), ox_, oy_)
at(revolve('sel collar', fillet([(orr + 2.6, z, 0), (orr + 2.6, z + .7, .2), (orr - .2, z + 1.2, 0)], 3), m_ring, cap=False), ox_, oy_)
bar = slab('sel bar', (-5.4, -21, 5.4, 13), 5.2, fillet([(0, z + 2, 0), (0, z + 11, 1.2), (2.2, z + 14.5, 1.0), (3.4, z + 14.5, 0)], 5), m_knob)
bar.data.transform(Matrix.Translation((0, 4, 0))); at(bar, ox_, oy_, 0, OUT_ANG[OUT_SEL])
ptr = mesh('sel line', [(-.8, 5, z + 14.7), (.8, 5, z + 14.7), (.8, 22.3, z + 14.7), (-.8, 22.3, z + 14.7)], [(0, 1, 2, 3)], m_white, False); at(ptr, ox_, oy_, 0, OUT_ANG[OUT_SEL])

# ---------------------------------------------------------------- the badge
BZ = ZP; Z1, Z2 = BZ + 4.6, BZ + 5.5; PZ = BZ + 3.3; BD = BZ + 4.4
brect = (B_X0, B_Y0, B_X0 + B_W, B_Y0 + B_H); R_B = 7.0
case = fillet([(0, BZ, 0), (0, BZ + 2.2, .15), (.35, BZ + 2.4, .1), (.35, BZ + 2.8, .1), (0, BZ + 3.0, .15), (0, Z1, 1.4), (2.3, Z1, .3),
               (2.6, Z1 - .4, .1), (3.0, Z1 - .4, .1), (3.3, Z2, .4), (B_FR - .25, Z2, .4), (B_FR, BD - .2, 0)], 5)
slab('badge case', brect, R_B, case, m_case, cap=False)
slab('badge border', brect, R_B, [(B_FR - .2, BD), (B_OPEN, BD), (B_OPEN + .25, PZ - .1)], m_border, cap=False, smooth=False)
slab('badge pcb', brect, R_B, [(B_OPEN, PZ - .2), (B_OPEN + .1, PZ)], m_pcb, smooth=False)
slab('plexi edge', brect, R_B, [(B_FR + .12, BD + .15), (B_FR + .12, Z2 - .35), (B_FR + .62, Z2 + .02), (B_FR + .80, Z2 + .02), (B_FR + .82, BD)], m_edge, cap=False, smooth=False)
# one LED material: object colour carries the lamp colour, its alpha the drive level
m_led, nt, b = principled('led', Roughness=.30, Coat_Weight=.8, Coat_Roughness=.10)
N, L = nt.nodes, nt.links; oi = N.new('ShaderNodeObjectInfo'); tc = N.new('ShaderNodeTexCoord')
ml = N.new('ShaderNodeVectorMath'); ml.operation = 'MULTIPLY'; ml.inputs[1].default_value = (1 / (.36 * PITCH), 1 / (.25 * PITCH), 0)
ln = N.new('ShaderNodeVectorMath'); ln.operation = 'LENGTH'; L.new(tc.outputs['Object'], ml.inputs[0]); L.new(ml.outputs[0], ln.inputs[0])
R1 = N.new('ShaderNodeValToRGB'); e = R1.color_ramp; e.interpolation = 'EASE'
for p_, k in ((.26, 1.5), (.46, .85), (.72, .50)): e.elements.new(p_).color = (k, k, k, 1)
e.elements[0].color = (2.1, 2.1, 2.1, 1); e.elements[-1].color = (.40, .40, .40, 1)
st = N.new('ShaderNodeMath'); st.operation = 'MULTIPLY'; s2 = N.new('ShaderNodeMath'); s2.operation = 'MULTIPLY'; s2.inputs[1].default_value = 2.1 * LK
L.new(ln.outputs['Value'], R1.inputs[0]); L.new(oi.outputs['Alpha'], s2.inputs[0]); L.new(R1.outputs[0], st.inputs[0]); L.new(s2.outputs[0], st.inputs[1])
UNLIT = lin([0xF0/255, 0xA0/255, 0x70/255]) * .030
mixc = N.new('ShaderNodeMix'); mixc.data_type = 'RGBA'; ca = [q for q in mixc.inputs if q.type == 'RGBA']; ca[0].default_value = rgba(UNLIT)
sc = N.new('ShaderNodeVectorMath'); sc.operation = 'SCALE'; sc.inputs['Scale'].default_value = .45; L.new(oi.outputs['Color'], sc.inputs[0]); L.new(sc.outputs[0], ca[1])
gt = N.new('ShaderNodeMath'); gt.operation = 'GREATER_THAN'; gt.inputs[1].default_value = .001; L.new(oi.outputs['Alpha'], gt.inputs[0]); L.new(gt.outputs[0], mixc.inputs[0])
L.new(next(q for q in mixc.outputs if q.type == 'RGBA'), b.inputs['Base Color']); L.new(oi.outputs['Color'], b.inputs['Emission Color']); L.new(st.outputs[0], b.inputs['Emission Strength'])
CH = .90 * PITCH
def box(name, Lx, Wy, r, prof, mat):
    o = slab(name, (-Lx/2, -Wy/2, Lx/2, Wy/2), r, prof, mat, m=5); return o
P_body = box('led body', .66 * CH, .46 * CH, .055 * CH, [(d * CH, z * CH) for d, z in fillet([(0, 0, 0), (0, .17, .03), (.035, .205, .03), (.06, .205, 0)], 3)], m_led)
endp = [(0, 0), (.0, .05)] + [(.10*(1 - math.cos(math.pi/2*k/4)), .05 + .105*math.sin(math.pi/2*k/4)) for k in range(1, 5)] + [(.13, .157)]
P_end = box('led end', .30 * CH, .45 * CH, .11 * CH, [(d * CH, z * CH) for d, z in endp], m_solder)
P_pad = box('led pad', 1.10 * CH, .50 * CH, .12 * CH, [(0, 0), (0, .012 * CH), (.01 * CH, .016 * CH)], m_solder)
lv = leds(); hc = heat(lv); A = math.radians(60)      # chips lean 30 degrees to the right
def put(proto, x, y, zz, ang, dx=0, col=None):
    o = bpy.data.objects.new(proto.name, proto.data); S.collection.objects.link(o); c_, s_ = math.cos(ang), math.sin(ang)
    o.location = (X(x) + dx*c_, Y(y) + dx*s_, zz); o.rotation_euler = (0, 0, ang)
    if col is not None: o.color = col
    return o
for j in range(11):
    for i in range(44):
        x, y = led_xy(i, j); v = float(lv[j, i]); a = A + rng.normal(0, .012)
        if v > LEVEL:
            t = (v - LEVEL) / (1 - LEVEL); c = hc[j, i] / max(hc[j, i].max(), 1e-6); w_ = max(0, (t - .45) / .55) ** .8 * .22
            col = (*(c * (1 - w_) + w_), .16 + .84 * t)
        else: col = (0, 0, 0, 0)
        put(P_pad, x, y, PZ, a); put(P_body, x, y, PZ + .01 * CH, a, col=col)
        for d in (-.385, .385): put(P_end, x, y, PZ + .01 * CH, a + (math.pi if d < 0 else 0), dx=abs(d) * CH)
for o in (P_body, P_end, P_pad): o.hide_render = True

# ================================================================ light: one sun from the top left, a soft ceiling, a graded room
sun = bpy.data.lights.new('sun', 'SUN'); sun.energy = P['sun']; sun.angle = math.radians(7); sun.color = (1, .97, .92)
so = bpy.data.objects.new('sun', sun); S.collection.objects.link(so)
so.rotation_euler = Vector((-.42, .46, .78)).to_track_quat('Z', 'Y').to_euler()
# ceiling card: what the brushed metal reflects. Brighter to the left, with two soft bands; invisible to the camera
m_card = bpy.data.materials.new('card'); m_card.use_nodes = True; nt = m_card.node_tree; nt.nodes.clear(); N, L = nt.nodes, nt.links
em = N.new('ShaderNodeEmission'); mo = N.new('ShaderNodeOutputMaterial'); L.new(em.outputs[0], mo.inputs[0]); em.inputs[0].default_value = (1, .985, .96, 1)
tc = N.new('ShaderNodeTexCoord'); sp = N.new('ShaderNodeSeparateXYZ'); L.new(tc.outputs['Object'], sp.inputs[0])
def node_expr(expr_nodes): return expr_nodes
gx = N.new('ShaderNodeMapRange'); gx.interpolation_type = 'SMOOTHSTEP'
for k, val in (('From Min', -260), ('From Max', 260), ('To Min', 1.05), ('To Max', .36)): gx.inputs[k].default_value = val
L.new(sp.outputs['X'], gx.inputs['Value'])
def bandnode(x0, w_, amp):
    s_ = N.new('ShaderNodeMath'); s_.operation = 'SUBTRACT'; s_.inputs[1].default_value = x0; L.new(sp.outputs['X'], s_.inputs[0])
    d_ = N.new('ShaderNodeMath'); d_.operation = 'DIVIDE'; d_.inputs[1].default_value = w_; L.new(s_.outputs[0], d_.inputs[0])
    p_ = N.new('ShaderNodeMath'); p_.operation = 'POWER'; p_.inputs[1].default_value = 2; L.new(d_.outputs[0], p_.inputs[0])
    n_ = N.new('ShaderNodeMath'); n_.operation = 'MULTIPLY'; n_.inputs[1].default_value = -1; L.new(p_.outputs[0], n_.inputs[0])
    e_ = N.new('ShaderNodeMath'); e_.operation = 'EXPONENT'; L.new(n_.outputs[0], e_.inputs[0])
    a_ = N.new('ShaderNodeMath'); a_.operation = 'MULTIPLY'; a_.inputs[1].default_value = amp; L.new(e_.outputs[0], a_.inputs[0]); return a_
acc = gx.outputs[0]
for x0, w_, amp in ((-88, 34, 1.5), (80, 50, .50), (-168, 11, .55), (152, 9, .30)):
    ad = N.new('ShaderNodeMath'); ad.operation = 'ADD'; L.new(acc, ad.inputs[0]); L.new(bandnode(x0, w_, amp).outputs[0], ad.inputs[1]); acc = ad.outputs[0]
gy = N.new('ShaderNodeMapRange'); gy.interpolation_type = 'SMOOTHSTEP'
for k, val in (('From Min', -700), ('From Max', 700), ('To Min', .50), ('To Max', 1.30)): gy.inputs[k].default_value = val
L.new(sp.outputs['Y'], gy.inputs['Value'])
fin = N.new('ShaderNodeMath'); fin.operation = 'MULTIPLY'; L.new(acc, fin.inputs[0]); L.new(gy.outputs[0], fin.inputs[1])
f2 = N.new('ShaderNodeMath'); f2.operation = 'MULTIPLY'; f2.inputs[1].default_value = P['card']; L.new(fin.outputs[0], f2.inputs[0]); L.new(f2.outputs[0], em.inputs[1])
card = mesh('card', [(-1500, -2200, 320), (1500, -2200, 320), (1500, 2200, 320), (-1500, 2200, 320)], [(0, 3, 2, 1)], m_card, False)
card.visible_camera = False; card.visible_shadow = False
# the spun caps and screw heads get their own sky: one long strip from top left to bottom right, so the highlight is a bow tie
spun = [o for o in S.objects if o.name.split('.')[0] in ('cap', 'screw')]
c1 = bpy.data.collections.new('not for the card'); c2 = bpy.data.collections.new('for the strip')
for o in spun: c1.objects.link(o); c2.objects.link(o)
for q in c1.collection_objects: q.light_linking.link_state = 'EXCLUDE'
card.light_linking.receiver_collection = c1
m_strip = bpy.data.materials.new('strip'); m_strip.use_nodes = True; nt = m_strip.node_tree; nt.nodes.clear(); N, L = nt.nodes, nt.links
em = N.new('ShaderNodeEmission'); mo = N.new('ShaderNodeOutputMaterial'); L.new(em.outputs[0], mo.inputs[0]); em.inputs[0].default_value = (1, .98, .95, 1); em.inputs[1].default_value = P['strip']
d1 = np.array([-1, 1.0]) / math.sqrt(2); d2 = np.array([1, 1.0]) / math.sqrt(2)
strip = mesh('strip', [tuple(d1 * a_ * 9000 + d2 * b_ * 620) + (3000,) for a_, b_ in ((-1, -1), (-1, 1), (1, 1), (1, -1))], [(0, 1, 2, 3)], m_strip, False)
strip.visible_camera = False; strip.visible_shadow = False; strip.light_linking.receiver_collection = c2
m_fill = bpy.data.materials.new('fill'); m_fill.use_nodes = True; nt = m_fill.node_tree; nt.nodes.clear(); N, L = nt.nodes, nt.links
em = N.new('ShaderNodeEmission'); mo = N.new('ShaderNodeOutputMaterial'); L.new(em.outputs[0], mo.inputs[0]); em.inputs[0].default_value = (1, .97, .93, 1); em.inputs[1].default_value = .22 * P['strip']
fill = mesh('fill', [(-9000, -9000, 3100), (9000, -9000, 3100), (9000, 9000, 3100), (-9000, 9000, 3100)], [(0, 3, 2, 1)], m_fill, False)
fill.visible_camera = False; fill.visible_shadow = False; fill.light_linking.receiver_collection = c2      # so the dark quarters of the caps are grey, not black
# room: dim, brighter towards the top left, so every bevel facing the light shines and the others go dark
w = bpy.data.worlds.new('w'); S.world = w; w.use_nodes = True; nt = w.node_tree; N, L = nt.nodes, nt.links
bg = next(n for n in N if n.type == 'BACKGROUND'); ge = N.new('ShaderNodeNewGeometry'); dt = N.new('ShaderNodeVectorMath'); dt.operation = 'DOT_PRODUCT'
dt.inputs[1].default_value = tuple(Vector((-1, 1, .25)).normalized()); L.new(ge.outputs['Incoming'], dt.inputs[0])
mr = N.new('ShaderNodeMapRange'); mr.interpolation_type = 'SMOOTHSTEP'
for k, val in (('From Min', -.9), ('From Max', -.1), ('To Min', 2.6 * P['amb']), ('To Max', .10 * P['amb'])): mr.inputs[k].default_value = val
L.new(dt.outputs['Value'], mr.inputs['Value']); L.new(mr.outputs[0], bg.inputs[1]); bg.inputs[0].default_value = (1, .97, .93, 1)

cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); S.collection.objects.link(co); S.camera = co
cam.type = 'ORTHO'; cam.ortho_scale = H; co.location = (0, 0, 400); cam.clip_start = 1; cam.clip_end = 1000

# ================================================================ render
S.render.engine = 'CYCLES'; c = S.cycles; c.device = 'CPU'; c.samples = P['spp']; c.seed = P['seed']; c.use_adaptive_sampling = True
c.adaptive_threshold = .015; c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.max_bounces = 5; c.sample_clamp_indirect = 6
S.render.threads_mode = 'FIXED'; S.render.threads = P['threads']
S.render.resolution_x = round(W * P['s']); S.render.resolution_y = round(H * P['s']); S.render.resolution_percentage = 100
S.view_settings.view_transform = 'Raw' if 'Raw' in [i.identifier for i in S.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Standard'
fd, exr = tempfile.mkstemp(suffix='.exr', dir=HERE); os.close(fd)
S.render.image_settings.file_format = 'OPEN_EXR'; S.render.image_settings.color_depth = '32'; S.render.filepath = exr
bpy.ops.render.render(write_still=True)
im = bpy.data.images.load(exr); im.colorspace_settings.name = 'Non-Color'; rx, ry = S.render.resolution_x, S.render.resolution_y
a = np.empty(rx * ry * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(ry, rx, 4)[::-1, :, :3]; os.remove(exr)
out = os.path.join(HERE, 'panel_%s_s%g.npy' % ('lit' if LK else 'off', P['s'])); np.save(out, a.astype(np.float16)); print('wrote', out)
