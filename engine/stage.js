// stage.js - materials, loading, the shots, and the finished picture of any moment of the film. MIT licence.
//
// index.html calls run({ materials, plan }). shots.json names the shots; every shot is a module shots/NAME.js with
//   export const light = 'dusk', sets = ['street'];                    a preset of light.js; sets: modules in sets/ (or names of built geometry)
//   export async function make({ scene, load, sets, THREE }) { ... return A }          once: people and things
//   export function pose(A, t, cam) { ... return { lens, focus, lamps, ... } }         for every part of a frame: everything that moves
//   export const sub = 8, spp = 24;                                    optional: moments per frame and rays per point
// t = seconds since the start of the shot. pose() may be called in any order and must give the same picture for the same t.
import * as THREE from './vendor/three.module.min.js';
import { Tracer } from './pt.js';
import { Post } from './post.js';
import { light, gaffer } from './light.js';
export { THREE };

const query = new URLSearchParams(location.search), here = name => new URL(name, document.baseURI).href;
async function get(name, kind = 'json') { const r = await fetch(here(name)); if (!r.ok) throw new Error(`${name} is missing: run "cinema.mjs build PROJECT"`); return r[kind](); }

// ---------- materials ----------
// name: [kind, colour, second colour, roughness, { metal, scale, bump, coat, sheen, sss, w, f0 }], or only '#rrggbb' for painted wood or metal. See references/materials.md
const DEFINED = {}, MADE = new Map();
export function mat(name) {
  if (MADE.has(name)) return MADE.get(name);
  let d = DEFINED[name]; if (!d) { console.log(`no material "${name}" in materials.js: it is shown in pink`); d = '#ff00ff'; }
  if (typeof d === 'string') d = [2, d, d, .40, { bump: .0035, coat: .25 }];
  const o = d[4] || {}, m = new THREE.MeshPhysicalMaterial({ color: new THREE.Color(d[1]), roughness: d[3], metalness: o.metal || 0, clearcoat: o.coat || 0, sheen: o.sheen || 0 });
  m.name = name; m.userData = { kind: d[0], c2: d[2], scale: o.scale, bump: o.bump, sss: o.sss, w: o.w, f0: o.f0 }; MADE.set(name, m); return m;
}
// other colours for one copy, without new geometry: recolor(house, { plaster: 'plaster_pink' })
export function recolor(root, map) {
  const f = m => map[m.name] ? mat(map[m.name]) : m;
  root.traverse(o => { if (o.isMesh) o.material = Array.isArray(o.material) ? o.material.map(f) : f(o.material); }); return root;
}

// ---------- geometry built by models/build.py ----------
const FILES = new Map();
export async function load(name) {                                      // the same name shares one geometry
  if (!FILES.has(name)) FILES.set(name, read(name));
  const a = await FILES.get(name), m = new THREE.Mesh(a.geometry, a.material); m.name = name; return m;
}
async function read(name) {
  const j = await get(`data/${name}.json`), a = await get(`data/${name}.bin`, 'arrayBuffer'), g = new THREE.BufferGeometry(); let o = 0;
  const floats = (n, size) => { const r = new THREE.BufferAttribute(new Float32Array(a, o, n * size), size); o += n * size * 4; return r; };
  g.setAttribute('position', floats(j.nv, 3)); g.setAttribute('normal', floats(j.nv, 3)); g.setAttribute('uv', floats(j.nv, 2));
  g.setIndex(new THREE.BufferAttribute(new Uint32Array(a, o, j.nt * 3), 1)); o += j.nt * 12;
  const bytes = () => { const r = new Uint8Array(a, o, j.nt); o += j.nt + (4 - j.nt % 4) % 4; return r; };
  g.userData.mat = bytes(); g.userData.tint = bytes();                  // per triangle: which material of the list, and a random shade
  if (j.ref > 1) { g.userData.rs = j.ref; g.userData.ref = new Float32Array(a, o, j.nv * j.ref); }
  return new THREE.Mesh(g, j.mats.map(mat));
}

// ---------- the printed faces ----------
let faceNames = [];
export function faceNumber(name) {
  if (typeof name === 'number') return name;
  const i = faceNames.indexOf(name); if (i < 0) throw new Error(`no face "${name}" in data/faces.json: draw it in models/build.py`); return i;
}
export const hasFace = name => faceNames.includes(name);

// ---------- the film ----------
export async function run({ materials = {}, plan = {} }) {
  try {
    Object.assign(DEFINED, materials);
    const film = await get('shots.json'), size = +(query.get('s') || 1), even = v => Math.max(2, Math.round(v * size / 2) * 2);
    const W = even(film.width || 1080), H = even(film.height || 1920), fps = film.fps || 24, frames = film.frames || Math.max(...film.shots.map(s => s.to)) + 1;
    const canvas = document.querySelector('canvas') || document.body.appendChild(document.createElement('canvas')); canvas.width = W; canvas.height = H;
    const pen = canvas.getContext('2d', { willReadFrequently: true });
    // A full-size picture is computed in strips: one long step makes the graphics driver give up. The pixels are the same.
    const strip = +(query.get('strip') || (W * H > 1e6 ? 320 : 0));

    faceNames = (await get('data/faces.json').catch(() => ({ names: [] }))).names;
    const tr = new Tracer(W, H); let post, now = null; const ready = new Map();
    const shot = async i => {
      const { name } = film.shots[i], S = await import(here(`shots/${name}.js`)), scene = new THREE.Scene(), sets = {};
      for (const n of S.sets || []) {
        const module = await import(here(`sets/${n}.js`)).catch(e => { if (/Failed to fetch/.test(e.message)) return null; throw e; });
        scene.add(sets[n] = module ? await module.build({ THREE, load, recolor, mat }) : await load(n));
      }
      const A = await S.make({ scene, load, recolor, mat, sets, THREE }) || {};
      const cam = new THREE.PerspectiveCamera(40, W / H, .01, 1e4); cam.up.set(0, 0, 1);
      const { light: named, ...own } = query.has('light') ? {} : plan[name] || {};    // --q light=night: another preset, without the plan
      return { S, A, scene, cam, own, base: light(query.get('light') || named || S.light || 'day'), L: {} };
    };
    const enter = async i => {
      if (now === i) return ready.get(i);
      if (!ready.has(i)) ready.set(i, await shot(i));
      const s = ready.get(i); tr.collect(s.scene);
      if (!post) {                                                      // first picture: open the card, translate the programs, load faces and sky
        await tr.open(); tr.d.lost.then(() => { window.__contextLost = true; }); await tr.compile(); post = await new Post(tr).open();
        await tr.setFaces(faceNames.length ? faceNames.map(n => here(`data/face_${n}.png`)) : [canvas.toDataURL()]);
        const sky = s.base.env.a, e = await get(`data/${sky}.env.json`);
        tr.setEnv(e.w, e.h, new Uint16Array(await get(`data/${sky}.env.bin`, 'arrayBuffer')), e.cw, e.ch, new Float32Array(await get(`data/${sky}.cdf.bin`, 'arrayBuffer')));
      } else await tr.program({ ...tr.use, CLEAR: tr.list.some(b => b.T.clear) });
      tr.setScene(s.scene); now = i; console.log('shot', film.shots[i].name, JSON.stringify(tr.stat)); return s;
    };
    // everything of the shot at one moment: people, things, camera, light
    const set = (s, t) => { Object.assign(s.L, s.base, s.S.pose(s.A, t, s.cam)); s.L.time = t; gaffer(s.L, s.own, s.cam); s.cam.updateProjectionMatrix(); return Tracer.cam(s.cam, s.L); };

    async function draw(i, t) {
      const s = await enter(i), sub = +(query.get('sub') || s.S.sub || 4), spp = +(query.get('spp') || s.S.spp || 16);
      const open = .5 / fps, n = Math.max(1, Math.round(spp / sub));    // the shutter is open for half of the frame
      s.S.deform?.(s.A, t, tr); tr.clear();
      for (let k = 0; k < sub; k++) {
        const a = set(s, t - open / 2 + open * k / sub), b = set(s, t - open / 2 + open * (k + 1) / sub);
        set(s, t - open / 2 + open * (k + .5) / sub); tr.updateInstances(); await tr.sample(n, a, b, s.L, strip);
      }
      pen.putImageData(new ImageData(await post.picture(s.L), W, H), 0, 0);
    }
    let line = Promise.resolve();                                       // one picture after the other
    window.renderAt = t => line = line.catch(() => { }).then(async () => {
      const f = Math.min(frames - 1, Math.max(0, Math.floor(t * fps + 1e-6))), i = film.shots.findIndex(s => f >= s.from && f <= s.to);
      if (i < 0) throw new Error(`no shot in shots.json covers frame ${f}`);
      await draw(i, (f - film.shots[i].from + .5) / fps); return i;
    });
    window.frameData = () => canvas.toDataURL('image/png');
    window.FILM = { title: film.title, fps, frames, width: W, height: H, shots: film.shots };
    if (!navigator.gpu || !await navigator.gpu.requestAdapter()) throw new Error('this browser gives no WebGPU graphics card');
    window.READY = { ok: true };
    if (!query.has('quiet')) await window.renderAt(+(query.get('t') || 0));
  } catch (e) { console.log('FAIL', e.stack || e); window.READY = { ok: false, error: String(e.message || e) }; }
}
