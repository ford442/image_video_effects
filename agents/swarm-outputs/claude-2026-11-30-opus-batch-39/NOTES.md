# opus/batch-39 — per-shader notes

# Fork A notes: tone-histogram, tone-histogram-apply, analog-film-degrade

App pointer facts used: the default mouse uv is (0.5, 0.5) with no press (WebGPURenderer.offline.test.ts). Leaving the canvas parks the mouse at (-1, -1) (WebGPUCanvas.tsx handleMouseLeave). A ripple is added on mousedown **only in interactive modes** (WebGPUCanvas.tsx:614).

## tone-histogram (single pass)
- Kept verbatim: localStats/adaptGain stretch, the Wallis coarse mean, filmCurve, the dye shoulder, split tone, density grain, haze inversion, the hover spot-meter bias, and all params.
- A packing: ACES display RGBA, unchanged.
- Idea 7 (L169): Zone-V dodge/burn under the held meter. It replaces HEAD's flat ×1.4 brighten disc. Exposure moves in stops by `clamp(log2(0.45/meterLuma), ±1.25)`, using an aspect-correct card feather that is range-weighted against the metered tone. Pressing over a bright spot now darkens it, where HEAD brightened every pressed area.
- Idea 8 (L128): the stretch is soft-clipped. Tanh knees outside 0.08..0.92 replace the hard clamp(0,1). Value and slope are continuous at the knees.
- Rescue (L104): when the pointer left the canvas, HEAD metered the clamped top-left pixel, (-1, -1). Off-canvas now meters the frame centre.
- Default look: unchanged when the mouse is not pressed. The only exception is Idea 8, which affects pixels the gain pushed past 0.92 or below 0.08.

## tone-histogram-apply (pass 2)
- Kept verbatim: the in-pass 32×32 histogram, the CLAHE CDF, the p05/p95 reduction, Reinhard white, softEnds, luma-hold, hue mode, params, and the raw stats A packing (never ACES).
- Idea 4 (L115): tap-and-hold spot metering. While pressed, each sample is counted 1..16 times (Gaussian σ = 0.09, aspect-correct). The total now comes from the `wgTotal` atomic and replaces the `HIST_SAMPLES` constant, which was removed. When released, the histogram is HEAD's exactly.
- Idea 5 (L135, L215): grey-world AWB from the same (weighted) samples, using u32 fixed-point channel sums. Gains are clamped to 0.8..1.25 and luma-normalised. Strength is 25% released and 65% while pressed (tap-to-white-balance). It is applied before exposure (`src.rgb * wgWB * wgExposure`).
- Risk: the 25% released AWB slightly changes the default look on images with a strong cast (for example, a sunset is ~25% less orange, bounded by the clamp). Neutral images are unchanged.
- Cost: no new texture taps. Each sample adds 4 atomics.

## analog-film-degrade
- Kept verbatim: density grain, weave/hairline/dust, halation, the sepia fade, C print-through, the smoothstep vignette, params, and the ACES display A.
- Idea 3 (L43 geometry, L124 render): stalled-gate burn-through while the pointer is held. The burn centre and age come from the newest ripple when it is fresh (<30 s) and within 0.5 of the cursor. Otherwise it is centred on the cursor with a fixed age of 1.2 s, which covers non-interactive modes where no ripple is added. Radius is `0.015 + 0.10·sqrt(age)` (max 0.24), with a wobbly edge. Melt warp moves the source sample outward ahead of the front, followed by amber scorch, then a char ring with blister cells, then a lamp-white hole that opens after ~0.15–0.7 s. On release it is gone apart from the C ghost. burnMask feeds the alpha damage term. No extra texture taps; the src tap just uses the warped uv.
- Idea 4 (L144): 24 fps lamp flicker (one hash per projected frame) at ±8%·Fade, plus a breathing vignette radius at ±2.5%·Fade. At the default Fade of 0.3 this is ±2.4% exposure.
- Rescue (L31): uv sampled at the texel centre; HEAD used gid/res, which sampled the texel corner.
- JSON: `mouse-driven` was already in its features while HEAD WGSL never read the pointer. It is now earned.
- Open risk: the burn colours and sizes are unverified on a real GPU.

Gates: `wgsl_precommit_gate.py --files` passes on all 3 (naga OK, bindgroup compatible). JSON params are byte-exact; only description, features and tags changed.

# Fork B notes — spectrogram-displace pass1/pass2, green-tracer

Default pointer in the app is (0.5, 0.5), not pressed; there is no off-canvas sentinel. All new pointer behaviour is press-gated except the pass-1 harmonic comb, which stays faint (×0.3) while hovering.

## spectrogram-displace-pass1
- Kept verbatim: synth generator, colour schemes, Hann shoulder, FFT ink (read-only extraBuffer[5..132]), peak-hold from exact C.a, the ±30 % cursor band highlight, click blob boost, writeTexture passthrough, params.
- A packing: raw (spectroColor.rgb, magnitude). Unchanged.
- Ideas in the diff:
  - Idea 4 (zoom-FFT lens): `fn analysisY` plus `yA`. getFrequency, binIndex, Hann binF and the FFT bin all read yA instead of uv.y. z = 0.75 × held. The warp is monotonic: slope 1−z at the centre and ≤1+0.45z at the shoulders.
  - Idea 5 (harmonic cursor comb): the `kH = round(ratio)` block inside the cursor `if`.
  - Idea 6 (click impulse column): the `colX` / `dxCol` block in the ripple loop, which rides the scroll at effectiveTimeWindow.
- HEAD notes: the cursor highlight was always on (the default pointer sits at mid-height, about 112 Hz at default range). That is live and kept. `src`, `displacementX/Y` and `waveDisp` are computed but unused (HEAD dead code, left alone).

## spectrogram-displace-pass2
- Kept verbatim: displacement formulas, spectral shear, tick shape, low/high tint, vignette, ACES, alpha. It still does NOT write A.
- A packing: no A write. C is pass 1's field.
- Ideas in the diff:
  - Idea 3 (band solo on press): `solo` multiplies displacementX/Y, waveDisp, shear and the ink blend. The band is Gaussian (σ 0.05) on the warped axis.
  - Idea 4 (zoom-aware ticks): `binFrac = fract(yA * 128.0)`.
- Uses a byte-identical copy of pass 1's `analysisY`, from the same u.zoom_config, so both passes agree. Keep the copies in sync.
- HEAD bug: the JSON already claimed `mouse-driven` with no pointer code. It is now earned.

## green-tracer
- Kept verbatim: fade, threshold and edge gate maths, strike colour, 4-tap bloom, grain, ACES, params.
- A packing: trail RGB (untonemapped) in A.rgb, A.a coverage. Unchanged.
- Ideas in the diff:
  - Idea 3 (light pen): `pen` / `excitation`. The held pointer writes into the stored trail, and freshness is max'd with pen so the strike colour fires.
  - Idea 4 (storage-mode clicks): the `storage` loop over u.ripples, capped by config.y, with a 4 s relax. The fade mixes toward 0.9995.
- HEAD bug: features claimed `mouse-driven` but the WGSL never read the pointer. It is now earned.

## Gates
- wgsl_precommit_gate: 3/3 naga OK.
- audit:dead-sliders: 0 new.
- audit:extrabuffer: pass.
- The audits dirtied reports/* (churn, not restored here because the tree is shared with other forks).

## Open risks (need a GPU)
- The pass-1 comb changes the default look slightly: faint lines at 224/336/448… Hz rows under the default mid-height cursor.
- The zoom toggles instantly on press. Peak-hold smears the old field for about 0.5 s, which may read as a flash.
- The storage disc only holds traces that already exist; on a static image, clicks show nothing until motion arrives.
- Cost: pass 2 adds no texture loads. Green-tracer adds a ripple loop (0 iterations with no clicks). Pass 1's loop body is only slightly bigger. Not timed.

# Fork C notes — rd-on-video-pass2, rd-on-video-pass3, hyperbolic-dreamweaver

## HEAD finding that matters more than the ideas: rd-on-video-pass2 is never visible
Read from `src/renderer/webgpu/framePlan.ts` (`compileChain`, `pushFeedback`) and `slotDispatch.ts`:
a Tier B chain runs ALL its steps inside one slot (`resolveMultipassChain`), with no copies between steps.
So, in the frame:
- pass 2 and pass 3 both read `dataTextureC` = previous frame's pass-1 A (after the slot: B→C, then A→C, so A wins). pass 3's header is right.
- pass 3's `writeTexture` overwrites pass 2's. pass 2's B is overwritten in C by pass 1's A.
- Loading pass 2 directly still chains pass 3 after it (and then C would hold pass 2's own B, read as chemistry).
=> nothing pass 2 writes ever reaches the screen or another pass. Its ideas (old and new) are dead code in the app.
Also: the slot's uniforms are shared by the chain, so pass 2/3 run with pass 1's slider values (Feed/Kill/Diffusion/Time Step read as Pattern Gamma… / Luma Gate…). Their own saved params never apply in a chain.
Fix options (parent's call, not done): (a) port pass 2's palette into pass 3 as the stain colour (HEAD pass 3 uses raw (U, V, luma) as RGB); (b) drop pass 2 from the chain (pass1.nextShader → pass3); (c) Tier C graph so pass 2's B is handed to pass 3. I did not change packing or who writes A.

## rd-on-video-pass2
- Kept verbatim: palette(), 4 param roles, isochrones, substrate core, B packing (palette rgb, pattern), C read, no A write.
- A packing: does not write A. B unchanged.
- Ideas in the diff: (3) young-growth tint — `young` from C.a activity before the B store; (4) counter-stain objective — `field`/`fieldStop`/`counterStain`, held pointer only. Alpha gets the field terms.
- Default: hover does nothing → only idea 3 changes the default (and only where activity is high).
- Risk: invisible in the app (see above).

## rd-on-video-pass3
- Kept verbatim: luma gate / softness / glow / blend roles, activity simMask, dye take-up, meniscus, C read as (U, V, luma, activity), no A write.
- A packing: does not write A; ACES display RGBA on writeTexture.
- Ideas: (3) microscope objective — `field` lifts lumaMask to 1 and simMask to max(activity, V) under a held pointer, `fieldStop` dark ring; (4) agar sheen — 2 extra exact C loads (right/down forward differences), specular glint gated by `max(blend, field)` and gradient strength.
- Cost: +2 textureLoad per pixel on a very cheap pass; not timed on SwiftShader.
- Default: hover does nothing; the sheen is the only default change (glints only where chemistry is already composited).

## hyperbolic-dreamweaver
- Kept verbatim: param roles, time drift `hyperbolicTranslate`, rotation, angular wrap, chroma split, geoRing, weave, seams, alpha, ACES A.
- A packing: ACES display RGBA (unchanged).
- Ideas: (5) pointer Möbius drag — `mobiusToOrigin(centered, pointerA)` feeds both `hyperDist` and the drift translate; |a| ≤ 0.85; a = 0 at the default pointer (0.5, 0.5) → exact identity, default = HEAD. (6) geodesic ripple fronts — loop over active ripples (age < 3 s), hyperbolic distance 2·atanh|T_p(z)| vs age·1.8, adds `front` glow and offsets the weft phase via `buckle`.
- JSON already claimed "Mouse centers the dream; ripples perturb the fabric" and listed mouse-driven; HEAD read neither. Now true.
- Risk: hover drags the whole plane (by design; the description promised it). Pointer near a corner clamps to |a| = 0.85 (strong but tiles stay visible). Ripple loop is per-pixel over ≤50 slots, body only for live ripples.

## Gates
`python3 scripts/wgsl_precommit_gate.py --files` — all three naga OK, bindgroup compatible. No GPU visual QA.

# Fork D — vortex-pass1 / vortex-pass2

## vortex-pass1
- Kept verbatim: four Vortex structs and orbits, calculateVelocity / calculateVorticity / vorticityConfinement, Idea 1 pairing jet, FBM turbulence, 0.42 memory gated on C.a > 1.5, photo passthrough on writeTexture, params.
- A packing: raw (vx, vy, vorticity, velMag+2), unchanged.
- Ideas in the diff:
  - Idea 3 pointer-held fifth core: `if (u.zoom_config.w > 0.5)` block; spin = opposite sign of `calculateVorticity(tip, …)`; helpers `coreVelocity` / `coreVorticity` mirror the loop formulae. Adds to velocity and vorticity.
  - Idea 4 cursor-core pairing jet: same block, nearest opposite-spin core, (+,−) ordering as Idea 1, `min(1, 0.25/sepLen)` Γ/d falloff.
  - Idea 5 self-advected memory: `backUV = uv - velocity*0.04`, exact textureLoad at the back-traced texel replaces the same-pixel load.
- Idle (pointer up): Ideas 3/4 off; Idea 5 changes memory to upstream fetch (subtle; memory weight unchanged).
- Cost: idle +1 textureLoad coord math only; held adds one calculateVorticity call (4 cores) + one core + a 4-iteration min loop.
- HEAD notes (not fixed): uv = gid/res (texel corner), no aspect correction; both shared with pass2 and kept for identity. Released core spins down in ~5 frames (memory 0.42/frame); vorticity is not remembered, so the curl channel drops at release while velocity lingers briefly.

## vortex-pass2
- Kept verbatim: simGate + photo-flow fallback, upstream warp centre, RGB velocity blur, curl tint, Rankine eye + eyewall braids, pressure grading, ACES, no A write, params.
- A packing: pass 1 owns A; this pass still does not write A.
- Ideas in the diff:
  - Idea 3 dye-injection needle: `flowAt` + `segDist` helpers; held + within 0.4 of tip, 4-step upstream trace (step scales with Trail Length), Gaussian ribbon on min segment distance to tip, thinning with age; mixed into `graded` before ACES; alpha +dye*0.2.
  - Idea 4 cyclonic/anticyclonic hue split: `spinSplit = 0.14*clamp(curl*8,-1,1)` added to the hue.
- Idle: Idea 4 is always on (hue shifts ±0.14 on cores; default look changes slightly — intentional). Idea 3 off.
- Cost: idle ~zero; held, pixels within reach do 4 textureLoads (sim) or 4 samples (fallback).
- Open risks: in photo-as-flow fallback (pass2 alone) |velocity| can be ~1, so the trace steps are long and the ribbon is coarse/jumpy. Untimed on SwiftShader; real-GPU visual QA external.

## Gates
`python3 scripts/wgsl_precommit_gate.py --files` both: naga OK, bindgroup compatible. JSON params untouched; descriptions updated; features already listed mouse-driven (now earned).

