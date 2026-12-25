# NOTES — 2026-12-25 re-upgrade batch

Render proof: SwiftShader, a scratch harness on the app's bind group layout that adds 16:9 targets,
audio / pointer keyframes and clicks at fixed start times. JSON default params, T0 = 0 and 600.
HEAD and edit were rendered with the same inputs and compared as raw float32.

No param was appended: `zoom_params` is one vec4 and all four slots are in use in every file. Each
idea is driven by an input that is zero in the default frame.

| File | Default frame vs HEAD | Hover off centre vs HEAD | frameMs HEAD → edit, idle (256x144) |
|---|---|---|---|
| melting-tallow-candle-wax | byte-identical (T0 0, 600) | 1.6 % of pixels, spill side (rescue) | 7.0 → 11.6 |
| frost-pinecone-bloom | byte-identical (T0 0, 600) | byte-identical | 6.0 → 9.7 |
| aurora-snowdrift-lanterns | byte-identical (T0 0, 600) | byte-identical | 29 → 32 |
| glass-origami-flock | byte-identical (T0 0, 600) | max difference 2.2e-8 | 109 → 148 |

frameMs is a CPU renderer, 3 to 4 runs, spread up to 25 %. In the candle the cost was measured
block by block: it adds up over idle branches that are never entered (0.2 to 1.7 ms each), so no
single idea is responsible. On a GPU those branches should be skipped; that was not measured. Two
duplicated evaluations were folded into one (candle tears, lantern washi).

All inputs at once (audio 1.8 on all bands, two clicks, a held drag; T0 0 and 600; A / B / C as
rgba32float and rgba16float; sliders all 0 and all 1): no non-finite pixels or state in any file.
After the input stops, every added state value returns to exactly 0 on both formats.

No §12.2 formula is claimed; the ideas come from the subjects.

## gen-melting-tallow-candle-wax
- Kept verbatim: solver and rates, flutes, SSS, drip glow, flame shape, halo, wisp, bokeh, surge.
- Ideas in the diff:
  1. Pool meniscus — `// ── Idea 1` block (`level`, `pinned`, `surf`, `line`), `fill`, `waxRim`.
  2. Curling wick and ember — `// ── Idea 2` block (`a0..a2`, `cord`, `live`), `curl`, `ember`.
  3. Soot puffs and shimmer — `// ── Idea 3` block (`soot`, `beat`, `shimmer`), `waxSoot`.
  4. Draught lean and wax tear — `waxBow`, `bow`, the sheared read-back; `waxTear`, `tearHeat`, `bead`.
- Rescue 1: the breeze spilled wax upwind. Share of liquid and frozen wax on the downwind side
  after 6 s held, four start times: pointer left 13 % → 59 %, pointer right 24 % → 83 %. The
  spill spot is noise, so single windows vary. Visible on hover too.
- Rescue 2: the breeze's side was `sign(x)`; it is a ramp 0.08 wide, so the flame no longer jumps
  when the pointer crosses the wick.

## gen-frost-pinecone-bloom
- Kept verbatim: lattice, `pineScale`, bloom wave, all state rates, cedar, sheen, sparkle, halo,
  crystallization wave.
- Ideas in the diff:
  1. Resin beads — `swell` in the thaw block, `// ── Idea 1: the resin beads` (`gather`, `beadGlint`).
  2. Refreeze front — `// ── Idea 2` (`openShare`, `pace`, `closing`), `front`, `combs`.
  3. 22 degree halo — `// ── Idea 3` (`ring`, `haloTint`, `spike`, `stray`).
  4. Spiral frost-snap — `// ── Idea 4` loop, `pineSnapDelay`, `snapFlash`.
- The thaw only opens on a hold. Hover melts and regrows exactly as HEAD.
- While a thaw is open, frost regrowth inside it is slowed to 4 % until the front arrives.

## gen-aurora-snowdrift-lanterns
- Kept verbatim: curtains, crests, lantern bodies, bobbing, subsurface, bokeh, hero spring, ember.
- Ideas in the diff:
  1. Aurora skylight — `// ── Idea 1` in the snow shading (`windward`, `mirrored`, `cool`).
  2. Washi fibres and flame — `snowWashi`, `// ── Idea 2` block, `paper`, `paperLag`.
  3. Lantern wake — `// ── Idea 3` (`air`, `shed`, `spin`, `brush`), the motes' `air.xy` offset, `glitter`.
  4. Wish-lantern burst — `snowWish`, `// ── Idea 4` loop.
- `A` stored a display colour that nothing read. It now holds the wake; the hero texel is unchanged.
- Skylight and washi amounts ease after the audio (state texel (1,0)), so lanterns do not flicker
  with raw treble.

## gen-glass-origami-flock
- Kept verbatim: folds, film, curl flow, beat, glints, wakes, hover pull, scatter.
- Ideas in the diff:
  1. Crease caustics — `flockCaustic`, `// ── Idea 1` block (`slide`, `flare`).
  2. Wingtip spectra — `flockSpectrum`, `// ── Idea 2` block, `peak`; the fan also feeds the wake.
  3. Thermal — `// ── Idea 3` block (`soar`, `pull`), `flockThermal`.
  4. Roll wave — `// ── Idea 4` loop (`roll`, `rolling`).
- Changed for held input only: HEAD's hold keeps the flock blown open; it still opens it, and
  after about a second the open flock wheels round the pointer at that distance.
- The cull circle grows only while a peak is on, so the fans are not clipped.

## Pointer orientation probe
pinecone and lanterns: pointer and ripple correct. candle: no local response (the whole flame and
pillar react). flock: no local response / inconclusive (scatter pushes the change away). For those
two, placement was checked in the renders.

## Gates
naga 4/4, `npm run verify:shaders:fix` 11/11, dead sliders 0, extraBuffer pass (no writes),
Vitest 248 files / 2368 tests, `npm run build`. Generated and report files restored.

## Not done
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: marked stale by `upgrades:record`, refreshed on a GPU machine.
- `upgrades:record` was run with `--ids`: without it the tool also logs every other shader whose
  hash has drifted since its last entry, under this batch's note.
