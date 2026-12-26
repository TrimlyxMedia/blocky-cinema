# Figures, faces, acting

## Build a person
`models/courier.py` is the example. `Body('name', ...)` holds the measures: `u` half width, `D` depth, `legh` height of the legs, `torh` height of the body, `arm` lengths of upper arm and forearm, `scale`. Children: larger head in relation, shorter legs. Each figure needs its own silhouette: change width, height, hair and hat, not only colours.

| Call | Gives |
|---|---|
| `torso(B, mat, ...)` | the body block with folds |
| `B.arm_(k, 'long' or 'short', top, hem)`, `B.leg_(k, style, mat, cuff)` | arms and legs, `k` = `'R'` or `'L'`, with round elbows and knees |
| `B.shoe`, `B.foot` | shoe, or bare foot with toes |
| `skirt(B, ...)` | coat, robe, dress; the legs move inside |
| `B.rb`, `B.tube`, `B.ring`, `B.band`, `B.button`, `B.stitch` | soft box, cord, closed cord, strap, button, seam |
| `B.fuzz(joint, source, mat, n)` | short fibres on wool; seen against the light |
| `hairdo(...)`, `curls(...)`, `Shell(...).cap(...)` | carved locks, small curls, caps and hats |
| `B.attach(key, joint, data, pos)` | a thing that the figure always wears |

Joints: `hip`, `neck`, `head`, `armR/L`, `foreR/L`, `legR/L`, `shinR/L`. Points in the hands: `P.H.handR`, `P.H.handL`.

Rules that cost us time:
- Cloth lies 8 to 14 mm outside the body. Where a sweater hangs over trousers, make the hidden upper block 4 to 6 percent narrower AND less deep, or both surfaces flicker in patches.
- Stripes of neighbouring blocks must meet: use multiples of `SP` (1/15.5 m) as offsets.
- Legs poke through a skirt: scale them to .94 and .91 inside it.
- Under curls and thin hair lies a closed dark cap, or skin shines through.

## Faces
`face_set('pip', brow=..., iris=..., cheek=...)` draws 14 pictures: neutral, blink, smile, smile_blink, laugh, wonder, lookdown, worry, grit, asleep, sing1, sing2, talk1, talk2. A new expression is a function in `MOODS` (`kit/faces.py`). `P.face('smile')` shows it. Always change the whole face picture: a small patch over the old mouth shows its edges. Build all figures in one run, because the list of faces is written at the end.

## Poses
```js
const P = await person('pip', { seed: 4, colors: { knit: 'knit_red' } });
pose(P, 'stand', t, { nod: 8, turn: 20, tilt: 4 }).face('smile'); alive(P, t);
```
`stand sit lie wave ears sing shrug walk run post rope hold`. Every figure needs its own `seed`: it decides rhythm, lean and blinks, so two people never move alike.

- `walk` and `run` set `P.speed`. Move the figure by `P.speed * t` along its own front and the feet do not slide.
- `reach(P, 'R', [x, y, z], pole)` brings a hand to a point in the space of the hip; `pole` says where the elbow points.
- `hold` with `carry(P, thing, SIZE)`: both hands flat on the sides of a box. Give the same `SIZE` to both.
- `give(P, 'R', 'lantern')` puts a thing into a hand, `aim(P, 'heldR', dir)` turns it.
- `plant(P)` keeps the soles on the ground while the body turns.

## Acting (`engine/perform.js`)
`alive` breath, weight, small looks, blinks. `look` eyes first, head after, shoulders last. `take` surprise. `hop`, `land`, `stumble`. `talk` and `sing` with word times. `settle(t, t0)` a number that swings back a little, arrives in 3 to 5 frames and overshoots.

- Every action has three parts: getting ready, doing, settling. Without the first it looks like a machine.
- A reaction starts one or two frames after its cause; the face changes before the body.
- Not both arms alike. Turn the head against the shoulders.
- After an action a living pause of 8 to 14 frames. A picture that stands completely still for a second looks like a broken film: `alive()` or a slow camera, always.
