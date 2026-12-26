// Shot 1, wide: Pip comes along the pavement towards the door, where a parcel waits.
import { person, pose as act } from '../engine/figure.js';
import { key, drift } from '../engine/act.js';
import { PARCEL } from '../sets/street.js';

export const light = 'dusk', sets = ['street'];

export async function make({ scene, load }) {
  const P = await person('pip', { seed: 4 }), box = await load('parcel');
  box.position.set(...PARCEL); box.rotation.z = .22; scene.add(P, box); return { P };
}
export function pose({ P }, t, cam) {
  act(P, 'walk', t, { f: 1.45, swing: 27, phase: .15 }); P.face('neutral');
  P.rotation.z = Math.PI / 2;                                             // the front of a figure is -y, now it is +x
  P.position.set(-2.75 + P.speed * t, -1.00, 0);                           // as fast as the feet walk: no sliding
  P.J.neck.rotation.z -= .30; P.J.neck.rotation.x += .10 * key(t, [[1.6, 0], [2.0, 1]]);      // looks a little towards us, then down at the parcel
  const k = key(t, [[0, 0], [3, 1]]), x = P.position.x;                   // the camera travels with Pip, a little slower
  cam.fov = 41; cam.position.set(1.35 + .55 * (x + 1.6) + drift(t, 1, .5) * .010, -4.70 + drift(t, 2, .5) * .010, 1.30 + drift(t, 3, .5) * .008);
  cam.lookAt(-1.15 + .80 * (x + 1.6), -.60, 1.36 - .06 * k);
  return { lens: .008, focus: cam.position.distanceTo(P.position) };
}
