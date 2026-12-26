# Light

Light makes the difference between a game picture and a film. Give it more time than the models.

## Preset and plan
A preset has sun, sky, air, exposure and lamps: `day`, `morning`, `sunset`, `dusk`, `night`, `room`. `plan.js` holds one line per shot, because film crews move the sun for every shot too:
```js
s02_light: { light: 'dusk', az: 146, el: 11, sun: 1, sky: 1, ex: 1.4, fill: [.30, -35, 10, 1, '#cfd8ff'] },
```
- `az`, `el`: where the sun stands. 0 = +y, 90 = +x, 180 = -y. For a street in the picture, the best place was 45 to 55 degrees from the axis of the street, behind the camera: one side in light, long shadows across the ground.
- `fill`: `[strength, side, up, distance, colour]`, a soft lamp that travels with the camera and is never seen. It keeps faces readable. .2 to .5 is enough; more looks like a flash.
- `ex` exposure of this shot, `gain` times the exposure of the preset.
- The skies used in the film must be named in `models/build.py` (`skies`).
- `--q light=night` with `still` shows a shot with another preset, without its plan. The exposure of the presets `day`, `morning`, `sunset`, `night` and `room` is a first value: look at a still and set `ex`.

## Lamps
Up to 8 per shot: `{ type: 'sphere' | 'rect', pos, size, dir, color, power, hide }`. `power` is the light that arrives one metre in front of the lamp. `hide: true` = the camera does not see it, `hide: 2` = polished metal does not show it either. Without that, a ceiling lamp appears in a brass pot as a flat grey plate (`noglare: true` in the plan does this for all hidden lamps). Up to 4 windows `{ pos, size, dir }` bring daylight into a room.

Return lamps from `pose()` and the light may change inside a shot: `lamps: lampLight(k)`. A lamp that is switched on: 70 percent, almost off for one or two frames, then full. `mixLight('dusk', 'night', k)` goes from one time of day to another.

## Numbers from our film
- Rooms were at first black in 61 percent of the picture. A phone shows that as a hole. Window light from one side and a weak warm lamp under the whole ceiling (`room` has both) corrected it.
- A warm lamp against a blue evening gives more depth than any model. Never light everything in one colour: if the picture looks orange, make the sky and the fill bluer, not the sun weaker.
- One light leads, one fills, one draws an edge. A person needs a brighter or darker background behind the head.
- Skin needs light that walks through it. With too few steps inside, skin turned yellow: 0.71 of the red light came back instead of 0.90.
- `sss` distance is in metres of the built figure. A hand drawn ten times larger needs ten times the distance, or it glows red.
