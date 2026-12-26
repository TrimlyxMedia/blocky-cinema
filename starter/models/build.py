"""build.py - makes everything in data/: python models/build.py [what ...]      called by "cinema.mjs build PROJECT [what ...]". MIT licence.

Without words everything is built, with words only these parts: python models/build.py pip      Your own parts go into WHAT.
"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit.faces import write_list
from kit.sky import write_sky, SKIES
from courier import pip
from street import street

WHAT = {
    'pip': pip,                                                          # the figure and its faces; the face list below needs ALL figures in one run
    'street': street,
    'skies': lambda: [write_sky(n, **SKIES[n]) for n in ('dusk',)],      # the skies that the film uses: day, morning, sunset, dusk, night
}
if __name__ == '__main__':
    names = sys.argv[1:] or list(WHAT)
    if any(n not in WHAT for n in names): sys.exit(f"unknown part: use {', '.join(WHAT)}")
    for n in names: t = time.time(); WHAT[n](); print(f'{n}: {time.time() - t:.1f} s')
    if 'pip' in names: write_list()
