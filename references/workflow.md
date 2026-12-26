# Workflow: from the idea to the file

## Order
1. **Script.** One sentence for the story, then the ending, then the way there. Read it aloud. For a Short the first two seconds show a person and a question.
2. **Voice, if there is one.** Record it before you draw. The start of a word is the clock of the film: a cut lies one or two frames before the word that it shows.
3. **Shot table.** Shot, frames, what we see and what changes, camera, light, sound. Every noun and every action of the text is visible in its shot. Wait for the user's yes.
4. **Places and people**, each looked at alone in good light before it goes into a shot.
5. **Rough film with sound**, a quarter of the size. Judge story, rhythm and movement here. This is the version to show to the user.
6. **Full-size stills**, at least one per shot and one per change inside a shot. Write one list: frame, what is seen, what it should be.
7. **Repair, then render.** Do not render between two repairs.
8. **Look at the finished frames**, not at the code: a contact sheet, then every shot from close by.
9. **Join, measure, deliver.**

## Shots
- One shot, one readable change. 1.5 to 4 seconds is a good length for a Short.
- Neighbouring shots differ in size or side. The camera stands still or moves slowly while people act; it moves fast only with a reason.
- A slow push of 3 to 6 percent keeps a quiet shot alive. `drift()` adds the breath of a hand-held camera: 5 to 10 mm, not more.
- Eyes of the main person in the upper third, nothing important in the lowest fifth: there the app draws its buttons.
- A film trick is allowed: a person looks towards the camera side and not exactly at the lamp behind them, or we would not see the face. The start template does this in shot 2.
- `pose(A, t, cam)` must give the same picture for the same `t`, in any order. No counters, no `Math.random()`; use `rnd(seed, k)` and `drift(t, seed)`.

## shots.json
`frames`, `fps`, `width`, `height` and the list `shots` with `name`, `from`, `to` (both included, no gap, no overlap). `"flashes": [120]` names frames where a jump of the light is meant, so that `check` does not report it.

## Sound
- `sound/cues.json`: `file`, `frame`, `gain_db`, `pan`, `fade_in`, `fade_out`, `rate`, `loop`, `to`. `scripts/mix.py` explains every word at the top.
- Take the frames from the movement. In `walk` a foot touches the ground each time `t * f + phase` passes a half or a whole number; the template sets `phase` and has the steps on these frames.
- Something always sounds: air, a room, a street. Complete silence reads as a mistake.
- The voice is in front, music lies about 15 dB below it. Only sounds and music with a licence that allows it; the user brings music.
- Encode AAC with `-aac_tns 0` (`finish` does it) and measure the peak in the finished file. In our film the sound file was clean and the AAC version was up to 4 dB over the limit.

## Working with helpers
Only if the user agrees to the cost. One plan for all with fixed names, one folder per helper, two never write the same file, only one draws with the graphics card. A report is not proof: look at the pictures.

## A rented graphics card
The project runs in headless Chrome on Linux too, through Vulkan. On an NVIDIA T4 a full frame took about 10 seconds, on an RTX 4060 4 to 8 seconds, depending on the shot. Copy the project folder with `data/`, draw different shots with `video --from --to` on each machine and join them at home. Four browser pages at once on one T4 hung; two are safe. Check the number of the pictures and look at them after the transport: we had a disk that returned wrong bytes without an error.
