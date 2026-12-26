"""The street corner of the start template. x runs along the houses, the fronts look along -y, the pavement lies at z = 0."""
from kit.parts import *


def house(name, door_x=None, w=4.4, seed=1):
    """one house front, two floors; the colours are names, so sets/street.js can give every copy its own"""
    b = Buf(); hw = w / 2; q = np.random.default_rng(seed); eave = 4.75; W = .98; H = 1.25; holes = []; wins = []
    low = [-1.15, 1.15] if door_x is None else [-1.42]                     # beside a door only one window: the other side is for the lamp
    for x in low: wins.append((x, 1.48, .84 if door_x is not None else W, H, True))
    for x in (-1.15, 1.15): wins.append((x, 3.62, W * .92, H * .96, q.random() < .5))
    for x, z, ww, hh, _ in wins: holes.append((x - ww / 2, x + ww / 2, z - hh / 2, z + hh / 2))
    if door_x is not None: holes.append((door_x - .50, door_x + .50, .14, 2.24))
    wall(b, 'plaster', -hw, hw, .42, eave, [h for h in holes if h[2] > .42] + [(h[0], h[1], .42, h[3]) for h in holes if h[2] <= .42], .16, None, 'reveal')
    for x, z, ww, hh, lit in wins: window(b, x, z, ww, hh, None, lit); shutters(b, x, z, ww, hh, 'shutter')
    # stone base in blocks, open at the door
    x = -hw
    while x < hw - .01:
        e = min(hw, x + q.uniform(.42, .66)); e = hw if hw - e < .2 else e
        for a, c in ((x, min(e, holes[-1][0])), (max(x, holes[-1][1]), e)) if door_x is not None else ((x, e),):
            if c - a > .06: box(b, 'stone', ((a + c) / 2, .02, .215), (c - a - .008, .14, .43), .014)
        x = e
    if door_x is not None:
        door(b, door_x, .98, 2.08, 'door', .15); box(b, 'stone', (door_x, -.26, .07), (1.42, .70, .14), .018); box(b, 'mat', (door_x, -.24, .150), (.78, .42, .022), .008)
        for s in (-1, 1): box(b, 'trim', (door_x + s * .56, -.02, 1.20), (.12, .10, 2.12), .014)
        box(b, 'trim', (door_x, -.03, 2.32), (1.36, .16, .13), .016)
    box(b, 'trim', (0, -.03, 2.62), (w, .10, .10), .014); box(b, 'trim', (0, -.12, eave + .02), (w, .36, .12), .016)
    # roof: rows of tiles and the gutter
    m = T(0, -.36, eave + .10) @ R(.72, 'X'); k = int(w / .21)
    for r in range(9):
        for i in range(k): x0 = -hw + (i + .5) * w / k; box(b, 'tile', (x0, .17 + r * .30, 0), (w / k - .006, .36, .030), .010, m, tint=int(q.integers(0, 256)))
    b.add('iron', *tube([(-hw, -.40, eave + .05), (hw, -.40, eave + .05)], .055, 18)); b.add('iron', *tube([(hw - .16, -.40, eave + .02), (hw - .16, -.30, eave - .22), (hw - .16, -.09, eave - .40), (hw - .16, -.09, .10)], .036, 14))
    b.save(name)


def lamp():
    """wall lamp; the light itself is a lamp of the shot, see BULB in sets/street.js"""
    b = Buf(); box(b, 'iron', (0, -.012, .16), (.09, .024, .26), .006)
    b.add('iron', *tube(spline([(0, -.02, .20), (0, -.12, .27), (0, -.25, .25), (0, -.30, .17)], 24), .010, 12)); b.add('iron', *tube(spline([(0, -.02, .08), (0, -.10, .10), (0, -.17, .20)], 14), .006, 10))
    m = T(0, -.30, 0); b.add('iron', *lathe([(.014, .17), (.030, .165), (.095, .118), (.100, .108), (.092, .108), (.028, .150), (.010, .152)], 40, False), M=m)
    for i in range(6): a = i * np.pi / 3; b.add('iron', *tube([(math.cos(a) * .088, math.sin(a) * .088, .110), (math.cos(a) * .066, math.sin(a) * .066, -.080)], .0040, 8), M=m)
    for r, z in ((.077, .010), (.066, -.080)): t = np.linspace(0, 2 * np.pi, 41); P = np.c_[np.cos(t) * r, np.sin(t) * r, np.full(41, z)]; b.add('iron', *tube(np.r_[P[:-1], P[:2]], .0044, 8, False), M=m)
    b.save('lamp')


def ground():
    b = Buf(); slabs(b, 'paving', -13, 9, -1.42, .02, 0., (.66, .47), .10, 3)
    x = -13.
    while x < 9: box(b, 'stone', (x + .44, -1.51, -.045), (.87, .17, .19), .020); x += .88
    cobbles(b, 'cobble', -13, 9, -7.2, -1.60, -.12, seed=5)
    g = A([(-13, -7.6, -.112), (9, -7.6, -.112), (9, -1.5, -.112), (-13, -1.5, -.112)], F); b.add('dirt', g, np.tile([0., 0, 1], (4, 1)), quads([[0, 1, 2, 3]])); b.save('ground')


def props():
    b = Buf(); pot_plant(b, 0, 0, seed=2); b.save('plant'); b = Buf(); crate(b, 0, 0); b.save('crate'); b = Buf(); parcel(b); b.save('parcel')


def street(): house('house_door', 0., seed=2); house('house', None, seed=5); lamp(); ground(); props()
