// Shot 2, close: Pip looks down at the parcel, the lamp above the door flicks on, Pip looks up. The light changes inside the shot.
import { person, pose as act } from '../engine/figure.js';
import { look, take } from '../engine/perform.js';
import { key, drift } from '../engine/act.js';
import { PARCEL, lampLight } from '../sets/street.js';

export const light = 'dusk', sets = ['street'];
const EYES = [1.5, -2.1, 2.05];                                          // Pip looks here: the lamp itself hangs behind the shoulder, the face would turn away from us
const ON = .75;                                                          // seconds in the shot; the click in sound/cues.json lies on the same frame (72 + 18)

export async function make({ scene, load }) {
  const P = await person('pip', { seed: 4 }), box = await load('parcel');
  P.position.set(.02, -1.05, 0); P.rotation.z = .62; box.position.set(...PARCEL); box.rotation.z = .22; scene.add(P, box); return { P };
}
export function pose({ P }, t, cam) {
  act(P, 'stand', t, { nod: 20 * (1 - key(t, [[ON, 0], [ON + .25, 1]])), turn: 12 }).face(t < ON ? 'lookdown' : 'wonder');
  if (t >= ON) look(P, EYES, t, ON + .10);
  if (t >= ON - .1 && t < ON + .55) P.face(t < ON + .05 ? 'blink' : 'wonder', false);
  const k = key(t, [[0, 0], [2, 1]]);
  cam.fov = 34; cam.position.set(.62 - .06 * k + drift(t, 4, .5) * .006, -5.10 + .14 * k + drift(t, 5, .5) * .006, 1.36);
  cam.lookAt(.33, -.90, 1.50);
  // a lamp with an old switch: two short flickers, then it stays
  const glow = t < ON ? 0 : key(t - ON, [[0, .7], [.05, .15, 'hold'], [.09, .15], [.12, 1, 'out']]);
  return { lens: .014, focus: 4.02 - .14 * k, lamps: lampLight(glow) };
}
