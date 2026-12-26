"""geo.py - plain numpy geometry: noise, shapes and the binary format that engine/stage.js loads. Part of blocky-cinema, MIT licence.

Every shape is a function that gives (points, normals, triangles). A Buf collects shapes with a material name each, Buf.save(name) writes
data/name.bin and data/name.json. Units are metres, x to the right, y away from the camera, z up.
    b=Buf(); b.add('wood',*boxg((1,.4,.05),.01),M=T(0,0,.7)); b.save('table')
"""
import numpy as np, math, json, os, random, time
DATA=(os.environ.get('BLOCKY_DATA') or os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','data')).replace('\\','/').rstrip('/')+'/'; os.makedirs(DATA,exist_ok=True)
A=np.array; F=np.float64
def nrm(v): v=np.asarray(v,F); return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)
def T(x,y,z): m=np.eye(4); m[:3,3]=(x,y,z); return m
def R(a,ax):
    c,s=math.cos(a),math.sin(a); m=np.eye(4); i,j={'X':(1,2),'Y':(2,0),'Z':(0,1)}[ax]; m[i,i]=c; m[j,j]=c; m[i,j]=-s; m[j,i]=s; return m
def Sc(x,y=None,z=None): return np.diag([x,x if y is None else y,x if z is None else z,1.])
def ap(m,p): p=np.asarray(p,F); return p@m[:3,:3].T+m[:3,3]
def dr(m,n): return nrm(np.asarray(n,F)@np.linalg.inv(m[:3,:3]))
def frame(d):
    d=nrm(d); h=A([0,0,1.]) if abs(d[2])<.9 else A([1.,0,0]); u=nrm(np.cross(h,d)); return u,np.cross(d,u),d
# ------------------------------------------------ noise
_r=np.random.default_rng(11); _P=_r.permutation(4096); _P=np.concatenate([_P,_P]); _G=nrm(_r.normal(size=(4096,3)))
def pn(p):
    p=np.asarray(p,F); s=p.shape[:-1]; p=p.reshape(-1,3); i=np.floor(p).astype(np.int64); f=p-i; w=f*f*f*(f*(f*6-15)+10); r=np.zeros(len(p)); i&=4095
    for dx in(0,1):
        for dy in(0,1):
            for dz in(0,1):
                g=_G[_P[_P[_P[(i[:,0]+dx)&4095]+((i[:,1]+dy)&4095)&4095]+((i[:,2]+dz)&4095)&4095]]; d=f-A([dx,dy,dz]); r+=(g*d).sum(1)*np.abs(1-dx-w[:,0])*np.abs(1-dy-w[:,1])*np.abs(1-dz-w[:,2])
    return (r*1.55).reshape(s)
def fbm(p,o=4,s=0.):
    p=np.asarray(p,F); return sum(pn(p*2**i+s+i*7.3)/2**i for i in range(o))
def vor(p):
    p=np.asarray(p,F); s=p.shape[:-1]; p=p.reshape(-1,3); i=np.floor(p).astype(np.int64); b=np.full(len(p),9.)
    for dx in(-1,0,1):
        for dy in(-1,0,1):
            for dz in(-1,0,1):
                c=i+A([dx,dy,dz]); h=_P[_P[_P[c[:,0]&4095]+(c[:,1]&4095)&4095]+(c[:,2]&4095)&4095]; o=(_G[h]*.5+.5)+c; b=np.minimum(b,((o-p)**2).sum(1))
    return np.sqrt(b).reshape(s)
# ------------------------------------------------ mesh buffer
class Buf:
    def __init__(s): s.p=[];s.n=[];s.u=[];s.i=[];s.m=[];s.t=[];s.o=0;s.names=[];s.r=[]
    def add(s,mat,p,n,f,uv=None,tint=128,M=None,ref=None):
        p=np.asarray(p,F).reshape(-1,3); n=np.asarray(n,F).reshape(-1,3); f=np.asarray(f,np.int64).reshape(-1,3)
        if M is not None: n=dr(M,n); p=ap(M,p); f=f if np.linalg.det(M[:3,:3])>0 else f[:,::-1]
        if mat not in s.names: s.names.append(mat)
        s.p.append(p.astype(np.float32)); s.n.append(n.astype(np.float32)); s.u.append(np.zeros((len(p),2),np.float32) if uv is None else np.asarray(uv,np.float32).reshape(-1,2)); s.i.append((f+s.o).astype(np.uint32)); s.m.append(np.full(len(f),s.names.index(mat),np.uint8)); s.t.append(np.broadcast_to(np.asarray(tint,np.uint8),(len(f),)).copy()); s.o+=len(p)
        if ref is not None: s.r.append(np.asarray(ref,np.float32).reshape(-1,3))
    def save(s,name):
        P,N,U_,I,M_,T_=[np.concatenate(a) for a in(s.p,s.n,s.u,s.i,s.m,s.t)]; ref=np.concatenate(s.r) if s.r else None
        fn=np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]); ok=np.linalg.norm(fn,axis=1)>1e-13; I,M_,T_=I[ok],M_[ok],T_[ok]; pad=lambda b:b+b'\0'*(-len(b)%4)
        with open(DATA+name+'.bin.part','wb') as f:
            for a in(P,N,U_,I): f.write(a.tobytes())
            f.write(pad(M_.tobytes())); f.write(pad(T_.tobytes())); 
            if ref is not None: f.write(ref.tobytes())
        os.replace(DATA+name+'.bin.part',DATA+name+'.bin')   # a page that loads right now never sees half a file
        json.dump(dict(stamp=int(time.time()*1000),nv=len(P),nt=len(I),mats=s.names,ref=ref is not None,min=P.min(0).tolist(),max=P.max(0).tolist()),open(DATA+name+'.json','w')); print(name,'verts',len(P),'tris',len(I),'mats',len(s.names)); return P,N,I
def smooth(p,f):
    p=np.asarray(p,F); f=np.asarray(f,np.int64); k=np.round(p,5); _,inv=np.unique(k,axis=0,return_inverse=True); inv=inv.ravel(); c=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]); n=np.zeros((inv.max()+1,3))
    for j in range(3): np.add.at(n,inv[f[:,j]],c)
    return nrm(n)[inv]
def quads(q): q=np.asarray(q,np.int64).reshape(-1,4); return np.concatenate([q[:,[0,1,2]],q[:,[0,2,3]]])
def grid(nu,nv,closed_v=False): # index quads of a (nu x nv) lattice, u major
    i,j=np.meshgrid(np.arange(nu-1),np.arange(nv if closed_v else nv-1),indexing='ij'); j2=(j+1)%nv; return quads(np.stack([i*nv+j,(i+1)*nv+j,(i+1)*nv+j2,i*nv+j2],-1))
# ------------------------------------------------ shapes, all return p,n,f
_cs=A([[i,j,k] for k in(-1,1) for j in(-1,1) for i in(-1,1)],F)
def _boxtopo():
    ix=lambda c,a:c*3+a; f=[]
    cid=lambda s:int((s[0]>0)+2*(s[1]>0)+4*(s[2]>0))
    for a in range(3):
        u,v=(a+1)%3,(a+2)%3
        for s in(-1,1):
            q=[]
            for su,sv in((-1,-1),(1,-1),(1,1),(-1,1)): c=[0,0,0]; c[a]=s;c[u]=su;c[v]=sv; q.append(ix(cid(c),a))
            f.append(q if s>0 else q[::-1])
    e=[]
    for a in range(3):   # edges along axis a join faces u and v
        u,v=(a+1)%3,(a+2)%3
        for su in(-1,1):
            for sv in(-1,1):
                c0=[0,0,0];c1=[0,0,0]; c0[a]=-1;c1[a]=1
                for c in(c0,c1): c[u]=su;c[v]=sv
                q=[ix(cid(c0),u),ix(cid(c1),u),ix(cid(c1),v),ix(cid(c0),v)]; e.append(q if su*sv<0 else q[::-1])
    t=[]
    for c in range(8): s=_cs[c]; q=[ix(c,0),ix(c,1),ix(c,2)]; t.append(q if s.prod()>0 else q[::-1])
    return np.concatenate([quads(f),quads(e),A(t)])
_bf=_boxtopo()
def boxg(size,b=.018):
    h=np.asarray(size,F)/2; b=min(b,h.min()*.45); p=np.zeros((24,3)); n=np.zeros((24,3))
    for c in range(8):
        for a in range(3): q=_cs[c]*(h-b); q[a]=_cs[c][a]*h[a]; p[c*3+a]=q; n[c*3+a][a]=_cs[c][a]
    return p,n,_bf
# make sure every bevel triangle faces outwards
_p,_n,_=boxg((1,1,1),.1); _fn=np.cross(_p[_bf[:,1]]-_p[_bf[:,0]],_p[_bf[:,2]]-_p[_bf[:,0]]); _w=(_fn*_p[_bf].mean(1)).sum(1)<0; _bf[_w]=_bf[_w][:,::-1]
def lathe(prof,n=24,cap=True,sharp=.7): # prof: (r,z) from bottom to top; hard corners are split
    pr=A(prof,F); seg=nrm(np.diff(pr,axis=0)); sn=np.c_[seg[:,1],-seg[:,0]]; R_=[];N_=[];cut=[]
    for i in range(len(pr)):
        a=sn[max(0,i-1)]; b=sn[min(len(sn)-1,i)]
        if a@b<sharp: R_+=[pr[i],pr[i]];N_+=[a,b];cut.append(len(R_)-2)
        else: R_.append(pr[i]);N_.append(nrm(a+b))
    R_,N_=A(R_),A(N_); th=np.arange(n)/n*2*np.pi; c,s=np.cos(th),np.sin(th); p=np.stack([R_[:,0,None]*c,R_[:,0,None]*s,np.repeat(R_[:,1,None],n,1)],-1).reshape(-1,3); q=np.stack([N_[:,0,None]*c,N_[:,0,None]*s,np.repeat(N_[:,1,None],n,1)],-1).reshape(-1,3); f=grid(len(R_),n,True)[:,::-1]; k=np.arange(len(f)); row=np.tile(np.repeat(np.arange(len(R_)-1),n),2); f=f[~np.isin(row,cut)]
    if cap:
        for e,z in((0,-1),(len(pr)-1,1)):
            if pr[e][0]>1e-6: o=len(p); p=np.r_[p,np.c_[pr[e][0]*c,pr[e][0]*s,np.full(n,pr[e][1])]]; q=np.r_[q,np.tile([[0,0,z]],(n,1))]; t=np.c_[np.zeros(n-2,int),np.arange(1,n-1),np.arange(2,n)]+o; f=np.r_[f,t if z>0 else t[:,::-1]]
    return p,q,f
def along(a,b): # matrix that carries +z to a->b, origin at a
    a,b=A(a,F),A(b,F); u,w,d=frame(b-a); m=np.eye(4); m[:3,0]=u;m[:3,1]=w;m[:3,2]=d;m[:3,3]=a; return m,np.linalg.norm(b-a)
def cylg(a,b,r,r2=None,n=14,bev=0): m,L=along(a,b); r2=r if r2 is None else r2; p,q,f=lathe([(r,0),(r2,L)],n); return ap(m,p),q@m[:3,:3].T,f
def tube(path,rad,n=8,cap=True): # path k x 3, rad scalar or k
    P=A(path,F); k=len(P); r=np.broadcast_to(np.asarray(rad,F),(k,)); t=nrm(np.gradient(P,axis=0)); u=[frame(t[0])[0]]
    for i in range(1,k): v=u[-1]-t[i]*(u[-1]@t[i]); u.append(nrm(v))
    u=A(u); w=np.cross(t,u); th=np.arange(n)/n*2*np.pi; d=u[:,None]*np.cos(th)[None,:,None]+w[:,None]*np.sin(th)[None,:,None]; p=(P[:,None]+d*r[:,None,None]).reshape(-1,3); f=grid(k,n,True)[:,::-1]; q=d.reshape(-1,3)
    if cap:
        for e,s in((0,-1),(k-1,1)): o=len(p); p=np.r_[p,[P[e]+t[e]*s*r[e]*.5]]; q=np.r_[q,[t[e]*s]]; i=np.arange(n)+e*n; j=(np.arange(n)+1)%n+e*n; c=np.full(n,o); f=np.r_[f,np.c_[i,j,c] if s>0 else np.c_[j,i,c]]
    return p,q,f
def dome(s,rings=4,n=12,e=.5):
    t=np.arange(n)/n*2*np.pi; a=np.linspace(0,np.pi/2,rings+1); x,y=np.cos(t),np.sin(t); ca=np.maximum(0,np.cos(a))**.6; p=np.stack([s[0]/2*np.sign(x)*np.abs(x)**e*ca[:,None],s[1]/2*np.sign(y)*np.abs(y)**e*ca[:,None],np.repeat(s[2]*np.sin(a)[:,None]**.8,n,1)],-1).reshape(-1,3); f=grid(rings+1,n,True)[:,::-1]; return p,smooth(p,f),f
def rbox(size,r,n=14,fn=None): # rounded box with a dense, displaceable surface
    h=A(size,F)/2; ps=[];fs=[];o=0
    def g(L): e=max(.02,1-r/L); return L*np.concatenate([np.linspace(-1,-e,5)[:-1],np.linspace(-e,e,n+1),np.linspace(e,1,5)[1:]])
    for ax in range(3):
        u,w=(ax+1)%3,(ax+2)%3; U,W=g(h[u]),g(h[w])
        for s in(-1,1):
            q=np.zeros((len(U),len(W),3)); q[...,ax]=s*h[ax]; q[...,u]=U[:,None]; q[...,w]=W[None]; f=grid(len(U),len(W)); ps.append(q.reshape(-1,3)); fs.append((f if s>0 else f[:,::-1])+o); o+=len(U)*len(W)
    p=np.concatenate(ps); f=np.concatenate(fs); c=np.clip(p,-(h-r),h-r); d=p-c; l=np.linalg.norm(d,axis=1,keepdims=True); m=d/np.maximum(l,1e-9); p=np.where(l>1e-9,c+m*r,p)
    if fn is not None: p=p+fn(p,m)
    return p,smooth(p,f),f
def ribbons(P,w,up=None,seed=0): # P: N x K x 3 strands -> flat tapered blades (N*(2K-3) triangles)
    N,K=P.shape[:2]; rg=np.random.default_rng(seed); t=nrm(np.gradient(P,axis=1)); s=nrm(np.cross(t,nrm(rg.normal(size=(N,1,3))))); wd=(np.asarray(w).reshape(-1,1,1) if np.ndim(w) else w)*(1-np.linspace(0,1,K)**2.2*.93)[None,:,None]; a=P-s*wd; b=P+s*wd; n=np.cross(s,t); n=nrm(n*np.sign((n*(A([0,0,1.]) if up is None else up)).sum(-1,keepdims=True)+1e-9)); p=np.stack([a,b],2).reshape(-1,3); q=np.stack([nrm(n-s*.5),nrm(n+s*.5)],2).reshape(-1,3); k=np.arange(K-1); base=(np.arange(N)[:,None]*2*K+k[None]*2).ravel(); f=quads(np.c_[base,base+1,base+3,base+2]); return p,q,f,np.tile(np.repeat(np.arange(N),K-1),2)
