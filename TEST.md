# What was tried

27 December 2026, Windows 10, NVIDIA RTX 4060 (8 GB), Chrome, Node.js 22.16, Python 3.12 with numpy 2.4 and Pillow 12.2.

| Command | Result |
|---|---|
| `doctor` | finds the programs and the graphics card |
| `new`, `build` | the start template is built in about 35 seconds, 63 MB |
| `still`, half size | first picture 16 to 20 seconds (the shader is translated), the next ones under 1 second each |
| `still --full`, 1080x1920, 16 light paths, 4 moments | about 3 seconds for each picture after the first |

The pictures in `docs/preview.jpg` come from the last line.

**Not tried yet in this package:** `sheet`, `strip`, `check`, `video`, `mix`, `finish` and `serve` with the start template, macOS, Linux, and cards of other makers. These commands are adapted from our skill lantern-ink. The engine itself rendered our film of 3323 frames on the computer above and on rented Linux machines with an NVIDIA T4 (about 10 seconds per frame). If something fails, please open an issue with the text of the error.
