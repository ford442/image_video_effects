# sonnet/batch-62 — coordinator review (2026-11-29)

Branch `sonnet/batch-62`, worktree `/root/iv-sonnet-batch-62`, from origin/main 2cc2164c. All ten were 2nd+ pass.
All renders and timings are SwiftShader. **No real-GPU visual QA.**

## Verdicts
Renders and sweep are the coordinator's, on the final files. meanL: t = 4, 384x224, defaults (history file: denoise, 256², frame 39).
Cost is new / HEAD on a quiet box (load ~2-6) with an identical-copy control (controls ~0.93-1.09).

| id | verdict | meanL HEAD → new | cost | formula rows |
|---|---|---|---|---|
| pixel-explode | pass | .396 → .379 | ~1.2× | domain-native |
| spatio-temporal-3d-conv | pass; **ACES regrades every image (requested)** | .295 → .414 | ~1.3× (cap) | §12.2A anti-halo + native |
| gen-sentient-holographic-neuro-lace-matrix | pass | .246 → .227 | ~1.1× | §12.2F Beer-Lambert + native |
| pixel-sort-glitch | pass | .431 → .433 | ~1.05× | §12.2B dropout bursts + native |
| gen-raptor-mini-flow | pass; loud default change (rescue) | .240 → .238 | ~1.0× | domain-native |
| fractal-image-surf | pass after coordinator trim | .584 → .593 | ~1.05× | §12.2F Cauchy + native |
| gen-acoustic-obsidian-resonator | pass | .343 → .365 | ~1.15-1.2× | §12.2F blackbody + native |
| hyb-chromatic-circuit | pass after review round | .513 → .504 | ~1.25-1.34× (cap) | domain-native |
| gen-neuro-kinetic-bloom | pass; loud alpha change (rescue) | .118 → .126 | ~1.1-1.25× | §12.2F inverse-square + native |
| gen-phyllotaxis-galaxy-spiral | pass | .036 → .041 | ~0.93× | §12.2E golden angle, §12.2F Airy |

No §12.2 row is on more than two files.

## Review round and trims
- hyb-chromatic-circuit: ground pour read as hex-shaped hatched blocks over the photo → now follows distance to the real traces,
  flat faint tint; black resistors read as dirt → tan capacitors with silver caps.
- fractal-image-surf (coordinator edit): lake ring light .16 → .10 (treble .14 → .09); the rings read as an overlay on a lake meant
  to stay calm.

## spatio-temporal-3d-conv: ACES
- Reverses the 2026-11-22 "no ACES, it would regrade every image" decision, at the user's request. `upgraded-rgba` restored.
- Shader output: white 1.0 → 0.80, mid 0.5 → 0.62, 0.05 → 0.044.
- From reading `src/renderer/ShaderTemplates.ts` (present blit applies pow 1/2.2) and `WebGPUMediaInput.ts` (no sRGB decode on
  upload), on screen that would be mid-grey ≈ .73 → .80 and white 1.00 → ≈ .91. **Not checked in the running app.** The same reading
  says every passthrough image shader is shown brighter than its source; that is engine behaviour, outside this batch.
- History taps are decoded with the exact inverse, so the curve is applied once: with new ideas and R2 off, output matches
  ACES(HEAD + R1) to ≤ 7.9e-5 (8 layers), ≤ 2.7e-5 (4), ≤ 1.8e-7 (1); static 200 frames ≤ 6.5e-4.
- The engine ring holds the FINAL frame. With a later slot in the chain it holds that slot's output, still decoded as ACES.

## Open calls for the user
1. 3D convolution: neither new idea shows in the default Denoise mode (only ACES and the latch rescue do); Denoise sliders have
   less reach than before.
2. Loud default changes from rescues: raptor (HEAD dissolved into noise; creatures now loop pounces from fixed cells), neuro bloom
   (alpha falls from .34-.48 to .10-.19; seen only when stacked), pixel sort (sharper: HEAD sampled texel corners).
3. Phyllotaxis held drag now moves the galaxy opposite the pointer on both axes (HEAD's direction turned with time).
4. Taste: pixel-explode embers are a new focal point; circuit pour touches ~43 % of pixels; lake rings are still the most visible
   fractal change; Cauchy spray is subtle at default framing; phyllotaxis halo / flash brightness.
5. Left unfixed: neuro bloom writes depth near = 1 (app is 0 = near) and ~30 % of its pixels are exhausted rays shaded as hits;
   obsidian boxes exceed the repetition cell (flat cut faces); pixel-sort Angular mode stays speckly.
6. Circuit and 3D convolution sit at the 1.3× cost cap; one circuit run read 1.34×.
7. **3D convolution is missing earlier work (pre-existing on main, not restored here).** `001c634d` (opus/batch-27, 2026-11-09)
   added grain-preserving NR, highlight persistence (long-exposure trails) and an arrival/departure colour split; bot commit
   `9b5cd56e` removed all three the same day, and sonnet/batch-52 built on the reverted file. Fork B did not know this: idea 6
   (light painting) overlaps highlight persistence. Restoring would need re-doing on top of the ACES decode path. Grain-preserving
   NR would show in the default Denoise mode (see item 1). None of the other nine files was touched by that commit.

## Gates (final tree)
- `npm run verify:shaders:fix`: 11/11 · `npm run verify:toolchain-foundation`: 13/13 · `npm run build`: ok
- On the committed tree: `npm run build` then `npm run verify:clean-tree` pass; wgsl precommit gate 10/10
- `npm run test:ci`: 233 files, 2125 passed, 1 skipped
- Extreme-input sweep (min/max sliders, held pointer, ripples, loud audio, t = 0 / 300; history ring at 8, 4 and 1 layers):
  56/56 runs, 0 NaN, 0 validation errors
- Saved `params` identical on all ten; every earlier `Ideas:` item still in its header.
- `upgrades:record --ids=…`: 10 recorded. Thumbnails are stale until refreshed on a GPU machine.
- `public/shader-search-index.json` and six shader lists regenerated for the description changes: commit them.

These notes are gitignored and were committed with `git add -f`.
