"""sky.py - skies made only with numpy: colour bands, light round the sun, clouds that shade themselves, stars. Part of blocky-cinema, MIT licence.

write_sky('evening', **SKIES['evening']) gives three files in data/: the picture of the sky (evening.env.bin), a table that lets the tracer
find its bright places (evening.cdf.bin) and the sizes (evening.env.json). The sun of a sky always stands in the middle of the picture;
engine/light.js turns the sky so that it agrees with the direction of the sun lamp. The sun disc itself is not in the picture.
"""
from .geo import *
from PIL import Image

W_, H_ = 2048, 1024                      # all skies of a film need the same size
colour = lambda c: (A([int(c[0][i:i + 2], 16) for i in (1, 3, 5)]) / 255.) ** 2.2 * c[1]          # ('#rrggbb', strength)
step = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def enlarge(a, w, h): return np.asarray(Image.fromarray(a.astype(np.float32), 'F').resize((w, h), Image.BICUBIC))


def clouds(sun_el, cover=.5, size=1., seed=0, streaks=0.):
    """amount (0..1) and light (0..1) of a cloud layer for the upper half of the sky, computed on a plane high above us"""
    w, h = W_ // 2, H_ // 4
    u, v = np.meshgrid((np.arange(w) + .5) / w, (np.arange(h) + .5) / (2 * h))
    az, el = (u - .5) * 2 * np.pi, np.pi / 2 - v * np.pi
    r = np.cos(el) / (np.sin(el) + .10)                       # .10 keeps the clouds at the horizon from becoming endlessly thin
    x, y = r * np.sin(az) / size, r * np.cos(az) / size
    bend = pn(np.stack([x * .8, y * .8, 0 * x + seed], -1))
    P = np.stack([x * 1.3 + .45 * bend, y * 1.3 + .3 * bend, 0 * x + seed * 3.7], -1)
    field = lambda q: sum(pn(q * 2 ** i + A([i * 5.1, i * 2.3, 0])) * .52 ** i for i in range(6))
    n = field(P)
    edge = .42 - .75 * cover                                  # more cover, lower threshold
    amount = step(edge, edge + .34, n)
    toward = field(P + A([0, .20, 0]))                        # the same field a little nearer to the sun: what is thicker there throws shade here
    light = np.clip(.55 + 1.15 * (n - toward) + .35 * (1 - amount), 0, 1)
    if streaks:                                               # fine ice clouds, drawn out in one direction
        s = sum(pn(np.stack([x * .6 * 2 ** i + bend, y * 3.1 * 2 ** i, 0 * x + seed + 9 + i], -1)) * .55 ** i for i in range(5))
        thin = step(0, .55, s) * step(math.radians(4), math.radians(22), el) * streaks
        light = light * amount + (1 - amount) * .62; amount = 1 - (1 - amount) * (1 - thin)
    return enlarge(amount, W_, H_ // 2).clip(0, 1), enlarge(light, W_, H_ // 2).clip(0, 1)


def write_sky(name, sun_el, zenith, middle, horizon, glow, glow_size, lit, shade, ground, halo=1., cover=.45, size=1., seed=0, streaks=.3, stars=0., gain=1.):
    """zenith, middle, horizon: the clear sky; glow: light round the sun; lit, shade: the two sides of a cloud; ground: below the horizon"""
    u, v = np.meshgrid((np.arange(W_) + .5) / W_, (np.arange(H_) + .5) / H_); az, el = (u - .5) * 2 * np.pi, np.pi / 2 - v * np.pi
    d = np.stack([np.cos(el) * np.sin(az), np.cos(el) * np.cos(az), np.sin(el)], -1); s = math.radians(sun_el)
    away = np.arccos(np.clip(d @ A([0, math.cos(s), math.sin(s)]), -1, 1)); deg = np.degrees(np.maximum(el, 0)); side = .5 + .5 * np.cos(az)
    a, b = step(0, 14, deg)[..., None], step(8, 62, deg)[..., None]
    im = (colour(horizon) * (.45 + .55 * side[..., None] ** 1.5) * (1 - a) + colour(middle) * a) * (1 - b) + colour(zenith) * b
    g = math.radians(glow_size)
    im = im + colour(glow) * np.exp(-(away / g) ** 1.25)[..., None] + colour(glow) * halo * np.exp(-(away / (g * .28)) ** 2)[..., None]
    if stars:
        q = np.random.default_rng(7); n = 2600; yy = (np.arccos(q.uniform(.05, 1, n)) / np.pi * H_).astype(int); xx = q.integers(0, W_, n)
        dots = np.zeros((H_, W_)); dots[yy, xx] = np.minimum(q.pareto(1.6, n) * .10 + .03, 1.4)
        im = im + dots[..., None] * A([.8, .9, 1.]) * stars * step(4, 24, deg)[..., None]
    if cover > 0:
        amount, light = clouds(sun_el, cover, size, seed, streaks); pad = lambda t: np.vstack([t, np.zeros((H_ - len(t), W_))])
        amount, light = pad(amount), pad(light)[..., None] ** 1.6; near = np.exp(-(away / math.radians(55)) ** 1.3)[..., None]
        c = colour(shade) * (1 - light) + colour(lit) * light * (.35 + 1.1 * near) + colour(glow) * near * .25 * (1 - light)
        amount = (amount * step(1.2, 7, np.degrees(el)))[..., None]; im = im * (1 - amount) + c * amount
    # below the horizon: the horizon runs on for a few degrees and then becomes ground
    row = im[int(H_ * .488):int(H_ * .496)].mean(0); k = np.exp(-.5 * (np.arange(-120, 121) / 40.) ** 2); k /= k.sum()
    row = np.stack([np.convolve(np.r_[row[-400:, i], row[:, i], row[:400, i]], k, 'same')[400:-400] for i in range(3)], -1)
    t = np.clip((v - .5) / .05, 0, 1)[..., None]
    im = np.where(v[..., None] > .496, row[None] * (1 - t) + colour(ground) * t, im) * gain
    save_sky(name, im); return im


def save_sky(name, im, cw=1024, ch=512):
    """any picture of the whole sky (height x 2 height x 3, linear light, float) becomes the three files; use it for your own HDR picture"""
    h, w = im.shape[:2]; im = np.clip(im, 0, 60000).astype(np.float32); el = (np.arange(h) + .5) / h * np.pi
    ground = (im * (np.cos(el) * np.sin(el))[:, None, None])[:h // 2].sum((0, 1)) * (np.pi / h) * (2 * np.pi / w)
    np.concatenate([im, np.ones((h, w, 1), np.float32)], 2).astype(np.float16).tofile(DATA + name + '.env.bin')
    s = im.reshape(ch, h // ch, cw, w // cw, 3).mean((1, 3)) @ A([.2126, .7152, .0722], np.float32)
    s = (s + .02 * s.mean()) * np.sin((np.arange(ch) + .5) / ch * np.pi)[:, None]; r = s.sum(1)
    rows, columns = np.r_[0, np.cumsum(r)] / r.sum(), np.c_[np.zeros(ch), np.cumsum(s, 1)] / r[:, None]
    np.r_[rows, columns.ravel()].astype(np.float32).tofile(DATA + name + '.cdf.bin')
    json.dump(dict(w=w, h=h, cw=cw, ch=ch, irr=ground.tolist()), open(DATA + name + '.env.json', 'w')); print('sky', name, 'light on the ground', ground.round(2).tolist())


# the names belong to the presets in engine/light.js
SKIES = dict(
    day=dict(sun_el=38, zenith=('#3f7fd0', .62), middle=('#8dbbe6', .95), horizon=('#dbe9f2', 1.25), glow=('#fff1d6', 2.2), glow_size=24, halo=1.6, lit=('#fffaf0', 2.6), shade=('#9fb0c8', .85), ground=('#8d9290', .7), cover=.42, seed=3, streaks=.35),
    morning=dict(sun_el=15, zenith=('#5f9ad6', .62), middle=('#b9d3e8', .95), horizon=('#ffd9b0', 1.55), glow=('#ffe0b0', 2.4), glow_size=30, halo=2., lit=('#fff0dc', 2.3), shade=('#a9b4cc', .75), ground=('#8f8f92', .9), cover=.35, seed=5, streaks=.6),
    sunset=dict(sun_el=7, zenith=('#4f7fb8', .55), middle=('#e3b08a', .95), horizon=('#ff9d4d', 1.9), glow=('#ffb45e', 3.2), glow_size=26, halo=2.2, lit=('#ffb27a', 3.), shade=('#8a6f92', .55), ground=('#6a4d38', .8), cover=.45, seed=1, streaks=.55),
    dusk=dict(sun_el=2, zenith=('#3a5cae', .62), middle=('#8088bf', .62), horizon=('#f29a74', .95), glow=('#ffa36a', 1.5), glow_size=32, halo=.7, lit=('#ff9a80', 1.5), shade=('#4b4a7a', .42), ground=('#3a3550', .5), cover=.45, seed=12, streaks=.4),
    night=dict(sun_el=34, zenith=('#16264f', .30), middle=('#24407a', .36), horizon=('#4a6ea0', .42), glow=('#a9c4ee', .30), glow_size=16, halo=.8, lit=('#a9bfe6', .50), shade=('#1b2745', .32), ground=('#0c1222', .35), cover=.30, seed=8, streaks=.2, stars=1.),
)
