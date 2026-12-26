"""figure.py - the kit for blocky toy people: cloth, hair, limbs and the class Body. Part of blocky-cinema, MIT licence.

A figure is a set of stiff, soft-edged blocks on joints. Every joint becomes one mesh file; three.js turns the joints.
Measures are metres before "scale". x = the figure's left (seen from the front: your right), -y = its front, z = up.
    B = Body('courier', scale=1.25)       proportions: u half width, D depth, legh leg, torh torso, arm=(upper, lower), knee
    B.head(); torso(B, 'sweater'); B.arm_('R', 'long', 'sweater', 'rib'); B.leg_('R', 'long', 'trousers', 'cuff'); B.shoe('R')
    hairdo(B.B('neck'), .42, low)         carved locks; low(angle) = height above the chin at which they end
    B.save()                              data/courier_*.bin and data/courier.rig.json
"""
from .geo import *
# ------------------------------------------------ cloth and shape helpers
def fold(amp,fr,sd,st=(1,1,1)): return lambda p,m:m*(np.abs(pn(p*A(st)*fr+sd))[:,None]*-1.6+.35)*amp+np.c_[pn(p*fr*.8+sd+9),pn(p*fr*.8+sd+31),np.zeros(len(p))]*amp*.6
def both(*fs): return lambda p,m:sum(f(p,m) for f in fs)
def belly(a,z0=.0,w=.20,h=.17): return lambda p,m:np.c_[np.zeros((len(p),1)),-a*np.exp(-(p[:,0]/w)**2-((p[:,2]-z0)/h)**2)*(p[:,1]<0),np.zeros((len(p),1))]
def loft(rows,n=64,fn=None,cap=(0,0)): # rings (z, rx, ry, exponent[, cx, cy]) from bottom to top; exponent 2 = ellipse, 5 = rounded square
    t=(np.arange(n)+.5)/n*2*np.pi; c,s=np.cos(t),np.sin(t); P=[]
    for r in rows: e=r[3]; k=(np.abs(c)**e+np.abs(s)**e)**(-1/e); cx,cy=(r[4],r[5]) if len(r)>4 else (0,0); P.append(np.c_[cx+r[1]*c*k,cy+r[2]*s*k,np.full(n,r[0])])
    p=np.concatenate(P); f=grid(len(rows),n,True)[:,::-1]
    for e,on in zip((0,len(rows)-1),cap):
        if on: o=len(p); p=np.r_[p,[P[e].mean(0)]]; i=np.arange(n)+e*n; j=(np.arange(n)+1)%n+e*n; f=np.r_[f,np.c_[i,j,np.full(n,o)] if e else np.c_[j,i,np.full(n,o)]]
    if fn is not None: p=p+fn(p,smooth(p,f))
    return p,smooth(p,f),f
def sheet(P,th): # lattice nu x nv x 3 -> soft cloth with thickness; also returns the u row of every face
    P=A(P,F); nu,nv=P.shape[:2]; N=nrm(np.cross(np.gradient(P,axis=0),np.gradient(P,axis=1))); a,b=(P+N*th/2).reshape(-1,3),(P-N*th/2).reshape(-1,3); m=nu*nv; f1=grid(nu,nv); ix=np.arange(m).reshape(nu,nv)
    B=np.r_[ix[0,:-1],ix[:-1,-1],ix[-1,:0:-1],ix[:0:-1,0]]; C=P.reshape(-1,3).mean(0); E=P.reshape(-1,3)[B]; t=nrm(np.roll(E,-1,0)-np.roll(E,1,0)); out=nrm(np.cross(t,N.reshape(-1,3)[B])); inn=np.r_[ix[1,:-1],ix[:-1,-2],ix[-2,:0:-1],ix[:0:-1,1]]
    if ((E-P.reshape(-1,3)[inn])*out).sum()<0: out=-out
    R_=E+out*th*.45; p=np.r_[a,b,R_]; k=len(B); i=np.arange(k); j=(i+1)%k; q=np.r_[np.c_[B[i],B[j],2*m+j,2*m+i],np.c_[2*m+i,2*m+j,m+B[j],m+B[i]]]; f3=quads(q); fn=np.cross(p[f3[:,1]]-p[f3[:,0]],p[f3[:,2]]-p[f3[:,0]]); w=(fn*np.tile(out[i],(4,1))).sum(1)
    if w.sum()<0: f3=f3[:,::-1]
    f=np.r_[f1,f1[:,::-1]+m,f3]; row=np.r_[f1.min(1)//nv,f1.min(1)//nv]; r3=(np.minimum(B[i],B[j])//nv); row=np.r_[row,np.tile(r3,4)]; return p,smooth(p,f),f,row
def limb(w,d,L,r,n=16,fn=None): # box that hangs from a hinge on the x axis (z=0) and is round there
    h=d/2; off=(h-L)/2
    def g(p,m):
        z=p[:,2]+off; y=p[:,1]; up=z>0; a,b=np.abs(y)/h,np.maximum(z,0)/h; k=np.where(up,np.maximum(a,b)/np.maximum(np.hypot(a,b),1e-9),1); o=np.zeros_like(p); o[:,1]=y*(k-1); o[:,2]=np.where(up,z*(k-1),0); return o if fn is None else o+fn(p+A([0,0,off]),m)*np.clip(1.15-up*b,0,1)[:,None]
    p,q,f=rbox((w,d,L+h),r,n,g); return p+A([0,0,off]),q,f
def rr(hx,hy,r,z,n=9): # closed rounded rectangle, for piping and seams
    t=np.linspace(0,np.pi/2,n); q=[]
    for i,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))): a=t+i*np.pi/2; q.append(np.c_[sx*(hx-r)+r*np.cos(a),sy*(hy-r)+r*np.sin(a)])
    q=np.concatenate(q); q=np.r_[q,q[:1]]; return np.c_[q,np.full(len(q),z)]
def dense(P,step): P=A(P,F); d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]; s=np.linspace(0,d[-1],max(2,int(d[-1]/step)+1)); return np.stack([np.interp(s,d,P[:,i]) for i in range(3)],1)
def spline(P,n): # smooth curve through points
    P=A(P,F); k=len(P); Q=np.r_[[2*P[0]-P[1]],P,[2*P[-1]-P[-2]]]; o=[]
    for x in np.linspace(0,k-1-1e-9,n): i=int(x); t=x-i; a,b,c,d=Q[i:i+4]; o.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return A(o)
class Shell: # soft block around the head: origin O, half axes ax, squareness P
    def __init__(s,ax,O,P=5.2): s.ax,s.O,s.P=A(ax,F),A(O,F),P
    def __call__(s,ph,th,up=0.): ph,th=np.broadcast_arrays(A(ph,F),A(th,F)); d=np.stack([np.cos(th)*np.cos(ph),np.cos(th)*np.sin(ph),np.sin(th)],-1); p=d*(np.abs(d/s.ax)**s.P).sum(-1,keepdims=True)**(-1/s.P); g=nrm(np.copysign(np.abs(p/s.ax)**(s.P-1)/s.ax,p)); return s.O+p+g*np.asarray(up,F)[...,None],g
    def at(s,ph,z): # latitude at which the shell has the height z
        a,b=np.full(np.shape(ph),-1.45),np.full(np.shape(ph),1.55)
        for _ in range(30): m=(a+b)/2; k=s(ph,m)[0][...,2]>z; a,b=np.where(k,a,m),np.where(k,m,b)
        return (a+b)/2
    def cap(s,rim,fn=None,roll=.007,nph=112,nth=30,top=np.pi/2): # cloth or rubber over the head; rim(ph)=height of the edge
        ph=np.arange(nph)/nph*2*np.pi; tr=s.at(ph,rim(ph)); R_=[]
        for up,dt in((-.014,.05),(-.012,.0),(-.002,-.022),(roll,-.020),(roll*1.25,.0),(roll*.9,.022),(.0,.040)): R_.append(s(ph,tr+dt,up)[0])
        for x in np.linspace(0,1,nth)[1:]: th=tr+.05+(top-tr-.05)*x; R_.append(s(ph,th,(0 if fn is None else fn(ph,x))*min(1,x*6))[0])
        p=np.concatenate(R_); f=grid(len(R_),nph,True)[:,::-1]; return p,smooth(p,f),f
def lock(b,C,G,wd,tint,n=20,flat=.56,strands=18,rnd=0.,mats=('hair','hairs'),tip=1.7,root=.10): # one carved lock along C with outward normals G
    k=len(C); t=np.linspace(0,1,k); th=np.arange(n)/n*2*np.pi; e=nrm(np.gradient(C,axis=0)); g=nrm(G-e*(G*e).sum(1,keepdims=True)); s=np.cross(e,g); f=np.minimum(1,(t+root)/.34)**.7*np.where(t<.45,1,np.maximum(.02,1-np.maximum(0,(t-.45)/.55)**tip)); up=np.sin(th)>-.2; rr_=1+(.10*np.cos(th[None]*6+t[:,None]*2.2)+.035*np.cos(th[None]*13+t[:,None]*5+rnd))*up
    p=(C[:,None]+s[:,None]*(np.cos(th)*rr_*wd*f[:,None])[...,None]+g[:,None]*(np.sin(th)*rr_*wd*flat*(f**.8)[:,None])[...,None]).reshape(-1,3); fc=grid(k,n,True); nn=smooth(p,fc)
    if ((p-np.repeat(C,n,0))*nn).sum(1).mean()<0: fc=fc[:,::-1]; nn=-nn
    b.add(mats[0],p,nn,fc,uv=np.stack(np.meshgrid(t,np.arange(n)/n,indexing='ij'),-1).reshape(-1,2),tint=tint)
    if strands: rg=np.random.default_rng(int(rnd*1e4)+7); a=rg.uniform(.25,2.9,strands); r=rg.uniform(1.0,1.10,strands); jt=rg.normal(0,.0016,(strands,1,3))*t[None,:,None]**3*3; S=C[None]+s[None]*(np.cos(a)[:,None]*r[:,None]*wd*f[None])[...,None]+g[None]*(np.sin(a)[:,None]*r[:,None]*wd*flat*f[None]**.8)[...,None]+jt; p,qn,f_,_=ribbons(S[:,::2],.00055,seed=2); b.add(mats[1],p,qn,f_,uv=np.full((len(p),2),.5),tint=tint)
def whorl(b,seed,z,radius,depth,mat='hair',count=10):
    """Closed crown insert. The flutes sweep outwards and die away inside the locks."""
    n=count*10
    a=np.arange(n)*2*np.pi/n
    t=np.linspace(0,1,20)[:,None]
    phase=a+seed*.8
    turn=(1 if seed%2 else -1)*1.25*(1-t)**2
    theta=phase+turn+.035*np.sin(3*phase+seed)
    r=radius*t
    x=r*np.cos(theta)+.010*np.cos(seed)*(1-t)**2
    y=r*np.sin(theta)+.012*(1-t)**2
    groove=(.5+.5*np.cos(count*phase+.46*np.sin(3*phase)))**2
    height=z+depth*(.13*np.sin(3*phase+seed)+.26*groove+.032*np.sin(3*count*phase))*np.sin(np.pi*t)**.8
    height+=depth*(.14*np.sin(np.pi*t)-.85*t**4)
    # One shared pole and one bottom fan, with no open or collapsed seam.
    p=np.vstack(([x[0,0],y[0,0],z],np.stack((x,y,height),-1)[1:].reshape(-1,3),[0,0,z-depth]))
    i=np.arange(n)+1; j=np.roll(i,-1); m=len(p)-n-2
    f=np.vstack((np.c_[i*0,i,j],grid(len(t)-1,n,True)+1,np.c_[j+m,i+m,i*0+len(p)-1]))
    uv=np.vstack(([0,.5],np.stack(np.broadcast_arrays(t,a/(2*np.pi)),-1)[1:].reshape(-1,2),[1,.5]))
    b.add(mat,p,smooth(p,f),f,uv=uv)

def hairdo(b,hh,low,seed=1,ax=None,layers=((34,.78,.010,.044),(28,.98,.026,.047),(20,1.18,.044,.049),(11,1.36,.056,.047)),k=30,n=22,strands=18,sweep=(.10,.30),flick=(.010,.034),part=.9,wave=1.,keep=None,base=True,rim=None):
    # locks from the crown over the block head; low(ph) = height above the chin where they end, below .12 they hang free
    q=random.Random(seed); h2=.21; sh=Shell(ax or (h2+.020,h2*.92+.024,.210+.026),(0,.004,.1974)); sw=.11
    if base: p,nn,f=Shell((.2165,.1995,.212),(0,.002,.1974),5.6).cap(rim or (lambda ph:np.where(np.sin(np.atleast_1d(ph))<-.56,.345,np.maximum(.10,A([low(x) for x in np.atleast_1d(ph)])+.03))),nph=144,nth=16); b.add('hairbase',p,nn,f)
    for lay,(cnt,t0,up,wd) in enumerate(layers):
        for i in range(cnt):
            ph=(i+.5*(lay%2)+q.uniform(-.25,.25))/cnt*6.2832; zt=low(ph)+.42*(q.uniform(-.03,.06)+(.09*lay if low(ph)>sw else .05*lay)); r=[q.random() for _ in range(6)]
            if keep and not keep(ph,lay): continue
            w=q.uniform(*sweep)*(1 if math.cos(ph-part)>0 else -1); wv=(.05+.06*r[0])*wave; fl=flick[0]+(flick[1]-flick[0])*r[1]; w0=r[2]*6.28; t1=float(sh.at(A(ph+w),max(zt,sw))); x=np.linspace(0,1,k); L1=(t0-t1)*.24; L2=max(0,sw-zt); c=L1/(L1+L2) if L2>0 else 1.
            y=np.minimum(x/c,1); C,G=sh(ph+w*y*y+wv*np.sin(w0+y*7.5)*y,t0+(t1-t0)*y,up+.012*np.sin(np.pi*x)+(fl*np.maximum(0,(x-.62)/.38)**2 if L2==0 else 0))
            if L2>0: z=np.maximum(0,x-c)/max(1e-6,1-c); C=C-np.c_[0*z,0*z,z*L2]; h=nrm(G*A([1,1,0])); C+=h*(np.sin(z*5.5+w0)*.010*wave*z+fl*z**3*.8)[:,None]; G=nrm(G*(1-z)[:,None]+h*z[:,None]+1e-6)
            lock(b,C,G,wd*(.80+.45*r[3]),int(r[4]*255),n,strands=strands,rnd=r[5]*6)
    if keep is None:
        cnt,t0,up,wd=layers[-1]
        radius=sh.ax[2]/math.tan(t0)
        whorl(b,seed,sh.O[2]+sh.ax[2]+up+.22*wd,radius+.065,.84*wd,count=min(cnt,13))
def ball(c,r,n=14): a=np.linspace(-np.pi/2,np.pi/2,n//2+2); p,q,f=lathe(np.c_[np.cos(a)*r,np.sin(a)*r],n,False,-2); p=p+A(c); return p,nrm(p-A(c)),f
# ------------------------------------------------ the body
SP=1/15.5 # stripes of kind 8 repeat every SP metres: joints sit on a multiple of it, so the stripes run on over an elbow
class Body:
    def __init__(s,name,u=.28,D=None,legh=.50,torh=.54,aw=None,lw=None,arm=(.215,.25),knee=.24,gap=.012,n=24,scale=1.25,seed=1,fz=1.,light=False):
        s.name,s.u,s.D,s.legh,s.torh=name,u,D or u*1.02,legh,torh; s.aw=aw or u; s.lw=lw or u-.004; s.arm,s.knee,s.gap,s.n,s.scale,s.sd,s.fz,s.light=arm,knee,gap,n,scale,seed,fz,light; s.swing=None; s.J={}; s.pt={}; s.extra={}; s.mesh={}; s.fy=-s.D/2
        s.sx=u+s.aw/2+.012; s.joints=dict(hip=(None,(0,0,legh)),neck=('hip',(0,0,torh+gap)),head=('neck',(0,0,.1974)))
        for k,g in(('R',-1),('L',1)): s.joints['arm'+k]=('hip',(g*s.sx,0,torh-.09)); s.joints['fore'+k]=('arm'+k,(0,0,-arm[0])); s.joints['leg'+k]=('hip',(g*u*.5,0,0)); s.joints['shin'+k]=('leg'+k,(0,0,-knee)); s.pt['hand'+k]=['fore'+k,[0,0,-arm[1]+.062]]
    def B(s,j): return s.J.setdefault(j,Buf())
    def rb(s,j,mat,size,r,off=(0,0,0),n=None,fn=None,M=None,seg=None): # rounded box; mat may be (a,b,width): stripes along z
        n=n or s.n; p,q,f=rbox(size,min(r,min(size)*.49),n,fn); s.put(j,mat,p,q,f,off,M)
    def put(s,j,mat,p,q,f,off=(0,0,0),M=None,**k):
        p=p+A(off,F)
        if isinstance(mat,str): s.B(j).add(mat,p,q,f,M=M,**k); return
        a,b,w=mat; c=p[f].mean(1); m=np.abs(q[f].mean(1)); k_=np.where(m[:,0]>m[:,1],c[:,1],c[:,0]); o=np.floor(k_/w+.5).astype(int)%2==0; s.sel(j,p,q,f,np.where(o,0,1),(a,b),M)
    def sel(s,j,p,q,f,ix,names,M=None):
        for i,nm in enumerate(names):
            g=f[ix==i]
            if len(g): v,inv=np.unique(g,return_inverse=True); s.B(j).add(nm,p[v],q[v],inv.reshape(-1,3),M=M)
    def tube(s,j,mat,P,r,n=10,cap=True,M=None): s.B(j).add(mat,*tube(P,r,n,cap),M=M)
    def ring(s,j,mat,P,r,n=8,M=None): P=A(P,F); s.B(j).add(mat,*tube(np.r_[P[:-1],P[:2]],r,n,False),M=M) # closed loop: first point repeated at the end
    def stitch(s,j,loop,step=.021,ln=.0125,r=.0014,mat='thread'):
        if s.light: return
        P=A(loop,F)
        for a,b in zip(P,P[1:]):
            L=np.linalg.norm(b-a)
            if L<1e-6: continue
            k=max(1,int(L/step)); d=(b-a)/k; e=nrm(d)
            for i in range(k): c=a+d*(i+.5); s.B(j).add(mat,*tube([c-e*ln/2,c-e*ln*.3,c,c+e*ln*.3,c+e*ln/2],[r*.6,r,r*1.1,r,r*.6],5))
    def button(s,j,mat,x,z,y,r=.0225,M=None): p,q,f=lathe([(0,.0),(r*.7,.0),(r*.95,.002),(r,.006),(r*.87,.0095),(r*.7,.0082),(r*.5,.0078),(0,.0078)],16 if s.light else 28,False); s.B(j).add(mat,p,q,f,M=(M if M is not None else np.eye(4))@T(x,y,z)@R(math.pi/2,'X'))
    def band(s,j,mat,P,w,th,W=(1,0,0),nv=7,nu=40): # strap along the curve P, width direction W (or one per point)
        P=spline(P,nu); W=np.broadcast_to(A(W,F),P.shape) if np.ndim(W)<2 else nrm(spline(W,nu)); v=np.linspace(-.5,.5,nv); p,q,f,row=sheet(P[:,None]+W[:,None]*(v*w)[None,:,None],th); s.B(j).add(mat,p,q,f)
    def fuzz(s,j,src,mat,n,ln=(.004,.009),z=None,stripe=False,seed=3,wd=.00022,tint=None):
        n=int(n*s.fz)
        if n<1: return
        b=s.J[j]; k=b.names.index(src); P=np.concatenate(b.p); N=np.concatenate(b.n); I=np.concatenate(b.i)[np.concatenate(b.m)==k].astype(np.int64); rg=np.random.default_rng(seed); ar=np.linalg.norm(np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]),axis=1); c=rg.choice(len(I),n,p=ar/ar.sum()); w=rg.dirichlet((1,1,1),n)[...,None]; q=(P[I[c]]*w).sum(1); m=nrm((N[I[c]]*w).sum(1)); d=nrm(m+rg.normal(0,.8,(n,3))); L=(ln[0]+ln[1]*rg.random((n,1))**2); S=np.stack([q+d*L*t+rg.normal(0,.35,(n,3))*L*t*t for t in(0,.5,1)],1); p,qn,f,_=ribbons(S,wd,seed=5); st=((q[:,2]+5)*15.5)%1<.5; ti=np.where(st,40,220) if stripe else rg.integers(60,200,n) if tint is None else np.full(n,tint); b.add(mat,p,qn,f,tint=np.tile(np.repeat(ti,2),2))
    # -------------------------------------------- parts
    def head(s,mat='head',skin='skin',ears=True,neck=True,wide=1.):
        s.rb('head',mat,(.42*wide,.3864,.3948),.078,n=16 if s.light else 30)
        if ears:
            for g in(-1,1): s.rb('neck',skin,(.036,.09,.10),.0165,(g*(.21*wide+.012),0,.176),8); s.rb('neck',skin,(.016,.055,.062),.0075,(g*(.21*wide+.026),.004,.178),5)
        if neck: s.B('neck').add(skin,*cylg((0,0,-s.gap-.02),(0,0,.03),.095,None,36))
    def nose(s,size=(.05,.045,.06),z=-.035,skin='skin'): s.rb('neck',skin,size,min(size)*.46,(0,-.1932-size[1]*.30,.1974+z),8)
    def two(s,j,jc,mat,w,d,zt,zk,zb,r,fn=None,q=None): # one soft block from zt to zb, cut at the hinge zk: straight it looks like one piece, bent it has a round knee
        q=q or s.n; e=r+.002; zc=(zt+zb)/2; za=zk-e; g=lambda dz:None if fn is None else (lambda p,m:fn(p+A([0,0,dz]),m)); c=(zt+za)/2
        s.put(j,mat,*rbox((w,d,zt-za),r,q,g(c-zc)),(0,0,c)); s.put(jc,mat,*limb(w,d,zk-zb,r,q,g(zk-zc)))
    def arm_(s,k,style='short',top='tee',hem='tee2',skin='skin',cuff=.05,amp=.014,hand=None):
        g=-1 if k=='R' else 1; a,b=s.arm; w=s.aw; j,jf='arm'+k,'fore'+k; sd=g*4+20+s.sd; hw=w-.026; q=s.n
        if style=='bare': s.two(j,jf,skin,w-.016,w-.016,.09,-a,-(a+b),.040)
        elif style=='short':
            zb=-.25 if a<.24 else -a-.05; fl=lambda p,m:np.c_[p[:,:2]*(.10*np.maximum(0,-p[:,2:]/.17)**2),np.zeros(len(p))]+fold(amp,8.5,sd,(1,1,2.1))(p,m)*(1-.6*(p[:,2:]<-.13))
            s.two(j,jf,top,w+.014,w+.014,.09,-a,zb,.042,fl); e=(w+.014)*1.10/2; s.rb(jf,hem,(e*2+.010,e*2+.010,.044),.018,(0,0,a+zb+.013),max(5 if s.light else 12,q-4),fold(.006,13,g)); x=e+.0075; s.stitch(jf,[(-x,-x,a+zb+.028),(x,-x,a+zb+.028),(x,x,a+zb+.028),(-x,x,a+zb+.028),(-x,-x,a+zb+.028)]); s.rb(jf,skin,(hw,hw,b+.03),.034,(0,0,(.03-b)/2),5 if s.light else 14)
        else: # long sleeve with cuff
            L=b-.105; s.two(j,jf,top,w+.014,w+.014,.09,-a,-a-L,.042,fold(amp,8.5,sd,(1,1,2.1))); s.rb(jf,hem,(w+.030,w+.030,cuff),.018,(0,0,-L+cuff*.35),max(4 if s.light else 10,q-6),fold(.005,13,sd)); s.stitch(jf,rr(w/2+.0165,w/2+.0165,.02,-L+cuff*.62,4)); s.rb(jf,hand or skin,(hw,hw,.16),.034,(0,0,-b+.08),max(4 if s.light else 10,q-8))
    def shoe(s,k,mat='boot',trim='boot2',sole='sole',h=.10,z0=None,toe=.05): # z0: height of the ground in the shin joint
        j='shin'+k; z=-(s.legh-s.knee) if z0 is None else z0; w=s.lw; m=4 if s.light else 16; s.rb(j,mat,(w-.008,w+.008,h),.034,(0,0,z+.026+h/2),m); s.rb(j,mat,(w-.006,.13,min(h,.105)),.048,(0,-w*.5-.02,z+.026+min(h,.105)/2),m); mat==trim or s.rb(j,trim,(w+.002,w+.018,.026),.012,(0,0,z+.026+h),m)
        # Match the rounded plan of each shoe. The upper runs from -w/2-.085 to w/2+.004.
        lip=.010/s.scale
        def outline(inset,height):
            p=rr(w/2-.0035+lip-inset,w/2+.0445+lip-inset,.049-inset,z+height,5 if s.light else 10)[:-1]
            p[:,1]-=.0405
            return p
        rings=[outline(i,h) for i,h in [(.006,0),(.002,.002),(0,.006),(0,.021),(.002,.027),(.006,.031)]]
        n=len(rings[0]); ix=np.arange(n); next_ix=(ix+1)%n; m=n*len(rings)
        p=np.vstack(rings+[[rings[0].mean(0),rings[-1].mean(0)]])
        f=np.r_[grid(len(rings),n,True)[:,::-1],np.c_[next_ix,ix,ix*0+m],np.c_[ix+m-n,next_ix+m-n,ix*0+m+1]]
        s.put(j,sole,p,smooth(p,f),f)
        if not s.light:
            s.ring(j,sole,np.vstack([rings[4],rings[4][0]]),.003,6)
            for i in range(7):
                s.rb(j,sole,(.010,.006,.014),.002,((i-3)*w*.106,-w*.5-.085-lip+.001,z+.013),4)
    def leg_(s,k,style='long',mat='pants',cuff='cuff',skin='skin',amp=.013,shoe=.10,st=(.7,.7,2.2),z0=None,flare=0.):
        g=-1 if k=='R' else 1; w=s.lw; K=s.knee; j,js='leg'+k,'shin'+k; z=(-(s.legh-K) if z0 is None else z0); sd=g*3+40+s.sd; q=s.n
        if style=='long': # trousers
            L=-z-.026-shoe-.012; fl=fold(amp,8,sd,st); s.two(j,js,mat,w,w+.008,.02,-K,-K-L,.036,(lambda p,m:fl(p,m)+np.c_[p[:,:2]*flare*np.maximum(0,-p[:,2:]/.15)**2,np.zeros(len(p))]) if flare else fl)
            if cuff: s.rb(js,cuff,(w+.026,w+.034,.075),.022,(0,0,-L+.030),max(4 if s.light else 10,q-6),fold(.006,12,sd)); s.stitch(js,rr(w/2+.0145,w/2+.0185,.022,-L+.056,4))
        else: # shorts or bare
            if style=='shorts': h=K*.86; s.rb(j,mat,(w+.004,w+.012,h+.02),.034,(0,0,(.02-h)/2),q,fold(amp,8,sd,st)); s.rb(j,cuff or mat,(w+.018,w+.026,.04),.016,(0,0,-h+.012),max(4 if s.light else 10,q-6),fold(.005,12,sd)); s.two(j,js,skin,w-.026,w-.024,-.03,-K,-K+z+.03,.036)
            else: s.two(j,js,skin,w-.006,w-.004,.02,-K,-K+z+.03,.040)
    def foot(s,k,skin='skin',z0=None): # bare foot with five toes
        j='shin'+k; g=-1 if k=='R' else 1; z=-(s.legh-s.knee) if z0 is None else z0; w=s.lw-.020; s.rb(j,skin,(w,w+.05,.085),.036,(0,-.030,z+.0425),14); x=w/2; ws=[.062,.046,.043,.040,.036]; sc=(w-.012)/sum(ws)
        for i,t in enumerate(ws): t*=sc; x0=x-.006-sum(ws[:i])*sc-t/2; s.rb(j,skin,(t*.97,.075,.050-.004*i),.0165,(-g*x0,-w/2-.062+.007*i*(i>0),z+.0255-.002*i),6)
    def fringe(s,j,mat,P,d,n,ln=.02,wd=.0011,seed=1): rg=np.random.default_rng(seed); P=A(P,F); i=rg.random(n)*(len(P)-1); a=i.astype(int); q=P[a]+(P[a+1]-P[a])*(i-a)[:,None]; v=nrm(A(d,F)+rg.normal(0,.13,(n,3))); L=ln*rg.uniform(.75,1.2,(n,1)); S=np.stack([q+v*L*t+rg.normal(0,.05,(n,3))*L*t*t for t in(0,.4,1)],1); p,nn,f,_=ribbons(S,wd,seed=2); s.B(j).add(mat,p,nn,f)
    def attach(s,key,j,data,pos,rot=(0,0,0)): s.extra[key]=[j,data,[float(x) for x in pos],[float(x) for x in rot]]
    def save(s,share=None): # share: {joint: data name of another figure}
        s.mesh.update(share or {})
        for j,b in s.J.items(): b.save(s.name+'_'+j)
        json.dump(dict(joints=s.joints,mesh=s.mesh,points=s.pt,extra=s.extra,scale=s.scale,dims=dict(u=s.u,D=s.D,legh=s.legh,torh=s.torh,aw=s.aw,lw=s.lw,arm=s.arm,knee=s.knee,gap=s.gap,sx=s.sx,swing=s.swing)),open(DATA+s.name+'.rig.json','w'))
def torso(B,mat,g=.010,amp=.010,bl=None,n=30,r=.048,z0=0.,z1=None,sd=0,st=(1,1,1.6)): # body block with an optional belly (depth, height of its centre, half width, half height); B.front(x,z) = y of its front
    z1=B.torh if z1 is None else z1; c=(z0+z1)/2; fs=[fold(amp,7,B.sd+sd,st)]
    if bl: fs.append(lambda p,m:np.c_[np.zeros((len(p),1)),-bl[0]*np.exp(-np.abs(p[:,:1]/bl[2])**2.6-((p[:,2:]+c-bl[1])/bl[3])**2)*(p[:,1:2]<0),np.zeros((len(p),1))])
    B.rb('hip',mat,(2*B.u+g,B.D+g,z1-z0),r,(0,0,c),n,both(*fs)); B.bl=bl or getattr(B,'bl',None)
    B.front=lambda x,z,g=g:-(B.D+g)/2-(B.bl[0]*np.exp(-np.abs(np.asarray(x)/B.bl[2])**2.6-((np.asarray(z)-B.bl[1])/B.bl[3])**2) if B.bl else 0*np.asarray(z))
def skirt(B,mat,z0,z1,g0,g1,nf=9,amp=.012,trim=None,sd=1,n=216,trimr=.005,ex=4.2,front=True): # hanging part of a coat, robe or dress; legs move inside it
    u,h=B.u,B.D/2; L=z0-z1; bf=lambda z:(lambda b:b[0]*np.exp(-((z-b[1])/b[3])**2) if b and front else 0.)(getattr(B,'bl',None))
    def fn(p,m): a=np.arctan2(p[:,1]/h,p[:,0]/u); t=np.clip((z0-p[:,2])/L,0,1); w=(np.sin(a*nf+B.sd+sd)*.75+.6*pn(np.c_[a*nf*.55,t*.7,np.full(len(p),B.sd+sd*3.1)]))*amp*t**1.2; o=np.c_[m[:,:2]*w[:,None],np.zeros(len(p))]; o[:,1]-=np.where(p[:,1]<0,1,0)*np.exp(-np.abs(p[:,0]/(u*.72))**2.6)*np.vectorize(bf)(np.maximum(p[:,2],0))*(1-t*.55); return o
    t=np.linspace(0,1,11); rows=[(z0-L*x,u+g0+(g1-g0)*x**1.25,h+g0+(g1-g0)*x**1.25,5+(ex-5)*x) for x in t]; rows+=[(z1-.005,u+g1-.004,h+g1-.004,ex)]+[(z1+L*.0+x*L,u+g0+(g1-g0)*(1-x)**1.25-.011,h+g0+(g1-g0)*(1-x)**1.25-.011,ex) for x in(.02,.35,.8)]
    p,nn,f=loft(rows[::-1],n,fn); B.put('hip',mat,p,nn,f)
    if trim: i=(len(rows)-1-10)*n; B.ring('hip',trim,np.r_[p[i:i+n],p[i:i+1]],trimr,6)
    k=len(rows)-1
    i0=int(n*.75); B.sk=[p[(k-j)*n+i0] for j in range(11)]; B.swing=math.degrees(math.asin(min(.9,max(.12,(g1+.045)/max(.12,B.legh*.75))))) # legs may swing this far without leaving the skirt
