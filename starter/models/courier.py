"""Pip, the courier of the start template: moss green sweater, blue corduroy trousers, white trainers, orange beanie, short black curls."""
from kit.figure import *
from kit.parts import curls
from kit.faces import face_set


def pip():
    B = Body('pip', u=.240, D=.250, legh=.47, torh=.46, aw=.214, lw=.226, arm=(.190, .220), knee=.225, gap=.026, n=26, scale=1.17, seed=7)
    u, D, th = B.u, B.D, B.torh
    # sweater: body, ribbed hem, ribbed collar
    torso(B, 'knit', .014, .012, None, 32)
    B.rb('hip', 'rib', (2 * u + .034, D + .034, .060), .024, (0, 0, .016), 28, fold(.004, 12, 3))
    a = np.linspace(0, 2 * np.pi, 49); B.ring('hip', 'rib', np.c_[np.cos(a) * .110, np.sin(a) * .098, np.full(49, th + .006)], .017, 14)
    # the hips of the trousers under the hem; a little narrower than the sweater, so that nothing pokes through
    B.rb('hip', 'cord', (2 * u - .006, D + .004, .100), .030, (0, 0, -.004), 20, fold(.005, 8, 5))
    for k in 'RL':
        B.arm_(k, 'long', 'knit', 'rib', cuff=.056, amp=.012)
        B.leg_(k, 'long', 'cord', 'cord_cuff', shoe=.088, amp=.011)
        B.shoe(k, 'shoe', 'shoe_trim', 'sole', .088)
    B.head(ears=False); B.nose((.046, .040, .044), -.030)
    # hair: a dark cap low on the head, curls on it wherever the beanie does not sit
    neck = B.B('neck'); head = Shell((.2165, .1995, .212), (0, .002, .1974), 5.6)
    edge = lambda ph: np.where(np.sin(np.atleast_1d(ph)) < -.52, .350, .150)
    neck.add('hair_base', *head.cap(edge, nph=144, nth=16))
    curls(neck, Shell((.222, .205, .214), (0, .002, .1974), 5.4), lambda ph, z: float(edge(ph)[0]) - .012 < z < .352, 380, seed=4)
    # beanie: a rolled, ribbed brim and a knitted cap with small folds
    hat = Shell((.238, .221, .262), (0, .004, .1974), 4.2); rim = lambda ph: np.full(np.shape(ph), .352)
    B.B('neck').add('beanie', *hat.cap(rim, lambda ph, x: .010 * np.sin(ph * 3 + 1) * np.sin(np.pi * x) + .016 * np.sin(np.pi * min(1, x * 1.2)), nph=160, nth=36))
    a = np.linspace(0, 2 * np.pi, 121); P, G = hat(a, hat.at(a, np.full(121, .352)), .006); o = [P + A([0, 0, z]) + G * r for z, r in ((-.026, .000), (-.030, .009), (-.020, .017), (.010, .020), (.034, .016), (.042, .004), (.036, -.016), (.018, -.040))]
    p = np.concatenate([q[:-1] for q in o]); f = grid(len(o), 120, True)[:, ::-1]; n = smooth(p, f)
    if ((p - A([0, 0, .35])) * n * A([1, 1, 0])).sum() < 0: f, n = f[:, ::-1], -n
    neck.add('beanie_rib', p, n, f)
    B.fuzz('hip', 'knit', 'knit_fuzz', 9000); B.fuzz('neck', 'beanie', 'beanie_fuzz', 7000)
    for k in 'RL': B.fuzz('arm' + k, 'knit', 'knit_fuzz', 2600); B.fuzz('fore' + k, 'knit', 'knit_fuzz', 2200)
    B.save(); face_set('pip', brow=(34, 24, 22, 255), iris=(110, 66, 40), cheek=(190, 74, 58))
