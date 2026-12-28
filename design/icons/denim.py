#!/usr/bin/env python3
"""LED Lab app icon - self contained path tracer (numpy + numba + pillow).
   python3 render.py                       -> final.png, final-<colour>.png for every LED colour, sheet.png
   python3 render.py 400 24 a.png yellow   -> quick preview (size, samples, file, LED colour)
The LED colour is one parameter: COLOURS[name]. Lit, dim, halo, core and unlit resin tones derive from it.
Units: 1 = LED pitch. Badge corner at the origin, badge spans +x / -y, z is up."""
import sys, os, time, math
import numpy as np
from numba import njit, prange
from PIL import Image, ImageDraw
HERE=os.path.dirname(os.path.abspath(__file__))
SEED=44011
COLOURS=dict(yellow=(1,.66,.016),red=(1,.040,.012),green=(.055,1,.13),blue=(.035,.20,1),purple=(.46,.050,1),white=(1,.90,.76))
J=dict(cache=False,fastmath=True)
# ---------- geometry ----------
NX,NY=44,11
RC=1.65                 # case corner radius (plan)
H=1.60                  # case thickness
BZ=0.60                 # slim rim, outside of the window
RI=1.10                 # window corner radius
BRD=0.42                # black border between window edge and LED field
MARG=BRD+0.60           # window edge -> first LED centre
W,HB=2*(BZ+MARG)+NX-1,2*(BZ+MARG)+NY-1
X0=BZ+MARG; Y0=-(BZ+MARG)
ZG=H-.05                # top of the plexiglass
TG=.16                  # its thickness
BV=.13                  # width of its polished bevel
ZP=H-.46                # circuit board
CA,SA=math.cos(math.radians(53.)),math.sin(math.radians(53.))   # chip tilt
CL,CW,CH=.355,.222,.190 # chip body: half length, half width, height
# ---------- camera ----------
TGT=np.array([3.10,-2.85,ZP])
AZ,EL=math.radians(212.),math.radians(54.)
DIST=20.; FOVW=8.2
ROLL=math.radians(-6.)
# ---------- lights ----------
def rect(c,look,hw,hh,rgb,rot=0.):
    c=np.array(c,float); n=np.array(look,float)-c; n/=np.linalg.norm(n)
    u=np.cross(n,[0,0,1.]); u/=np.linalg.norm(u); v=np.cross(u,n); a=math.radians(rot); u,v=u*math.cos(a)+v*math.sin(a),v*math.cos(a)-u*math.sin(a)
    return np.concatenate([c,u*hw,v*hh,n,np.array(rgb,float),[4*hw*hh]])
LIGHTS=np.array([
    rect([6.5,9.5,12.],[1,-1,1],2.0,2.0,[66,61,53.]),         # key, low from the right
    rect([-14,-3,6],[0,-3,0],6.0,1.8,[9.5,10.2,11.2]),           # cool edge strip, left
    rect([2,16,8],[2,0,1],7.0,.9,[9,8.5,7.8]),              # hair light along the top edge
    rect([14.5,9.5,21],[2,-2,1],6.5,5.0,[2.3,2.3,2.4],28.),    # gloss card, mirrored in the glass
])
AMB=np.array([.10,.12,.155])
GAIN=9.0                # real LEDs are far brighter than the clipped display value
# ---------- materials ----------
CASE=np.array([.034,.030,.028])
BOARD=np.array([.013,.030,.012])
GOLD=np.array([1.,.80,.60])
WARP=np.array([.018,.075,.24]); WEFT=np.array([.22,.34,.50])
THREAD=np.array([.80,.30,.045])
YS=.132                 # yarn spacing
TW=math.radians(28.)    # fabric rotation
CT,ST=math.cos(TW),math.sin(TW)
SEAM=(-.62,.98)         # stitch line distance above badge, stitch pitch
# ---------- plasma ----------
def plasma():
    i,j=np.meshgrid(np.arange(NX),np.arange(NY),indexing='ij')
    # a wave rolling diagonally across the field
    s=(i*.64+j*.76)+.60*np.sin((i-j)*.75+.3)
    v=np.exp(-((s-3.5)/1.35)**2)*(.90+.12*np.sin((i-j)*.9+.5))
    v+=.62*np.exp(-((s-8.6)/1.5)**2)+.5*np.exp(-((s-13.)/1.4)**2)
    return np.clip(v,0,1)
B=plasma(); B=np.where(B<.05,0.0,B)
SPILL=.045
LEDI=B**1.9*10.         # chip power
def tones(rgb):         # one LED colour -> every tone the scene needs
    L=np.array(rgb,float)
    lit=L[None,None]**(2.3-1.3*np.clip(B*1.15,0,1))[...,None]    # deeper hue when driven softly
    dim=L**2.3
    P=LEDI[...,None]*lit; sp=np.zeros_like(P)                    # light soaking into neighbouring chips
    for a in range(-3,4):
        for b in range(-3,4):
            if a or b:
                q=np.zeros_like(P); q[max(0,a):NX+min(0,a),max(0,b):NY+min(0,b)]=P[max(0,-a):NX+min(0,-a),max(0,-b):NY+min(0,-b)]
                sp+=q*SPILL/(a*a+b*b)**1.35
    k=min(1.,.49/(dim@np.array([.2126,.7152,.0722])))**1.25      # keep unlit chips equally dark in every colour
    res=(.085+.30*dim)*k; sp=sp*k
    return lit, .60*(.6+.4*L)*2.2, res, L**1.3, sp*(.10+.90*dim+.0*res)      # lit, core, unlit resin, halo, spill
ii,jj=np.meshgrid(np.arange(NX),np.arange(NY),indexing='ij')
WL=np.where((ii<11),LEDI,LEDI*.15); CDF=np.cumsum(WL.ravel())/WL.sum(); PL=WL.ravel()/WL.sum()

# ---------- noise ----------
@njit(**J)
def h3(i,j,k):
    n=(i*374761393+j*668265263+k*2147483647+1013)&0xffffffff
    n=((n^(n>>13))*1274126177)&0xffffffff
    return ((n^(n>>16))&0xffffff)/16777215.
@njit(**J)
def noise(x,y,z):
    i=math.floor(x);j=math.floor(y);k=math.floor(z);x-=i;y-=j;z-=k;i=int(i);j=int(j);k=int(k)
    x=x*x*(3-2*x);y=y*y*(3-2*y);z=z*z*(3-2*z)
    a=h3(i,j,k)*(1-x)+h3(i+1,j,k)*x; b=h3(i,j+1,k)*(1-x)+h3(i+1,j+1,k)*x
    c=h3(i,j,k+1)*(1-x)+h3(i+1,j,k+1)*x; d=h3(i,j+1,k+1)*(1-x)+h3(i+1,j+1,k+1)*x
    return (a*(1-y)+b*y)*(1-z)+(c*(1-y)+d*y)*z-.5
# ---------- distance field ----------
@njit(**J)
def smax(a,b,k):
    h=max(k-abs(a-b),0.)/k
    return max(a,b)+h*h*k*.25
@njit(**J)
def plan(x,y,ins,r):    # rounded rectangle, negative inside
    qx=abs(x-W/2)-W/2+ins+r; qy=abs(y+HB/2)-HB/2+ins+r
    return min(max(qx,qy),0.)+math.hypot(max(qx,0.),max(qy,0.))-r
@njit(**J)
def slab(d,z,z0,z1,r):
    a=d+r; b=abs(z-(z0+z1)*.5)-(z1-z0)*.5+r
    return min(max(a,b),0.)+math.hypot(max(a,0.),max(b,0.))-r
@njit(**J)
def ledidx(x,y):
    i=int(math.floor(x-X0+.5)); j=int(math.floor(Y0-y+.5))
    return min(max(i,0),NX-1),min(max(j,0),NY-1)
@njit(**J)
def cloth(x,y):         # 3/1 twill: height, is-weft, worn amount, yarn tone
    u=(x*CT+y*ST)/YS; v=(-x*ST+y*CT)/YS
    u+=.10*noise(v*.35,u*.2,3.); v+=.10*noise(u*.35,v*.2,9.)
    cu=math.floor(u); fu=(u-cu)*2-1
    ph=(v*.9+cu)/3.; ph-=math.floor(ph); a=abs(ph*2-1)          # 1 at the dip
    tone=h3(int(cu),7,3)-.5
    dip=max(0.,min(1.,(a-.60)/.34)); dip=dip*dip*(3-2*dip)
    fib=noise(u*6+v*3.,v*1.6,1.)+.55*math.sin((v*1.15+u*.95)*2*math.pi+tone*9)*.5   # fibres + ply twist
    hw=.064*math.sqrt(max(0.,1-fu*fu*.96))*(1-dip)*(1-.25*a*a)+.013*fib
    cv=math.floor(v*.9); fv=(v*.9-cv)*2-1
    he=.030*math.sqrt(max(0.,1-fv*fv*.9))+.009*noise(u*1.2,v*5,5.)+.005*math.sin((u*1.3+v*.8)*2*math.pi)
    big=.05*noise(x*.55,y*.55,2.)
    if hw>he: return hw+big,0.,(1-a)*(1-fu*fu)+fib*.8,tone
    return he+big,1.,0.,h3(int(cv),1,9)-.5
@njit(**J)
def sdf(x,y,z):         # distance, material 0 cloth 1 shell 2 glass 3 lens 4 metal 5 rubber 6 thread
    m=0
    if z>.22: d=z-.10
    else: d=(z-cloth(x,y)[0])*.62
    # top stitching, parallel to the badge's upper edge
    if z<.5 and y>0:
        for q in range(2):
            yy=y-(1.02+q*.62)-.0*x
            if abs(yy)<.35:
                sx=x/.60+.37*q; f=(sx-math.floor(sx)-.5)*.60
                cx=max(abs(f)-.19,0.); zc=.085-.55*f*f
                r=math.sqrt(cx*cx+yy*yy+(z-zc)**2)
                tw=math.sin((f*1.+math.atan2(z-zc,yy)*.05)*58.)
                s=(r-.078-.007*tw)*.8
                if s<d: d=s;m=6
    p=plan(x,y,0.,RC)
    if p>d+.5 or p>1.5:
        return min(d,max(p-.25,.02)),m
    c=slab(p,z,.5,H-.11,.20); c2=slab(p+.21,z,1.,H,.075)    # rim in two steps
    h=max(.05-abs(c-c2),0.)/.05; c=min(c,c2)-h*h*.0125
    c=min(c,slab(p-.075,z,.03,.98,.09))                     # wider back shell
    pi=plan(x,y,BZ,RI)
    if z>ZP-.3: c=smax(c,-slab(pi,z,ZP-.05,H+2.,.02),.06)
    if p>-.3:                                               # parting line
        zz=(z-1.005)/.028
        if abs(zz)<3: c+=.035*math.exp(-zz*zz)
    if c<d: d=c;m=1
    if z>ZP-.4 and pi<.3:
        s=slab(abs(pi+.052)-.034,z,ZP-.2,ZG+.01,.024)        # ground outer edge of the plexiglass
        if s<d: d=s;m=7
        s=slab(-(pi+BRD),z,ZP-.3,ZP+.045,.012)               # black border, open over the field
        s=max(s,pi)
        if s<d: d=s;m=5
        s=max(z-ZP,pi)
        if s<d: d=s;m=2
        i,j=ledidx(x,y)
        u=x-(X0+i);v=y-(Y0-j); a=abs(u*CA+v*SA); b=abs(v*CA-u*SA); zc=z-ZP
        if zc<.5:
            e0=1. # metal end caps, half round notch
            e0=max(slab(max(a-.470,b-.200),zc,-.1,.140,.050),.30-a)
            e0=smax(e0,.060-math.hypot(a-.485,b),.04)
            f=math.sqrt((a-.468)**2+(b-.125)**2+(zc-.01)**2)-.068   # solder beads
            e0=min(e0,f)
            if e0<d: d=e0;m=4
            t=slab(max(a-CL,b-CW)+.10*max(zc,0.),zc,-.1,CH,.035)    # resin body with three pits
            uu=u*CA+v*SA
            for q in range(3):
                t=smax(t,.050-math.sqrt((uu-(q-1)*.150)**2+b*b+(zc-CH-.026)**2),.012)
            if t<d: d=t;m=3
    return d,m
@njit(**J)
def march(ox,oy,oz,dx,dy,dz,tmax):
    t=0.; top=H+.08
    if oz>top:
        if dz>=0: return -1.,0
        t=(top-oz)/dz
    for k in range(220):
        z=oz+dz*t
        if z>top and dz>0: return -1.,0
        d,m=sdf(ox+dx*t,oy+dy*t,z)
        if d<.0008: return t,m
        t+=d*.93
        if t>tmax: return -1.,0
    return t,m
@njit(**J)
def normal(x,y,z,e):
    a=sdf(x+e,y-e,z-e)[0];b=sdf(x-e,y-e,z+e)[0];c=sdf(x-e,y+e,z-e)[0];d=sdf(x+e,y+e,z+e)[0]
    nx=a-b-c+d; ny=-a-b+c+d; nz=-a+b-c+d
    l=math.sqrt(nx*nx+ny*ny+nz*nz)+1e-12
    return nx/l,ny/l,nz/l
@njit(**J)
def basis(nx,ny,nz):
    s=1. if nz>=0 else -1.
    a=-1./(s+nz); b=nx*ny*a
    return 1.+s*nx*nx*a,s*b,-s*nx,b,s+ny*ny*a,-ny
@njit(**J)
def envlight(ox,oy,oz,dx,dy,dz,cards):   # soft boxes + ambient for escaping rays
    if cards:
        for k in range(LIGHTS.shape[0]):
            L=LIGHTS[k]
            den=dx*L[9]+dy*L[10]+dz*L[11]
            if den>=-1e-6 and den<=1e-6: continue
            if den<0: continue
        for k in range(LIGHTS.shape[0]):
            L=LIGHTS[k]
            den=dx*L[9]+dy*L[10]+dz*L[11]
            if den>=0: continue             # card normal points at the badge
            t=((L[0]-ox)*L[9]+(L[1]-oy)*L[10]+(L[2]-oz)*L[11])/den
            if t<=0: continue
            px=ox+dx*t-L[0];py=oy+dy*t-L[1];pz=oz+dz*t-L[2]
            uu=L[3]**2+L[4]**2+L[5]**2; vv=L[6]**2+L[7]**2+L[8]**2
            u=(px*L[3]+py*L[4]+pz*L[5])/uu; v=(px*L[6]+py*L[7]+pz*L[8])/vv
            if abs(u)<1 and abs(v)<1:
                f=(1-.45*abs(u)**4)*(1-.45*abs(v)**4)
                if k==3: f*=.10+.90*(.5-.5*u)**1.6      # graded card
                return L[12]*f,L[13]*f,L[14]*f
    k=.35+.65*max(dz,0.)
    return AMB[0]*k,AMB[1]*k,AMB[2]*k
@njit(**J)
def refract(dx,dy,dz,nx,ny,nz,eta):
    c=-(dx*nx+dy*ny+dz*nz); k=1-eta*eta*(1-c*c)
    if k<0: k=0.
    q=eta*c-math.sqrt(k)
    return eta*dx+q*nx,eta*dy+q*ny,eta*dz+q*nz
@njit(**J)
def trace(ox,oy,oz,dx,dy,dz,LIT,CORE,RESIN,SP,T,O):
    # T throughput, O radiance per LED colour variant and channel; O[:,3] is the LED-only layer
    nv=LIT.shape[0]; spec=True; cards=True; dif=False
    T[:]=1.; al=np.empty(3)
    for depth in range(6):
        t,m=march(ox,oy,oz,dx,dy,dz,90.)
        if depth==0 and dz<0:                    # plexiglass: reflect a little, bend the view, go on
            q=(ZG-oz)/dz; gx=ox+dx*q; gy=oy+dy*q; pi=plan(gx,gy,BZ,RI)
            if (t<0 or q<t) and pi<-.085:
                nx=ny=0.;nz=1.;
                if pi>-.085-BV:                  # polished bevel, falls away outwards
                    e=.004
                    nx=(plan(gx+e,gy,BZ,RI)-pi)/e;ny=(plan(gx,gy+e,BZ,RI)-pi)/e
                    w=min(1.,(pi+.085+BV)/.02)*.55
                    nx=nx*w+.22*(np.random.random()-.5);ny=ny*w+.22*(np.random.random()-.5);l=math.sqrt(nx*nx+ny*ny+1);nx/=l;ny/=l;nz=1/l
                c=-(dx*nx+dy*ny+dz*nz); f=.04+.96*(1-c)**5; f*=1.3
                if nz<.999: f=min(1.,f*2.2)
                e=envlight(gx,gy,ZG,dx+2*c*nx,dy+2*c*ny,dz+2*c*nz,True)
                for v in range(nv):
                    O[v,0]+=f*e[0];O[v,1]+=f*e[1];O[v,2]+=f*e[2]
                T[:]*=(1-f)
                if nz<.999: T[:]*=.92
                ax,ay,az=refract(dx,dy,dz,nx,ny,nz,1/1.49)
                q=-TG/az
                ox=gx+ax*q;oy=gy+ay*q;oz=ZG-TG
                dx,dy,dz=refract(ax,ay,az,0.,0.,1.,1.49)
                t,m=march(ox,oy,oz,dx,dy,dz,90.)
        if t<0:
            e=envlight(ox,oy,oz,dx,dy,dz,spec and cards)
            for v in range(nv):
                for c in range(3): O[v,c]+=T[v,c]*e[c]
            break
        x=ox+dx*t;y=oy+dy*t;z=oz+dz*t
        nx,ny,nz=normal(x,y,z,.004 if (m==0 or m==6) else .0015)
        F0=.04; rough=.3; al[:]=0.
        if m==0:
            _,we,worn,tone=cloth(x,y)
            k=(1+.60*tone+.5*noise(x*1.1,y*1.1,7.))*(1+.7*noise(x*60,y*60,4.))
            q=1. if we>.5 else max(0.,worn-.45)*.55
            for c in range(3): al[c]=(WARP[c]*(1-q)+WEFT[c]*q)*k
            rough=.7; F0=.008
        elif m==1:
            al[:]=CASE;rough=.40;F0=.036
            g=.06; f=58.                       # spark-eroded mould grain
            nx+=g*noise(x*f,y*f,z*f);ny+=g*noise(x*f+31,y*f,z*f);nz+=g*noise(x*f,y*f+57,z*f)
            l=math.sqrt(nx*nx+ny*ny+nz*nz);nx/=l;ny/=l;nz/=l
        elif m==2:                             # solder mask, traces and vias
            al[:]=BOARD;rough=.34
            i,j=ledidx(x,y);u=x-(X0+i);v_=y-(Y0-j)
            if abs(math.sin((x+y*.33)*9.))<.10 or abs(u+.46)<.02: al*=1.7
            q=math.hypot(u-.40,v_+.02-.18*(h3(i,j,5)-.5))
            if q<.050: al[0]=.34;al[1]=.21;al[2]=.07
            if q<.026: al[:]=.004
        elif m==4: rough=.38;F0=.34;al[0]=.46;al[1]=.31;al[2]=.18      # tinned solder ends
        elif m==5: al[0]=.020;al[1]=.018;al[2]=.016;rough=.34
        elif m==6: al[:]=THREAD;rough=.5;F0=.03
        elif m==7: al[:]=.42;rough=.30;F0=.06
        cs=-(dx*nx+dy*ny+dz*nz)
        if cs<.001: cs=.001
        fr=F0+(1-F0)*(1-cs)**5*(1-.8*min(1.,rough*1.4))
        ps=fr if depth>0 else max(fr,.25)
        near=depth==0 or (depth==1 and not dif)                          # sample the soft boxes directly
        k0=0;k1=LIGHTS.shape[0];kw=1.
        if depth>0: k0=int(np.random.random()*k1);kw=float(k1);k1=k0+1     # later hits: one box at random
        a2=rough**4; k2=rough*rough*.5
        for k in range(k0,k1):
            L=LIGHTS[k]
            u=2*np.random.random()-1;v_=2*np.random.random()-1
            lx=L[0]+u*L[3]+v_*L[6]-x;ly=L[1]+u*L[4]+v_*L[7]-y;lz=L[2]+u*L[5]+v_*L[8]-z
            d2=lx*lx+ly*ly+lz*lz;d=math.sqrt(d2);lx/=d;ly/=d;lz/=d
            c1=nx*lx+ny*ly+nz*lz; c2=-(lx*L[9]+ly*L[10]+lz*L[11])
            if c1<=0 or c2<=0: continue
            if march(x+nx*.004,y+ny*.004,z+nz*.004,lx,ly,lz,d)[0]>=0: continue
            f=kw*c1*c2*L[15]/d2*(1-.45*abs(u)**4)*(1-.45*abs(v_)**4)
            if k==3: f*=.10+.90*(.5-.5*u)**1.6
            sp=0.
            if near:
                hx=lx-dx;hy=ly-dy;hz=lz-dz;q=math.sqrt(hx*hx+hy*hy+hz*hz)
                nh=(nx*hx+ny*hy+nz*hz)/q
                sp=a2/(math.pi*(nh*nh*(a2-1)+1)**2)*fr*.25/((c1*(1-k2)+k2)*(cs*(1-k2)+k2))
            for v in range(nv):
                for c in range(3):
                    A=RESIN[v,c] if m==3 else al[c]
                    O[v,c]+=T[v,c]*f*L[12+c]*(sp*(GOLD[c] if m==4 else 1.)+(1-fr)/math.pi*A)
        if np.random.random()<ps:
            T*=fr/ps
            if m==4: T[:,1]*=.80;T[:,2]*=.60
            u1=np.random.random();u2=np.random.random()*2*math.pi
            ct=math.sqrt((1-u1)/(1+(a2-1)*u1)); st=math.sqrt(max(0.,1-ct*ct))
            a,b,c_,d,e_,f=basis(nx,ny,nz)
            hx=st*math.cos(u2);hy=st*math.sin(u2)
            mx=a*hx+d*hy+nx*ct;my=b*hx+e_*hy+ny*ct;mz=c_*hx+f*hy+nz*ct
            k=2*(dx*mx+dy*my+dz*mz)
            dx-=k*mx;dy-=k*my;dz-=k*mz
            if dx*nx+dy*ny+dz*nz<=0: break
            spec=not dif; cards=False               # no caustics: boxes are sampled above
            ox=x+nx*.004;oy=y+ny*.004;oz=z+nz*.004
            continue
        T*=(1-fr)/(1-ps)
        if m==3 and not dif:       # glowing resin: white hot die under tinted epoxy
            i,j=ledidx(x,y); I=LEDI[i,j]
            u=x-(X0+i);v_=y-(Y0-j);a=u*CA+v_*SA;b=v_*CA-u*SA
            r2=(a/.090)**2+(b/.082)**2
            core=math.exp(-r2)*min(1.,B[i,j]*1.15)**2; halo=math.exp(-r2*.15)
            edge=max(abs(a)/CL,abs(b)/CW); edge=1-.45*min(1.,edge)**6
            if depth>0: I=min(I,3.);core=0.         # calm reflections of the hot die
            e=I*edge*(.24+.36*halo)
            for v in range(nv):
                for c in range(3): O[v,c]+=T[v,c]*(e*LIT[v,i,j,c]+I*core*CORE[v,c]+SP[v,i,j,c]*edge)
                if depth==0: O[v,3]+=T[v,0]*(e+I*core)
        for v in range(nv):
            for c in range(3): T[v,c]*=RESIN[v,c] if m==3 else al[c]
        ox=x+nx*.004;oy=y+ny*.004;oz=z+nz*.004
        spec=False; dif=True
        ni,nj=ledidx(x,y)                      # direct: one LED chip, half the picks from the 9 nearest
        if np.random.random()<.5:
            i=ni+int(np.random.random()*3)-1;j=nj+int(np.random.random()*3)-1
            if i<0 or j<0 or i>=NX or j>=NY: i=0;j=0
        else:
            n=min(np.searchsorted(CDF,np.random.random()),NX*NY-1); i=n//NY;j=n%NY
        pl=.5*PL[i*NY+j]+(.5/9 if (abs(i-ni)<2 and abs(j-nj)<2) else 0.)
        if LEDI[i,j]>0 and not (m==3 and i==ni and j==nj):
            a=(np.random.random()-.5)*.36;b=(np.random.random()-.5)*.26
            lx=X0+i+a*CA-b*SA-x;ly=Y0-j+a*SA+b*CA-y;lz=ZP+CH*(.55+.6*np.random.random())-z
            d2=lx*lx+ly*ly+lz*lz;d=math.sqrt(d2);lx/=d;ly/=d;lz/=d
            c1=nx*lx+ny*ly+nz*lz
            if m==7: c1=.5                     # light piped to the edge of the sheet
            if c1>0:
                h,hm=march(ox,oy,oz,lx,ly,lz,d)
                ok=h<0 or m==7
                if not ok and hm==3:
                    oi,oj=ledidx(ox+lx*h,oy+ly*h); ok=oi==i and oj==j
                if ok:
                    f=c1*.030/((d2+.03)*pl)*LEDI[i,j]*GAIN
                    for v in range(nv):
                        for c in range(3): O[v,c]+=T[v,c]*f*LIT[v,i,j,c]
        if depth>=2: break
        u1=np.random.random();u2=np.random.random()*2*math.pi    # cosine bounce
        r=math.sqrt(u1);h=math.sqrt(1-u1)
        a,b,c_,d,e_,f=basis(nx,ny,nz)
        hx=r*math.cos(u2);hy=r*math.sin(u2)
        dx=a*hx+d*hy+nx*h;dy=b*hx+e_*hy+ny*h;dz=c_*hx+f*hy+nz*h
        if np.max(T)<.04:
            if np.random.random()>.3: break
            T/=.3
CLAMP=14.
@njit(parallel=True,**J)
def render(n,spp,C,F,Rt,U,LIT,CORE,RESIN,SP,seed,x0=0,y0=0,m=0):
    if m==0: m=n
    nv=LIT.shape[0]; img=np.zeros((m,m,nv,4)); sq=int(math.sqrt(spp))
    for iy in prange(m):
        np.random.seed(seed+iy*7919)
        T=np.ones((nv,3)); O=np.zeros((nv,4))
        for ix in range(m):
            px=ix+x0;py=iy+y0
            for s in range(sq*sq):          # stratified, tent filter
                u=(s%sq+np.random.random())/sq;v=(s//sq+np.random.random())/sq
                u=math.sqrt(2*u)-1 if u<.5 else 1-math.sqrt(2-2*u)
                v=math.sqrt(2*v)-1 if v<.5 else 1-math.sqrt(2-2*v)
                sx=((px+.5+u*.9)/n-.5)*FOVW;sy=(.5-(py+.5+v*.9)/n)*FOVW
                dx=F[0]*DIST+Rt[0]*sx+U[0]*sy;dy=F[1]*DIST+Rt[1]*sx+U[1]*sy;dz=F[2]*DIST+Rt[2]*sx+U[2]*sy
                l=math.sqrt(dx*dx+dy*dy+dz*dz)
                O[:]=0.
                trace(C[0],C[1],C[2],dx/l,dy/l,dz/l,LIT,CORE,RESIN,SP,T,O)
                for w in range(nv):         # keep fireflies down
                    k=min(1.,CLAMP/(max(O[w,0],O[w,1],O[w,2])+1e-9))
                    for c in range(3): img[iy,ix,w,c]+=O[w,c]*k/(sq*sq)
                    img[iy,ix,w,3]+=min(O[w,3],CLAMP)/(sq*sq)
    return img
def camera():
    d=np.array([math.cos(EL)*math.cos(AZ),math.cos(EL)*math.sin(AZ),math.sin(EL)])
    C=TGT+d*DIST; F=-d
    Rt=np.cross(F,np.array([0,1.,0]));Rt/=np.linalg.norm(Rt);U=np.cross(Rt,F)
    c,s=math.cos(ROLL),math.sin(ROLL)
    return C,F,Rt*c+U*s,U*c-Rt*s
# ---------- finishing ----------
def blur(a,s):
    n=a.shape[0]; r=min(int(3*s)+1,n-1); x=np.arange(-r,r+1);k=np.exp(-x*x/(2*s*s));k/=k.sum()
    def ax(m):
        p=np.pad(m,((r,r),(0,0)),'edge'); kk=np.zeros(p.shape[0]); kk[:len(k)]=k; kk=np.roll(kk,-r)
        return np.fft.irfft(np.fft.rfft(p,axis=0)*np.fft.rfft(kk)[:,None],n=p.shape[0],axis=0)[r:-r]
    return np.stack([ax(ax(a[...,c]).T).T for c in range(3)],-1)
EXPO=.62
def finish(img,halo):
    n=img.shape[0]; k=n/1024
    led=img[...,3:]*halo; img=img[...,:3]        # only LED light blooms
    glow=.12*blur(led,5*k)+.36*blur(led,17*k)+.18*blur(led,48*k)
    x=(img+glow)*EXPO
    x=np.clip(x*(2.51*x+.03)/(x*(2.43*x+.59)+.14),0,1)      # filmic per channel: red > orange > white
    s=np.where(x<=.0031308,12.92*x,1.055*x**(1/2.4)-.055)
    s=s+.05*np.sin((s-.5)*2*np.pi)*s*(1-s)*4*.5            # gentle contrast curve
    rng=np.random.default_rng(SEED)
    d=rng.random(s.shape)-rng.random(s.shape)
    return Image.fromarray(np.clip(s*255+.5+d*.6,0,255).astype(np.uint8))
def sheet(im,path):
    def mask(s):
        g=np.abs((np.arange(s*4)+.5)/(s*2)-1); return Image.fromarray((((g[:,None]**5+g[None]**5)<=1)*255).astype(np.uint8)).resize((s,s),Image.LANCZOS)
    out=Image.new('RGB',(1000,560))
    for r,bg in enumerate([((236,238,242),(208,214,226)),((28,30,38),(8,9,12))]):
        t=np.linspace(0,1,280)[:,None,None]
        out.paste(Image.fromarray(np.broadcast_to(t*np.array(bg[1])+(1-t)*np.array(bg[0]),(280,1000,3)).astype(np.uint8)),(0,280*r))
        x=50
        for s in (180,120,60,40):
            out.paste(im.resize((s,s),Image.LANCZOS),(x,280*r+140-s//2),mask(s)); x+=s+50
        for q in range(9):         # home-screen test: icon among plain neighbours
            c=[(52,120,246),(48,176,80),(245,245,247),(250,190,40),None,(20,20,22),(230,60,60),(140,150,165),(255,255,255)][q]
            t=im.resize((60,60),Image.LANCZOS) if c is None else Image.new('RGB',(60,60),c)
            out.paste(t,(690+(q%3)*90,280*r+25+(q//3)*80),mask(60))
    out.save(path)
def main():
    a=sys.argv[1:]; n=int(a[0]) if a else 1024; spp=int(a[1]) if len(a)>1 else 36*5
    names=[a[3]] if len(a)>3 else (list(COLOURS) if not a else ['yellow'])
    tn=[tones(COLOURS[c]) for c in names]; LIT,CORE,RESIN,HALO,SP=[np.stack([t[k] for t in tn]) for k in range(5)]
    passes=max(1,spp//36) if not a else 1; t=time.time(); P=[]
    for p in range(passes):
        P.append(render(n,36 if not a else spp,*camera(),LIT,CORE,RESIN,SP,SEED+p*1000003).astype(np.float32)); print('pass',p+1,'/',passes,round(time.time()-t),'s',flush=True)
    P=np.stack(P)
    if passes>2:                      # firefly removal: no pass may stand far above the median pass
        P=np.minimum(P,np.median(P,0)*1.5+.03)
    img=P.mean(0)
    for k,c in enumerate(names):
        out=a[2] if len(a)>2 else ('final.png' if c=='yellow' else 'final-%s.png'%c)
        if a: np.save(os.path.join(HERE,out[:-4]+'.npy'),img[:,:,k])
        im=finish(img[:,:,k].astype(float),HALO[k]); im.save(os.path.join(HERE,out))
        if c=='yellow': sheet(im,os.path.join(HERE,'sheet.png' if out=='final.png' else out[:-4]+'_sheet.png'))
if __name__=='__main__': main()
