// figure.js - jointed people: loading, hands that reach a point, feet that stay on the ground, poses, faces. MIT licence.
//
// const P = await person('pip', { seed: 3 }); scene.add(P)              data/pip.rig.json and data/pip_*.bin, made by models/kit/figure.py
// pose(P, 'stand', t); P.face('smile')                                   a pose sets every joint, so it may be called for any t
// The front of a figure looks along -y. J = joints, H = points in the hands, X = things the figure wears or holds, dims = its measures.
import { THREE, load, recolor, faceNumber, hasFace } from './stage.js';
import { drift, EASE } from './act.js';

const V = (x, y, z) => new THREE.Vector3(x, y, z), D2R = Math.PI / 180, { sin, cos, PI, min, max, abs, floor } = Math;
export const rnd = (seed, k = 0) => { const x = sin(seed * 127.1 + k * 311.7 + 74.7) * 43758.5453; return x - floor(x); };

const RIGS = new Map();
const rig = n => { if (!RIGS.has(n)) RIGS.set(n, fetch(new URL(`data/${n}.rig.json`, document.baseURI)).then(r => { if (!r.ok) throw new Error(`data/${n}.rig.json is missing: build the figure in models/build.py`); return r.json(); })); return RIGS.get(n); };

// options: seed (own rhythm of breath and blinks), scale, colors ({ knit: 'knit_red' }), without (list of extras), faces (name of the face set, usually the name of the figure)
export async function person(name, o = {}) {
  const r = await rig(name), P = new THREE.Group(), J = P.J = {}, H = P.H = {}, X = P.X = {};
  P.name = name; P.faces = o.faces || name; P.dims = r.dims; P.seed = o.seed ?? 1; P.base = {};
  const group = (at, to, turn) => { const g = new THREE.Group(); g.position.set(...at); g.rotation.order = 'ZYX'; if (turn) g.rotation.set(...turn.map(v => v * D2R)); to.add(g); return g; };
  for (const [k, [parent, at]] of Object.entries(r.joints)) {
    J[k] = group(at, parent ? J[parent] : P); P.base[k] = V(...at);
    const m = await load(r.mesh?.[k] || `${name}_${k}`); J[k].add(m); if (k === 'head') P.faceMesh = m;
  }
  for (const [k, [joint, at]] of Object.entries(r.points || {})) H[k] = group(at, J[joint]);
  for (const [k, [joint, data, at, turn]] of Object.entries(r.extra || {})) if (!o.without?.includes(k)) {
    X[k] = group(at, J[joint], turn); X[k].add(await load(data)); X[k].home = { position: X[k].position.clone(), quaternion: X[k].quaternion.clone() };
  }
  // face('smile') shows the picture data/face_<faces>_smile.png and remembers it as the mood; face(name, false) only shows it
  P.face = (mood, remember = true) => { P.faceMesh.userData.face = faceNumber(`${P.faces}_${mood}`); if (remember) P.mood = mood; return P; };
  P.rest = () => {
    for (const k in J) { J[k].rotation.set(0, 0, 0); J[k].position.copy(P.base[k]); J[k].scale.setScalar(1); }
    for (const g of Object.values(X)) if (g.home) { g.position.copy(g.home.position); g.quaternion.copy(g.home.quaternion); }
    P.speed = 0; return P;
  };
  P.scale.setScalar(o.scale ?? r.scale ?? 1.25); if (o.colors) recolor(P, o.colors); return P.face('neutral');
}
// a thing in one hand: await give(P, 'R', 'lantern', { pos: [0, -.05, 0], as: 'lantern' }); then P.X.lantern
export async function give(P, side, thing, o = {}) {
  const g = new THREE.Group(); g.rotation.order = 'ZYX'; g.add(typeof thing === 'string' ? await load(thing) : thing); if (o.scale) g.scale.setScalar(o.scale);
  g.position.set(...(o.pos || [0, 0, 0])); P.H['hand' + side].add(g); return P.X[o.as || 'held' + side] = g;
}
// a thing between both hands: carry(P, box, SIZE) once, then pose(P, 'hold', t, SIZE) with the same SIZE = { w, d, h, y, z } (half sizes and middle, in metres before the scale of the figure)
export function carry(P, thing, { y = -.30, z = P.dims.torh * .55 } = {}) { const g = new THREE.Group(); g.position.set(0, y, z); thing.scale.setScalar(1 / P.scale.x); g.add(thing); P.J.hip.add(g); return P.X.carried = g; }

// ---------- hands ----------
// Brings one hand to a point in the space of the hip (metres before the scale); pole = direction in which the elbow points. Two bones, solved exactly.
export function reach(P, side, point, pole) {
  const g = side === 'R' ? -1 : 1, J = P.J, shoulder = J['arm' + side].position, a = P.dims.arm[0], b = -P.H['hand' + side].position.z;
  const d = V(...point).sub(shoulder), L = min(max(d.length(), abs(a - b) + .03), a + b - .0015), u = d.normalize(), p = V(...(pole || [g, .35, -.8]));
  p.addScaledVector(u, -p.dot(u)).normalize();
  const c = (a * a + L * L - b * b) / (2 * a * L), elbow = u.clone().multiplyScalar(a * c).addScaledVector(p, a * Math.sqrt(max(0, 1 - c * c)));
  const z = elbow.clone().normalize().negate(), fore = u.clone().multiplyScalar(L).sub(elbow).normalize(), bend = -fore.dot(z), y = fore.clone().addScaledVector(z, bend).negate();
  if (y.length() < .02) y.copy(p).addScaledVector(z, -p.dot(z));
  y.normalize(); const x = y.clone().cross(z);
  J['arm' + side].quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(x, y, z));
  J['fore' + side].rotation.set(-Math.acos(min(1, max(-1, bend))), 0, 0); return P;
}
// Turns a held thing so that its +z points along dir and its front (-y) along front, both in the space of the figure.
export function aim(P, name, dir, front = [0, -1, 0]) {
  const g = P.X[name]; if (!g) return P;
  P.updateMatrixWorld(true);
  const z = V(...dir).normalize(), y = V(...front).negate(); y.addScaledVector(z, -y.dot(z)).normalize();
  const q = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(y.clone().cross(z), y, z)), parent = new THREE.Quaternion(), own = new THREE.Quaternion();
  g.parent.getWorldQuaternion(parent); P.getWorldQuaternion(own); g.quaternion.copy(parent.invert().multiply(own).multiply(q)); return P;
}
// Lays the rounded end of a block hand on a surface: distance(v) = how far the point v (space of the hip) is away from it, normal = the way back.
function touch(P, k, point, pole, distance, normal) {
  const d = P.dims, r = .034, h = (d.aw - .026) / 2 - r, arm = P.J['arm' + k], fore = P.J['fore' + k];
  const v = V(), M = new THREE.Matrix4();
  for (let it = 0; it < 6; it++) {
    reach(P, k, point, pole);
    arm.updateMatrix(); fore.updateMatrix(); M.multiplyMatrices(arm.matrix, fore.matrix);
    let gap = Infinity;
    for (const x of [-h, 0, h]) for (const y of [-h, 0, h]) for (const z of [.034, .075, .113]) {
      gap = min(gap, distance(v.set(x, y, z - d.arm[1]).applyMatrix4(M)) - r);
    }
    if (abs(gap - .002) < .0007) break;
    for (let i = 0; i < 3; i++) point[i] += normal[i] * (.002 - gap);
  }
}

// ---------- feet ----------
// Puts a leg at a place of its own, whatever the torso does. Coordinates in the space of the figure.
function legAt(P, k, x, y, z, thigh, shin = 0) {
  const hip = P.J.hip, leg = P.J['leg' + k];
  hip.updateMatrix();
  leg.position.set(x, y, z).applyMatrix4(hip.matrix.clone().invert());
  leg.quaternion.copy(hip.quaternion).invert().multiply(new THREE.Quaternion().setFromAxisAngle(V(1, 0, 0), thigh));
  leg.scale.set(1, 1, 1 / hip.scale.z);
  P.J['shin' + k].rotation.x = shin - thigh;
}

const ground = P => P.dims.legh;
// The soles stay where the shot placed them, even when the torso turns or sways.
export function plant(P, split = .015) {
  for (const [k, g] of [['R', -1], ['L', 1]]) legAt(P, k, g * P.dims.u / 2, g * split, ground(P), 0);
  return P;
}

// ---------- poses: (P, t, options). Every figure sways, breathes and holds its head by its own seed ----------
const base = (P, t, o = {}) => {
  const s = o.seed ?? P.seed, { hip, neck } = P.J, sway = drift(t, s, .35); P.rest();
  hip.position.x = (rnd(s, 1) < .5 ? -.014 : .014) + sway * .008;
  hip.rotation.set((rnd(s, 4) - .5) * 2 * D2R, sway * 1.2 * D2R, (rnd(s, 5) - .5) * 8 * D2R);
  hip.scale.set(1, 1, 1 + sin(t * (1.5 + rnd(s, 3) * .5) + s) * .0035);
  neck.rotation.set((drift(t, s + 3, .5) * 4 + (o.nod ?? 0)) * D2R, ((rnd(s, 6) - .5) * 9 + drift(t, s + 5, .4) * 4 + (o.tilt ?? 0)) * D2R, ((rnd(s, 7) - .5) * 14 + drift(t, s + 7, .3) * 10 + (o.turn ?? 0)) * D2R);
  for (const [k, g] of [['R', 1], ['L', -1]]) {
    P.J['arm' + k].rotation.set((-2 - rnd(s, 8 + g) * 7 + drift(t, s + 9 + g, .6) * 3) * D2R, g * (4 + rnd(s, 11 + g) * 5) * D2R, 0);
    P.J['fore' + k].rotation.set(-(6 + rnd(s, 14 + g) * 16) * D2R, 0, 0);
  }
  return s;
};
export const POSE = {
  stand(P, t, o) { base(P, t, o); return P; },
  sit(P, t, o = {}) {                                                   // the origin lies on the seat, the shins hang free below its edge
    const seed = base(P, t, o), d = P.dims, J = P.J, lean = (o.lean ?? 3) * D2R;
    J.hip.position.set(0, 0, .002);
    J.hip.rotation.set(lean, 0, 0);
    J.hip.scale.z = 1;
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      const w = (o.swing ?? 5) * sin(t * (2 + rnd(seed, 20)) + (g < 0 ? 0 : 2.4));
      J['leg' + k].position.z = d.lw / 2;
      J['leg' + k].rotation.set(-PI / 2 - lean, 0, g * .037);
      J['shin' + k].rotation.x = (86 + (o.knee ?? 0) + w) * D2R;
      if (!o.free) {
        // Fold the elbow down beside the ribs, then turn in across the knee.
        const hand = [g * (d.u * .742 + g * .008), -d.knee - .070 + g * .007,
          d.lw + (d.aw - .026) / 2 + .021 + g * .002 + (lean - 3 * D2R) * d.knee];
        J['arm' + k].position.y -= .022;
        reach(P, k, hand, [g, -.14, -.35]);
      }
    }
    return P;
  },
  lie(P, t, o = {}) {
    const s = base(P, t, { ...o, tilt: 0 }), J = P.J;
    // The torso is inclined from the hips, so that the back of the hair rests on the mattress. Long hair needs more recline (about .29).
    const recline = o.recline ?? .11;
    J.hip.position.set(0, 0, P.dims.D / 2 + .027);
    J.hip.rotation.set(-PI / 2 + recline, 0, 0);
    J.hip.scale.z = 1;
    J.neck.rotation.set((o.nod ?? 12) * D2R, 0, ((o.turn ?? 0) + drift(t, s, .2) * 2) * D2R);
    for (const [k, g] of [['R', 1], ['L', -1]]) {
      J['arm' + k].rotation.set((g > 0 ? -2 : -11) * D2R, g * (g > 0 ? 7 : 15) * D2R, 0);
      J['fore' + k].rotation.set((g > 0 ? -8 : -43) * D2R, 0, 0);
      J['leg' + k].position.y += .0107;
      J['leg' + k].rotation.set(-recline, g * 2 * D2R, 0);
    }
    const u = max(0, min(1, o.kick ?? 0));
    J.legR.rotation.x -= 82 * u * D2R;
    J.shinR.rotation.x = 40 * u * (1 - u) * 4 * D2R;
    return P;
  },
  wave(P, t, o = {}) {
    const s = base(P, t, o), k = o.side || (rnd(s, 30) < .5 ? 'R' : 'L'), g = k === 'R' ? -1 : 1, w = sin(t * (o.f ?? 6 + rnd(s, 31) * 3) + s * 3);
    reach(P, k, [g * (P.dims.sx + .09 + w * .07), -.09 - .03 * rnd(s, 32), P.dims.torh + .24 * (o.up ?? 1) + .02 * w], [g, .5, -.35]);
    P.J.hip.rotation.y += g * -2.5 * D2R;
    return P;
  },
  ears(P, t, o = {}) {                                                  // hands over the ears
    base(P, t, { ...o, nod: 8 + (o.nod ?? 0) });
    P.J.neck.rotation.y *= .22; P.J.neck.rotation.z *= .18;
    P.J.neck.updateMatrix();
    const inv = P.J.neck.matrix.clone().invert();
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      const ear = V(g * (.244 + (o.hair ?? 0)), 0, .176).applyMatrix4(P.J.neck.matrix);
      const h = (P.dims.aw - .026) / 2;
      touch(P, k, [ear.x + g * h, ear.y - .014, ear.z + g * .013],
        [g, .22 + g * .24, -.32], v => {
          v.applyMatrix4(inv);
          return Math.hypot(max(0, abs(v.x) - .244 - (o.hair ?? 0)), max(0, abs(v.y) - .045), max(0, abs(v.z - .176) - .05));
        }, [g, 0, 0]);
    }
    P.J.hip.rotation.x = 4 * D2R;
    return P;
  },
  sing(P, t, o = {}) {                                                  // hands: 'wide' or 'heart'; big 0..1
    const s = base(P, t, { ...o, nod: -9 + 5 * sin(t * 2.1 + (o.seed ?? P.seed)) + (o.nod ?? 0) }), d = P.dims, x = d.sx, z = d.torh;
    const a = o.big ?? .5 + rnd(s, 40) * .5, w = sin(t * 2.6 + s) * .03;
    P.J.hip.rotation.y = sin(t * 2.6 + s) * 3.5 * D2R;
    if ((o.hands || (rnd(s, 41) < .4 ? 'heart' : 'wide')) === 'wide') {
      for (const [k, g] of [['R', -1], ['L', 1]]) reach(P, k, [g * (x + .17 + .14 * a), -.13 - .06 * a + g * .04, z - .16 + .26 * a + (.065 + w) * g], [g * .4, .5, -1]);
    } else {
      reach(P, 'R', [-.12, -d.D / 2 - (d.aw - .026) / 2 - (o.chest ?? .022), z - .17], [-1, -.1, -.5]);
      reach(P, 'L', [x + .26, -.16, z - .06 + w], [.4, .5, -1]);
    }
    return P;
  },
  shrug(P, t, o = {}) {
    base(P, t, { ...o, tilt: 9, nod: -3 });
    const u = o.up ?? 1;
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      P.J['arm' + k].position.z += .035 * u;
      reach(P, k, [g * (P.dims.sx + .16 + .037 * g), -.25 + g * .025, P.dims.torh - .24 + (.06 + g * .051) * u], [g * .3, .6, -1]);
    }
    return P;
  },
  // Walk and run: f = strides per second. The foot on the ground moves exactly against the body, so there is no sliding if the shot moves
  // the figure along its own -y by P.speed metres per second (P.speed is set here).
  gait(P, t, o = {}) {
    P.rest();
    const seed = o.seed ?? P.seed, run = o.run ?? 1, d = P.dims, hip = P.J.hip;
    // Frequency is strides/s. The stance interval consumes exactly 2*strideHalf.
    const f = o.f ?? (run ? 2.55 : 1.65) * (1 + (rnd(seed, 50) - .5) * .10);
    const phase = t * f + (o.phase ?? rnd(seed, 51)), duty = run ? .34 : .55;
    const arc = min(o.swing ?? (run ? 49 : 29), d.swing ?? 55) * D2R;
    const strideHalf = d.knee * sin(arc), stride = 2 * strideHalf / duty;
    P.speed = stride * f * P.scale.x;
    const angle = 2 * PI * (phase - duty / 2), weight = cos(angle);
    const bob = sin(angle) ** 2;
    hip.position.set(-weight * (run ? .019 : .026), 0, ground(P) + (run ? .038 : -.019) * bob);
    hip.rotation.set((run ? 10 : 2.5) * D2R, -.043 * weight, sin(angle - .22) * (run ? .13 : .065));
    P.J.neck.rotation.set((run ? -7 : 0) * D2R + drift(t, seed) * .045 + (o.nod ?? 0) * D2R,
      .036 * weight + .024, -hip.rotation.z * .73 + (o.turn ?? 0) * D2R);
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      const u = phase + (g > 0 ? .5 : 0) - floor(phase + (g > 0 ? .5 : 0));
      let thigh, shin = 0, h;
      if (u <= duty) {
        // The shin stays vertical. Its entire sole travels exactly opposite root translation.
        thigh = Math.asin((stride * u - strideHalf) / d.knee);
        h = ground(P) - d.knee * (1 - cos(thigh));
      } else {
        const v = (u - duty) / (1 - duty), lift = sin(PI * v) ** 2;
        thigh = arc * (1 - 2 * EASE.io(v)) - .26 * arc * sin(PI * v) ** 3;
        shin = arc * (run ? 1.39 : .28) * lift * (1 + .37 * sin(2 * PI * v));
        // The toe projects beyond the shin. Raise the moving knee enough to clear it.
        const clearance = (d.lw / 2 + .136) * sin(shin) + (run ? .036 : .020) * lift;
        const sole = d.knee * cos(thigh) + (ground(P) - d.knee) * cos(shin);
        h = sole + clearance;
      }
      legAt(P, k, g * d.u / 2, 0, h, thigh, shin);
      const drag = g * sin(angle - (run ? .53 : .35));
      P.J['arm' + k].rotation.set((run ? .76 : .41) * drag, -g * (.12 + rnd(seed, k === 'R' ? 52 : 53) * .06), 0);
      P.J['fore' + k].rotation.x = -(run ? 1.12 + .25 * drag : .27 + .15 * drag);
    }
    return P;
  },
  run(P, t, o) { return POSE.gait(P, t, { ...o, run: 1 }); },
  walk(P, t, o) { return POSE.gait(P, t, { ...o, run: 0 }); },
  post(P, t, o = {}) {                                                  // both hands round a post at (0, y)
    const seed = base(P, t, { ...o, nod: -6 }), d = P.dims, r = o.r ?? .056 / P.scale.x;
    const y = o.y ?? -(d.D / 2 + r + .157), z = d.torh * (.66 + rnd(seed, 60) * .1);
    const hip = P.J.hip;
    hip.position.x = 0; hip.rotation.set((o.lean ?? 0) * D2R, 0, 0); hip.updateMatrix();
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      P.J['arm' + k].position.y -= .103;
      const target = V(g * (r + (d.aw - .026) / 2), y, d.legh + z - g * .065).applyMatrix4(hip.matrix.clone().invert());
      touch(P, k, target.toArray(), [g, -.15, -.55], v => {
        v.applyMatrix4(hip.matrix);
        return Math.hypot(v.x, v.y - y) - r;
      }, [g, 0, 0]);
    }
    P.J.neck.rotation.z = (rnd(seed, 61) < .5 ? -1 : 1) * (26 + 13 * rnd(seed, 62)) * D2R;
    return P;
  },
  rope(P, t, o = {}) {                                                  // hangs on a rope and swings
    const seed = base(P, t, o), p = sin(t * (o.f ?? 1.1) * 2 * PI + (o.phase ?? rnd(seed, 70)));
    const d = P.dims, r = o.r ?? .02, hip = P.J.hip;
    hip.position.set(0, 0, d.legh - .018); hip.rotation.set((-11 - 4 * p) * D2R, 0, 0);
    hip.scale.z = 1; hip.updateMatrix();
    P.J.neck.rotation.set((7 + 3 * p) * D2R, .04, (rnd(seed, 71) - .5) * .35);
    const z = d.legh + d.torh * .68;
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      P.J['arm' + k].position.y -= .04;
      const goal = V(g * (r + .105), -.228 + .024 * p + g * .023, z).applyMatrix4(hip.matrix.clone().invert());
      touch(P, k, goal.toArray(), [g, -.16, -.55 + g * .15], v => {
        v.applyMatrix4(hip.matrix);
        return Math.hypot(v.x, v.z - z) - r;
      }, [g, 0, 0]);
      const angle = g * (g < 0 ? .40 : .26);
      legAt(P, k, g * d.u / 2, 0, ground(P) - d.knee * (1 - cos(angle)), angle);
    }
    return P;
  },
  // both hands flat on the two sides of a thing in front of the chest: w, d, h = its half width, half depth and half height, y, z = its middle.
  // carry() puts the thing there, so that hands and thing always agree.
  hold(P, t, o = {}) {
    base(P, t, o);
    const d = P.dims, hand = (d.aw - .026) / 2, { w = .15, d: deep = .065, h = .115, y = -.30, z = d.torh * .55 } = o, hip = P.J.hip;
    hip.position.x = 0; hip.rotation.set(0, 0, 0); hip.scale.z = 1;
    for (const [k, g] of [['R', -1], ['L', 1]]) {
      P.J['arm' + k].position.y -= .03;
      touch(P, k, [g * (w + hand), y, z + g * .3 * h], [g, .12, -.65 + g * .26],
        v => Math.hypot(max(0, abs(v.x) - w), max(0, abs(v.y - y) - deep), max(0, abs(v.z - z) - h)), [g, 0, 0]);
    }
    return P;
  },
};
const FREE = ['sit', 'lie', 'rope', 'walk', 'run', 'gait'];              // poses in which the feet are not simply standing
export const standing = P => !FREE.includes(P.action.name);
// options that every standing pose understands: nod, tilt, turn (head, degrees), seed
export function pose(P, name, t = 0, o = {}) {
  if (!POSE[name]) throw new Error(`no pose "${name}": use ${Object.keys(POSE).join(', ')}`);
  P.action = { name, options: o }; POSE[name](P, t, o); return standing(P) ? plant(P) : P;
}

// ---------- faces ----------
// words: [[start, end, 'text'], ...] in seconds. Gives the mood for this moment: an open mouth on the vowels, closed between the words.
export function mouth(t, words, { a = 'sing1', o = 'sing2', rest = 'neutral' } = {}) {
  for (const [from, to, text = 'la'] of words) if (t >= from && t < to) {
    const vowels = text.toLowerCase().match(/[aeiouy]+/g) || ['a'], x = (t - from) / (to - from) * vowels.length, i = min(vowels.length - 1, floor(x));
    if ((x - i > .88 && i < vowels.length - 1) || (t > to - .05 && to - from > .2)) return o;
    return 'ou'.includes(vowels[i][0]) ? o : a;
  }
  return rest;
}
// the same mood with natural blinks; at: forced times. A mood with its own blink picture (smile_blink) uses it.
export function withBlink(P, t, mood, at = []) {
  const shut = hasFace(`${P.faces}_${mood}_blink`) ? mood + '_blink' : 'blink';
  for (const x of at) if (t >= x && t < x + .13) return shut;
  const every = 3.1 + rnd(P.seed, 1) * 2.2; return (t + rnd(P.seed, 2) * every) % every < .12 ? shut : mood;
}
