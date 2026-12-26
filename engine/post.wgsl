// From traced samples to a finished picture: noise cleaning guided by geometry, bloom, film tone curve.
struct P{size:vec4u,a:vec4f,b:vec4f};   // size: w h step seed | a: exposure bloom grain contrast | b: saturation vignette halation keep-noise
@group(0) @binding(0) var<uniform> U:P;
@group(0) @binding(1) var<storage,read> acc:array<vec4f>;
@group(0) @binding(2) var<storage,read_write> S:array<vec4f>;    // source of a filter step
@group(0) @binding(3) var<storage,read_write> D:array<vec4f>;    // its result
@group(0) @binding(4) var<storage,read_write> gn_:array<vec4f>;   // normal, depth
@group(0) @binding(5) var<storage,read_write> ga:array<vec4f>;   // albedo, depth slope
@group(0) @binding(6) var<storage,read_write> FS:array<vec4f>;   // light in the air
@group(0) @binding(7) var<storage,read_write> FD:array<vec4f>;
@group(0) @binding(8) var<storage,read_write> outp:array<u32>;
fn lum(c:vec3f)->f32{return dot(c,vec3f(.2126,.7152,.0722));}
fn at(p:vec2i)->u32{let q=clamp(p,vec2i(0),vec2i(U.size.xy)-1);return u32(q.y)*U.size.x+u32(q.x);}
fn ok(v:vec4f,e:vec4f)->vec4f{return select(e,v,all(abs(v)<vec4f(1e12)));}   // one broken number would spread through every filter step
fn raw(p:vec2i)->vec3f{let i=at(p)*5u;return acc[i].xyz/max(acc[i].w,1.);}
@compute @workgroup_size(8,8) fn prep(@builtin(global_invocation_id) id:vec3u){if(any(id.xy>=U.size.xy)){return;}let p=vec2i(id.xy);let o=at(p);let i=o*5u;let n=max(acc[i].w,1.);var c=raw(p);
 var mx=0.;var av=vec3f(0.);for(var y=-1;y<=1;y++){for(var x=-1;x<=1;x++){if(x==0&&y==0){continue;}let k=raw(p+vec2i(x,y));mx=max(mx,lum(k));av+=k;}}let l=lum(c);if(l>mx*1.8+.04){c=c*(mx*1.8+.04)/l;} // single hot pixels
 let al=max(acc[i+1u].xyz/n,vec3f(.02));let m1=acc[i+3u].y/n;let v=max(0.,acc[i+3u].x/n-m1*m1)/n;let d=min(acc[i+2u].w/n,3000.);let dx=min(acc[at(p+vec2i(1,0))*5u+2u].w,acc[at(p+vec2i(1,0))*5u+2u].w)/n-d;let dy=acc[at(p+vec2i(0,1))*5u+2u].w/n-d;let ex=d-acc[at(p-vec2i(1,0))*5u+2u].w/n;let ey=d-acc[at(p-vec2i(0,1))*5u+2u].w/n;
 let la=lum(al);S[o]=ok(vec4f(c/al,v/(la*la)),vec4f(0.));gn_[o]=ok(vec4f(acc[i+2u].xyz/n,d),vec4f(0.,0.,0.,3000.));ga[o]=ok(vec4f(al,max(min(abs(dx),abs(ex)),min(abs(dy),abs(ey)))+5e-4*d+1e-4),vec4f(.5,.5,.5,1.));FS[o]=ok(vec4f(acc[i+4u].xyz/n,1.),vec4f(0.,0.,0.,1.));}
@compute @workgroup_size(8,8) fn clean(@builtin(global_invocation_id) id:vec3u){if(any(id.xy>=U.size.xy)){return;}let p=vec2i(id.xy);let o=at(p);let s=i32(U.size.z);let c0=S[o];let n0=gn_[o];let a0=ga[o];let l0=lum(c0.xyz);
 var gv=0.;for(var y=-1;y<=1;y++){for(var x=-1;x<=1;x++){gv+=S[at(p+vec2i(x,y))].w*(1./f32(1+abs(x)))*(1./f32(1+abs(y)))*.25;}}let sd=2.4*sqrt(max(gv,0.))+1e-4;
 let K=array<f32,3>(.375,.25,.0625);var C=c0.xyz*K[0]*K[0];var V=c0.w*K[0]*K[0]*K[0]*K[0];var W=K[0]*K[0];
 for(var y=-2;y<=2;y++){for(var x=-2;x<=2;x++){if(x==0&&y==0){continue;}let q=p+vec2i(x,y)*s;if(any(q<vec2i(0))||any(q>=vec2i(U.size.xy))){continue;}let j=at(q);let c=S[j];let n=gn_[j];let a=ga[j].xyz;let dn=n.xyz-n0.xyz;let da=a-a0.xyz;
  let w=K[abs(x)]*K[abs(y)]*exp(-abs(l0-lum(c.xyz))/sd-abs(n.w-n0.w)/(a0.w*f32(s)*f32(abs(x)+abs(y))*1.6)-dot(dn,dn)*18.-dot(da,da)*50.);C+=c.xyz*w;V+=c.w*w*w;W+=w;}}
 D[o]=vec4f(C/W,V/(W*W));}
@compute @workgroup_size(8,8) fn air(@builtin(global_invocation_id) id:vec3u){if(any(id.xy>=U.size.xy)){return;}let p=vec2i(id.xy);let o=at(p);let s=i32(U.size.z);let d0=gn_[o].w;let c0=FS[o].xyz;var m=0.;var m2=0.;for(var y=-2;y<=2;y++){for(var x=-2;x<=2;x++){let l=lum(FS[at(p+vec2i(x,y)*s)].xyz);m+=l;m2+=l*l;}}m/=25.;let sd=sqrt(max(0.,m2/25.-m*m))*1.6+1e-4;let l0=mix(lum(c0),m,.6);
 var C=vec3f(0.);var W=0.;for(var y=-2;y<=2;y++){for(var x=-2;x<=2;x++){let j=at(p+vec2i(x,y)*s);let c=FS[j].xyz;let w=exp(-f32(x*x+y*y)*.22-abs(lum(c)-l0)/sd-abs(gn_[j].w-d0)/(.05*d0+.05));C+=c*w;W+=w;}}FD[o]=vec4f(C/max(W,1e-6),1.);}
@compute @workgroup_size(8,8) fn comb(@builtin(global_invocation_id) id:vec3u){if(any(id.xy>=U.size.xy)){return;}let o=at(vec2i(id.xy));let i=o*5u;let n=max(acc[i].w,1.);let al=ga[o].xyz;D[o]=vec4f(mix(S[o].xyz*al,acc[i].xyz/n,U.b.w)+FS[o].xyz,1.);}
// ---- bloom pyramid: level k lives in FS at an offset; S = full picture
fn off(k:u32)->vec4u{var o=0u;var w=(U.size.x+1u)/2u;var h=(U.size.y+1u)/2u;for(var i=0u;i<k;i++){o+=w*h;w=(w+1u)/2u;h=(h+1u)/2u;}return vec4u(o,w,h,0u);}
fn rd(k:i32,p:vec2i)->vec3f{if(k<0){let q=clamp(p,vec2i(0),vec2i(U.size.xy)-1);return min(D[u32(q.y)*U.size.x+u32(q.x)].xyz,vec3f(30.));}let f=off(u32(k));let q=clamp(p,vec2i(0),vec2i(f.yz)-1);return FD[f.x+u32(q.y)*f.y+u32(q.x)].xyz;}
@compute @workgroup_size(8,8) fn down(@builtin(global_invocation_id) id:vec3u){let k=U.size.z;let f=off(k);if(any(id.xy>=f.yz)){return;}let p=vec2i(id.xy)*2;var c=vec3f(0.);let K=array<f32,4>(.125,.375,.375,.125);for(var y=0;y<4;y++){for(var x=0;x<4;x++){c+=rd(i32(k)-1,p+vec2i(x-1,y-1))*K[x]*K[y];}}FD[f.x+id.y*f.y+id.x]=vec4f(c,1.);}
fn smp(k:u32,uv:vec2f)->vec3f{let f=off(k);let q=uv*vec2f(f.yz)-.5;let i=vec2i(floor(q));let w=q-floor(q);let ww=w*w*(3.-2.*w);return mix(mix(rd(i32(k),i),rd(i32(k),i+vec2i(1,0)),ww.x),mix(rd(i32(k),i+vec2i(0,1)),rd(i32(k),i+vec2i(1,1)),ww.x),ww.y);}
fn soft(k:u32,uv:vec2f)->vec3f{let f=off(k);let e=1./vec2f(f.yz);return (smp(k,uv)*2.+smp(k,uv+vec2f(e.x,0.))+smp(k,uv-vec2f(e.x,0.))+smp(k,uv+vec2f(0.,e.y))+smp(k,uv-vec2f(0.,e.y)))/6.;}
fn curve(x:vec3f)->vec3f{let a=x*x;let b=a*a;return 15.5*b*a-40.14*b*x+31.96*b-6.868*a*x+.4298*a+.1191*x-.00232;}
fn hs(a:u32)->f32{var x=a;x^=x>>16u;x*=0x7feb352du;x^=x>>15u;x*=0x846ca68bu;x^=x>>16u;return f32(x>>8u)/16777216.;}
@compute @workgroup_size(8,8) fn tone(@builtin(global_invocation_id) id:vec3u){if(any(id.xy>=U.size.xy)){return;}let wh=vec2f(U.size.xy);let uv=(vec2f(id.xy)+.5)/wh;let o=id.y*U.size.x+id.x;var c=D[o].xyz;
 // gentle sharpening of the cleaned picture
 let pi=vec2i(id.xy);let bl=(rd(-1,pi+vec2i(1,0))+rd(-1,pi-vec2i(1,0))+rd(-1,pi+vec2i(0,1))+rd(-1,pi-vec2i(0,1)))*.25;let lc=lum(c);c*=clamp((lc+(lc-lum(bl))*.35)/max(lc,1e-5),.7,1.4);
 let g=soft(1u,uv)*.30+soft(2u,uv)*.26+soft(3u,uv)*.20+soft(4u,uv)*.14+soft(5u,uv)*.10;c=c*(1.-U.a.y)+g*U.a.y;let hl=max(soft(2u,uv)-1.3,vec3f(0.));c+=hl*vec3f(.085,.022,.004)*U.b.z;
 let q=(uv-.5)*vec2f(1.5,2.);c*=1.-U.b.y*pow(clamp(length(q)-.45,0.,1.),1.7);c*=U.a.x;
 let M=mat3x3f(vec3f(.842479062253094,.0423282422610123,.0423756549057051),vec3f(.0784335999999992,.878468636469772,.0784336),vec3f(.0792237451477643,.0791661274605434,.879142973793104));let Mi=mat3x3f(vec3f(1.19687900512017,-.0528968517574562,-.0529716355144438),vec3f(-.0980208811401368,1.15190312990417,-.0980434501171241),vec3f(-.0990297440797205,-.0989611768448433,1.15107367264116));
 c=M*max(c,vec3f(1e-10));c=clamp((log2(c)+12.47393)/16.5,vec3f(0.),vec3f(1.));c=max(curve(c),vec3f(0.));c=pow(c,vec3f(U.a.w));let l=lum(c);c=max(vec3f(l)+(c-l)*U.b.x,vec3f(0.));c=clamp(Mi*c,vec3f(0.),vec3f(1.));
 let r=hs(id.x*1973u+id.y*9277u+U.size.w*26699u)+hs(id.x*7919u+id.y*3571u+U.size.w*104729u)-1.;let y=lum(c);c+=r*U.a.z*(.35+2.8*y*(1.-y));let b=vec3u(clamp(c,vec3f(0.),vec3f(1.))*255.+.5);outp[o]=b.x|(b.y<<8u)|(b.z<<16u)|0xff000000u;}
