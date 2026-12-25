# NOTES — 2026-12-25 re-upgrade batch 3

Render proof: SwiftShader, a scratch harness on the app's bind group layout with 16:9 targets,
audio / pointer keyframes and clicks at fixed start times. HEAD and edit rendered with the same
inputs and compared as raw float32.

No param was appended: `zoom_params` is one vec4 and all four slots are in use in every file. Each
idea is driven by an input that is zero in the default frame.

| File | Default frame vs HEAD | frameMs HEAD -> edit, idle (160x90) |
|---|---|---|
| frost-etched-windowpane | byte-identical | 22 -> 29 |
| mulled-spice-amber-swirl | byte-identical | 27 -> 34 |
| stained-glass-winter-rose | byte-identical | 56 -> 75 |
| sugarplum-prism-carousel | byte-identical | 59 -> 68 |

Byte-identical at T0 0 and 600, with all sliders at 0 and at 1, and with rgba16float A / C (sliders
at 1). The windowpane was also checked with a picture bound. frameMs is a CPU renderer; the cost is
idle branches, not measured on a GPU.

All inputs at once (audio 1.8 on all bands with a dip, two clicks, a held drag; T0 0 with sliders 0,
T0 600 with sliders 1; rgba32float and rgba16float): no non-finite pixels or state. After the input
stops, every added state value returns to exactly 0 on both formats.

No §12.2 formula is claimed; the ideas come from the subjects.

## gen-frost-etched-windowpane
- Kept verbatim: growth front, melt, beads, ferns, refraction, village / picture modes, candles, glints.
- Ideas in the diff:
  1. Crazing — `fwCraze`, `fwKink`, `// Idea 1` block.
  2. Breath fog — texel (3), `mist`, `fwCorona`, `// Idea 2` blocks.
  3. Crystal colours — `// Idea 3` block (`late`, `grain`, `fringe`).
  4. Struck leads — texel (4), `// Idea 4` blocks (`tap`, `tapAt`, `line`).

## gen-mulled-spice-amber-swirl
- Kept verbatim: solver and its forces, spice, silk, bodies, oil film, glitter, steam, click pinch.
- Ideas in the diff:
  1. Simmer — `msSimmer`.
  2. Whirl well — texel (16), `dip`, `wellN`, the `foam` block. Surface only; the flow is HEAD's.
  3. Flambe — `// Idea 3` loop (`front`, `patches`, `tip`).
  4. Zest pearls — `// Idea 4` loop.
- Pre-existing, left alone: with strong bass the wine shows faint square, axis-aligned creases.
  HEAD shows them with the same input.

## gen-stained-glass-winter-rose
- Kept verbatim: window, landing, web, march, stone, moon swing, chime, motes. No new state.
- Ideas in the diff:
  1. Snow shadows and 3. Peal of lancets — `wrOutside`, called by `wrThrough` and the wall glass,
     so the glass, the shafts and the pool agree.
  2. Bevel spectra — `wrBevels`, on the floor and the columns.
  4. Incense bank — `bank` in the march, and the `veil` layer over the flags.

## gen-sugarplum-prism-carousel
- Kept verbatim: ride, gem tracing, canopy, room, dust, spin and tilt, click ring and shards, halo.
- Ideas in the diff:
  1. Plum caustics — `scCaustic`.
  2. Spun sugar — texel (3), `scFloss`.
  3. Finial beacon — `beacon` loop.
  4. Climbing light — `scClimb`.

## Not done
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: marked stale by `upgrades:record`.

## Pointer orientation probe
windowpane and mulled spice: pointer and ripple correct. carousel: ripple correct (weak), pointer no
local response (it steers the ride). winter rose: inconclusive (the whole picture reacts); it uses
the same helpers, and all pointer and click code there is HEAD's.

## Gates
naga-wasm 4/4, `npm run verify:shaders` 11/11, dead sliders 0, extraBuffer pass (no writes), Vitest
248 files / 2368 tests, `npm run build`. Generated and report files restored.
