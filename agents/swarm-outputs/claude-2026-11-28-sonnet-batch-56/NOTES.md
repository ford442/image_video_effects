# sonnet/batch-56 — implementation notes

Single agent. Base origin/main 8fdfebb5. Cards: BRIEFS.md (with a "build differs" section).
All pictures and timings are SwiftShader compute; no real-GPU visual QA was done.

## What changed per shader

| id | new ideas | rescue / floor work | mean luma HEAD → new | A packing |
|---|---|---|---|---|
| gen-kryonic-quantum-aether-fractal-core | refreeze lag; six-fold hoar frost | 4 named params | .648 → .648 | a = thaw |
| gen-magmatic-cyber-hex-lattice | wall heat memory; blister bubbles | uv flip, floored hex repeat, upright prisms, fold, pointer ray-cast, fog; 4th slider | .082 → .226 | a = wall heat |
| distortion_gravitational_lens | horizon shadow + photon ring; Shapiro delay | aspect-correct lens plane; ACES | .222 → .238 | display RGBA |
| gen-abyssal-leviathan-iridescence | photophore wake; growth circuli | uv flip, floored hex repeat, pointer ray-cast; ACES, semantic alpha, A write | .269 → .279 | a = wake; texel (0,0).a clock |
| gen-supernova-remnant | pulsar beams; recombination afterglow | vignette clamp; 4 named params | .081 → .153 | display RGBA |
| synthwave-grid-warp | gravity dent; elastic wake; click rings | first pointer code; alpha clamped to 1 | .213 → .213 | a = dent × 0.96 |
| gen-silica-tsunami | foam wake; crest cleavage | dead extraBuffer spring removed; 4 named params | .526 → .528 | a = foam; texel (0,0).a clock |
| neon-edges | cooling afterglow; electrode junctions | multi-scale sums normalised; named ACES | .885 → .746 | a = tube heat |
| gen-symbiotic-chrono-mycelium-engine | spore drift; colonising net | 4 named params | .096 → .101 | a = spore |
| alucinate | reaction-front light; dilation hue | fitted ACES (exposure 1.15, contrast 1.55) | .528 → .551 | (a, b, grad, front) |

Luma: 384×224, 90 frames, default sliders, centred idle pointer.

## Checks

- wgsl_precommit_gate 10/10; naga-wasm catalog 0 new failures; verify:shaders all 11 gates.
- audit:dead-sliders on the ten ids: 0 new. audit:extrabuffer: pass.
- verify:toolchain-foundation 13/13; npm run build ok.
- test:ci on base 8fdfebb5: 1 failure, physicsLabSet2.test.ts vs physarum-agents-step.wgsl
  (neither touched here). After merging origin/main (through 92fdcdf4, PR #1741), which updates that test:
  2045 pass, 1 skipped, 0 fail; verify:shaders 11/11, build ok, toolchain-foundation 13/13.
  Renders and timings were not repeated; main changed none of the ten shaders.
- Slider min/max renders: no NaN, no validation errors.
- Each new idea was switched off and the picture diffed; every one changes pixels. Small ones:
  lens photon ring (0.6 % of pixels), neon electrodes (about 1 %), neon cooling on a still photo
  (3.6 %; 26 % on moving input), mycelium spores and net (about 2 %), silica cleavage (3–7 %).

## Timing vs HEAD (256², interleaved A/B, shared 8-core box, noisy)

kryonic 1.0, lens 1.05, abyssal 1.0, supernova 1.0, neon 1.05, mycelium ≤1.0, alucinate 1.1,
silica 1.1–1.4, magmatic 1.3 (HEAD baseline was the broken near-black march),
synthwave 1.3–1.6 (≈4 → 6 ms; five texture taps on floor pixels went to three, still the highest).
