# NOTES — 2026-12-25 re-upgrade batch 2

Render proof: SwiftShader, a scratch harness on the app's bind group layout with 16:9 targets, audio /
pointer keyframes and clicks at fixed start times. HEAD and edit rendered with the same inputs and
compared as raw float32.

No param was appended: `zoom_params` is one vec4 and all four slots are in use in every file. Each
idea is driven by an input that is zero in the default frame.

| File | Default frame vs HEAD | frameMs HEAD → edit, idle (256x144, mean of 3) |
|---|---|---|
| north-star-astrolabe | byte-identical (T0 0, 600; FP16 A with sliders at 1) | 42 → 48 |
| icicle-organ-chimes | byte-identical (same) | 40 → 60 |
| peppermint-glass-ribbon | byte-identical (same) | 48 → 70 |
| sleigh-bell-resonance | byte-identical (same) | 27 → 35 |

frameMs is a CPU renderer with a spread of about 20 %. The cost is idle branches; a GPU should skip
them, but that was not measured.

All inputs at once (audio 1.8 on all bands with a dip, two clicks, a held drag; T0 0 with sliders 0,
T0 600 with sliders 1; A / C as rgba32float and rgba16float): no non-finite pixels or state. After
the input stops, every added state value returns to exactly 0 on both formats (peppermint sugar is
the slowest).

No §12.2 formula is claimed; the ideas come from the subjects.

## gen-north-star-astrolabe
- Kept verbatim: plate, rete, rings, engraving, shaft march, beam, flare arcs, alignment, state.
- Ideas in the diff:
  1. Sapphire bearings — `// ── Idea 1` block (`hingeA`, `seatA`, `gem`, `bright`).
  2. Solstice stardust — `// ── Idea 2` block, `nsDust`, A.b.
  3. Gimbal parallax glint — `// ── Idea 3` block (`hv`, `tn`, `ray`).
  4. Degree-tick harmonics — `// ── Idea 4` in `nsShadeRing`, `nsHarmonics`, row-0 texel (4).
- Changed from the card: the click flash does not light the bearings. It fires when the rings are
  in one plane, and then they have no crossing line to seat a bearing on.

## gen-icicle-organ-chimes
- Kept verbatim: facade, FFT mapping, energy / sway / strike state, spectrum, pane solver, sparks.
- Ideas in the diff:
  1. Sympathetic overtones — `// ── Ideas 1 and 2` state block (`over`, `come`), `partial` / `node`
     in the ice, `hum` on the wind-chest.
  2. Melt-drops — `icFall`, `// ── Idea 2: the melt-drop` (`inner`, `arcs`).
  3. Bow drag — `// ── Idea 3: the bow` (`charge`, `grip`), `slip` / `sheen` in the ice.
  4. Rose window — `// ── Idea 4` loop (`bars`, `glass`), `lead` feeds the laid frost.
- Ideas 1 and 2 answer any strike, so they also show on a hover pluck, as HEAD's pluck does.

## gen-peppermint-glass-ribbon
- Kept verbatim: warp, centre lines, twist, slab march, cane colours, studio, coat, pull, pulse, halo.
- Ideas in the diff:
  1. Seeds — `pmSeeds`, `seedHot`.
  2. Sugar on the bends — `// Idea 2` block (`bend`, `lay`, `facet`), texel (5).w.
  3. Molten stretch — `pmSoft`, `pmUnpull`, the `pmMolten` branches, `ember`, texels (5) and (6).
  4. Stripe sparkle — `pmStripe` (split out of `pmCane`, same expression), `// Idea 4` block.

## gen-sleigh-bell-resonance
- Kept verbatim: pendulums, strikes, wave solver, caustics, brass, slots, hoarfrost, bursts, strap.
- Ideas in the diff:
  1. Breath vapour — `// ── Idea 1` block (`flow`, `breath`, `slots`), `sbVapour`, A.a.
  2. Pea flash — texel (10).y, `peaFlash` star in the bell loop, `ball` / `throwIt` in the slot.
  3. Chime sweep — texel (11), the gust strike in the bell state, `comb` / `streak`.
  4. Harmonic chorus — the `e` echo loop in the click state, the strings between bells.
- Pre-existing, left alone: holding the pointer still for over a second leaves a faint grid in the
  caustics at that spot. HEAD shows the same grid with the same input.

## Not done
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: deferred since #1933; marked stale by `upgrades:record`.

## Pointer orientation probe
astrolabe and sleigh bells: pointer and ripple correct. peppermint: pointer correct, ripple no local
response (HEAD's pulse runs along the ribbons). icicles: inconclusive (the whole organ reacts); there
the bow line and the rose window were checked against the pointer and click position in the renders.

## Gates
naga-wasm 4/4, `npm run verify:shaders` 11/11, dead sliders 0, extraBuffer pass (no writes), Vitest
248 files / 2368 tests, `npm run build`. Generated and report files restored.
