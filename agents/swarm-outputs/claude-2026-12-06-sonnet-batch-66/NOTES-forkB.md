# NOTES — fork B (ascii-decode, quantized-ripples)

Cards and interrogation: `BRIEFS-forkB.md` (written before the WGSL). Harness: `agents/mr_wide.mjs`, `SRC=img SCENE=public/fixtures/thumbnail-scene.png`,
384x224, JSON default params unless stated. "moved" = % of pixels whose max channel differs by > 4/255 (left panel). Scratch: `<S>/b/`.
Edited files: `public/shaders/ascii-decode.wgsl`, `public/shaders/quantized-ripples.wgsl`, and the `description` string of
`shader_definitions/interactive-mouse/{ascii-decode,quantized-ripples}.json` (params untouched). Nothing else.

## ascii-decode

KEPT VERBATIM: 5..35 px grid, the seven glyph shapes of `character()`, `i32(lum*6.99)` ramp, Decode Radius / Matrix Speed / Effect
Strength roles, `colHash > 0.9` rain columns, the falling head (`headRow`, `rowDist`, `head`, glyph shift, whitish head ink), cell gutter,
decode rim, C "matrix green", alpha, saved params, A = ACES display RGBA (C holds a little matrix green).

IDEAS (pointable in the diff as `// ── Idea 4` / `// ── Idea 5`):
- Idea 4 stream tail: `behind` / `tailLen` / `tail`, stepped 2.5 Hz glyph re-roll in tail cells, `inkLum = max(lum, 0.8*tail, ...)`.
  Native: Matrix streams. No §12.2 claim. Outside a stream `tail = 0` and the pixel is HEAD's.
- Idea 5 decode scramble halo: `cellDist` at the cell centre (`sampleUV`), `scrambleP` 0.6 falling to 0 over 0.18 beyond Decode Radius,
  per-cell order/phase from one `pcg3d`, stepped 4 Hz glyph flips, pale-green ink. Native: decode. (§12.9 H glyph-coverage-ramp
  considered and rejected: it re-chooses every glyph.) pcg3d / u32ToUnit / hashCell31 are copied verbatim from `_std/_std_hash.wgsl`.

RESCUES: R1 head over a highlight: HEAD `(charIdx + 1) % 7` turns block (6) into empty (0). Proof: flat 0.92 source, HEAD shows black holes
  in the rain column's head cells (`<S>/b/adflat_view.png`, left), NEW keeps the block with the pale head tint; 0.29 % of pixels differ from
  a head-wrap probe on that source, 0.00 % on the thumbnail scene (no head crosses a > 0.858 cell there). Fix `min(charIdx + 1, 6)`.

NOT RESCUED (proved, left alone):
- `time = config.x * (1 + speed*5)`: Matrix Speed multiplies absolute time. 0.50 -> 0.53 at uptime 600 s moves 0.88 % of pixels, 0.41 % at
  t = 1 s. Only the ~10 % rain columns jump; slider is the documented speed role; no stateless fix exists. (A sweep at t = 4.0 reads 0.00 %: not
  dead, `4*5*0.15` is an integer, the heads alias. At t = 3.3 HEAD moves 0.81 %, NEW 1.63 %.)
- Texel corners (`uv = gid / res`): tried `+ 0.5`; it alone moved ~4.5 % of pixels (glyph-edge rasterisation: tiny dots go from plus-shaped
  to 3x3 squares at cells <= 14 px) for no visible gain, because every cell position derives from the continuous uv. Reverted to keep the
  default picture.
- C "matrix green" does not compound: 40 vs 400 frames at the same t differ 0.11 % (mean 0.03/255). It is also almost invisible (it only
  brightens pixels already lit), which is why the tail is analytic.
- `character()` comment says 5 is a "box outline": 5 and 6 are both solid squares (half-size 0.35 vs 0.4), so the ramp has six distinct
  shapes. Left (shapes must stay). Idea 4 draws glyph 5 as one of its five stream glyphs, so it can be a block.

NUMBERS (HEAD -> NEW): default t=4, 40 frames: 2.37 % of pixels differ, meanL 0.074 -> 0.080. t=600: 1.83 %, meanL 0.074 -> 0.078. NaN 0.
  Idea 4 disabled moves 0.4-0.65 % (t = 1.7 / 4 / 5.3 / 8.9), idea 5 disabled moves 1.0-1.9 % (mouse placement dependent); glyph ink is
  sparse so % pixels understates what reads. Frame to frame (16 ms): 0.50 % (HEAD 0.27 %); 0.25 s apart: 2.24 %. No full-frame luma swing.
  Sliders (0 -> 1, NEW / HEAD): Grid 21 % / 16 %, Radius 58 % / 58 %, Speed (t=3.3) 1.6 % / 0.8 %, Effect Strength 94 % / 94 %. No dead slider.
  frameMs 48 (HEAD ~37-56 at that load). Interleaved A/B (shared, noisy box; HEAD-copy control swings +-15 %): min ratio 1.10, 1.14;
  paired medians 1.1-1.4. The hashes only run in tail cells and the scramble band (first version hashed every pixel and read 1.2-1.9x).
GATES: precommit 1/1, naga-wasm 1/1, dead sliders 0 new, extraBuffer 0 violations (no extraBuffer use).

## quantized-ripples ("Haptic Ripple Field")

KEPT VERBATIM: the four param roles and mappings, the 50-ripple loop with the age <= 3.5 gate, pressure from the previous click, decayProfile,
envelope, deep-water dispersion octave (phase2 / wave2 0.42), crest posterization, held-pointer fallback, touchTexture, alpha, A raw
(effectStrength, shimmer, roughness, alpha) with C unread, ACES on writeTexture only, saved params.

IDEAS:
- Idea 3 cel-lit crest bands: slope of the smooth ring sum (`kPhase`, `kPhase2`, nominal wavenumber, no grain) accumulated in the loop and the
  fallback branch, lit from the upper left, `cel = floor(lit*2 + 0.5)/2` (five bands), gain 0.17 plus a 0.04 lift on lit bands, weighted by
  `shadeW = clamp(energy*1.6, 0, 1)` so a settled surface is the plain photo. Native: the surface the effect models; no §12.2 claim.
- Idea 4 touch dimple: Gaussian (sigma = 1.4 / stiffness) at each click with the ring's own `decay * pressure`; kept OFF `interference`
  (a first attempt through `interference` amplified HEAD's grainy level count into confetti speckle, caught in the render) and applied as a flat
  three-level, x0.85 patch (`pitW`), its gradient entering the slope so its rim is cel-lit. Held pointer: dimple only while pressed.

RESCUES (all proved on HEAD, see BRIEFS):
- R1 strobe: `age` inside the hash floor re-rolled the per-pixel grain every frame. HEAD frames 16 ms apart (clicks at age 0.3 / 0.7 s,
  defaults): 26.8 % of pixels change; with `age` removed from the hash 3.45 %; with no grain 3.16 %. (Touch Texture 0: 25.4 %; 1: 27.3 %.)
- R2 Touch Texture 0 still jittered the ring frequency (`mix(0.8, 1.65, noise)` ignored `roughness`): jitter weight `clamp(roughness*2.5,0,1)`,
  so the default 0.4 keeps HEAD's full jitter and the slider's low end is now clean rings. Roughness 0, 16 ms apart, fresh clicks: HEAD 44.8 %
  of pixels change, NEW 11.4 % (that is the legitimate band motion).
- R3 texel centres (`+ 0.5`); the grain grid is random so this is invisible.

DEFAULT PICTURE CHANGES, LOUDLY (clicks at age 0.15 / 0.45 s, t = 3.0, defaults): NEW vs HEAD 64.8 % of pixels (27 % of that is just the frozen
  grain being a different realisation; the rest is the cel bands and dimples), meanL 0.397 -> 0.396. With no ripples and the pointer held: 35.6 %
  (21.7 % button up). Rings now read as rings on a flat grey source (`<S>/b/qr_flat.png`); HEAD shows only static speckle there. Grain at the
  default Touch Texture is still there (static now): it is the slider's designed look.
  Idea 3 disabled moves 21.6 % at age 0.15 / 0.45 s and 1.1 % at 0.5 / 0.9 s; idea 4 disabled moves 1.3 % and 0.7 %. The effect is short lived at
  the default damping (envelope e-folds in ~0.5 s) exactly as in HEAD, so the ideas are visible for about the first second after a tap.
  T0 = 600 s: identical to t = 3 (no time drift). NaN 0. Sliders 0 -> 1 with fresh clicks (NEW / HEAD): Stiffness 81 % / 74 %, Damping 84 % / 71 %,
  Touch Texture 49 % / 50 %, Decay Mode 15 % / 13 %. No dead slider.
  frameMs ~230-330 with clicks on the loaded box (HEAD in the same range). Interleaved A/B with two clicks, HEAD-copy control: min ratios 1.11,
  1.04, 1.00; p25 1.23, 1.10, 1.08; paired medians 1.10, 1.19, 1.07.
GATES: precommit 1/1, naga-wasm 1/1, dead sliders 0 new, extraBuffer 0 violations (no extraBuffer use).

## Open calls for the coordinator / user
1. quantized-ripples default picture after a tap is much busier than HEAD (cel bands + dimple); gain is `cel * 0.17` and `pitW` 0.9. Easy to halve.
2. The header's "octave travels at 1/sqrt(2) the phase speed" does not match `phase2` (omega/sqrt(2) with wavenumber 2k gives 0.354 c; deep water
   would be omega*sqrt(2) for 0.707 c). Left as a KEEP VERBATIM; qualitatively dispersive either way.
3. After the first click the held-pointer fallback of quantized-ripples never returns (config.y does not fall back to 0): HEAD design, not changed.
4. Timing was taken on a shared box; re-time both on a quiet one (ascii-decode is the file with the larger ratio, but it is a ~30 ms shader).
