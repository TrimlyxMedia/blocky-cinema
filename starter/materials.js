// materials.js - name: [kind, colour, second colour, roughness, { bump, coat, sheen, sss, w, f0, metal, scale }]      what a kind does: references/materials.md
export default {
  // Pip
  skin: [10, '#93623f', '#93623f', .46, { bump: .00045, sss: .75, w: .018, coat: .10 }], head: [11, '#93623f', '#93623f', .44, { bump: .00045, sss: .75, w: .018, coat: .10 }],
  knit: [8, '#6f7d3c', '#6f7d3c', .92, { bump: .0032, sheen: .5, w: 92 }], rib: [8, '#efe2c4', '#efe2c4', .92, { bump: .0030, sheen: .5, w: 84 }], knit_fuzz: [17, '#8c9a55', '#6f7d3c', .8, { w: .5 }],
  cord: [9, '#3d5a86', '#2a4166', .88, { bump: .0046, sheen: .45, w: 62 }], cord_cuff: [9, '#5a7aa8', '#40608e', .88, { bump: .0046, sheen: .45, w: 62 }], thread: [0, '#f3e6c8', '#f3e6c8', .7, { sheen: .3 }],
  shoe: [10, '#f4f0e6', '#f4f0e6', .34, { bump: .0004, coat: .5 }], shoe_trim: [10, '#d8572f', '#d8572f', .4, { bump: .0004, coat: .4 }], sole: [10, '#d9c7a3', '#d9c7a3', .6, { bump: .0008 }],
  hair: [21, '#2b211d', '#0f0b0a', .34, { bump: .5, coat: .14, sheen: .1 }], hair_base: [0, '#120d0b', '#120d0b', .85, {}],
  beanie: [8, '#dc6b22', '#dc6b22', .94, { bump: .0034, sheen: .6, w: 76 }], beanie_rib: [8, '#c85a18', '#c85a18', .94, { bump: .0036, sheen: .6, w: 60 }], beanie_fuzz: [17, '#f08b45', '#dc6b22', .8, { w: .5 }],
  // houses
  plaster: [1, '#eed9b4', '#d8b887', .85, { bump: .016 }], plaster_rose: [1, '#dfa08f', '#c67c6d', .85, { bump: .016 }], plaster_sage: [1, '#a9bd9c', '#849c78', .85, { bump: .016 }], reveal: [1, '#e6d8bf', '#cdb794', .85, { bump: .010 }],
  shutter: '#3f7f78', shutter_blue: '#476c9a', shutter_wine: '#8b3540', door: [2, '#2f6b66', '#1d4340', .36, { bump: .0040, coat: .40 }], trim: '#efe4d0',
  stone: [5, '#b9ae9d', '#8c8274', .8, { bump: .014 }], paving: [5, '#b3a998', '#8b8275', .72, { bump: .010, coat: .10 }], cobble: [5, '#948c82', '#666059', .50, { bump: .010, coat: .18 }], dirt: [0, '#3a322a', '#3a322a', .95, {}],
  tile: [4, '#b8583b', '#7a3829', .66, { bump: .008, coat: .08 }], iron: [2, '#1d2125', '#3a2a1c', .45, { bump: .004, coat: .2 }], brass: [0, '#e0ab4c', '#e0ab4c', .22, { metal: 1 }],
  glass: [13, '#141d22', '#3b4a4c', .3, { w: 0 }], glass_lit: [13, '#5a3a18', '#ffc070', .3, { w: 1.1 }], mat: [8, '#7a5a38', '#7a5a38', .98, { bump: .005, sheen: .2, w: 120 }],
  // things
  crate: [3, '#c99a5e', '#865a2f', .68, { bump: .0035, scale: 2 }], clay: [4, '#c0714a', '#9c5a36', .8, { bump: .008 }], leaf: [12, '#64913c', '#3d6b2b', .42, { w: .5 }], stem: [0, '#4d6a30', '#4d6a30', .7, {}],
  paper: [0, '#b88a56', '#b88a56', .72, { bump: .0006 }], string: [8, '#f4ead2', '#f4ead2', .9, { bump: .0008, w: 420, sheen: .3 }], label: [0, '#f7f2e6', '#f7f2e6', .6, {}], ink: [0, '#2b2a30', '#2b2a30', .6, {}],
};
