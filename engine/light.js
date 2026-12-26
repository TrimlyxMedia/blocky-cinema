// light.js - light presets, a light plan per shot, and light that changes inside a shot. MIT licence.
// Directions in degrees: az 0 = straight ahead of the world (+y), 90 = right (+x), 180 = towards us (-y); el = height above the horizon.
const RAD = Math.PI / 180;
export const sunAt = (az, el) => [Math.sin(az * RAD) * Math.cos(el * RAD), Math.cos(az * RAD) * Math.cos(el * RAD), Math.sin(el * RAD)];

const preset = (sky, az, el, irr, grade, fog, more = {}) => ({
  grade: { sat: 1.12, contrast: 1.22, ...grade },                       // exposure, sat, contrast, halation, bloom, grain, vignette
  sun: { dir: sunAt(az, el), irr, deg: more.deg ?? .55 },               // irr: strength in red, green, blue; deg: size of the disc = softness of shadow edges
  env: { a: sky, rot: -az * RAD, k: more.k ?? 1 },                      // a: name of the sky, k: its strength; the sky turns with the sun
  fog: { d: .0004, H: 90, z: 0, col: [1, 1, 1], sky: [.62, .78, 1], amb: .7, g: .72, far: 5000, ...fog },   // d: density per metre, H: height at which it thins out
  bounces: 6, clamp: 10, lamps: [], windows: [], ...more.L,
});

export const PRESETS = {
  day: preset('day', 103, 40, [10, 8.2, 6.2], { exposure: .80 }, {}),
  morning: preset('morning', 70, 17, [9.4, 6.6, 4.1], { exposure: .84 }, { d: .0007, sky: [1, .92, .86] }),
  sunset: preset('sunset', -62, 9, [11.5, 5.6, 2.1], { exposure: .92, halation: 1.4 }, { d: .00055, sky: [1, .66, .52] }),
  dusk: preset('dusk', -60, 7, [2.7, 1.80, 1.25], { exposure: 1.40, halation: 1.4 }, { d: .0008, sky: [.55, .5, .75], amb: .5 }, { deg: 1.6 }),
  night: preset('night', 55, 34, [.42, .60, 1], { exposure: 2.1, sat: 1.05, halation: 1.3 }, { d: .0005, sky: [.10, .16, .30], amb: .5 }, { deg: .8 }),
  // a room: no sun, a lamp under the ceiling, soft window light from the left and a weak return from above. Without the last two, corners are black on a phone.
  room: preset('day', 103, 40, [0, 0, 0], { exposure: 1.05, halation: 1.5 }, { d: .0001, sky: [.3, .24, .18], amb: .2 }, { k: .5, L: { lamps: [
    { type: 'sphere', pos: [0, 0, 2.1], size: .09, color: '#ffc98a', power: 9 },
    { type: 'rect', pos: [-2.4, 0, 1.5], size: [1.2, 1.4], dir: [1, 0, -.1], color: '#cfe0ff', power: 7, hide: true },
    { type: 'rect', pos: [0, 0, 2.45], size: [2.5, 2.5], dir: [0, 0, -1], color: '#ffdcb8', power: 1.6, hide: 2 }] } }),
};

// a full copy of a preset, to change it and hand it back from pose()
export const light = name => { if (!PRESETS[name]) throw new Error(`no light preset "${name}"`); return structuredClone(PRESETS[name]); };

// between two presets, k = 0..1: sky, sun, air, exposure and lamps move together. turn: extra turn of the sky in degrees
export function mixLight(a, b, k, turn = 0) {
  const A = typeof a === 'string' ? light(a) : a, B = typeof b === 'string' ? light(b) : b;
  const m = (x, y) => typeof x === 'number' && typeof y === 'number' ? x + (y - x) * k
    : Array.isArray(x) && Array.isArray(y) ? x.map((v, i) => m(v, y[i]))
      : x && y && typeof x === 'object' ? Object.fromEntries([...new Set([...Object.keys(x), ...Object.keys(y)])].map(n => [n, x[n] === undefined ? y[n] : y[n] === undefined ? x[n] : m(x[n], y[n])]))
        : k < .5 ? x : y;
  const d = m(A.sun.dir, B.sun.dir), l = Math.hypot(...d) || 1, e = turn * RAD;
  return { ...A, grade: m(A.grade, B.grade), sun: { ...m(A.sun, B.sun), dir: d.map(v => v / l) }, fog: m(A.fog, B.fog),
    env: { a: A.env.a, rot: A.env.rot + e, k: A.env.k, b: B.env.a, brot: B.env.rot + e, bk: B.env.k, mix: k },
    lamps: [...A.lamps.map(x => ({ ...x, power: x.power * (1 - k) })), ...B.lamps.map(x => ({ ...x, power: x.power * k }))], windows: A.windows.length ? A.windows : B.windows };
}

// The light plan of a shot, applied for every part of a frame:
//   az, el   the sun of this shot (film crews move the sun too)        sun, sky   strength of sun and sky, times
//   ex       exposure instead of the preset                            gain       exposure, times
//   fill     [strength, side, up, distance, colour]: a soft lamp out of the picture that travels with the camera; side and up in degrees,
//            distance 1 = as far from the subject as the camera. The subject is the point in focus.
//   lamps    more lamps                                                noglare    hidden panels do not show in polished metal either
export function gaffer(L, g, cam) {                                     // never writes into the objects of the preset
  if (!g) return L;
  if (g.az !== undefined) { const el = g.el ?? Math.asin(L.sun.dir[2]) / RAD; L.sun = { ...L.sun, dir: sunAt(g.az, el) }; L.env = { ...L.env, rot: -g.az * RAD }; }
  if (g.sun !== undefined) L.sun = { ...L.sun, irr: L.sun.irr.map(v => v * g.sun) };
  if (g.sky !== undefined) L.env = { ...L.env, k: (L.env.k ?? 1) * g.sky };
  if (g.ex || g.gain) L.grade = { ...L.grade, exposure: (g.ex ?? L.grade.exposure) * (g.gain ?? 1) };
  if (g.noglare) L.lamps = L.lamps.map(l => l.hide ? { ...l, hide: 2 } : l);
  if (g.lamps) L.lamps = [...L.lamps, ...g.lamps];
  if (g.fill) {
    const [strength, side = 35, up = 30, far = 1, color = '#ffe9d2'] = g.fill, f = L.focus || 4, D = f * far, q = cam.quaternion;
    const view = [-2 * (q.x * q.z + q.w * q.y), -2 * (q.y * q.z - q.w * q.x), -(1 - 2 * (q.x * q.x + q.y * q.y))];
    const subject = [cam.position.x + view[0] * f, cam.position.y + view[1] * f, cam.position.z + view[2] * f];
    const yaw = Math.atan2(view[0], view[1]) + side * RAD, u = up * RAD;
    const d = [-Math.sin(yaw) * Math.cos(u), -Math.cos(yaw) * Math.cos(u), Math.sin(u)];      // from the subject to the lamp
    L.lamps = [...L.lamps, { type: 'rect', pos: subject.map((v, i) => v + d[i] * D), size: [.55 * D, .4 * D], dir: d.map(v => -v), color, power: strength * D * D, hide: true }];
  }
  return L;
}
