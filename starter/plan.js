// plan.js - the light plan: one line per shot (references/light.md). light = preset; az, el = where the sun stands (0 = +y, 90 = +x, 180 = towards the camera side);
// fill = [strength, side, up, distance, colour] travels with the camera and keeps the face readable.
export default {
  s01_walk: { light: 'dusk', az: 146, el: 13, fill: [.35, 40, 20, 1.2, '#f3f0ff'] },
  s02_light: { light: 'dusk', az: 146, el: 11, fill: [.30, -35, 10, 1, '#cfd8ff'] },
  s03_parcel: { light: 'dusk', az: 146, el: 10, fill: [.40, -35, 15, 1, '#f3f0ff'] },
};
