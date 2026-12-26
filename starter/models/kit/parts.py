"""parts.py - building blocks for places: walls with openings, windows, doors, paving, leaves. Part of blocky-cinema, MIT licence.

All parts write into a Buf (first argument). M is a matrix: T(x, y, z) @ R(angle, 'Z'). A front looks along -y, the wall face lies at y = 0.
"""
from .geo import *
from .figure import rr, spline


def box(b, mat, centre, size, bevel=.012, M=None, tint=None, seed=[0]):
    seed[0] += 1; b.add(mat, *boxg(size, bevel), M=(np.eye(4) if M is None else M) @ T(*centre), tint=seed[0] * 37 % 256 if tint is None else tint)


def wall(b, mat, x0, x1, z0, z1, holes=(), depth=.16, M=None, reveal=None):
    """a flat wall at y = 0 with openings (x0, x1, z0, z1) and the sides of these openings"""
    X = sorted({x0, x1, *[h[0] for h in holes], *[h[1] for h in holes]}); Z = sorted({z0, z1, *[h[2] for h in holes], *[h[3] for h in holes]}); q = []; n = []
    for a, c in zip(X, X[1:]):
        for d, e in zip(Z, Z[1:]):
            if not any(h[0] <= a and c <= h[1] and h[2] <= d and e <= h[3] for h in holes): q.append([(a, 0, d), (c, 0, d), (c, 0, e), (a, 0, e)]); n.append((0, -1, 0))
    k = len(q)
    for x, X_, z, Z_ in holes:
        q += [[(x, 0, z), (x, 0, Z_), (x, depth, Z_), (x, depth, z)], [(X_, 0, Z_), (X_, 0, z), (X_, depth, z), (X_, depth, Z_)], [(x, 0, Z_), (X_, 0, Z_), (X_, depth, Z_), (x, depth, Z_)], [(X_, 0, z), (x, 0, z), (x, depth, z), (X_, depth, z)]]
        n += [(1, 0, 0), (-1, 0, 0), (0, 0, -1), (0, 0, 1)]
    P, N = A(q, F), A(n, F)
    for part, name in ((slice(0, k), mat), (slice(k, None), reveal or mat)):
        p, m = P[part], N[part]
        if len(p): f = np.arange(len(p) * 4).reshape(-1, 4); f = quads(f); p = p.reshape(-1, 3); m = np.repeat(m, 4, 0); up = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]); f[(up * m[f[:, 0]]).sum(1) < 0] = f[(up * m[f[:, 0]]).sum(1) < 0][:, ::-1]; b.add(name, p, m, f, M=M)


def window(b, x, z, w, h, M=None, lit=True, frame='trim', nx=2, split=.62, sill='stone', depth=.10):
    """glass with a dim room behind it (kind 13), frame and bars; put it into an opening of wall()"""
    f = .06; box(b, 'glass_lit' if lit else 'glass', (x, depth + .02, z), (w, .02, h), .001, M)
    for s in (-1, 1): box(b, frame, (x + s * (w / 2 - f / 2), depth - .015, z), (f, .07, h), .010, M); box(b, frame, (x, depth - .015, z + s * (h / 2 - f / 2)), (w - 2 * f + .02, .066, f), .010, M)
    for i in range(1, nx): box(b, frame, (x - w / 2 + w * i / nx, depth - .010, z), (.032, .045, h - f), .007, M)
    box(b, frame, (x, depth - .008, z - h / 2 + h * split), (w - f, .040, .030), .007, M)
    if sill: box(b, sill, (x, -.05, z - h / 2 - .035), (w + .22, .28, .07), .014, M)


def shutters(b, x, z, w, h, mat, M=None, wide=.27):
    for s in (-1, 1):
        c = x + s * (w / 2 + wide / 2 + .02); box(b, mat, (c, -.025, z), (wide, .040, h + .06), .010, M)
        for i in range(9): box(b, mat, (0, 0, 0), (wide * .74, .030, .018), .004, (np.eye(4) if M is None else M) @ T(c, -.050, z - h / 2 + .10 + (h - .20) * i / 8) @ R(-.55, 'X'))


def door(b, x, w, h, mat, z0=0., M=None, depth=.10, planks=5):
    """a wooden door of planks with a small window, handle and letter slot, in an opening of wall()"""
    k = w / planks; box(b, mat, (x, depth + .05, z0 + h / 2 - .02), (w + .04, .02, h + .08), .002, M)          # closes the gaps, or the sky shines through
    for i in range(planks): box(b, mat, (x - w / 2 + k * (i + .5), depth, z0 + h / 2), (k - .006, .05, h), .008, M)
    for z in (.26, 1.02, h - .20): box(b, mat, (x, depth - .035, z0 + z), (w - .04, .030, .11), .008, M)
    box(b, 'glass_lit', (x, depth - .028, z0 + h - .52), (.30, .02, .34), .002, M)
    for s in (-1, 1): box(b, mat, (x + s * .17, depth - .045, z0 + h - .52), (.05, .05, .44), .009, M); box(b, mat, (x, depth - .045, z0 + h - .52 + s * .195), (.30, .05, .05), .009, M)
    m = (np.eye(4) if M is None else M); p, n, f = dome((.07, .07, .05), 8, 28, 1.); b.add('brass', p, n, f, M=m @ T(x + w * .37, depth - .055, z0 + 1.02) @ R(np.pi / 2, 'X')); b.add('brass', *cylg((0, 0, 0), (0, 0, .035), .012, None, 20), M=m @ T(x + w * .37, depth - .025, z0 + 1.02) @ R(np.pi / 2, 'X'))
    box(b, 'brass', (x, depth - .058, z0 + 1.02), (.26, .012, .055), .004, M)


def scatter_domes(b, mat, C, S_, yaw, seed=1):
    """many round stones at once: middles C (n x 3), sizes S_ (n x 3), turned by yaw"""
    p, _, f = dome((1, 1, 1), 5, 18); N = len(C); C, S_ = A(C, F), A(S_, F); c, s = np.cos(yaw)[:, None], np.sin(yaw)[:, None]; q = p[None] * S_[:, None]
    q = q + nrm(p)[None] * (pn(q * 9 + np.arange(N)[:, None, None] * 3.1)[..., None] * .010); q = np.stack([q[..., 0] * c - q[..., 1] * s, q[..., 0] * s + q[..., 1] * c, q[..., 2]], -1) + C[:, None]
    g = (np.arange(N)[:, None, None] * len(p) + f).reshape(-1, 3); q = q.reshape(-1, 3); b.add(mat, q, smooth(q, g), g, tint=np.repeat(np.random.default_rng(seed).integers(0, 256, N), len(f)))


def cobbles(b, mat, x0, x1, y0, y1, z=0., row=.17, sizes=(.14, .23), height=(.040, .062), seed=1):
    q = np.random.default_rng(seed); C, S_, Y = [], [], []
    for j in range(int((y1 - y0) / row) + 1):
        x = x0 - q.uniform(0, .2); y = y0 + (j + .5) * row
        while x < x1: w = q.uniform(*sizes); C.append((x + w / 2, y + q.normal(0, .008), z - .02)); S_.append((w * .95, row * .95, q.uniform(*height))); Y.append(q.normal(0, .05)); x += w
    scatter_domes(b, mat, C, S_, A(Y), seed)


def slabs(b, mat, x0, x1, y0, y1, z=0., size=(.62, .42), thick=.08, seed=1):
    """paving in running bond, the top lies at z"""
    q = np.random.default_rng(seed); rows = max(1, round((y1 - y0) / size[1])); d = (y1 - y0) / rows
    for j in range(rows):
        x = x0 - (j % 2) * size[0] / 2
        while x < x1:
            a, e = max(x, x0), min(x + size[0], x1); x += size[0]
            if e - a > .05: box(b, mat, ((a + e) / 2, y0 + (j + .5) * d, z - thick / 2 + q.normal(0, .0018)), (e - a - .010, d - .010, thick), .010, tint=int(q.integers(0, 256)))


def leaves(b, mat, P, size, seed=1, up=.35, toward=None):
    """folded leaves (kind 12) at the points P"""
    q = np.random.default_rng(seed); P = A(P, F); n = len(P); d = q.normal(0, 1, (n, 3)) + A([0, 0, up * 2]); d = nrm(d if toward is None else d * .6 + nrm(toward)); u = nrm(np.cross(d, nrm(q.normal(size=(n, 3))))); w = np.cross(d, u); s = (size * q.uniform(.7, 1.25, n))[:, None]
    p = np.stack([P - u * s, P - u * s * .1 + w * s * .46 + d * s * .14, P + u * s - d * s * .12, P - u * s * .1 - w * s * .46 + d * s * .14, P - u * s * .05], 1); m = np.stack([d, nrm(d - w * .35), d, nrm(d + w * .35), d], 1); o = np.arange(n)[:, None] * 5
    f = np.concatenate([o + A(t) for t in ([0, 4, 1], [1, 4, 2], [2, 4, 3], [3, 4, 0])]); b.add(mat, p.reshape(-1, 3), m.reshape(-1, 3), f, tint=np.tile(q.integers(0, 256, n), 4))


def pot_plant(b, x, y, z=0., r=.17, h=.26, seed=1, n=520, M=None):
    m = (np.eye(4) if M is None else M) @ T(x, y, z); b.add('clay', *lathe([(r * .68, 0), (r * .94, h * .82), (r * 1.08, h * .82), (r * 1.10, h), (r * .96, h), (r * .92, h * .86), (0, h * .86)], 48, False), M=m)
    q = np.random.default_rng(seed); a, t = q.uniform(0, 2 * np.pi, n), q.random(n) ** .6; R_ = r * 1.9 * np.sin(t * 2.2) ** .8; P = np.c_[np.cos(a) * R_ * q.uniform(.55, 1, n), np.sin(a) * R_ * q.uniform(.55, 1, n), h * .9 + t * r * 3.1]; leaves(b, 'leaf', ap(m, P), .040, seed)
    k = 16; e = q.uniform(0, 2 * np.pi, k); stems = [spline([(0, 0, h * .8), (math.cos(v) * r * .5, math.sin(v) * r * .5, h + r * 1.1), (math.cos(v) * r * 1.3, math.sin(v) * r * 1.3, h + r * 2.2)], 7) for v in e]
    for s in stems: b.add('stem', *tube(s, np.linspace(.006, .002, 7), 5), M=m)


def crate(b, x, y, z=0., size=(.62, .46, .40), yaw=0., M=None):
    m = (np.eye(4) if M is None else M) @ T(x, y, z) @ R(yaw, 'Z'); w, d, h = size; t = .018; k = 4
    for i in range(k):
        c = h / k * (i + .5)
        for s in (-1, 1): box(b, 'crate', (0, s * (d / 2 - t / 2), c), (w, t, h / k - .012), .003, m); box(b, 'crate', (s * (w / 2 - t / 2), 0, c), (t, d - 2 * t, h / k - .012), .003, m)
    for sx in (-1, 1):
        for sy in (-1, 1): box(b, 'crate', (sx * (w / 2 - .035), sy * (d / 2 + .008), h / 2), (.055, .016, h), .003, m)
    box(b, 'crate', (0, 0, .02), (w - .04, d - .04, .02), .003, m)


def parcel(b, w=.36, d=.17, h=.28, M=None):
    """a parcel in brown paper with string, bow and label; its middle lies at the origin"""
    M = np.eye(4) if M is None else M; f = lambda p, m: m * (pn(p * 14)[:, None] * .0030); b.add('paper', *rbox((w, d, h), .012, 20, f), M=M); g = .004
    loop = lambda hx, hy: rr(hx + g, hy + g, .014, 0, 7)[:, :2]
    a = loop(w / 2, h / 2); b.add('string', *tube(np.r_[np.c_[a[:, 0], 0 * a[:, 0], a[:, 1]][:-1], np.c_[a[:, 0], 0 * a[:, 0], a[:, 1]][:2]], .0032, 8, False), M=M)
    a = loop(d / 2, h / 2); b.add('string', *tube(np.r_[np.c_[0 * a[:, 0], a[:, 0], a[:, 1]][:-1], np.c_[0 * a[:, 0], a[:, 0], a[:, 1]][:2]], .0032, 8, False), M=M)
    top = h / 2 + g
    for s in (-1, 1): b.add('string', *tube(spline([(0, 0, top), (s * .028, -.016, top + .020), (s * .058, -.004, top + .016), (s * .040, .016, top + .006), (0, 0, top + .003)], 26), .0028, 8), M=M); b.add('string', *tube(spline([(0, 0, top), (s * .030, -.030, top + .006), (s * .046, -.062, top + .001)], 14), .0028, 8), M=M)
    b.add('string', *boxg((.014, .012, .012), .004), M=M @ T(0, 0, top + .004)); b.add('label', *boxg((.115, .002, .075), .0006), M=M @ T(-w * .22, -d / 2 - .0022, h * .20) @ R(.05, 'Y'))
    for i in range(3): b.add('ink', *boxg((.078 - .020 * (i == 2), .0008, .0045), .0003), M=M @ T(-w * .22, -d / 2 - .0036, h * .20 + .016 - .016 * i) @ R(.05, 'Y'))


def curls(b, shell, where, n, mat='hair', size=(.013, .019), seed=1):
    """short curly hair: small spirals that stand on the head; where(angle, height) says yes or no. Under them belongs a closed cap, so that no skin shines through"""
    q = np.random.default_rng(seed); k = 0; t = np.linspace(0, 1, 15)
    for _ in range(n * 30):
        if k >= n: break
        ph, th = q.uniform(0, 2 * np.pi), np.arcsin(q.uniform(-.95, .98)); p, g = shell(ph, th)
        if not where(ph, p[2]): continue
        k += 1; r = q.uniform(*size); u, w, d = frame(nrm(g + q.normal(0, .45, 3))); a = q.uniform(0, 6.28) + t * q.choice([-1, 1]) * q.uniform(8, 11); s = r * (1 - .35 * t)
        C = p + u * (np.cos(a) * s)[:, None] + w * (np.sin(a) * s)[:, None] + d * (t * r * 1.5 - .006)[:, None]; b.add(mat, *tube(C, np.interp(t, [0, .15, .8, 1], [.004, .0062, .0056, .002]), 7), tint=int(q.integers(0, 256)), uv=None)
