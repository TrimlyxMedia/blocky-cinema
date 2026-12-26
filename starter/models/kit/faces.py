"""faces.py - printed faces: 1024 x 1024 pictures with a clear background, drawn with Pillow at three times the size. Part of blocky-cinema, MIT licence.

The front of the head block shows the picture (material kind 11). Middle x = 512, eyes near y = 430, mouth near y = 750.
A mood is always a WHOLE new face. Do not lay a patch with another mouth over a face: its edge shows.
    face_set('pip', brow=(38, 26, 24, 255), cheek=(196, 84, 70))       all moods of one person: data/face_pip_smile.png ...
    write_list()                                                       data/faces.json, call it once after all sets
"""
from .geo import *
from PIL import Image, ImageDraw, ImageFilter

S = 3; N = 1024 * S; INK = (30, 21, 22, 255); RED = (112, 28, 34, 255); TONGUE = (226, 104, 104, 255); TOOTH = (255, 252, 244, 255); LIST = []


class Face:
    def __init__(s): s.im = Image.new('RGBA', (N, N), (0, 0, 0, 0)); s.d = ImageDraw.Draw(s.im)
    def poly(s, P, c): s.d.polygon([(float(x) * S, float(y) * S) for x, y in P], fill=c)
    def ell(s, x, y, rx, ry, c): t = np.linspace(0, 2 * np.pi, 120); s.poly(np.c_[x + np.cos(t) * rx, y + np.sin(t) * ry], c)
    def line(s, P, w, c=INK):
        """a round brush along the points; w = one width or a list of widths from start to end"""
        P = np.asarray(P, float); k = len(P); w = np.interp(np.linspace(0, 1, k), np.linspace(0, 1, len(w)), w) if np.ndim(w) else np.full(k, w)
        L = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; t = np.linspace(0, L[-1], max(2, int(L[-1] / 1.2)))
        for x, y, r in zip(np.interp(t, L, P[:, 0]), np.interp(t, L, P[:, 1]), np.interp(t, L, w) / 2): s.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=c)
    def cheeks(s, c=(232, 96, 88), k=.42, x=205, y=602, freckles=0):
        yy, xx = np.mgrid[0:256, 0:256] * 4. + 2; a = sum(np.exp(-(((xx - cx) / 62) ** 2 + ((yy - y) / 46) ** 2)) for cx in (x, 1024 - x))
        a = np.asarray(Image.fromarray((a * 255 * k).clip(0, 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)); g = np.zeros((N, N, 4), np.uint8); g[..., :3] = c; g[..., 3] = a
        s.im = Image.alpha_composite(Image.fromarray(g, 'RGBA'), s.im); s.d = ImageDraw.Draw(s.im)
        for cx in (x, 1024 - x):
            for dx, dy in ((-41, -29), (0, -3), (41, -29))[:freckles]: s.ell(cx + dx, y + dy, 8, 8, (150, 78, 54, 225))
    def inside(s, P, fn):
        """draws fn only inside the polygon P"""
        m = Image.new('L', (N, N), 0); ImageDraw.Draw(m).polygon([(float(x) * S, float(y) * S) for x, y in P], fill=255); f = Face(); fn(f)
        o = Image.new('RGBA', (N, N), (0, 0, 0, 0)); o.paste(f.im, (0, 0), m); s.im = Image.alpha_composite(s.im, o); s.d = ImageDraw.Draw(s.im)
    def save(s, name):
        """the colour runs on a little under the clear part, otherwise every line gets a dark rim"""
        a = np.asarray(s.im).astype(np.float32); al = a[..., 3:] / 255; h = 1024; pm = (a[..., :3] * al).reshape(h, S, h, S, 3).mean((1, 3)); al = al.reshape(h, S, h, S, 1).mean((1, 3)); rgb = np.where(al > 1e-4, pm / np.maximum(al, 1e-4), 0)
        soft = lambda q: np.asarray(Image.fromarray(q).filter(ImageFilter.GaussianBlur(5))).astype(np.float32); wa = soft((al[..., 0] * 255).astype(np.uint8))[..., None] / 255; bl = soft(pm.clip(0, 255).astype(np.uint8)) / np.maximum(wa, 1e-3)
        rgb = np.where(al > .02, rgb, np.where(wa > .01, bl, (150, 90, 70))); Image.fromarray(np.concatenate([rgb.clip(0, 255), al * 255], -1).round().astype(np.uint8), 'RGBA').save(DATA + 'face_' + name + '.png'); LIST.append(name)


def arc(x0, x1, y, sag, n=40): t = np.linspace(-1, 1, n); return np.c_[x0 + (x1 - x0) * (t + 1) / 2, y + sag * (1 - t * t)]


def eyes(f, kind='open', look=(0, 0), size=(68, 98), y=430, iris=(120, 71, 45), lash=0):
    """kind: open, wide, shut, happy, squeeze. look: where the pupils go, in points"""
    rx, ry = size; dx, dy = look; W = (255, 255, 255, 255)
    for x, g in ((317, -1), (707, 1)):
        if kind in ('open', 'wide'):
            r, cx, cy = 1., x + dx * .35, y + dy * .35
            if kind == 'wide': f.ell(x, y, rx * 1.12 + 15, ry * 1.10 + 13, INK); f.ell(x, y, rx * 1.12 + 3, ry * 1.10 + 1, (255, 253, 248, 255)); r, cx, cy = .80, x + dx, y + dy; f.ell(cx, cy, rx * .78, ry * .80, INK)
            else: f.ell(x, y, rx, ry, INK)
            f.ell(cx - 2 * r, cy + 62 * r, 37 * r, 21 * r, iris + (170,)); f.ell(cx + 21 * r, cy - 40 * r, 26 * r, 34 * r, W); f.ell(cx - 22 * r, cy + 36 * r, 13 * r, 16 * r, W)
        elif kind == 'shut': f.line(arc(x - rx - 6, x + rx + 6, y + 14, 34), [13, 21, 13])
        elif kind == 'happy': f.line(arc(x - rx - 4, x + rx + 4, y + 34, -62), [13, 22, 13])
        elif kind == 'squeeze': f.line([(x - g * 60, y - 46), (x + g * 44, y + 6), (x - g * 60, y + 54)], 20)
        if lash and kind != 'squeeze':
            for a, l in ((.60, 44), (.95, 40)):
                p = (x + g * math.cos(a) * (rx - 3), y - math.sin(a) * (ry - 3)) if kind in ('open', 'wide') else (x + g * (rx - 30 * a + 14), y + 16 - (62 * (1 - a) if kind == 'happy' else 0) * .2)
                f.line([p, (p[0] + g * math.cos(a) * l, p[1] - math.sin(a) * l)], [15, 6])


def brows(f, up=0, tilt=0, arch=30, w=(34, 48, 20), c=(74, 40, 26, 255), y=240, L=176):
    """tilt above 0: the inner ends go up (worry), below 0: they go down (anger)"""
    for x, g in ((312, 1), (712, -1)): t = np.linspace(-1, 1, 40); f.line(np.c_[x - g * t * L / 2, y - up - arch * (1 - t * t) + tilt * t], w, c)


def mouth(f, y=755, w=250, h=190, top=.42, teeth=.18, tongue=.44, rim=16, x=512):
    """an open mouth; top = part of the height above the corners (a smile has little, a round o has .5)"""
    t = np.linspace(0, 2 * np.pi, 160); yy = np.sin(t); Y = np.where(yy < 0, yy * h * top, yy * h * (1 - top)); X = np.sign(np.cos(t)) * np.abs(np.cos(t)) ** .82 * w / 2; P = np.c_[x + X, y + Y]
    f.line(np.r_[P, P[:1]], rim * 2.1); f.poly(P, INK)
    f.inside(P, lambda g: (g.poly([(0, 0), (1024, 0), (1024, 1024), (0, 1024)], RED), g.ell(x, y + h * (1 - top) + h * .12, w * .40, h * tongue, TONGUE), teeth and g.poly([(x - w, y - h), (x + w, y - h), (x + w, y - h * top + h * teeth), (x - w, y - h * top + h * teeth)], TOOTH)))
def smile(f, y=742, w=250, sag=76, wd=23, x=512): t = np.linspace(-1, 1, 50); f.line(np.c_[x + t * w / 2, y + sag * (1 - t * t) ** .72], [wd * .55, wd, wd, wd * .55])


# mood: (eyes, brows, mouth). Every mood that stays on screen longer than two seconds needs its own blink.
MOODS = {
    'neutral': (('open',), (0, 0, 32), lambda f: f.line(arc(436, 588, 752, 10), [13, 21, 13])),
    'blink': (('shut',), (-6, 0, 30), lambda f: f.line(arc(436, 588, 752, 10), [13, 21, 13])),
    'smile': (('open',), (14, 4, 36), lambda f: smile(f)),
    'smile_blink': (('shut',), (8, 4, 34), lambda f: smile(f)),
    'laugh': (('happy',), (30, 6, 40), lambda f: mouth(f, 736, 290, 190, .16, .20)),
    'wonder': (('wide', (0, -6)), (44, 8, 40), lambda f: mouth(f, 765, 104, 112, .5, 0, .36, 15)),
    'lookdown': (('open', (0, 60)), (6, 6, 28), lambda f: f.line(arc(448, 576, 756, 8), [12, 20, 12])),
    'worry': (('open', (0, 16)), (12, 36, 16), lambda f: f.line(arc(430, 594, 792, -40), [13, 22, 13])),
    'grit': (('squeeze',), (-14, -18, 18), lambda f: mouth(f, 752, 230, 92, .5, .9, 0, 15)),
    'asleep': (('shut',), (-6, 6, 26), lambda f: mouth(f, 760, 58, 42, .5, 0, .4, 12)),
    'sing1': (('happy',), (34, 8, 40), lambda f: mouth(f, 752, 250, 190, .40)),
    'sing2': (('happy',), (26, 6, 38), lambda f: mouth(f, 762, 112, 128, .5, 0, .36)),
    'talk1': (('open',), (8, 2, 32), lambda f: mouth(f, 752, 190, 130, .36)),
    'talk2': (('open',), (8, 2, 32), lambda f: mouth(f, 758, 100, 96, .5, 0, .36, 15)),
}


def face_set(who, moods=None, brow=(74, 40, 26, 255), iris=(120, 71, 45), cheek=(232, 96, 88), freckles=0, lash=0, size=(68, 98)):
    for m in moods or MOODS:
        e, b, draw = MOODS[m]; f = Face(); f.cheeks(cheek, freckles=freckles); eyes(f, *e, size=size, iris=iris, lash=lash); brows(f, *b, c=brow); draw(f); f.save(who + '_' + m)
    print('faces', who, len(moods or MOODS))


def write_list(sheet=True):
    """the order in this list is the number of a face in the picture card; it must be written after the last face"""
    json.dump(dict(names=LIST), open(DATA + 'faces.json', 'w'))
    if sheet:
        c = 7; im = Image.new('RGB', (c * 200, -(-len(LIST) // c) * 200), (196, 142, 112))
        for i, n in enumerate(LIST): p = Image.open(DATA + 'face_' + n + '.png').resize((200, 200), Image.LANCZOS); im.paste(p, (i % c * 200, i // c * 200), p)
        im.save(DATA + 'faces.jpg', quality=88)
