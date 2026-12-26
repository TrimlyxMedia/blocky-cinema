// act.js - numbers over time: keys with easing, slow noise, blinks, a rail for the camera. MIT licence.
import { CatmullRomCurve3, Vector3 } from './vendor/three.module.min.js';

export const EASE = {
  lin: x => x, io: x => x * x * (3 - 2 * x), io5: x => x * x * x * (x * (6 * x - 15) + 10),
  in: x => x * x * x, out: x => 1 - (1 - x) ** 3, out5: x => 1 - (1 - x) ** 5,
  back: x => { const c = 1.9; return 1 + (c + 1) * (x - 1) ** 3 + c * (x - 1) ** 2; },
  spring: x => 1 - Math.exp(-6.5 * x) * Math.cos(11 * x), hold: () => 0,
};
const mix = (a, b, k) => Array.isArray(a) ? a.map((v, i) => v + (b[i] - v) * k) : a + (b - a) * k;

// key(t, [[time, value], [time, value, 'out'], ...]): the ease belongs to the way INTO a key; values are numbers or lists of numbers
export function key(t, K) {
  if (t <= K[0][0]) return K[0][1];
  for (let i = 1; i < K.length; i++) if (t < K[i][0]) return mix(K[i - 1][1], K[i][1], EASE[K[i][2] || 'io']((t - K[i - 1][0]) / (K[i][0] - K[i - 1][0])));
  return K[K.length - 1][1];
}

// slow noise between -1 and 1 for breath, sway and a hand-held camera; f = changes per second
const hash = n => { const x = Math.sin(n * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); };
export function drift(t, seed = 0, f = 1) {
  let sum = 0, a = 1;
  for (let o = 0; o < 3; o++) {
    const x = t * f * 2 ** o + seed * 17.3 + o * 5.1, i = Math.floor(x), k = EASE.io5(x - i);
    sum += a * ((hash(i) * (1 - k) + hash(i + 1) * k) * 2 - 1); a *= .5;
  }
  return sum / 1.75;
}

// a smooth curve through points: rail([[x, y, z], ...]).getPointAt(0..1)
export const rail = points => new CatmullRomCurve3(points.map(p => new Vector3(...p)), false, 'centripetal');
