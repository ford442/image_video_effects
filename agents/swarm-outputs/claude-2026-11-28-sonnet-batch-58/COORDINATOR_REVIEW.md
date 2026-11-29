# sonnet/batch-58 — coordinator review (2026-11-28/29)

Branch `sonnet/batch-58`, worktree `/root/iv-sonnet-batch-58`, from origin/main 01729b40. All ten were 2nd+ pass.
All renders and timings are SwiftShader. **No real-GPU visual QA.**

## Verdicts (renders HEAD vs new, two times; timing HEAD / HEAD-copy / new, min · p25 · paired-median)

| id | verdict | meanL HEAD → new (t=4) | cost vs HEAD |
|---|---|---|---|
| gen-crystalline-nebula-weaver-forge | pass | .169 → .189 | ~0.95× |
| parallax_depth_layers | pass after review round | .331 → .368 | 1.01 · 1.05 · 1.03 |
| gen-biomechanical-neural-mycelium | pass, **at the cost cap** | .152 → .156 | ~1.3× (1.22–1.36 over 5 runs) |
| neural-raymarcher-gabor | pass after review round (ideas now subtle) | .317 → .321 | ~1.0–1.1× |
| soft-vignette-bloom | pass after review round | .134 → .143 | 1.17 · 1.27 · 1.18 |
| vhs-chroma-bleed | pass (loud default change, rescue) | .373 → .370 | ~1.0–1.15× |
| gen-astral-plasma-accretion-forge | pass after cost trim | .036 → .042 | 1.17 · 1.19 · 1.18 |
| gen-neon-lotus | pass | .080 → .075 | 1.26 · 1.25 · 1.18 |
| gen-chromodynamic-glass-labyrinth | pass after cost/brightness trim | .251 → .281 | 1.18 · 1.24 · 1.18 |
| supernova-core | pass (loud default change, rescue) | .078 → .154 | ~1.05–1.08× |

## Review round (what was sent back)
- soft-vignette-bloom: highlight-priority vignette showed bright text/squares as hard cut-outs in the black border → capped soft ember.
- neural-raymarcher-gabor: contour spikes read as white zigzag scribbles → short tinted dashes, dominant orientation only.
- gen-biomechanical-neural-mycelium: near growth tips clipped to cream blobs → saturating amber blend, smaller near the lens.
- Cost: labyrinth (~1.45×), accretion forge (~1.46×), parallax (~1.2–1.5×) trimmed; forge output bit-identical after its trim.
- Mycelium without the tip halo was timed: no measurable saving, so the halo stays.

## Open calls for the user
1. Default looks change loudly from rescues on vhs (row jitter was ±10% of frame height), accretion forge (camera never
   aimed at the hole) and supernova (spring state zeroed, seam, mirrored pointer, dead ray audio, runaway blast radius).
2. Rescues also change: labyrinth held-pointer picture (rays stopped inside glass), lotus petal outlines, vignette at
   Strength < 0.5, parallax silhouettes, mycelium pointer position.
3. Mycelium sits at the 1.3× cap; broken thin strands and a few unshaded exhausted rays remain (HEAD behaviour).
4. Gabor additions move only ~4% of pixels after toning down. Raise gain if too quiet.
5. Parallax mist is the main default change (`paneA` factor); supernova filament shell is strong and reads pastel
   (HEAD applies gamma after ACES).
6. Lotus flower is small against the pad (HEAD sizing). VHS "Jitter Amount" still only sets drift/roll speed.
7. Vignette haze is strongest on near pixels under the app's depth (0 = near). `neural-raymarcher-gabor` never writes A
   (HEAD behaviour).

## Gates (final tree)
- `npm run verify:shaders:fix`: 11/11 · `npm run verify:toolchain-foundation`: 13/13 · `npm run build`: ok
- `npm run test:ci`: 2044 passed, 1 skipped, 1 failed — `RendererManager` "second loss right after a recovery";
  56/56 when the file runs alone; batch touches nothing under `src/`.
- Extreme-input sweep (min/max sliders, held pointer, ripples, loud audio, t=0 / t=300): 0 NaN, 0 validation errors.
- Saved `params` identical on all ten. JSON: descriptions; `mouse-driven` added to supernova-core; `x-meta.upgrade.params`
  added to soft-vignette-bloom.
- `upgrades:record --ids=…`: 10 recorded. Thumbnails are stale until refreshed on a GPU machine.
- Before pushing: `npm run build && npm run verify:clean-tree` on the committed tree (search index must be committed).
