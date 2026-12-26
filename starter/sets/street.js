// The street: one house front used five times with other colours, pavement, cobbles, lamp and small things.
export const LAMP = [1.02, 0, 2.02], BULB = [1.02, -.30, 2.04];           // metres in the world
export const PARCEL = [-.10, -.34, .163 + .141];                           // where the parcel waits: on the mat on the stone step

// the light of the wall lamp: k = 0 off, 1 on
export const lampLight = k => k > 0 ? [{ type: 'sphere', pos: BULB, size: .042, color: '#ffb765', power: 2.6 * k }] : [];

export async function build({ THREE, load, recolor }) {
  const G = new THREE.Group(), put = async (name, x, y = 0, z = 0, turn = 0, colours) => {
    const m = await load(name); m.position.set(x, y, z); m.rotation.z = turn; if (colours) recolor(m, colours); G.add(m); return m;
  };
  await put('ground', 0);
  await put('house_door', 0);
  await put('house', -4.4, 0, 0, 0, { plaster: 'plaster_rose', shutter: 'shutter_blue' });
  await put('house', -8.8, 0, 0, 0, { plaster: 'plaster_sage', shutter: 'shutter_wine' });
  await put('house', 4.4, 0, 0, 0, { plaster: 'plaster_sage', shutter: 'shutter_wine' });
  // the other side of the street: we never look at it, but it closes the sky behind the camera and shows in the windows
  await put('house', 1, -8.6, 0, Math.PI); await put('house', -3.4, -8.6, 0, Math.PI, { plaster: 'plaster_rose' });
  await put('lamp', ...LAMP);
  await put('plant', -1.40, -.22); await put('crate', 1.40, -.36, 0, .10); await put('plant', 1.36, -.36, .40, 2);
  return G;
}
