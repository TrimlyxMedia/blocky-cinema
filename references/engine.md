# Engine: scene, materials, geometry

`engine/stage.js` reads `shots.json`, imports the shots, and draws any moment. `engine/pt.js` and `pt.wgsl` are the path tracer, `post.js` and `post.wgsl` the denoiser and the look of the picture. You normally only write shots, sets, materials and models.

Units are metres, z is up. The front of a house or a figure looks along -y.

## A shot
```js
export const light = 'dusk', sets = ['street'];             // preset, places
export async function make({ scene, load, recolor, sets, THREE }) { ...; return A; }
export function pose(A, t, cam) { ...; return { lens: .010, focus: 3.2, lamps: [...] }; }
```
`lens` is the radius of the lens in metres: 0 = all sharp, .006 to .015 normal, more for a miniature look. `focus` is the distance that is sharp. `sub` and `spp` can be exported for one shot (more moments for fast movement).

## Materials
`name: [kind, colour, second colour, roughness, { metal, scale, bump, coat, sheen, sss, w, f0 }]`. A plain `'#rrggbb'` is painted wood or metal with small worn places. `recolor(mesh, { plaster: 'plaster_rose' })` gives one copy other colours.

| Kind | Surface | Values that worked |
|---|---|---|
| 0 | plain; metal, glossy, cloth sheen | brass `[0,'#e0ab4c','#e0ab4c',.22,{metal:1}]` |
| 1 | lime plaster with stains | `[1,'#f1e0bd','#dfc291',.85,{bump:.018}]` |
| 2 | brushed paint, worn; iron | `[2,'#1d2125','#3a2a1c',.45,{bump:.004,coat:.2}]` |
| 3 | wood, grain along z | `[3,'#b0763f','#74481f',.66,{bump:.008}]` |
| 4 | clay, roof tiles | `[4,'#bf5a3c','#7d3a2a',.66,{bump:.008,coat:.08}]` |
| 5 | stone, cobbles | `[5,'#c2b7a5','#94897a',.8,{bump:.014}]` |
| 6 | ground cut open: earth layers | uv.x along, uv.y depth |
| 7 | grass ground | |
| 8 | knitted cloth, `w` = wales per metre; `f0:-1` = stripes; negative `w` = yarn from very near | `[8,c,c2,.92,{bump:.0032,sheen:.5,w:92}]` |
| 9 | corduroy, `w` = ribs per metre | `[9,c,c2,.88,{bump:.005,sheen:.45,w:62}]` |
| 10 | soft skin, rubber; `sss` strength and `w` distance of the light inside | `[10,'#f3b58c','#f3b58c',.46,{bump:.00045,sss:.75,w:.018,coat:.1}]` |
| 11 | the head with its printed face, values like skin | |
| 12 | leaves, thin things with light behind them | `[12,'#64913c','#3d6b2b',.42,{w:.5}]` |
| 13 | window in front of a dim room, `w` = how much it glows | dark `w:0`, lit `w:1.1` |
| 14 | brushed steel | |
| 15 | human skin from very near | |
| 17 | fuzz and single hairs | `[17,c,c2,.8,{w:.5}]` |
| 18 | fields far away | |
| 19 | party paper | |
| 20 | bricks | |
| 21 | carved hair | `[21,'#a45a2a','#4a2210',.36,{bump:.55,coat:.12,sheen:.1}]` |
| 22 | wet eyeball | |
| 23 | striped shirt | |
| 24 | water | see below |
| 25 | a picture: `data/pics/N.png`, 1024x1024, `w` = N; transparent parts show the first colour, `sss` makes it glow | |
| 26 | clear glass; with `sheen` a puff of smoke | see below |

- **Water** is ONE open sheet, normals up, never a closed box. The second colour is what a white thing looks like through `w` metres of it. `bump` .03 for a bath, .06 for a pool, .10 with wind.
- **Glass** without `w` is thin, like a window or a bubble. `w` 1.33 to 1.5 is a solid, closed body that bends the light. Roughness .1 to .3 looks frosted. Falling drops: use the thin one, or they leave a comb of rings in the picture.
- Water and glass must exist in `make()`, not only later in `pose()`.
- A colour is darker in the picture than in a colour field: walls between 40 and 75 percent of brightness, nothing pure white or pure black.

## Geometry from Python
`models/kit/geo.py` has the shapes (`boxg`, `rbox`, `lathe`, `tube`, `dome`, `ribbons`) and `Buf`, which collects triangles with a material name and writes `data/NAME.bin` and `.json`. `kit/parts.py` has walls with openings, windows, doors, shutters, paving, cobbles, leaves, a pot plant, a crate, a parcel.
```python
b = Buf(); box(b, 'wood', (0, 0, .4), (1.2, .6, .05)); b.add('brass', *cylg((0, 0, 0), (0, 0, .3), .02)); b.save('table')
```
Then `await load('table')` in a set or a shot. The same name shares one geometry, so fifty lamps cost one. Every edge gets a bevel: without one it catches no light and looks like a computer model.

`b.save('x')` of parts that move alone goes into a file of its own; `load()` returns a mesh that you move in `pose()`.

## Picture size and speed
Work grows with `--s` squared, times `--spp`. `--sub` is the number of moments per frame and costs little. A full-size picture is computed in strips of 320 lines, or the graphics driver gives up after a long step (DXGI_ERROR_DEVICE_HUNG); the pixels are the same. The first picture takes 15 seconds or more, because the shader is translated.
