// Path tracer for three.js scenes (WebGPU compute). One dispatch = one sample per pixel for one tile.
// what this scene uses: pt.js sets these when it builds the program, so that unused features cost nothing
override LAMPS:bool=true; override WINS:bool=true; override CLEAR:bool=true; override SKY2:bool=true; override SUN:bool=true;
const PI=3.14159265359; const LEAF=0x80000000u; const INF=1e9;
struct Cam{p:vec4f,r:vec4f,u:vec4f,f:vec4f};           // p.w tan(half height) | r.w lens radius | u.w focus distance | f.w aspect
struct Lamp{p:vec4f,u:vec4f,v:vec4f,c:vec4f};        // p.w type 0 ball 1 panel 2 window to the sky | u, v half sides with their length (ball: u.w radius) | c light, w 1 = the camera does not see it
struct UB{a:Cam,b:Cam,res:vec4u,tile:vec4u,m:vec4u,sun:vec4f,sunc:vec4f,fog:vec4f,fogc:vec4f,env:vec4f,sky:vec4f,x:vec4f,t:vec4f,e2:vec4f,e3:vec4f,lamp:array<Lamp,12>}; // t: time, caustics, number of lamps, number of windows | e2: mix of the second sky, its turn, its strength, share of the sky table when there are windows
struct Node{a:vec4f,b:vec4f,c:vec4f,d:vec4u};
struct Tri{a:vec4f,b:vec4f,c:vec4f};
struct Attr{n0:u32,n1:u32,n2:u32,u0:u32,u1:u32,u2:u32,mat:u32,tint:u32};
struct Inst{w0:vec4f,w1:vec4f,w2:vec4f,o0:vec4f,o1:vec4f,o2:vec4f,pw0:vec4f,pw1:vec4f,pw2:vec4f,k:vec4u,q:vec4f}; // object->world, world->object, spare | k: root, first triangle, auxOffset, flags + first material * 256 | q: random, face id, ..
struct Mat{c1:vec4f,c2:vec4f,p:vec4f,q:vec4f};          // c1.w kind | c2.w ior/f0 | p rough metal scale bump | q coat sheen sss trans/emission
@group(0) @binding(0) var<uniform> U:UB;
@group(0) @binding(1) var<storage,read> nodes:array<Node>;
@group(0) @binding(2) var<storage,read> tris:array<Tri>;
@group(0) @binding(3) var<storage,read> attrs:array<Attr>;
@group(0) @binding(4) var<storage,read> insts:array<Inst>;
@group(0) @binding(5) var<storage,read> mats:array<Mat>;
@group(0) @binding(6) var<storage,read> aux:array<f32>;
@group(0) @binding(7) var<storage,read> cdf:array<f32>;
@group(0) @binding(8) var<storage,read_write> acc:array<vec4f>;   // 5 per pixel: surface light, albedo+hit, normal+depth, luminance moments, light in the air
@group(0) @binding(9) var envT:texture_2d_array<f32>;
@group(0) @binding(10) var smp:sampler;
@group(0) @binding(11) var faceT:texture_2d_array<f32>;
@group(0) @binding(12) var picT:texture_2d_array<f32>;
@group(0) @binding(14) var smpP:sampler;
@group(0) @binding(13) var<storage,read_write> st:array<vec4f>;   // paths in flight, 9 per pixel of the strip: origin+pdf | direction+dimension | throughput+state | t u v tri | light+instance | base+rough | metal f0 coat coatR | sheen sss trans normal | mfp+geometric normal
// ---------------------------------------------------------------- random numbers: shuffled Owen-scrambled Sobol pairs
fn hash(a:u32)->u32{var x=a;x^=x>>16u;x*=0x7feb352du;x^=x>>15u;x*=0x846ca68bu;x^=x>>16u;return x;}
fn hc(a:u32,b:u32)->u32{return a^(hash(b)+0x9e3779b9u+(a<<6u)+(a>>2u));}
fn lk(v:u32,s:u32)->u32{var x=v;x^=x*0x3d20adeau;x+=s;x*=(s>>16u)|1u;x^=x*0x05526c56u;x^=x*0x53a22864u;return x;}
fn owen(v:u32,s:u32)->u32{return reverseBits(lk(reverseBits(v),s));}
var<private> rs:u32; var<private> ri:u32; var<private> rd_:u32;
fn r2()->vec2f{rd_+=1u;let s=hc(rs,rd_);let i=owen(ri,s);let x=reverseBits(i);var y=0u;var v=0x80000000u;var k=i;loop{if(k==0u){break;}if((k&1u)!=0u){y^=v;}k>>=1u;v^=v>>1u;}
 return vec2f(f32(owen(x,hc(s,1u))>>8u),f32(owen(y,hc(s,2u))>>8u))*5.9604645e-8;}
fn r1()->f32{return r2().x;}
// ---------------------------------------------------------------- traversal
struct Hit{t:f32,u:f32,v:f32,tri:u32,inst:u32};
var<private> stk:array<u32,56>;
const NO=0xffffffffu; const LAMP=0xfffffffeu;
var<private> thr:vec3f; var<private> shk:u32;   // what clear things let through of a shadow ray | 0 light of the sky, 1 of the sun or a lamp
fn safeInv(d:vec3f)->vec3f{let e=1e-12;return vec3f(1.)/select(d,vec3f(e),abs(d)<vec3f(e));}
fn trace(ro0:vec3f,rd0:vec3f,tmax:f32,shadow:bool,only:u32)->Hit{
 var h=Hit(tmax,0.,0.,0xffffffffu,0u);var ro=ro0;var rd=rd0;var inv=safeInv(rd);var sp=0u;var cur=U.res.w;var ins=0xffffffffu;
 if(only!=0xffffffffu){let I=insts[only];ro=vec3f(dot(I.o0,vec4f(ro0,1.)),dot(I.o1,vec4f(ro0,1.)),dot(I.o2,vec4f(ro0,1.)));rd=vec3f(dot(I.o0.xyz,rd0),dot(I.o1.xyz,rd0),dot(I.o2.xyz,rd0));inv=safeInv(rd);cur=I.k.x;ins=only;}
 for(var it=0u;it<3000u;it++){
  if((cur&LEAF)==0u){let n=nodes[cur];
   let l0=(n.a.xyz-ro)*inv;let l1=(vec3f(n.a.w,n.b.xy)-ro)*inv;let r0=(vec3f(n.b.zw,n.c.x)-ro)*inv;let r1_=(n.c.yzw-ro)*inv;
   let lmn=min(l0,l1);let lmx=max(l0,l1);let rmn=min(r0,r1_);let rmx=max(r0,r1_);
   let ln=max(max(lmn.x,lmn.y),max(lmn.z,0.));let lf=min(min(lmx.x,lmx.y),min(lmx.z,h.t));let rn=max(max(rmn.x,rmn.y),max(rmn.z,0.));let rf=min(min(rmx.x,rmx.y),min(rmx.z,h.t));
   let hl=ln<=lf*1.0000004;let hr=rn<=rf*1.0000004;
   if(hl&&hr){if(ln<=rn){stk[sp]=n.d.y;cur=n.d.x;}else{stk[sp]=n.d.x;cur=n.d.y;}sp+=1u;continue;}
   if(hl){cur=n.d.x;continue;} if(hr){cur=n.d.y;continue;}
  }else if(ins==0xffffffffu){ // top level leaf: step into the instance
   let i=cur&0x7ffffffu;let I=insts[i];if(!(shadow&&(I.k.w&2u)!=0u)){
   ro=vec3f(dot(I.o0,vec4f(ro0,1.)),dot(I.o1,vec4f(ro0,1.)),dot(I.o2,vec4f(ro0,1.)));rd=vec3f(dot(I.o0.xyz,rd0),dot(I.o1.xyz,rd0),dot(I.o2.xyz,rd0));inv=safeInv(rd);ins=i;stk[sp]=0xffffffffu;sp+=1u;cur=I.k.x;continue;}
  }else{let c=(cur>>27u)&15u;let s=cur&0x7ffffffu;
   for(var i=s;i<s+c;i++){let T=tris[i];let e1=T.b.xyz;let e2=T.c.xyz;let p=cross(rd,e2);let det=dot(e1,p);if(abs(det)<1e-20){continue;}let id=1./det;let tv=ro-T.a.xyz;let u=dot(tv,p)*id;if(u<0.||u>1.){continue;}let q=cross(tv,e1);let v=dot(rd,q)*id;if(v<0.||u+v>1.){continue;}let t=dot(e2,q)*id;if(t>1e-5&&t<h.t){if(CLEAR&&shadow&&T.a.w>0.){through(i,ins,rd,t,ro0+rd0*t);if(max(thr.x,max(thr.y,thr.z))>.004){continue;}}h=Hit(t,u,v,i,ins);if(shadow){return h;}}}
  }
  loop{ if(sp==0u){return h;} sp-=1u;cur=stk[sp]; if(cur==0xffffffffu){ins=cur;ro=ro0;rd=rd0;inv=safeInv(rd);continue;} break; }
 }
 return h;}
fn vis(o:vec3f,d:vec3f,tm:f32,k:u32)->bool{thr=vec3f(1.);shk=k;return trace(o,d,tm,true,NO).tri==NO;}
// ---------------------------------------------------------------- noise
fn h3(p:vec3i)->u32{var x=(u32(p.x)*0x8da6b343u)^(u32(p.y)*0xd8163841u)^(u32(p.z)*0xcb1ab31fu);x^=x>>15u;x*=0x2c1b3c6du;x^=x>>12u;x*=0x297a2d39u;x^=x>>15u;return x;}
fn gr(p:vec3i,f:vec3f)->f32{let h=h3(p);let g=vec3f(f32(h&1023u),f32((h>>10u)&1023u),f32((h>>20u)&1023u))/511.5-1.;return dot(g,f);}
fn gn(p:vec3f)->f32{let i=vec3i(floor(p));let f=fract(p);let w=f*f*f*(f*(f*6.-15.)+10.);
 return 1.1*mix(mix(mix(gr(i,f),gr(i+vec3i(1,0,0),f-vec3f(1.,0.,0.)),w.x),mix(gr(i+vec3i(0,1,0),f-vec3f(0.,1.,0.)),gr(i+vec3i(1,1,0),f-vec3f(1.,1.,0.)),w.x),w.y),mix(mix(gr(i+vec3i(0,0,1),f-vec3f(0.,0.,1.)),gr(i+vec3i(1,0,1),f-vec3f(1.,0.,1.)),w.x),mix(gr(i+vec3i(0,1,1),f-vec3f(0.,1.,1.)),gr(i+vec3i(1,1,1),f-vec3f(1.)),w.x),w.y),w.z);}
fn fbm(p:vec3f,o:i32)->f32{var s=0.;var a=.5;var q=p;for(var i=0;i<o;i++){s+=a*gn(q);q=q*2.03+vec3f(17.1,3.7,9.2);a*=.5;}return s;}     // about -0.6..0.6
fn vor(p:vec3f)->vec3f{let i=vec3i(floor(p));let f=fract(p);var d1=9.;var d2=9.;var id=0u;for(var z=-1;z<=1;z++){for(var y=-1;y<=1;y++){for(var x=-1;x<=1;x++){let c=vec3i(x,y,z);let h=h3(i+c);let o=vec3f(c)+vec3f(f32(h&1023u),f32((h>>10u)&1023u),f32((h>>20u)&1023u))/1023.-f;let d=dot(o,o);if(d<d1){d2=d1;d1=d;id=h;}else if(d<d2){d2=d;}}}}return vec3f(sqrt(d1),sqrt(d2)-sqrt(d1),f32(id&0xffffu)/65535.);}
fn ss(a:f32,b:f32,x:f32)->f32{return smoothstep(a,b,x);}
var<private> gi:bool; var<private> M0:vec4f; var<private> M1:vec4f;   // rest-pose object with masks: redness forehead crowsfeet lips | beard lids hands ears
const EYE=vec3f(.0313,-.1218,1.6109);
// close-up human skin in metres: pores, cross hatching, folds, forehead lines, crow's feet, lip creases
fn skinH(p:vec3f)->f32{let w=vec3f(gn(p*31.),gn(p*31.+7.3),gn(p*31.+3.1));let v=vor(p*760.);let v2=vor(p*520.+w*2.5);var h=-ss(.40,.05,v.x)*.000042*(1.+M0.x*1.8-M0.w)-ss(.10,.0,v2.y)*.000014*(1.+M1.z)+fbm(p*vec3f(150.,150.,230.),4)*.00022+(abs(gn(p*420.+w*2.))+abs(gn(p*vec3f(640.,640.,310.)+w)))*.000050;
 let f=pow(.5+.5*cos((p.z-1.655)*560.+w.x*4.2+abs(p.x)*22.),5.);h-=M0.y*f*(.65+.5*gn(p*55.))*.00125;
 let c=vec2f(abs(p.x)-.046,p.z-1.611);let an=atan2(c.y,c.x);h-=M0.z*pow(.5+.5*cos(an*15.+w.y*3.5),5.)*ss(.002,.012,length(c))*.00075;
 let r=length(vec2f(abs(p.x)-EYE.x,(p.z-EYE.z)*1.15));h-=ss(.045,.018,r)*step(p.y,-.07)*pow(.5+.5*cos(r*1500.+w.z*4.),4.)*.00030*(1.-M0.x);
 h-=M0.w*pow(.5+.5*cos(p.x*1900.+w.x*5.),3.)*.00028;h-=M1.z*(pow(.5+.5*cos(p.x*1250.+w.x*5.+w.y*3.),5.)*.00010*(.5+gn(p*45.)));h+=M1.z*fbm(p*42.,3)*.0011;return h;}
fn cable(q:vec2f)->f32{let x=(fract(q.x/.092)-.5)*.092/.021;if(abs(x)>1.3){return 0.;}let a=.52*sin(q.y*98.);let d1=(x-a)/.56;let d2=(x+a)/.56;let k=cos(q.y*98.);let h1=sqrt(max(0.,1.-d1*d1))*(.80+.20*k);let h2=sqrt(max(0.,1.-d2*d2))*(.80-.20*k);return max(h1,h2);}
// the same knit for a camera that is very near (material parameter w below zero): every stitch is a leaf of yarn that lies over the next one, twisted from plies
fn yarn(q:vec2f)->f32{let fx=fract(q.x)-.5;let e=(abs(fx)-.25)/.25;let fy=fract(q.y+abs(fx)*1.25)-.5;var h=0.;for(var j=-1;j<2;j++){let v=(fy-f32(j))/.80;let t=1.-v*v;if(t>0.){let b=e/(.42+.62*sqrt(t));let k=1.-b*b;if(k>0.){let ply=abs(sin(PI*((fy-f32(j))*2.1+e*.62)));h=max(h,k*(.42+.58*t)*(.80+.20*sqrt(ply))+.16*v*k);}}}return h;}
fn clothH(kind:i32,q:vec2f,p:vec3f,w_:f32)->f32{let w=abs(w_);if(kind==23){return weave(q*w)*.00010+fbm(p*600.,2)*.00006;}
 if(w_<0.){let c=cable(q);let g=(fract(q.x/.092)-.5)*.092/.021;let purl=ss(1.0,1.15,abs(g))*ss(1.9,1.75,abs(g));return yarn(q*vec2f(w,w*1.18)+vec2f(c*.3,0.))*(.00105-.00045*purl)+c*.0042-purl*.0012+fbm(p*700.,3)*.00016+fbm(p*vec3f(2600.),2)*.00007;}
 let c=cable(q);let g=(fract(q.x/.092)-.5)*.092/.021;let purl=ss(1.0,1.15,abs(g))*ss(1.9,1.75,abs(g));return knit(q*vec2f(w,w*1.18)+vec2f(c*.3,0.))*(.00135-.0006*purl)+c*.0042-purl*.0012+fbm(p*700.,3)*.00045+fbm(p*2200.,2)*.00012;}
fn weave(p:vec2f)->f32{let a=sin(p.x*PI)*sin(p.y*PI);return .5+.5*a;}
// ---------------------------------------------------------------- surface
struct S{base:vec3f,rough:f32,metal:f32,f0:f32,coat:f32,coatR:f32,sheen:f32,sss:f32,trans:f32,emi:vec3f,N:vec3f,mfp:vec3f,aniso:f32};
struct G{p:vec3f,n:vec3f,uv:vec2f,rnd:f32,tint:f32,lod:f32};
fn triUV(p:vec3f,n:vec3f)->vec2f{let a=abs(n);if(a.z>a.x&&a.z>a.y){return p.xy;}if(a.x>a.y){return p.yz;}return p.xz;}
// stocking stitch: height of a knitted surface; u across the wales, v along them
fn knit(q:vec2f)->f32{let c=floor(q.x);let fx=fract(q.x)-.5;let s=sign(fx);let y=q.y+abs(fx)*1.25;let fy=fract(y)-.5;let e=(abs(fx)-.25)/.25;let k=1.-e*e;let r=1.-pow(abs(fy)*2.,3.);return sqrt(max(0.,k))*(.35+.65*sqrt(max(0.,r)));}
fn height(kind:i32,g:G,M:Mat)->f32{let s=M.p.z;let p=g.p*s;
 switch(kind){
  case 1:{return fbm(p*1.1,5)*1.0+fbm(p*14.,3)*.35+max(0.,fbm(p*vec3f(2.,2.,2.),3)-.12)*.8;}                     // lime plaster
  case 2:{return fbm(p*vec3f(24.,24.,3.),3)*.6+fbm(p*9.,3)*.3;}                                                      // brushed paint
  case 3:{return fbm(p*vec3f(20.,20.,2.6)+vec3f(g.tint*40.),5);}                                                     // wood along z
  case 4:{return fbm(p*3.2+vec3f(g.tint*50.),4)*.7+fbm(p*24.,3)*.5;}                                                 // clay
  case 5:{let v=vor(p*7.+vec3f(g.tint*30.));return fbm(p*5.+vec3f(g.tint*30.),5)*1.2-ss(.35,.0,v.x)*.12;}             // stone
  case 7:{return fbm(p*12.,4);}
  case 8:{let q=triUV(g.p,g.n)*vec2f(M.q.w,M.q.w*1.18);return knit(q)*.9+fbm(g.p*s*3.,3)*1.2;}                        // knitted cloth
  case 9:{let q=triUV(g.p,g.n);let r=abs(sin(q.x*M.q.w*PI));return pow(r,.55)*.85+.14*sin(q.y*M.q.w*22.)*r+fbm(p*3.5,3)*1.4+fbm(g.p*420.,2)*.3;} // corduroy
  case 10,11:{return fbm(p*38.,3)*.5+fbm(p*9.,2)*.4;}                                                                // moulded vinyl skin
  case 12:{return fbm(p*8.,3);}
  case 15:{return skinH(g.p);}
  case 16:{return fbm(p*vec3f(1.,1.,.05),4);}
  case 25:{return fbm(p*70.,3)*.7+fbm(p*9.,2)*.5;}                                                                   // paper
  case 20:{let q=triUV(g.p,g.n)*vec2f(4.6,12.);let r=floor(q.y);let f=fract(vec2f(q.x+.5*(r-2.*floor(r/2.)),q.y));let e=min(min(f.x,1.-f.x)*2.6,min(f.y,1.-f.y));return ss(.03,.12,e)*1.1+fbm(g.p*18.,4)*.5;}
  default:{return fbm(p*6.,3)*.6;}
 }}
fn bumpN(kind:i32,g:G,M:Mat,N:vec3f,d:f32)->vec3f{ // d: size of the finite difference in object units
 let e=max(d,select(.0004,.00005,gi));let t=normalize(select(cross(N,vec3f(0.,0.,1.)),cross(N,vec3f(0.,1.,0.)),abs(N.z)>.9));let b=cross(N,t);var q=g;var hh=vec3f(0.);for(var k=0;k<3;k++){q.p=g.p+select(vec3f(0.),t*e,k==1)+select(vec3f(0.),b*e,k==2);let x=height(kind,q,M);if(k==0){hh.x=x;}else if(k==1){hh.y=x;}else{hh.z=x;}}
 return normalize(N-(t*(hh.y-hh.x)+b*(hh.z-hh.x))*M.p.w/e);}
fn lin(c:vec3f)->vec3f{return pow(c,vec3f(2.2));}
fn surface(mi:u32,g0:G,N0:vec3f,Ng:vec3f,detail:f32,inst:u32,depth:u32)->S{ // all in object space
 let M=mats[mi];let kind=i32(M.c1.w);var g=g0;var s:S;s.base=M.c1.rgb;s.rough=M.p.x;s.metal=M.p.y;s.f0=M.c2.w;s.coat=M.q.x;s.coatR=.06;s.sheen=M.q.y;s.sss=M.q.z;s.N=N0;s.mfp=vec3f(1.);
 let p=g.p*M.p.z;let c1=M.c1.rgb;let c2=M.c2.rgb;let hi=depth<2u;
 switch(kind){
  case 1:{let a=fbm(p*1.1,5);let st=fbm(p*vec3f(6.,6.,.8),4);var c=mix(c1,c2,ss(-.18,.22,a));c=mix(c,c*vec3f(.62,.55,.45),ss(.08,.34,st)*.55);let w=ss(1.1,.1,g.p.z)*ss(-.25,.2,fbm(p*2.6,4));c=mix(c,c*vec3f(.55,.52,.44),w*.6);s.base=c;}
  case 2:{let a=fbm(p*9.,5);let wear=ss(.20,.27,a);s.base=mix(c1*(1.+.12*fbm(p*2.,3)),vec3f(.16,.09,.045),wear*.75);s.rough=mix(M.p.x,.8,wear);}
  case 3:{let r=fbm(p*vec3f(20.,20.,2.6)+vec3f(g.tint*40.),5);s.base=mix(c1,c2,ss(-.2,.25,r))*(.75+.5*g.tint);s.rough=M.p.x+.12*r;}
  case 4:{let a=fbm(p*3.2+vec3f(g.tint*50.),4);let l=fbm(p*1.3+vec3f(5.),4);var c=mix(c1,c2,ss(-.2,.25,a))*(.72+.55*g.tint);c=mix(c,vec3f(.23,.25,.12),ss(.16,.34,l)*.55);s.base=c;}
  case 5:{let a=fbm(p*6.+vec3f(g.tint*30.),5);s.base=mix(c1,c2,ss(-.25,.25,a))*(.66+.62*g.tint);s.rough=M.p.x+.25*a;}
  case 6:{ // a cut through ground: sponge-like earth, chalk layer, turf on top. uv.x = icing, uv.y = turf
   let n1=fbm(p*1.3,6);let n2=fbm(p*9.,5);let l=ss(.44,.56,g.uv.x+n2*.22);let t=ss(.42,.58,g.uv.y+n2*.35);var sp=mix(vec3f(.46,.20,.055),vec3f(.205,.072,.022),ss(-.22,.26,n1));let v=vor(p*3.1);sp=mix(sp,vec3f(.07,.022,.008),ss(.30,.10,v.x)*.7);let v2=vor(p*2.3+vec3f(4.));let st=ss(.17,.13,v2.x)*ss(.0,.05,gn(p*.9));sp=mix(sp,vec3f(.60,.44,.29),st);
   var ic=mix(vec3f(.93,.86,.72),vec3f(.80,.62,.42),ss(-.1,.4,n1)*.7);let tf=mix(vec3f(.075,.032,.014),vec3f(.08,.19,.03),ss(.0,.15,n2));s.base=mix(mix(sp,ic,l),tf,t);s.rough=mix(.92,.5,l*(1.-t));s.coat=.45*l*(1.-t);s.coatR=.24;s.sss=0.;
   if(hi){let e=max(.003,detail);let T=normalize(cross(N0,vec3f(.3,.2,.9)));let B=cross(N0,T);let am=mix(1.,.035,l);let H0=vec3f(n2,fbm(p*38.,2),0.);let h1=vec2f(fbm((p+T*e)*9.,5)-n2,fbm((p+B*e)*9.,5)-n2)*.10*am+vec2f(fbm((p+T*e)*38.,2)-H0.y,fbm((p+B*e)*38.,2)-H0.y)*.03*mix(1.,.03,l);s.N=normalize(N0-(T*h1.x+B*h1.y)/e);}
   return s;}
  case 7:{let a=fbm(p*.8,5);let soil=ss(.18,-.06,abs(g.p.x)-1.78);s.base=mix(mix(c1,c2,ss(-.2,.25,a)),vec3f(.13,.075,.035),soil);}
  case 8:{if(gi){let near_=M.q.w<0.;let h=clothH(8,g.uv,g.p,M.q.w);let q=g.uv*vec2f(abs(M.q.w),abs(M.q.w)*1.18);let tw=fbm(g.p*vec3f(900.),2);var c=mix(c1,c2,ss(-.2,.25,fbm(g.p*11.,4)+.25*(f32(h3(vec3i(vec3f(floor(q),3.)))&255u)/255.-.5)));c*=1.+.5*tw;s.base=c*mix(.22,1.12,ss(-.0004,select(.0032,.0021,near_),h));s.f0=.03;return s;}
let q=triUV(g.p,g.n)*vec2f(M.q.w,M.q.w*1.18);let k=knit(q);var c=c1;if(M.c2.w<-.5){let f=fract((g.p.z+5.)*15.5);c=mix(c1,c2,ss(.47,.50,f)-ss(.97,1.,f));}c*=1.+.22*fbm(g.p*9.,3)+.10*(f32(h3(vec3i(vec3f(floor(q),1.)))&255u)/255.-.5);s.base=c*mix(.30,1.06,ss(.05,.75,k));s.f0=.035;}
  case 9:{let q=triUV(g.p,g.n);let r=abs(sin(q.x*M.q.w*PI));let w=fbm(g.p*3.5,4);var c=mix(c1,c2,ss(-.1,.3,w));s.base=c*mix(.34,1.08,ss(.05,.8,r))*(1.+.35*fbm(g.p*300.,2));s.f0=.035;}
  case 10:{s.mfp=vec3f(1.,.42,.26)*M.q.w;s.base=c1*(1.+.05*fbm(p*4.,3));}
  case 11:{ // head: the drawn face is a printed, slightly glossy layer on warm vinyl
   s.mfp=vec3f(1.,.42,.26)*M.q.w;s.base=c1*(1.+.05*fbm(p*4.,3));if(g.p.y<-.05){let uv=vec2f(g.p.x/.40+.5,.5-g.p.z/.40);if(all(uv>vec2f(0.))&&all(uv<vec2f(1.))){let t=textureSampleLevel(faceT,smp,uv,i32(insts[inst].q.y),0.);s.base=mix(s.base,lin(t.rgb),t.a);s.sss=s.sss*(1.-t.a);s.coat=mix(s.coat,.35,t.a);s.coatR=mix(s.coatR,.2,t.a);}}
   let bl=exp(-dot((vec2f(abs(g.p.x)-.125,g.p.z+.035))/vec2f(.045,.030),(vec2f(abs(g.p.x)-.125,g.p.z+.035))/vec2f(.045,.030)))*step(g.p.y,-.05);s.base=mix(s.base,s.base*vec3f(1.05,.62,.58),bl*.55);}
  case 12:{var v=.65+.7*g.tint;if(M.p.z>.4&&M.p.z<.6){v*=.62+.75*g.rnd;}s.base=mix(c1,c2,ss(-.2,.2,fbm(p*2.6,2)))*v;s.trans=M.q.w;s.rough=M.p.x;}
  case 13:{ // window glass over a dim room with a curtain
   let q=triUV(g.p,g.n);let w=fbm(vec3f(q*.35+g.rnd*30.,g.tint*9.),2);s.base=mix(c1,c2,ss(-.1,.3,w));s.coat=1.;s.coatR=.015;s.rough=.35;s.emi=c2*M.q.w*(.55+.9*fbm(vec3f(q*1.6,3.),3));s.N=normalize(N0+.012*vec3f(gn(g.p*2.3),gn(g.p*2.3+7.),gn(g.p*2.3+13.)));}
  case 14:{ // brushed and slightly used steel
   let b=fbm(p*vec3f(60.,60.,1.4),4);let w=fbm(p*.9,4);s.rough=clamp(M.p.x+.04*b+.06*ss(.05,.4,w),.05,.6);s.base=c1*(1.-.12*ss(.1,.4,w));s.aniso=.0;let e=.05/M.p.z;let T=normalize(cross(N0,vec3f(0.,0.,1.)));s.N=normalize(N0+T*b*M.p.w+.030*vec3f(gn(p*.9),gn(p*.9+7.),gn(p*.9+13.)));}
  case 15:{ // close-up human skin, all from the rest pose
   let q=g.p;let a=fbm(q*38.,4);let b=fbm(q*140.,3);var c=c1*(1.+.16*a+.10*b);c=mix(c,vec3f(.70,.40,.24),ss(-.1,.35,fbm(q*22.+5.,4))*.30);c=mix(c,c2,clamp(M0.x*(.50+.35*a),0.,.8));
   let cap=ss(.030,.0,abs(fbm(q*120.+9.,4)))*ss(-.05,.2,gn(q*60.));c=mix(c,vec3f(.42,.045,.04),cap*M0.x*.38);let v=vor(q*52.);let sp=step(.74,v.z)*ss(.34,.20,v.x+b*.25);c=mix(c,c*vec3f(.50,.36,.26),sp*(.55+.3*M1.z)*(1.-M0.w)*(1.-M0.x*.7));
   c=mix(c,c*vec3f(.80,.82,.86),M1.x*.42);c=mix(c,vec3f(.50,.17,.13)*(1.+.3*b),M0.w*.72);c=mix(c,vec3f(.56,.20,.15),M1.y*.42);c=mix(c,c*vec3f(1.04,.74,.68),M1.w*.5);let h=skinH(q);c*=mix(vec3f(.70,.52,.45),vec3f(1.),ss(-.0011,-.00008,h));
   s.base=c;s.rough=M.p.x+.10*a+.05*b-.10*M0.x-.07*M0.y-.10*M0.w+.05*M1.z;s.mfp=vec3f(1.,.37,.21)*M.q.w;s.f0=.028;s.coatR=.30;s.coat=M.q.x*(.4+.9*M0.x+.8*M0.y+M0.w);}
  case 17:{s.base=mix(c1,c2,g.tint);}
  case 18:{ // far fields seen through the air
   let v=vor(vec3f(g.p.xy/130.,0.5));let c=array<vec3f,4>(vec3f(.16,.33,.05),vec3f(.28,.44,.075),vec3f(.53,.46,.10),vec3f(.11,.25,.042));var f=c[u32(v.z*3.999)];f=mix(f,mix(vec3f(.11,.26,.04),vec3f(.32,.49,.09),ss(-.2,.25,fbm(g.p/40.,5))),.4);let row=sin((g.p.x*cos(v.z*20.)+g.p.y*sin(v.z*20.))*1.1);f*=1.+.10*row;s.base=mix(vec3f(.045,.13,.022),f,ss(.02,.05,v.y));}
  case 19:{ // striped party paper
   let st=fract(g.uv.x*7.+g.uv.y*2.2);var c=vec3f(.92,.81,.62);if(st<.36){c=c1;}else if(st>.5&&st<.86){c=c2;}let w=fbm(p*3.,5);s.base=mix(c,vec3f(.40,.25,.13),ss(.05,.4,w)*.35);}
  case 20:{let q=triUV(g.p,g.n)*vec2f(4.6,12.);let r=floor(q.y);let qq=vec2f(q.x+.5*(r-2.*floor(r/2.)),q.y);let f=fract(qq);let e=min(min(f.x,1.-f.x)*2.6,min(f.y,1.-f.y));let id=f32(h3(vec3i(vec3f(floor(qq),2.)))&255u)/255.;s.base=mix(vec3f(.55,.45,.34),mix(c1,c2,id)*(.8+.4*fbm(p*8.,3)+.2*id),ss(.05,.09,e));}
  case 21:{ // carved locks: strands run along uv.x
   let a=fbm(vec3f(g.uv.x*2.2,g.uv.y*34.,g.tint*20.),4);let b=fbm(vec3f(g.uv.x*3.,g.uv.y*120.,g.tint*31.),2);s.base=mix(c2,c1,ss(-.25,.28,a))*(.82+.36*g.tint);let T=normalize(cross(N0,vec3f(.21,.93,.3)));let e=.012;let a1=fbm(vec3f(g.uv.x*2.2,(g.uv.y+e)*34.,g.tint*20.),4);let b1=fbm(vec3f(g.uv.x*3.,(g.uv.y+e*.3)*120.,g.tint*31.),2);if(hi){let B=normalize(cross(N0,vec3f(g.n.y,-g.n.x,.2)));s.N=normalize(N0-T*((a1-a)*1.1+(b1-b)*.5)*M.p.w);}s.rough=M.p.x+.12*b;}
  case 22:{ // wet human eyeball: uv = disc coordinates, wet
   let r=length(g.uv);let an=atan2(g.uv.y,g.uv.x);let fr=fbm(vec3f(cos(an)*4.,sin(an)*4.,r*1.7),5);let k=r+fr*.13;var ir=mix(vec3f(.36,.155,.024),vec3f(.10,.30,.37),ss(.27,.39,k));ir=mix(ir,vec3f(.03,.11,.17),ss(.40,.52,k));ir=mix(ir,vec3f(.006,.010,.014),ss(.50,.565,k));ir=mix(vec3f(.003),ir,ss(.235,.262,r));let ve=ss(.022,.0,abs(fbm(vec3f(g.uv*5.,2.),4)))*ss(.6,1.,r);var w=mix(vec3f(.86,.80,.72),vec3f(.48,.08,.05),ve*.55);w=mix(w,vec3f(.72,.44,.36),ss(.85,1.3,r)*.5);s.base=mix(ir,w,ss(.555,.605,r));s.mfp=vec3f(1.,.55,.42)*M.q.w;s.sss=M.q.z*ss(.56,.62,r);s.coat=1.;s.coatR=.012;s.rough=.4;}
  case 23:{ // striped cotton shirt
   let q=select(triUV(g.p,g.n),g.uv,gi);let f=fract(q.x/.011);s.base=mix(c1,c2,ss(.60,.63,f)-ss(.86,.89,f))*(1.+.10*fbm(g.p*300.,3));s.f0=.035;}
  case 24:{s.rough=1.;s.f0=0.;s.coat=0.;s.sss=0.;}                                                                   // the body of deep water; its surface is in go()
  case 25:{let t=textureSampleLevel(picT,smpP,vec2f(g.uv.x,1.-g.uv.y),i32(M.q.w),g.lod);s.base=mix(c1,t.rgb,t.a);s.emi=t.rgb*t.a*M.q.z;s.sss=0.;}
  case 26:{s.base=vec3f(.02);s.coat=1.;s.sss=0.;if(M.q.y>0.){s.base=c1;s.coat=0.;s.f0=0.;s.rough=1.;}}   // sheen on a glass = a puff of smoke, see go()
  default:{s.base=c1;}
 }
 if(kind==12||kind==17){s.trans=M.q.w;}
 if(depth>0u&&(kind==18||kind==7||(kind==12&&s.base.g>s.base.r))){s.base=mix(vec3f(lum(s.base)),s.base,.22)*vec3f(1.12,1.,.86);if(kind==12){s.trans=M.q.w;}}
 if(hi&&M.p.w>0.&&kind!=14&&kind!=21&&!(gi&&(kind==8||kind==23))&&kind!=22&&kind!=13&&kind!=18&&kind!=24&&kind!=26){s.N=bumpN(kind,g,M,N0,detail);}
 s.base=clamp(s.base,vec3f(.001),vec3f(.97));s.rough=clamp(s.rough,.03,1.);
 return s;}
// ---------------------------------------------------------------- bsdf
fn onb(n:vec3f)->mat3x3f{let s=select(-1.,1.,n.z>=0.);let a=-1./(s+n.z);let b=n.x*n.y*a;return mat3x3f(vec3f(1.+s*n.x*n.x*a,s*b,-s*n.x),vec3f(b,s+n.y*n.y*a,-n.y),n);}
fn D(nh:f32,a:f32)->f32{let a2=a*a;let d=nh*nh*(a2-1.)+1.;return a2/(PI*d*d);}
fn G1(c:f32,a:f32)->f32{let a2=a*a;return 2.*c/(c+sqrt(a2+(1.-a2)*c*c));}
fn fre(f0:vec3f,c:f32)->vec3f{return f0+(vec3f(1.)-f0)*pow(clamp(1.-c,0.,1.),5.);}
fn vndf(v:vec3f,a:f32,u:vec2f)->vec3f{let vh=normalize(vec3f(a*v.xy,v.z));let ph=2.*PI*u.x;let z=(1.-u.y)*(1.+vh.z)-vh.z;let st=sqrt(clamp(1.-z*z,0.,1.));let h=vec3f(st*cos(ph),st*sin(ph),z)+vh;return normalize(vec3f(a*h.xy,max(1e-6,h.z)));}
fn cosH(u:vec2f)->vec3f{let r=sqrt(u.x);let p=2.*PI*u.y;return vec3f(r*cos(p),r*sin(p),sqrt(max(0.,1.-u.x)));}
struct W{c:f32,s:f32,d:f32,t:f32};
fn lum(c:vec3f)->f32{return dot(c,vec3f(.2126,.7152,.0722));}
fn weights(s:S,nv:f32)->W{let F0=mix(vec3f(abs(s.f0)),s.base,s.metal);let fs=lum(fre(F0,nv));let fc=s.coat*(.04+.96*pow(1.-nv,5.));let d=lum(s.base)*(1.-s.metal);var w=W(fc,(1.-fc)*fs*max(.15,1.-s.rough*.6),(1.-fc)*d*(1.-s.trans*.5),(1.-fc)*d*s.trans*.5);let k=w.c+w.s+w.d+w.t+1e-6;return W(w.c/k,w.s/k,w.d/k,w.t/k);}
struct E{f:vec3f,pdf:f32,d:vec3f};       // f*cos of everything, pdf, and the diffuse part alone
fn eval(s:S,v:vec3f,l:vec3f,w:W)->E{var e=E(vec3f(0.),0.,vec3f(0.));let nv=max(v.z,1e-3);
 if(l.z<=0.){if(s.trans>0.){let c=-l.z;e.f=s.base*vec3f(1.25,1.25,.65)*s.trans*c/PI*.8;e.d=e.f;e.pdf=w.t*c/PI;}return e;}
 let h=normalize(v+l);let nl=l.z;let vh=max(dot(v,h),1e-4);let F0=mix(vec3f(abs(s.f0)),s.base,s.metal);let a=max(s.rough*s.rough,.0009);
 let F=fre(F0,vh);let Dh=D(h.z,a);let g=G1(nv,a)*G1(nl,a);var sp=F*Dh*g/(4.*nv);e.pdf+=w.s*Dh*G1(nv,a)/(4.*nv);
 let ems=1.+F0*(1./max(.35,1.-.55*a*a)-1.);sp*=ems;
 let fc=s.coat*(.04+.96*pow(1.-vh,5.));var co=vec3f(0.);if(s.coat>0.){let ca=max(s.coatR*s.coatR,.0002);let Dc=D(h.z,ca);co=vec3f(fc*Dc*G1(nv,ca)*G1(nl,ca)/(4.*nv));e.pdf+=w.c*Dc*G1(nv,ca)/(4.*nv);}
 let fd=.5+2.*s.rough*vh*vh;let bd=(1.+(fd-1.)*pow(1.-nl,5.))*(1.+(fd-1.)*pow(1.-nv,5.));var di=s.base*(1.-s.metal)*(1.-s.trans*.5)*nl/PI*mix(1.,bd,.6)*(1.-lum(F));e.pdf+=w.d*nl/PI;
 if(s.sheen>0.){let sh=pow(1.-min(nl,1.)*0.-h.z,3.)*s.sheen;di+=mix(vec3f(1.),s.base,.5)*sh*nl*.55;di+=s.base*s.sheen*pow(1.-nv,3.)*nl/PI*.9;}
 e.d=di*(1.-fc);e.f=co+(sp+di)*(1.-fc);return e;}
fn samp(s:S,v:vec3f,w:W)->vec3f{let k=r1();let u=r2();if(k<w.c){let h=vndf(v,max(s.coatR*s.coatR,.0002),u);return reflect(-v,h);}if(k<w.c+w.s){let h=vndf(v,max(s.rough*s.rough,.0009),u);return reflect(-v,h);}let c=cosH(u);if(k<w.c+w.s+w.d){return c;}return vec3f(c.xy,-c.z);}
// ---------------------------------------------------------------- lights
fn envUV(d:vec3f,turn:f32)->vec2f{return vec2f(fract(atan2(d.x,d.y)/(2.*PI)+.5+turn),acos(clamp(d.z,-1.,1.))/PI);}
fn envL(d:vec3f)->vec3f{var c=textureSampleLevel(envT,smp,envUV(d,U.env.z),0,0.).rgb*U.env.w;if(SKY2&&U.e2.x>0.){c=mix(c,textureSampleLevel(envT,smp,envUV(d,U.e2.y),1,0.).rgb*U.e2.z,U.e2.x);}return c;}
fn tabPdf(uv:vec2f,o0:u32,z:f32)->f32{let w=u32(U.env.x);let h=u32(U.env.y);let x=min(w-1u,u32(uv.x*f32(w)));let y=min(h-1u,u32(uv.y*f32(h)));let o=o0+h+1u+y*(w+1u);let p=(cdf[o0+y+1u]-cdf[o0+y])*(cdf[o+x+1u]-cdf[o+x]);let st=max(1e-4,sqrt(max(0.,1.-z*z)));return p*f32(w)*f32(h)/(2.*PI*PI*st);}
fn tabN()->u32{return u32(U.env.y)+1u+u32(U.env.y)*(u32(U.env.x)+1u);}
fn envPdf(d:vec3f)->f32{var p=tabPdf(envUV(d,U.env.z),0u,d.z);if(SKY2&&U.e2.x>0.){p=mix(p,tabPdf(envUV(d,U.e2.y),tabN(),d.z),U.e2.x);}return p;}
fn find(o:u32,n:u32,u:f32)->u32{var a=0u;var b=n;loop{if(b-a<=1u){break;}let m=(a+b)/2u;if(cdf[o+m]<=u){a=m;}else{b=m;}}return a;}
fn envSample(u:vec2f)->vec3f{var o0=0u;var turn=U.env.z;if(SKY2&&U.e2.x>0.){if(r1()<U.e2.x){o0=tabN();turn=U.e2.y;}}let w=u32(U.env.x);let h=u32(U.env.y);let y=find(o0,h,u.y);let fy=(u.y-cdf[o0+y])/max(1e-12,cdf[o0+y+1u]-cdf[o0+y]);let o=o0+h+1u+y*(w+1u);let x=find(o,w,u.x);let fx=(u.x-cdf[o+x])/max(1e-12,cdf[o+x+1u]-cdf[o+x]);let th=PI*(f32(y)+fy)/f32(h);let ph=((f32(x)+fx)/f32(w)-.5-turn)*2.*PI;return vec3f(sin(th)*sin(ph),sin(th)*cos(ph),cos(th));}
fn sunDir(u:vec2f)->vec3f{let c=1.-u.x*(1.-U.sun.w);let s=sqrt(max(0.,1.-c*c));let p=2.*PI*u.y;return onb(U.sun.xyz)*vec3f(s*cos(p),s*sin(p),c);}
fn sunRad()->vec3f{return U.sunc.rgb/(2.*PI*(1.-U.sun.w));} // sunc is irradiance
fn fogTr(z0:f32,dz:f32,t:f32)->f32{ // height fog, density d*exp(-(z-z0)/H)
 let H=U.fog.y;let a=U.fog.x*exp(-clamp((z0-U.fog.z)/H,-4.,30.));let k=dz/H;let od=select(a*(1.-exp(-clamp(k*t,-30.,30.)))/select(k,1e-6,abs(k)<1e-6),a*t,abs(k*t)<1e-4);return exp(-max(0.,od));}
fn hg(c:f32,g:f32)->f32{let d=1.+g*g-2.*g*c;return (1.-g*g)/(4.*PI*d*sqrt(d));}
fn oct(e:u32)->vec3f{let p=vec2f(f32(e&0xffffu),f32(e>>16u))/32767.5-1.;var n=vec3f(p,1.-abs(p.x)-abs(p.y));let t=max(-n.z,0.);n.x+=select(t,-t,n.x>=0.);n.y+=select(t,-t,n.y>=0.);return normalize(n);}
fn clampL(c:vec3f,m:f32)->vec3f{let l=max(c.x,max(c.y,c.z));return select(c,c*m/l,l>m);}
fn octE(n0:vec3f)->u32{let n=n0/(abs(n0.x)+abs(n0.y)+abs(n0.z));var p=n.xy;if(n.z<0.){p=(1.-abs(n.yx))*select(vec2f(-1.),vec2f(1.),n.xy>=vec2f(0.));}let q=vec2u(round((clamp(p,vec2f(-1.),vec2f(1.))*.5+.5)*65535.));return q.x|(q.y<<16u);}
// ---- lamps: balls and panels that shine, and windows through which the sky comes in
fn lampN(i:u32)->vec3f{return normalize(cross(U.lamp[i].u.xyz,U.lamp[i].v.xyz));}
fn lampW(i:u32,p:vec3f)->f32{let A=U.lamp[i];let q=p-A.p.xyz;let d2=max(dot(q,q),1e-9);let l=select(lum(A.c.rgb),1.,A.p.w>1.5);if(A.p.w<.5){return l*A.u.w*A.u.w/max(d2,A.u.w*A.u.w)*PI;}let ar=4.*A.u.w*A.v.w;let c=dot(q,lampN(i));let hi=c/sqrt(d2);if(c<=1e-6*sqrt(d2)){return 0.;}return l*ar*max(hi,.06)/(d2+.3*ar);}
// a panel seen from p: its solid angle, by Urena, Fajardo and King (2013); small ones are sampled by area
struct SQ{x:vec3f,y:vec3f,z:vec3f,z0:f32,x0:f32,y0:f32,x1:f32,y1:f32,b0:f32,b1:f32,k:f32,S:f32};
fn sq(i:u32,p:vec3f)->SQ{let A=U.lamp[i];var s:SQ;s.x=A.u.xyz/A.u.w;s.y=A.v.xyz/A.v.w;s.z=cross(s.x,s.y);let d=A.p.xyz-A.u.xyz-A.v.xyz-p;s.z0=dot(d,s.z);if(s.z0>0.){s.z=-s.z;s.z0=-s.z0;}s.x0=dot(d,s.x);s.y0=dot(d,s.y);s.x1=s.x0+2.*A.u.w;s.y1=s.y0+2.*A.v.w;
 let c=A.p.xyz-p;let d2=dot(c,c);if(4.*A.u.w*A.v.w*abs(s.z0)<.03*d2*sqrt(d2)){s.S=-1.;return s;}
 let a=vec3f(s.x0,s.y0,s.z0);let b=vec3f(s.x1,s.y0,s.z0);let e=vec3f(s.x1,s.y1,s.z0);let f=vec3f(s.x0,s.y1,s.z0);let n0=normalize(cross(a,b));let n1=normalize(cross(b,e));let n2=normalize(cross(e,f));let n3=normalize(cross(f,a));
 let g0=acos(clamp(-dot(n0,n1),-1.,1.));let g1=acos(clamp(-dot(n1,n2),-1.,1.));let g2=acos(clamp(-dot(n2,n3),-1.,1.));let g3=acos(clamp(-dot(n3,n0),-1.,1.));s.b0=n0.z;s.b1=n2.z;s.k=2.*PI-g2-g3;s.S=max(1e-4,g0+g1-s.k);return s;}
struct LS{d:vec3f,t:f32,pdf:f32};
fn lampPdf(i:u32,p:vec3f,d:vec3f)->f32{let A=U.lamp[i];let q=A.p.xyz-p;if(A.p.w<.5){let d2=dot(q,q);let r2_=A.u.w*A.u.w;if(d2<=r2_){return 0.;}let s2=r2_/d2;let omc=select(1.-sqrt(1.-s2),s2*.5*(1.+s2*.25),s2<.01);return 1./(2.*PI*omc);}
 let s=sq(i,p);if(s.S>0.){return 1./s.S;}let c=abs(dot(d,s.z));let t=abs(s.z0)/max(c,1e-6);return t*t/(4.*A.u.w*A.v.w*max(c,1e-6));}
fn lampTake(i:u32,p:vec3f,u:vec2f)->LS{let A=U.lamp[i];let q=A.p.xyz-p;var o:LS;if(A.p.w<.5){let d2=dot(q,q);let r2_=A.u.w*A.u.w;if(d2<=r2_*1.0001){o.pdf=0.;return o;}let s2=r2_/d2;let omc=select(1.-sqrt(1.-s2),s2*.5*(1.+s2*.25),s2<.01);let z=u.x*omc;let r=sqrt(max(0.,z*(2.-z)));let f=2.*PI*u.y;let dc=sqrt(d2);o.d=normalize(onb(q/dc)*vec3f(r*cos(f),r*sin(f),1.-z));let b=dot(q,o.d);let pp=q-o.d*b;o.t=b-sqrt(max(0.,r2_-dot(pp,pp)));o.pdf=1./(2.*PI*omc);return o;}
 let s=sq(i,p);var a:vec3f;if(s.S>0.){let au=u.x*s.S+s.k;let fu=(cos(au)*s.b0-s.b1)/sin(au);let cu=clamp(select(-1.,1.,fu>0.)/sqrt(fu*fu+s.b0*s.b0),-1.,1.);let xu=clamp(-(cu*s.z0)/max(sqrt(1.-cu*cu),1e-7),s.x0,s.x1);let dd=sqrt(xu*xu+s.z0*s.z0);let h0=s.y0/sqrt(dd*dd+s.y0*s.y0);let h1=s.y1/sqrt(dd*dd+s.y1*s.y1);let hv=h0+u.y*(h1-h0);let yv=clamp(select(s.y1,hv*dd/sqrt(max(1e-9,1.-hv*hv)),hv*hv<.999999),s.y0,s.y1);a=s.x*xu+s.y*yv+s.z*s.z0;}
 else{a=s.x*mix(s.x0,s.x1,u.x)+s.y*mix(s.y0,s.y1,u.y)+s.z*s.z0;}
 o.t=length(a);o.d=a/o.t;o.pdf=lampPdf(i,p,o.d);return o;}
fn panelT(i:u32,ro:vec3f,d:vec3f)->f32{let A=U.lamp[i];let n=lampN(i);let dn=dot(d,n);if(dn>-1e-6){return -1.;}let t=dot(A.p.xyz-ro,n)/dn;let q=ro+d*t-A.p.xyz;return select(-1.,t,t>0.&&abs(dot(q,A.u.xyz))<=A.u.w*A.u.w&&abs(dot(q,A.v.xyz))<=A.v.w*A.v.w);}
fn lampHit(ro:vec3f,d:vec3f,tm:f32,cam:bool,sharp:bool)->vec2f{var t=tm;var k=-1.;for(var i=0u;i<u32(U.t.z);i++){let A=U.lamp[i];if((cam&&A.c.w>.5)||(sharp&&A.c.w>1.5)){continue;}var x=-1.;if(A.p.w<.5){let q=A.p.xyz-ro;let b=dot(q,d);let pp=q-d*b;let e=A.u.w*A.u.w-dot(pp,pp);if(e>0.){x=b-sqrt(e);}}else{x=panelT(i,ro,d);}if(x>1e-5&&x<t){t=x;k=f32(i);}}return vec2f(t,k);}
fn lampSum(a:u32,n:u32,p:vec3f)->f32{var s=0.;for(var i=a;i<a+n;i++){s+=lampW(i,p);}return s;}
fn pick(a:u32,n:u32,p:vec3f,u:f32)->vec2f{let s=lampSum(a,n,p);if(s<=0.){return vec2f(-1.,0.);}var x=u*s;var j=-1.;var w=0.;for(var i=a;i<a+n;i++){let k=lampW(i,p);if(k>0.){j=f32(i);w=k;if(x<k){break;}x-=k;}}return vec2f(j,w/s);}
// how likely the sky sampling below would have chosen d
fn skyPdf(p:vec3f,d:vec3f)->f32{let n=u32(U.t.w);if(!WINS||n==0u){return envPdf(d);}let a=u32(U.t.z);let s=lampSum(a,n,p);var x=0.;if(s>0.){for(var i=a;i<a+n;i++){let k=lampW(i,p);if(k>0.&&panelT(i,p,d)>0.){x+=k/s*lampPdf(i,p,d);}}}return U.e2.w*envPdf(d)+(1.-U.e2.w)*x;}
// light arriving from the sky or the sun disc when a ray leaves the scene
fn missL(p:vec3f,d:vec3f,pb:f32,b:u32)->vec3f{var L=envL(d);if(b==0u){let u=max(0.,L.z-L.x)/max(L.z,1e-4);L*=mix(vec3f(1.),vec3f(1.03,1.27,1.05),u);}if(pb>=0.){L*=pb/(pb+skyPdf(p,d));}if(SUN&&dot(d,U.sun.xyz)>=U.sun.w){var ws=1.;if(pb>=0.){let ps=1./(2.*PI*(1.-U.sun.w));ws=pb/(pb+ps);}if(b>0u||U.x.x>0.){L+=sunRad()*ws*select(1.,U.x.x,b==0u);}}return L;}
// ---- clear things: water (24) and glass (26)
struct Wv{g:vec2f,h:vec3f,lost:f32,hr:f32};       // slope, curvature, slope that is too fine to see, usual curvature
fn waves(p:vec2f,M:Mat,foot:f32)->Wv{var o=Wv(vec2f(0.),vec3f(0.),0.,0.);let q=(p+.35*sin(p.yx*.83*M.p.z+vec2f(1.7,.4))/M.p.z)*M.p.z;var k=2.3;for(var i=0;i<10;i++){let f=f32(i);let a=f*2.39996+.7*sin(f*5.1);let e=vec2f(cos(a),sin(a));let s=M.p.w*pow(k/8.,-.22);let c=dot(e,q)*k+f*f*1.93+U.t.x*sqrt(9.8*k)*.55;let v=1.-smoothstep(.7,2.4,k*M.p.z*foot);o.g+=e*(s*cos(c)*v);let r=s*k*M.p.z;o.h-=vec3f(e.x*e.x,e.x*e.y,e.y*e.y)*(r*sin(c)*v);o.lost+=s*s*.5*(1.-v*v);o.hr+=r*r*.5;k*=1.37;}o.hr=sqrt(o.hr);return o;}
fn wet(M:Mat,t:f32)->vec3f{return pow(max(M.c2.rgb,vec3f(1e-3)),vec3f(min(t,1e6)/max(M.q.w,1e-3)));}
fn fres(c:f32,e:f32)->f32{let g=e*e-1.+c*c;if(g<=0.){return 1.;}let s=sqrt(g);let a=(s-c)/(s+c);let b=(c*(s+c)-1.)/(c*(s-c)+1.);return .5*a*a*(1.+b*b);} // e: index behind / index in front
fn through(i:u32,ins:u32,rd:vec3f,t:f32,P:vec3f){let T=tris[i];let at=attrs[i];let M=mats[at.mat+(insts[ins].k.w>>8u)];let kd=i32(M.c1.w);if(kd!=24&&kd!=26){thr=vec3f(0.);return;}
 let n=cross(T.b.xyz,T.c.xyz);let c=abs(dot(n,rd))/max(1e-20,length(n)*length(rd));if(kd==26){thr*=pow(M.c1.rgb,vec3f(.5/max(c,.12)))*(1.-(.04+.96*pow(1.-c,5.)));return;}
 thr*=1.-(.02+.98*pow(1.-c,5.));if(dot(oct(at.n0),rd)>0.){thr*=wet(M,t);if(shk==1u&&U.t.y>0.){let w=waves(P.xy,M,0.);let D=min(t*c*.25,.75/max(w.hr,1e-6));let e=(1.-D*w.h.x)*(1.-D*w.h.z)-D*D*w.h.y*w.h.y;thr*=mix(1.,clamp(.72/max(abs(e),.02),.30,5.),U.t.y);}}}
var<private> gRo:vec3f; var<private> gD:vec3f; var<private> gBe:vec3f; var<private> gEm:vec3f; var<private> gFar:f32; var<private> gAir:f32; var<private> gMir:bool;
// the next solid surface: goes through and off clear things on the way, stops at lamps. cam: straight from the camera; pb: how likely this direction was
fn go(p0:vec3f,d0:vec3f,cam:bool,pb:f32)->Hit{gRo=p0;gD=d0;gBe=vec3f(1.);gEm=vec3f(0.);gFar=0.;gAir=0.;gMir=false;var line=true;var ent=false;var under=false;var hw=Hit(0.,0.,0.,NO,0u);var rw=p0;var dw=d0;var mw=0u;var h=hw;
 if(!CLEAR&&!LAMPS){h=trace(gRo,gD,INF,false,NO);gAir=h.t;return h;}
 for(var k=0u;k<14u;k++){h=trace(gRo,gD,INF,false,NO);
  if(LAMPS&&U.t.z>0.){let l=lampHit(gRo,gD,h.t,cam&&!gMir,gMir||pb>20.);if(l.y>=0.){let i=u32(l.y);var w=1.;if(pb>=0.&&!gMir){let s=lampSum(0u,u32(U.t.z),p0);w=pb/(pb+lampPdf(i,p0,gD)*lampW(i,p0)/max(s,1e-20));}gEm=gBe*U.lamp[i].c.rgb*w;if(cam){gEm=clampL(gEm,30.);}if(line){gAir+=l.x;}h.t=l.x;h.tri=LAMP;return h;}}
  if(line){gAir+=h.t;}
  if(ent){ent=false;let T=wet(mats[mw],h.t);let q=clamp(1.-lum(T),0.,1.);if(r1()<q){gBe*=(1.-T)/q;gRo=rw;gD=dw;gFar-=hw.t;return hw;}gBe*=T/max(1.-q,1e-4);}
  if(!CLEAR||h.tri==NO){return h;}let T=tris[h.tri];if(T.a.w==0.){return h;}
  let I=insts[h.inst];let at=attrs[h.tri];let mi=at.mat+(I.k.w>>8u);let M=mats[mi];let kd=i32(M.c1.w);if(kd!=24&&kd!=26){return h;}
  let nm=mat3x3f(I.o0.xyz,I.o1.xyz,I.o2.xyz);let P=gRo+gD*h.t;var N=normalize(nm*(oct(at.n0)*(1.-h.u-h.v)+oct(at.n1)*h.u+oct(at.n2)*h.v));var Ng=normalize(nm*cross(T.b.xyz,T.c.xyz));if(dot(Ng,N)<0.){Ng=-Ng;}
  if(kd==26&&M.q.y>0.){let nd=dot(N,gD);if(dot(Ng,gD)<0.&&r1()<M.q.y*nd*nd){return h;}gFar+=h.t;gRo=P+gD*max(1e-4,2e-5*h.t+1e-5*length(P));continue;}   // smoke: dense where one looks into it, nothing at its rim
  let far=gFar+h.t;let water=kd==24;let solid=water||M.q.w>1.;let ior=select(max(M.q.w,1.),1.333,water);let out=dot(Ng,gD)>0.;if(out){N=-N;Ng=-Ng;}
  if(water){let c=max(.05,-dot(gD,Ng));let w=waves(P.xy,M,select(.02*h.t,far*U.a.p.w*2./f32(U.res.y),cam)/c);let z=r2();let r=sqrt(-2.*log(max(1e-6,1.-z.x*.99))*w.lost);let g=w.g+r*vec2f(cos(z.y*2.*PI),sin(z.y*2.*PI))*.7;N=normalize(N-vec3f(g,0.)*select(1.,-1.,out));}
  else if(M.p.w>0.){let q=P*M.p.z;N=normalize(N+M.p.w*vec3f(gn(q),gn(q+7.),gn(q+13.)));}
  if(dot(N,-gD)<.03){N=normalize(N-gD*(.05-dot(N,-gD)));}let c=dot(N,-gD);
  if(out&&water&&!under){gBe*=wet(M,h.t);}under=false;
  let F=select(.04+.96*pow(1.-c,5.),fres(c,select(ior,1./ior,out)),solid);var pr=F;if(cam&&k<2u&&F<.999){pr=clamp(F,.18,.82);}let eps=max(1e-4,2e-5*h.t+1e-5*length(P));gFar=far;
  if(r1()<pr){gBe*=F/pr;gRo=P+Ng*eps;gD=reflect(gD,N);if(dot(gD,Ng)<.005){gD=normalize(gD+Ng*(.01-dot(gD,Ng)));}gMir=true;line=false;continue;}
  gBe*=(1.-F)/(1.-pr);
  if(solid){if(water&&!out){ent=true;under=true;hw=h;rw=gRo;dw=gD;mw=mi;}else if(!water&&out){gBe*=M.c1.rgb;}let t=refract(gD,N,select(1./ior,ior,out));gD=select(t,gD,dot(t,t)<.5);line=false;}
  else{gBe*=pow(M.c1.rgb,vec3f(.5/max(c,.12)));if(M.p.x>.05){let z=r2();let r=sqrt(z.x)*M.p.x*M.p.x*1.5;let B=onb(gD);gD=normalize(gD+(B[0]*cos(z.y*2.*PI)+B[1]*sin(z.y*2.*PI))*r);line=false;}}
  gRo=P-Ng*eps;}
 return h;}
fn seed(id:vec3u)->vec2u{let px=id.xy+U.tile.xy;rs=hc(hash(px.x*7919u+px.y*104729u),U.m.z);ri=U.m.y;return px;}
fn outside(id:vec3u)->bool{return id.x>=U.tile.z||id.y>=U.tile.w||id.x+U.tile.x>=U.res.x||id.y+U.tile.y>=U.res.y;}
// ================================================================ 1: camera ray, first hit, air in front of it
@compute @workgroup_size(8,8) fn gen(@builtin(global_invocation_id) id:vec3u){
 if(outside(id)){return;}let px=seed(id);let k0=(id.y*U.tile.z+id.x)*9u;let ai=(px.y*U.res.x+px.x)*5u;rd_=0u;let j=r2();let ln=r2();let tm=r1();
 // camera at a random moment of the open shutter
 let A=U.a;let B=U.b;let cp=mix(A.p.xyz,B.p.xyz,tm);let cf=normalize(mix(A.f.xyz,B.f.xyz,tm));let cr=normalize(mix(A.r.xyz,B.r.xyz,tm));let cu=cross(cr,cf);let th=mix(A.p.w,B.p.w,tm);
 // Blackman-Harris like pixel filter by warping, radius 1 px
 let g=sqrt(-2.*log(max(1e-6,1.-j.x*.985)))*.42;let xy=(vec2f(px)+.5+g*vec2f(cos(j.y*2.*PI),sin(j.y*2.*PI)))/vec2f(U.res.xy)*2.-1.;
 var d=normalize(cf+cr*xy.x*th*A.f.w-cu*xy.y*th);var ro=cp;if(A.r.w>0.){let fo=mix(A.u.w,B.u.w,tm);let P=cp+d*fo/dot(d,cf);let r=sqrt(ln.x)*A.r.w;let a=ln.y*2.*PI;ro=cp+cr*r*cos(a)*.8+cu*r*sin(a);d=normalize(P-ro);}
 var be=vec3f(1.);var F=vec3f(0.);var L=vec3f(0.);let h=go(ro,d,true,-1.);let miss=h.tri>=LAMP;let b=0u;
   let T1=min(gAir,U.fog.w);let tr=fogTr(ro.z,d.z,T1);if(tr<.9995){let u=r1();
    // sample distance proportional to extinction with a few bisection steps
    let tg=1.-u*(1.-tr);var a=0.;var c=T1;for(var i=0;i<14;i++){let m=(a+c)*.5;if(fogTr(ro.z,d.z,m)>tg){a=m;}else{c=m;}}let P=ro+d*(a+c)*.5;
    var li=vec3f(0.);let sd=sunDir(r2());if(SUN&&vis(P,sd,INF,1u)){li=U.sunc.rgb*thr*(.75*hg(dot(d,sd),U.sky.w)+.25/(4.*PI));}
    li+=U.sky.rgb*U.fogc.w;F+=be*(1.-tr)*U.fogc.rgb*li;
    if(LAMPS&&U.t.z>0.){ // the glow of a lamp in the air: points along the ray are chosen by the angle seen from the lamp
     let n=u32(U.t.z);var w:array<f32,8>;var s=0.;for(var i=0u;i<n;i++){let q=U.lamp[i].p.xyz;let x=ro+d*clamp(dot(q-ro,d),0.,T1);w[i]=lampW(i,x);s+=w[i];}
     if(s>0.){var x=r1()*s;var j=0u;for(var i=0u;i<n;i++){if(w[i]>0.){j=i;if(x<w[i]){break;}x-=w[i];}}let q=U.lamp[j].p.xyz-ro;let dl=dot(q,d);let D_=max(1e-3,length(q-d*dl));let ta=atan2(-dl,D_);let tb=atan2(T1-dl,D_);let y=D_*tan(mix(ta,tb,r1()));let t=clamp(dl+y,0.,T1);let X=ro+d*t;let pt=D_/((tb-ta)*(D_*D_+y*y));
      let S_=lampTake(j,X,r2());if(S_.pdf>0.&&pt>0.&&(U.lamp[j].p.w<.5||dot(S_.d,lampN(j))<0.)){if(vis(X,S_.d,S_.t*.9998,1u)){let de=U.fog.x*exp(-clamp((X.z-U.fog.z)/U.fog.y,-4.,30.));let c=be*U.fogc.rgb*U.lamp[j].c.rgb*thr*(de*fogTr(ro.z,d.z,t)*(.6*hg(dot(d,S_.d),U.sky.w)+.4/(4.*PI))/(S_.pdf*pt*w[j]/s));F+=clampL(c,U.x.y);}}}}}be*=tr;
 if(miss){if(h.tri==NO){L=be*gBe*missL(gRo,gD,-1.,select(0u,1u,gMir));}else{L=be*gEm;}acc[ai+1u]+=vec4f(1.,1.,1.,0.);}
 acc[ai+4u]+=vec4f(select(vec3f(0.),F,all(abs(F)<vec3f(1e12))),0.);
 st[k0]=vec4f(gRo,-1.-gFar);st[k0+1u]=vec4f(gD,bitcast<f32>(rd_));st[k0+2u]=vec4f(be*gBe,select(1.,0.,miss));st[k0+3u]=vec4f(h.t,h.u,h.v,bitcast<f32>(h.tri));st[k0+4u]=vec4f(L,bitcast<f32>(h.inst));}
// ================================================================ 2: what is the surface made of
@compute @workgroup_size(8,8) fn mat_(@builtin(global_invocation_id) id:vec3u){
 if(outside(id)){return;}let k0=(id.y*U.tile.z+id.x)*9u;let s2=st[k0+2u];if(s2.w<.5){return;}let b=u32(s2.w)-1u;let ro=st[k0].xyz;let d=st[k0+1u].xyz;let s3=st[k0+3u];let s4=st[k0+4u];let h=Hit(s3.x,s3.y,s3.z,bitcast<u32>(s3.w),bitcast<u32>(s4.w));
  let I=insts[h.inst];let T=tris[h.tri];let at=attrs[h.tri];let bw=vec3f(1.-h.u-h.v,h.u,h.v);let op=T.a.xyz+T.b.xyz*h.u+T.c.xyz*h.v;let on=normalize(oct(at.n0)*bw.x+oct(at.n1)*bw.y+oct(at.n2)*bw.z);let og=normalize(cross(T.b.xyz,T.c.xyz));
  let uv=unpack2x16float(at.u0)*bw.x+unpack2x16float(at.u1)*bw.y+unpack2x16float(at.u2)*bw.z;var gg=G(op,og,uv,I.q.x,f32(at.tint&255u)/255.,0.);
  var e1r=T.b.xyz;var e2r=T.c.xyz;gi=false;var ku0=vec2f(0.);var ku1=vec2f(0.);var ku2=vec2f(0.);let mi=at.mat+(I.k.w>>8u);let kd=i32(mats[mi].c1.w);
  if(I.k.z!=0xffffffffu){let k=I.k.z+(h.tri-I.k.y)*15u;let p0=vec3f(aux[k],aux[k+1u],aux[k+2u]);let p1=vec3f(aux[k+5u],aux[k+6u],aux[k+7u]);let p2=vec3f(aux[k+10u],aux[k+11u],aux[k+12u]);gg.p=p0*bw.x+p1*bw.y+p2*bw.z;e1r=p1-p0;e2r=p2-p0;let cr_=cross(e1r,e2r);let cl=length(cr_);gi=cl>1e-14;if(gi){gg.n=cr_/cl;}
   if(kd==15){M0=unpack4x8unorm(bitcast<u32>(aux[k+3u]))*bw.x+unpack4x8unorm(bitcast<u32>(aux[k+8u]))*bw.y+unpack4x8unorm(bitcast<u32>(aux[k+13u]))*bw.z;M1=unpack4x8unorm(bitcast<u32>(aux[k+4u]))*bw.x+unpack4x8unorm(bitcast<u32>(aux[k+9u]))*bw.y+unpack4x8unorm(bitcast<u32>(aux[k+14u]))*bw.z;}
   else{ku0=vec2f(aux[k+3u],aux[k+4u]);ku1=vec2f(aux[k+8u],aux[k+9u]);ku2=vec2f(aux[k+13u],aux[k+14u]);gg.uv=ku0*bw.x+ku1*bw.y+ku2*bw.z;}}
  let foot=h.t*U.a.p.w*2./f32(U.res.y)*length(I.o0.xyz);let sc_=length(I.o0.xyz);if(kd==25){let a=unpack2x16float(at.u1)-unpack2x16float(at.u0);let c=unpack2x16float(at.u2)-unpack2x16float(at.u0);let r=sqrt(abs(a.x*c.y-a.y*c.x)/max(1e-20,length(cross(T.b.xyz,T.c.xyz))));gg.lod=clamp(log2(max(1e-6,foot*r*1024.*select(8.,.7,b==0u))),0.,7.);}var s=surface(mi,gg,select(on,gg.n,gi),og,foot*.9,h.inst,b);s.mfp/=sc_;
  let nm=mat3x3f(vec3f(I.o0.x,I.o0.y,I.o0.z),vec3f(I.o1.x,I.o1.y,I.o1.z),vec3f(I.o2.x,I.o2.y,I.o2.z)); // rows of the inverse = normal matrix columns
  var N=normalize(nm*s.N);var Ng=normalize(nm*og);let P=ro+d*h.t;
  if(gi){ // relief found in the rest pose, carried to the posed triangle
   var dl=vec3f(0.);if(b<2u){if(kd==8||kd==23){let a=ku1-ku0;let c=ku2-ku0;let dt=a.x*c.y-c.x*a.y;if(abs(dt)>1e-13){let pu=(T.b.xyz*c.y-T.c.xyz*a.y)/dt;let pv=(T.c.xyz*a.x-T.b.xyz*c.x)/dt;let e=max(foot*.9,.00016);let w=mats[mi].q.w;var hh=vec3f(0.);for(var k=0;k<3;k++){let x=clothH(kd,gg.uv+vec2f(select(0.,e,k==1),select(0.,e,k==2)),gg.p+select(vec3f(0.),normalize(e1r)*e,k==1)+select(vec3f(0.),normalize(e2r)*e,k==2),w);if(k==0){hh.x=x;}else if(k==1){hh.y=x;}else{hh.z=x;}}dl=-(normalize(pu)*(hh.y-hh.x)+normalize(pv)*(hh.z-hh.x))/e;}}
    else{let c=dot(s.N,gg.n);let r=s.N/max(c,.2)-gg.n;let a=dot(e1r,e1r);let bb=dot(e1r,e2r);let cc=dot(e2r,e2r);let x=dot(r,e1r);let y=dot(r,e2r);let dt=a*cc-bb*bb;if(dt>1e-24){dl=T.b.xyz*((x*cc-y*bb)/dt)+T.c.xyz*((y*a-x*bb)/dt);}}}
   let m=length(dl);if(m>1.6){dl*=1.6/m;}s.N=normalize(on+dl);N=normalize(nm*s.N);}
  if(dot(Ng,d)>0.){Ng=-Ng;N=-N;} let vN=-d; if(dot(N,vN)<.02){N=normalize(N+vN*(.02-dot(N,vN)+.02));}
  if(b==0u){let px=id.xy+U.tile.xy;let ai=(px.y*U.res.x+px.x)*5u;let ba=select(vec3f(.5),s.base,all(abs(s.base)<vec3f(1e6)));let na=select(-U.a.f.xyz,N,all(abs(N)<vec3f(2.)));let da=h.t+(-st[k0].w-1.);acc[ai+1u]+=vec4f(ba,1.);acc[ai+2u]+=vec4f(na,select(0.,da,abs(da)<1e12));}
 if(b<2u&&i32(mats[mi].c1.w)==22){let rr=reflect(d,N);s.emi+=vec3f(9.,8.6,8.)*ss(.968,.982,dot(rr,normalize(vec3f(.42,-.72,.55))))+vec3f(1.6,1.7,1.9)*ss(.988,.996,dot(rr,normalize(vec3f(-.5,-.8,.30))));} // the eye light every portrait has
 st[k0+4u]=vec4f(s4.xyz+s2.xyz*s.emi,s4.w);st[k0+5u]=vec4f(s.base,s.rough);st[k0+6u]=vec4f(s.metal,s.f0,s.coat,s.coatR);st[k0+7u]=vec4f(s.sheen,s.sss,s.trans,bitcast<f32>(octE(N)));st[k0+8u]=vec4f(s.mfp,bitcast<f32>(octE(Ng)));}
// ================================================================ 3: light on it, and where the path goes next
@compute @workgroup_size(8,8) fn lit(@builtin(global_invocation_id) id:vec3u){
 if(outside(id)){return;}let k0=(id.y*U.tile.z+id.x)*9u;let s2=st[k0+2u];if(s2.w<.5){return;}let b=u32(s2.w)-1u;let px=seed(id);let s0=st[k0];let s1=st[k0+1u];let s3=st[k0+3u];let s4=st[k0+4u];rd_=bitcast<u32>(s1.w);let ro=s0.xyz;let d=s1.xyz;var be=s2.xyz;var L=s4.xyz;let h=Hit(s3.x,s3.y,s3.z,bitcast<u32>(s3.w),bitcast<u32>(s4.w));
 let s5=st[k0+5u];let s6=st[k0+6u];let s7=st[k0+7u];let s8=st[k0+8u];var s:S;s.base=s5.xyz;s.rough=s5.w;s.metal=s6.x;s.f0=s6.y;s.coat=s6.z;s.coatR=s6.w;s.sheen=s7.x;s.sss=s7.y;s.trans=s7.z;s.mfp=s8.xyz;var N=oct(bitcast<u32>(s7.w));var Ng=oct(bitcast<u32>(s8.w));
 let I=insts[h.inst];let nm=mat3x3f(I.o0.xyz,I.o1.xyz,I.o2.xyz);var P=ro+d*h.t;let vN=-d;
 {let at=attrs[h.tri];let mk=at.mat+(I.k.w>>8u);let kc=i32(mats[mk].c1.w);if((kc==8||kc==23)&&mats[mk].q.w<0.){ // the shadow ray starts on the smooth cloth, not on the flat triangle (Hanika), otherwise the shadow edge shows the triangles
  let T=tris[h.tri];let bw=vec3f(1.-h.u-h.v,h.u,h.v);let x=T.b.xyz*h.u+T.c.xyz*h.v;let n0=normalize(oct(at.n0));let n1=normalize(oct(at.n1));let n2=normalize(oct(at.n2));let sm=normalize(nm*(n0*bw.x+n1*bw.y+n2*bw.z));let sg=select(-1.,1.,dot(sm,Ng)>0.);
  let of_=-(n0*bw.x*min(0.,sg*dot(x,n0))+n1*bw.y*min(0.,sg*dot(x-T.b.xyz,n1))+n2*bw.z*min(0.,sg*dot(x-T.c.xyz,n2)))*sg;P+=nm*of_/max(1e-12,dot(I.o0.xyz,I.o0.xyz));Ng=sm*sg;}}
 var pos=P;let eps=max(1e-4,2e-5*h.t+1e-5*length(P));
  // ---- skin: a real random walk under the surface
  var B_=onb(N);var v=vN*B_;v.z=max(v.z,1e-3);var w=weights(s,v.z);
  if(s.sss>0.&&b<2u&&r1()<s.sss*w.d){
   let al=s.base;let ps=vec3f(1.)-exp(al*(-5.09406+al*(2.61188-al*4.31805)));let rad=s.mfp/max(vec3f(.05),vec3f(1.9)-al+3.5*(al-.8)*(al-.8));let sig=1./max(rad,vec3f(1e-6));
   var q=P-Ng*eps;var dd=onb(-Ng)*cosH(r2());var tp=vec3f(1.);var ok=false;var nn=N;
   for(var k=0u;k<40u;k++){var cw=tp*ps;cw/=max(cw.x+cw.y+cw.z,1e-9);let cu_=r1();let ch=select(select(2u,1u,cu_<cw.x+cw.y),0u,cu_<cw.x);let t=-log(max(1e-7,1.-r1()))/sig[ch];let hh=trace(q,dd,t,false,h.inst);let tt=hh.t;let T_=exp(-sig*tt);
    if(hh.tri!=0xffffffffu){tp*=T_/max(dot(cw,T_),1e-9);let H=insts[hh.inst];let TT=tris[hh.tri];nn=normalize(nm*normalize(cross(TT.b.xyz,TT.c.xyz)));if(dot(nn,dd)<0.){nn=-nn;}let a2=attrs[hh.tri];var sn=normalize(nm*normalize(oct(a2.n0)*(1.-hh.u-hh.v)+oct(a2.n1)*hh.u+oct(a2.n2)*hh.v));if(dot(sn,nn)<0.){sn=-sn;}q=q+dd*tt+nn*eps;nn=sn;ok=true;break;}
    tp*=ps*sig*T_/max(dot(cw,sig*T_),1e-9);q=q+dd*t;let z=1.-2.*r1();let r_=sqrt(max(0.,1.-z*z));let f=2.*PI*r1();dd=vec3f(r_*cos(f),r_*sin(f),z);if(k>8u){let c=clamp(max(tp.x,max(tp.y,tp.z)),.05,1.);if(r1()>c){tp=vec3f(0.);break;}tp/=c;}}
   if(!ok&&tp.x+tp.y+tp.z>0.){ok=true;q=P;nn=Ng;tp*=.72;} // very long walks leave where they came in
   if(!ok){st[k0+2u].w=0.;st[k0+4u]=vec4f(L,st[k0+4u].w);return;} be*=min(tp,vec3f(4.));N=mix(nn,N,select(0.,.65,dot(nn,N)>.5));N=normalize(N);Ng=nn;pos=q;s.base=vec3f(1.);s.metal=0.;s.f0=0.;s.coat=0.;s.sheen=0.;s.trans=0.;s.rough=1.;B_=onb(N);v=vec3f(0.,0.,1.);w=W(0.,0.,1.,0.);s.sss=0.;be*=1.;
  }
  let P1=pos+Ng*eps;let P2=pos-Ng*eps;
  // ---- sun
  {if(SUN&&U.sunc.x+U.sunc.y+U.sunc.z>0.){let l=sunDir(r2());let ll=l*B_;let gs=dot(l,Ng);if((ll.z>0.&&gs>0.)||(s.trans>0.&&ll.z<0.&&gs<0.)){let e=eval(s,v,ll,w);if(vis(select(P2,P1,gs>0.),l,INF,1u)){let ps=1./(2.*PI*(1.-U.sun.w));let ww=ps/(ps+e.pdf);L+=clampL(be*e.f*U.sunc.rgb*thr*ww,select(U.x.y,1e6,b==0u));}}}}
  // ---- sky
  {var l=vec3f(0.,0.,1.);var some=true;if(!WINS||U.t.w<.5){l=envSample(r2());}else{let u=r2();let a=r1();if(a<U.e2.w){l=envSample(u);}else{let j=pick(u32(U.t.z),u32(U.t.w),pos,(a-U.e2.w)/(1.-U.e2.w));some=j.x>=0.;if(some){l=lampTake(u32(j.x),pos,u).d;}}}let ll=l*B_;let gs=dot(l,Ng);if(some&&((ll.z>0.&&gs>0.)||(s.trans>0.&&ll.z<0.&&gs<0.))){let pe=skyPdf(pos,l);if(pe>0.){let e=eval(s,v,ll,w);let c=be*e.f*envL(l)/pe*(pe/(pe+e.pdf));if(max(c.x,max(c.y,c.z))>1e-4){if(vis(select(P2,P1,gs>0.),l,INF,0u)){L+=clampL(c*thr,select(U.x.y,1e6,b==0u));}}}}}
  // ---- lamps
  if(LAMPS&&U.t.z>0.){let u=r2();let j=pick(0u,u32(U.t.z),pos,r1());if(j.x>=0.){let k=u32(j.x);let S_=lampTake(k,pos,u);let l=S_.d;let ll=l*B_;let gs=dot(l,Ng);if(S_.pdf>0.&&((ll.z>0.&&gs>0.)||(s.trans>0.&&ll.z<0.&&gs<0.))&&(U.lamp[k].p.w<.5||dot(l,lampN(k))<0.)){let e=eval(s,v,ll,w);let pl=S_.pdf*j.y;let c=be*e.f*U.lamp[k].c.rgb/(pl+e.pdf);if(max(c.x,max(c.y,c.z))>1e-4){if(vis(select(P2,P1,gs>0.),l,S_.t*.9998,1u)){L+=clampL(c*thr,select(U.x.y,1e6,b==0u));}}}}}
  // ---- next direction
  st[k0+2u]=vec4f(be,0.);st[k0+4u]=vec4f(L,s4.w);if(b+1u>=U.m.x){return;}
  let l=samp(s,v,w);if(abs(l.z)<1e-4||(l.z<0.&&s.trans<=0.)){return;}let e=eval(s,v,l,w);if(e.pdf<1e-9){return;}be*=e.f/e.pdf;let dn=normalize(B_*l);let gs=dot(dn,Ng);if(l.z>0.&&gs<=0.){return;}let rn=select(P2,P1,gs>0.);
  if(b>1u){let c=clamp(max(be.x,max(be.y,be.z)),.05,.98);if(r1()>c){return;}be/=c;}
  let q=go(rn,dn,false,e.pdf);be*=gBe;
  if(q.tri==NO){st[k0+4u]=vec4f(L+clampL(be*missL(rn,gD,select(e.pdf,-1.,gMir),b+1u),U.x.y),s4.w);return;}
  if(LAMPS&&q.tri==LAMP){st[k0+4u]=vec4f(L+clampL(be/max(gBe,vec3f(1e-6))*gEm,U.x.y),s4.w);return;}
  st[k0]=vec4f(gRo,e.pdf);st[k0+1u]=vec4f(gD,bitcast<f32>(rd_));st[k0+2u]=vec4f(be,f32(b+2u));st[k0+3u]=vec4f(q.t,q.u,q.v,bitcast<f32>(q.tri));st[k0+4u]=vec4f(L,bitcast<f32>(q.inst));}
// ================================================================ 4: add the finished sample to the picture
@compute @workgroup_size(8,8) fn sum(@builtin(global_invocation_id) id:vec3u){
 if(outside(id)){return;}let px=id.xy+U.tile.xy;let ai=(px.y*U.res.x+px.x)*5u;var L=st[(id.y*U.tile.z+id.x)*9u+4u].xyz;if(!(L.x<1e9&&L.y<1e9&&L.z<1e9&&L.x>=0.&&L.y>=0.&&L.z>=0.)){L=vec3f(0.);}let l=lum(L);acc[ai]+=vec4f(L,1.);acc[ai+3u]+=vec4f(l*l,l,0.,0.);}
