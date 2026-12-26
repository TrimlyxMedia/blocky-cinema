// Shot 3: the parcel in both hands. The hands are solved on the sides of the box, the camera moves in.
import { person, carry, pose as act } from '../engine/figure.js';
import { alive } from '../engine/perform.js';
import { key, drift } from '../engine/act.js';
import { lampLight } from '../sets/street.js';

export const light = 'dusk', sets = ['street'];
const BOX = { w: .36 / 2 / 1.17, d: .17 / 2 / 1.17, h: .28 / 2 / 1.17, y: -.285, z: .235 };           // half sizes of the parcel, divided by the scale of Pip

export async function make({ scene, load }) {
  const P = await person('pip', { seed: 4 }); P.position.set(-.05, -1.02, 0); P.rotation.z = .30; carry(P, await load('parcel'), BOX); scene.add(P); return { P };
}
export function pose({ P }, t, cam) {
  const lift = key(t, [[.15, 0], [.45, 1, 'back']]);                      // a small, happy lift of the parcel
  const at = { ...BOX, z: BOX.z + .030 * lift, nod: 7 - 9 * lift, turn: -4 }; P.X.carried.position.z = at.z;
  act(P, 'hold', t, at).face('smile'); alive(P, t, { blinks: [1.25] });
  const k = key(t, [[0, 0], [2, 1, 'io']]);
  cam.fov = 34; cam.position.set(1.00 - .22 * k + drift(t, 7, .5) * .006, -4.25 + .80 * k + drift(t, 8, .5) * .006, 1.34);
  cam.lookAt(.02, -1.0, 1.16 + .06 * k);
  return { lens: .012, focus: 3.20 - .78 * k, lamps: lampLight(1) };
}
