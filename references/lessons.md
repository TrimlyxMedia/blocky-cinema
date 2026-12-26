# Mistakes of our film, and what helped

| What we saw | Cause | What helped |
|---|---|---|
| The browser needed more than 95 seconds for the shader, or gave up | one large program | four small ones; 13 seconds the first time, then from the cache |
| Black squares that grow | one invalid number (NaN) spread through the denoiser | the shader replaces invalid values before the denoiser reads them |
| "Device hung" at full size | one step on the graphics card took too long | strips of 320 lines, same pixels, a little more time |
| Fast arms are seen four times | only 4 moments per frame | 8 moments when something moves more than about 33 pixels per frame at full width: `export const sub = 8` |
| Patches of stripes that flicker at waist and shoulders | two surfaces at the same place | the hidden one 4 to 6 percent smaller in width and depth |
| A still person looks like a frozen film | held pose, no camera movement | `alive()`, a slow push |
| Hands stood beside the thing or inside it | posed by eye | `reach`, `touch` and `hold` solve it from the size of the thing |
| Dark rooms on the phone | only the ceiling lamp | window light, weak light from the whole ceiling |
| Grey plate in a brass pot | hidden lamp mirrored in the metal | `hide: 2` or `noglare` |
| Comb of rings under falling drops | drops that bend the light, 4 moments | thin drops without `w` |
| Everything looked fine small, wrong large | seams, noise and fingers disappear at a quarter of the size | one full still for every view before the long render |
| Peaks above 0 dB although the mix was clean | AAC encoder | `-aac_tns 0`, measure the finished file |
| Lost pictures | a failing external disk, no error message | a second copy of finished work, compare the checksum |
| Days of repairs nobody saw | no end defined | repair what is visible at normal speed on a phone, list the rest, ask |

## Checklist before the long render
- [ ] Every shot has one full-size still that you have opened.
- [ ] The story is clear in the contact sheet without sound.
- [ ] Feet on the ground, hands on the thing, nothing goes through anything.
- [ ] The face is readable in every shot in which somebody feels something.
- [ ] No colour covers the whole picture; something cool stands against something warm.
- [ ] Same clothes, same things in the hands, same time of day from shot to shot.
- [ ] Nothing is copied: own characters, own story, own names; no brands on signs or clothes.
