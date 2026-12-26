# blocky-cinema (free agent skill by Argonova)

A skill for coding agents that makes vertical short films with blocky toy figures and the light of an expensive animated movie. Everything is drawn by code with Python and three.js: no Blender, no image model, no video model.

![Three pictures of the start template, drawn by the skill](docs/preview.jpg)

## What you get
- **A path tracer in the browser** (WebGPU) for three.js scenes: soft shadows, light that bounces between walls, reflections, depth of field, motion blur, skin that lets light through, a denoiser.
- **Materials**: knitted wool, corduroy, plaster, brushed paint, wood, stone, roof tiles, leaves, hair, brass, glass, water, windows with a lit room behind them.
- **A figure builder** in Python: jointed block people with clothes, stitches, fuzz, hair, hats and shoes, and a set of 14 printed faces for each.
- **Acting**: walk, run, sit, lie, wave, shrug, hold, look, surprise, jump, stumble, talk, sing, blinks and breath. Hands are solved on the thing they hold.
- **Light**: day, morning, sunset, dusk, night and a room, a light plan per shot, light that changes inside a shot.
- **A start template** with three shots (7 seconds), nine CC0 sounds, and one command for building, stills, contact sheets, rendering, mixing and finishing.
- **The method**: five documents with the numbers and mistakes of a finished film of 138 seconds.

## Install
**1. Get the files.** One command, for your program:
```
git clone https://github.com/TrimlyxMedia/blocky-cinema ~/.claude/skills/blocky-cinema      Claude Code
git clone https://github.com/TrimlyxMedia/blocky-cinema ~/.agents/skills/blocky-cinema      Codex
```
On Windows the folder is `.claude\skills\blocky-cinema` or `.agents\skills\blocky-cinema` in your user folder. `SKILL.md` must be directly inside it.

**2. Start your program again.**

**3. Ask for a film.** For example:
> Use the blocky-cinema skill. I want a 15 second Short: a baker opens the shop early in the morning, and the bread has already been eaten. There are crumbs, and they lead to the cat's basket.

The agent asks up to four short questions, shows a shot table and waits for your yes. Then it builds, shows you pictures and a rough film with sound, changes what you want changed, and renders.

## Look at it without an agent
```
node scripts/cinema.mjs doctor
node scripts/cinema.mjs new my-film
node scripts/cinema.mjs build my-film
node scripts/cinema.mjs still my-film 1,4.5,6 --full
node scripts/cinema.mjs video my-film --quick
node scripts/cinema.mjs mix my-film
node scripts/cinema.mjs finish my-film
```

## What the computer needs
Node.js 20 or newer (no npm packages), Chrome or Edge with WebGPU, ffmpeg and ffprobe, Python 3 with numpy and Pillow, a graphics card, 5 GB of free space. `doctor` checks this and installs nothing. What was tried and how fast it was: [TEST.md](TEST.md).

## What it cannot do
No photorealistic people, no fingers, no exact lip sync, no big crowds. The agent cannot hear the sound that it mixes, so you have to listen. A good film takes hours of looking and repairing.

## Licences
The code is MIT, three.js is MIT, the sounds are CC0: [LICENSES/CREDITS.md](LICENSES/CREDITS.md). The films you make are yours. This project is not connected with any game company; use your own characters, not those of others.

---
Made by Argonova, https://argonova.app
