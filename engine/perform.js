// perform.js - acting on top of a pose: life in a held pose, looks, double takes, landings, speech. MIT licence.
//
// Set the pose first, then one of these: pose(P, 'stand', t); P.face('smile'); alive(P, t). Each of them starts again from the pose,
// so any order of times gives the same picture. t and t0 are seconds. The numbers are written in frames of a film with 24 per second.
import { THREE } from './stage.js';
import { EASE, key, drift } from './act.js';
import { pose, plant, standing, rnd, mouth, withBlink } from './figure.js';

const { PI, sin, min, max } = Math;
const clamp = x => min(1, max(0, x)), ease = x => EASE.io(clamp(x));
const held = (P, t) => { const { name = 'stand', options } = P.action ?? {}; return pose(P, name, t, options); };
const planted = P => standing(P) ? plant(P) : P;

// A number that goes from one value to another like a living thing: a short swing back, 3 to 5 frames of movement, a small overshoot.
// pose(P, 'shrug', t, { up: settle(t, 1.2) })
export function settle(t, t0, from = 0, to = 1, frames = 4) {
  const f = min(5, max(3, frames)), v = key((t - t0) * 24, [[-2, 0], [0, -.065], [f, 1.065], [f + 2, .992], [f + 3, 1]]);
  return from + (to - from) * v;
}

// Breath, shifting weight, small looks and blinks. Without it a figure that stands still for a second looks like a frozen film.
export function alive(P, t, { seed = P.seed, blinks = [] } = {}) {
  held(P, t);
  const { hip, neck } = P.J, b = sin(t * (1.63 + rnd(seed, 2) * .56) + seed);
  if (P.action.name !== 'lie') { hip.scale.z *= 1 + .006 * b; hip.position.x += drift(t, seed + 3, .58) * .012; }
  neck.rotation.x += .014 * b + .034 * drift(t, seed, .83);
  neck.rotation.y += .039 * drift(t, seed + 2, .72);
  neck.rotation.z += .064 * drift(t, seed + 7, .57);
  P.face(withBlink(P, t, P.mood, blinks), false);
  return planted(P);
}

// Turns to a point of the world from t0 on: the face leads, the head follows, the shoulders come two and a half frames later.
export function look(P, point, t, t0) {
  held(P, t);
  const { hip, neck, head } = P.J, d = hip.worldToLocal(point.isVector3 ? point.clone() : new THREE.Vector3(...point)).sub(neck.position); d.z -= .1974;
  const yaw = max(-1.38, min(1.38, Math.atan2(d.x, -d.y))), pitch = max(-.67, min(.51, -Math.atan2(d.z, Math.hypot(d.x, d.y))));
  const f = (t - t0) * 24, eyes = ease(f / 1.4), lead = settle(t, t0 + .9 / 24), body = ease((f - 2.5) / 5), follow = ['lie', 'sit'].includes(P.action.name) ? .08 : .30;
  head.rotation.z = yaw * .045 * (eyes - lead);                         // the face is a separate block: only a little, or the hair no longer fits
  head.rotation.x = pitch * .04 * (eyes - lead);
  neck.rotation.z += (yaw - neck.rotation.z) * lead - yaw * follow * body;
  neck.rotation.x += (pitch - neck.rotation.x) * lead - pitch * follow * body;
  hip.rotation.z += yaw * follow * body; hip.rotation.x += pitch * follow * body;
  return planted(P);
}

// Surprise at t0: a blink, a quick step back of the upper body, a slow return. mood = the face for the next half second.
export function take(P, t, t0, mood = 'wonder') {
  const f = (t - t0) * 24; held(P, t);
  const v = key(f, [[-2, 0], [0, -.25], [3, 1], [6, .53], [8, .70], [16, 0]]);
  P.J.neck.rotation.x -= .21 * v; P.J.neck.rotation.y += .10 * v; P.J.hip.rotation.x -= .115 * v;
  P.J.armR.rotation.y += .32 * v; P.J.armL.rotation.y -= .17 * v;
  P.face(f >= -1 && f < 1 ? 'blink' : f >= 1 && f < 13 ? mood : P.mood, false);
  return planted(P);
}

// pressed together or stretched along z without a change of volume
function squash(P, z) { P.J.hip.scale.set(1 / Math.sqrt(z), 1 / Math.sqrt(z), z); P.J.hip.position.z *= z; return P; }
const impact = f => key(f, [[0, 1], [2, .855], [5, 1.035], [8, 1]]);

// touches the ground at t0 and recovers over eight frames
export function land(P, t, t0) {
  pose(P, 'stand', t);
  const f = (t - t0) * 24, z = impact(f);
  P.J.armR.rotation.y += (1 - z) * 2.8; P.J.armL.rotation.y -= (1 - z) * 1.6; P.J.neck.rotation.x += (1 - impact(f - 1)) * .94;
  return squash(P, z);
}

// jumps h metres high at t0, falls as fast as things fall, and lands
export function hop(P, t, t0, h = .26) {
  const duration = 2 * Math.sqrt(2 * max(.001, h) / 9.81), u = clamp((t - t0) / duration);
  if (u === 1) return land(P, t, t0 + duration);
  pose(P, 'stand', t);
  squash(P, t < t0 ? key((t - t0) * 24, [[-5, 1], [-2, .875], [0, 1]]) : 1 + .042 * sin(PI * u));
  const lift = sin(PI * u); P.J.hip.position.z += 4 * h * u * (1 - u) / P.scale.z;
  P.J.legR.rotation.x -= .33 * lift; P.J.shinR.rotation.x += .66 * lift; P.J.legL.rotation.x -= .11 * lift;
  P.J.armR.rotation.y += .68 * lift; P.J.armL.rotation.y -= .40 * lift; P.J.neck.rotation.x -= .16 * sin(2 * PI * u);
  return P;
}

// catches a toe at t0, tips forward and finds the balance again
export function stumble(P, t, t0) {
  pose(P, 'stand', t);
  const f = (t - t0) * 24, tip = key(f, [[-2, 0], [0, -.08], [5, 1], [8, .78], [13, -.20], [19, 0]]), foot = sin(PI * clamp(f / 8));
  P.J.hip.rotation.x += .41 * tip; P.J.hip.position.x += .05 * tip;
  P.J.armL.rotation.y -= .93 * tip; P.J.armR.rotation.x -= 1.32 * tip; P.J.neck.rotation.x -= .22 * tip;
  plant(P, .015 + .09 * tip); P.J.legL.rotation.x -= .54 * foot; P.J.shinL.rotation.x += .54 * foot;
  P.face(f > 0 && f < 13 ? 'worry' : P.mood, false);
  return squash(P, impact(f - 8));
}

// words: [[start, end, 'text'], ...] from the recorded voice. The mouth closes between the words.
export function talk(P, words, t) {
  const w = words.find(([a, b]) => a <= t && t < b), u = w ? (t - w[0]) / (w[1] - w[0]) : 0;
  return P.face(!w || u < .08 || u > .84 ? P.mood : mouth(t, [w], { a: 'talk1', o: 'talk2', rest: P.mood }), false);
}
export const sing = (P, words, t) => P.face(mouth(t, words, { rest: P.mood }), false);
