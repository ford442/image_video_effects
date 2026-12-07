# NOTES — fork C (sonnet/batch-68): impasto-swirl, chroma-threads-gabor

Gates (both files, final state): `wgsl_precommit_gate.py` 2/2 pass (naga OK, bindgroup compatible, 0 pasted headers, 0 extraBuffer violations),
`verify-naga-wasm.mjs` 2/2 valid, `audit:extrabuffer` PASS, `audit:dead-sliders` 0 new, both JSON files parse with `params` and `x-meta`
byte-equal to HEAD (only `description` and `features` changed: `audio-reactive` added). Neither file touches extraBuffer. NaN 0 in every render.
The gate commands rewrote `reports/wgsl_precommit_report.json` (and the two audit reports): churn, left for the coordinator to restore.
Harness: `scripts/shader-minirender.mjs` semantics via a private copy (`/dev/shm/r68/forkC/mrC.mjs`) that adds a looping multi-point pointer path,
frame snapshots and an audio duty cycle (the repo script only interpolates between the first two path points). 256 px (impasto, held pointer
looping through four waypoints, 300-frame loop), 512 px 1 frame (chroma, pointer (0.5, 0.6)), `SRC=img` (smooth blobs) and `SRC=tex` (gratings,
steps, speckle, the one that shows detail). Real-GPU QA: external, not done.

## impasto-swirl  (Upgraded 2026-10-27, 2026-12-06, 2026-12-07)

KEPT VERBATIM: brush mask and the four slider roles, the `rotUV` swirl and its `smudge*2` gain, first-frame init, dry reversion and thickness
relaxation to 0.7, lip bead, knife ridge, cast shadow, linen weave, Kubelka-Munk smudge mix, thickness grade, paint alpha, specular, depth relief,
ACES on the display write only, texel-centre uv, aspect-corrected swirl, every batch-66 repair.
A PACKING: unchanged. A.rgb = linear paint colour ungraded, A.a = thickness. The new stored-state terms only scale (<= 1) how much of HEAD's mix /
deposit lands or cap the deposit (never remove paint); the craquelure and the glint are display only, after `paintStored`.

Ideas (where to find them: `// ── Idea 7` comment after `brushMask`, the lip-bead line, `// ── Idea 8` before the stores):
 7. Dry-brush tooth catch (domain-native, no §12 row). An unloaded knife catches only on the thread tops of the weave: stir (`sw`), deposit and the
    rim bead are scaled by `catchP`, and paint builds only as high as the tooth allows (`tooCap`, valleys stop at 0.55, a cap on the deposit only).
    The Canvas Texture slider is the tooth depth (`skipAmt = clamp(paintLoad*3, 0, 1)`; slider 0 is exactly HEAD); a bass hit presses the paint
    into the valleys. Visible as canvas grain along the stroke wake and rim.
 8. Craquelure in thick paint (Voronoi F2 - F1, §12.9G row, used by almost no file). Hairline fissures in paint above stored thickness ~0.82,
    never under the live knife, strength 0.45, fading as the film relaxes. The cell search is skipped where the amount is under 0.01.
Audio (plasma): bass = knife pressure (brush radius x(1+0.3 bass), deposit x(1+0.6 bass), presses paint into the weave); mid = hand speed (swirl
gain x(1+0.5 mid)); treble = wet glint (specular x(1+3 treble), gated to stored thickness > ~0.75). No time term, no state; silence = HEAD + ideas.

Numbers (256 px, tex source, defaults 0.5 / 0.8 / 0.1 / 0.2, 300 frames, held pointer loop; % of pixels with max-channel difference > .02 / > .05):
- NEW vs HEAD (audio silent): rgb 13.0 / 5.1, paint alpha > .05 on 9.9 %. Idea 7 toggled off (catch + cap): rgb 12.8 / 4.8, alpha 9.9 %. Idea 8
  toggled off: rgb 1.1 / 0.5. So idea 7 is nearly all of the change, and it covers about the stroke footprint (15.7 % of the frame).
- STABILITY (the lesson of batch-66; img source, 900-frame loop, meanL / stdL): HEAD .512/.176 @40, .509/.173 @300, .507/.172 @900;
  NEW .512/.176, .508/.173, .506/.172. Canvas Texture = 1.0: HEAD .512/.178, .509/.175, .507/.174; NEW .510/.180, .502/.177, .500/.175 (flat after 300).
  Mean paint alpha is about 1.4 points lower than HEAD (.569 -> .555 @300): the weave limits how thick the rim paint builds. No drift, no neon.
- Sliders min -> max (rgb > .02 / > .05): Brush Size 25.9 / 14.1; Smudge Strength 0.9 / 0.5 (HEAD 1.1 / 0.6: inherited, a stroke-footprint effect on a
  photo whose stirred colours differ little, max difference .57); Paint Dry Speed 16.3 / 8.3 (alpha 99.5 %); Canvas Texture 95.6 / 16.0 (alpha 17.9 %).
  (Sweeps were run before the last display-only change of idea 8; the sliders' reach is the same.)
- Audio, constant 0.8 per band, vs silence: bass 12.7 / 6.9 (a wider, heavier knife); mid 0.8 / 0.5 (same order as the Smudge slider itself);
  treble 14.0 / 9.2, 99 % of the moved pixels lie on the stroke (15.7 % of the frame), mean luma +0.065 on the stroke, +0.0001 off it; all three 23.4 / 14.6.
  The first treble version lifted the whole frame (meanL .490 -> .503): found, gated, fixed.
- Time: no time term (T0 irrelevant). Pointer (-1,-1): brush mask is 0 everywhere, no stroke, as HEAD.
- Cost (interleaved min per frame, 256 px, tex): rounds 1.18 / 1.21 / 1.35 / 2.6 (load spike) before the craquelure early-out, 1.15 / 1.22 / 0.66 / 0.77
  after; best frame 12.5 ms vs 11.2 ms = 1.12x. Machine load average was 25-48 the whole time.

Dropped / reworked on measurement (details in BRIEFS-forkC.md amendments): idea 7 as first carded (a gate on stir and deposit only) moved 0.01-0.14 %
of pixels, because the lip bead bypassed it and deposit saturates; idea 8's tie to Paint Dry Speed was wrong (a faster-drying film relaxes below the
thickness gate in ~20 frames, so the slider shortened the cracking: 0.3 % of pixels at the dry end) and was removed.

Open calls: (1) idea 7 reshapes the stroke at the default Canvas Texture 0.2 (12.8 % of the frame's pixels); if too much, lower the `3.0` in
`skipAmt` (slider 0 stays HEAD). (2) The mid band is nearly invisible on a photo (the stir is subtle by nature, like the Smudge slider).
(3) Craquelure reads as polygonal cell walls, not branching cracks; faint at 1x. (4) Real HEAD bugs: none found; HEAD is stable at 900 frames.

## chroma-threads-gabor  (Upgraded 2026-11-15, 2026-12-06, 2026-12-07)

KEPT VERBATIM: sliders and double roles, `gaborResponse` (9x9 cos kernel), the three orientations and palette weights, grain-following nudge,
thread id / mask / pattern, vibration + influence + mouseDown, channel split, `threadColor = mix(photo*mask, gabor*mask, 0.5)`, filament core, cord
shading and ply twist, weft weight follows the tone (its `weftK` is still the first term of the width edge), highlight blob, alpha, depth write.
A PACKING: unchanged. ACES display RGBA in A; C not read.
RESCUES: none. Carried-over open call, NOT touched: the Gabor kernel is not zero-mean, so `orient` is a constant pi/4 on flat grey and the palette
follows luma; a fix removes the whole-frame pastel wash that is the HEAD look (a user decision).

Ideas (`// ── Idea 5`, `// ── Idea 6` comments; no §12 row for either, no new texture loads, no new Gabor input):
 5. Silk sheen lobe lit from the pointer. Cylinder normal (0, s, sqrt(1 - s^2)), a light at the pointer 0.25 above the cloth, `pow(n.H, 28)`: the
    glint slides across each nearby cord toward the light (lower edge when the pointer is below, upper edge when above); Gaussian distance fade,
    masked by the yarn and by `cordFade`; off-canvas pointer = no light; tinted by the dye. Aspect-corrected (HEAD's highlight blob is not).
 6. Slub. Each thread thickens and thins along its own length: two incommensurate waves (~22 and ~9 thread widths) with phases from a hash of the
    thread id move the width edge by up to 0.14 (the total with the tone term clamped to 0.2) and darken the thin places about 10 %.
Audio (plasma): bass = the pluck (existing pointer-row shiver x(1+0.8 bass)); mid = the twist (ply phase +0.2 of a ply, ply contrast x(1+0.4 mid));
treble = sympathetic shimmer (every thread vibrates at its own pitch, constant rate per thread, treble sets only the amplitude, <= 0.008 uv, moves the
sample not the luma). No time x audio, no state; the shimmer's hash and sine only run when treble > 0.001, so silence is exactly HEAD.

Numbers (512 px, 1 frame, pointer (0.5, 0.6); % of pixels > .02 / > .05):
- NEW vs HEAD, silent audio: density .5 (2.9 px threads, cord shading faded) 44.8 / 21.7; density .2 (5 px threads) 50.1 / 26.9, alpha > .05 on 17.9 %,
  meanL .477 -> .485. Slub toggled off 41.2 / 20.4; sheen toggled off 11.6 / 6.4 (mean +0.008, max .35). Same order as batch-66's own ply/weft ideas.
- Sliders min -> max at the JSON defaults: Thread Density 92 / 84; Amplitude 86 / 79; Channel Split 83 / 73; Gabor Response 74 / 59.
- Audio on the tex source (density .2, constant 0.8), vs silence: bass 12.9 / 7.1 (the pointer-row region); mid 59.1 / 35.8, meanL .479 -> .475;
  treble 42.2 / 21.9, meanL .479 -> .478; all three 64.6 / 41.8. No full-frame luma swing (means move <= .004). HEAD with audio vs HEAD silent: 0.00 %.
- Off-canvas pointer (-1,-1): sheen on vs off 0.00 %. T0 = 600 vs 0 (pointer up): NEW 2.2 %, HEAD 2.4 % (the localised pointer-row vibration): no new drift.
- Cost: run concurrently, so every round sees the same load (4 variants at once, 256 px, 8 frames): NEW / HEAD per round 1.01, 1.02, 1.08, 1.03, 0.72,
  1.11; median 1.02, min-of-mins 0.98. Interleaved single runs under load average 25-48 read 0.64-1.87 per round (noise). The three Gabor kernels
  (243 taps) dominate; the added ALU is about 1 % of them.

Dropped / reworked on measurement: sheen distance fade `exp(-2.6 d)` drew a vertical streak far from the pointer (a low light keeps a facing line on
far cords) -> Gaussian `exp(-12 d^2)`; treble shimmer 0.0035 uv moved 0.55 % of pixels (invisible) -> 0.008; mid twist 0.35 of a ply crawled the ply
texture on 73 % of the frame -> 0.2.

Open calls: (1) the slub moves ~41 % of pixels at defaults (width edge on every thread); lower the `0.14` if it is too much. (2) The sheen is a
quiet lustre on a pastel wash (+0.008 meanL) and shows more on darker photos. (3) HEAD's pointer highlight blob is not aspect-corrected (an ellipse on
16:9) while the new sheen is: left. (4) The Gabor zero-mean call above. (5) Cords under ~4 px (density > ~0.35 at 512 px) have no across-profile, so the
sheen and the ply fade out by design (`cordFade`); both are live at a typical app size (1080 px rows at the default density are 6 px).

## Coordinator hand-off
Files: public/shaders/impasto-swirl.wgsl, public/shaders/chroma-threads-gabor.wgsl, shader_definitions/interactive-mouse/impasto-swirl.json,
shader_definitions/advanced-hybrid/chroma-threads-gabor.json, and this directory's BRIEFS-forkC.md / NOTES-forkC.md. Nothing committed.
Scratch (renders, private harness copies) is under /dev/shm/r68/forkC/ and /dev/shm/r68/{impasto-swirl,chroma-threads-gabor}/; /dev/shm/r68/cmp.py
and crop.py are another fork's (they overwrote mine mid-session: use the unique names under forkC/).
