# NOTES — fork A (sonnet/batch-66): edge-glow-mouse-em, chroma-threads-gabor

Gates per file (both): `wgsl_precommit_gate.py` pass, `verify-naga-wasm.mjs` 2/2 valid, `audit_dead_sliders.py` 0 new, `audit:extrabuffer` PASS
(edge-glow no longer touches extraBuffer at all). NaN 0 in every render. Params / `x-meta` / `features` of both JSONs byte-identical to HEAD;
only `description` changed (it was the placeholder "Catalog entry for ..."). Gate commands rewrote `reports/dead_sliders_audit.*` and
`reports/extrabuffer_write_audit.*`: left for the coordinator to restore. Harness: 384x224, 40 frames, tEnd 4, JSON defaults, mouse (0.5, 0.5) up,
audio 0.3/0.2/0.1, `SRC=img SCENE=thumbnail-scene.png`; chroma-threads at 384x768 x 1 frame (it is stateless and costs ~1 s/frame, and a
224-row frame is 1.3 px per thread, which aliases).

## edge-glow-mouse-em  (Upgraded 2026-09-11, 2026-11-02, 2026-12-06)

KEPT VERBATIM: sliders and their double roles, `hueShift`, ACES, Laplacian corona, field-line advection streak, soft inverse-square core,
leading-edge glow, `displacedUV`, `edgeGlowColor` palette, `coreGlow`, alpha, depth pass-through.
A PACKING: ACES display RGBA, except texels (0,0) = [mouse.xy, fract(time), 0.7371] and (1,0) = [smoothed velocity.xy, 0, 0.7371] (the scheme
already in `block-distort-em` / `mouse-electromagnetic-aurora`); the glow-history load skips them.

Rescues (R1 and R2 change the default picture; R3, R4 do not visibly):
- R1 pointer velocity. HEAD: `extraBuffer[133..134]` written by thread (0,0), read by all, zeroed by the host each frame. Instrumented HEAD
  (`mouseVel` -> RGB, parked pointer (0.3, 0.6)): `mousePos*60` (a position, 18..36) on 6.3 % of pixels in scattered 16x16 tiles, 0 elsewhere;
  other pointer position 4.2 % in another tile set. So `lead` and the hue rotation `bField` were confetti. NEW: parked = exactly 0 on 100 % of
  pixels; pointer sweeping 0.6 uv in 1 s = 0.612 uv/s on 100 %. `bField` got the E-field's soft core and a `tanh` bound (a real velocity made the
  bare 1/d^3 term reach > 100 rad of hue next to the cursor). Visible consequence: a parked cursor has no hue rotation and no leading-edge glow;
  moving it rotates hue (smooth, bounded) around the path (`eg_move_pair.png`).
- R2 static re-rolled every frame. HEAD: 57.4 % of pixels move > 0.05 between two frames 1/60 s apart (TV static at the default Field Vis). NEW: 0.00 %
  (max 0.008). T0 = 600 vs 4: 0.00 % moved (max 0.020).
- R3 atan2 seam. HEAD debug render (fieldColor only): row 111 left of the cursor = (0, .6, 1), row 112 = (1, .8, 0). Fix `0.5 + 0.5 * fieldDir.y`.
- R4 texel corners (`+ 0.5`).
Default picture vs HEAD (t4 / T0=600): 57.2 % / 57.5 % of pixels move > 0.05 (almost all of it R2: static -> filings), meanL .479 -> .484,
meanA .098 -> .093.

Ideas:
5. Iron-filing field lines — §12.9 H flow-aligned smoothing (LIC); `lic` was unused in `upgrades:idea-usage`. `filings()` averages the pixel-grid
   hash +-6 steps (1.6 px) along the radial ray (one charge: the field line is the ray, no field evaluation per step). On/off at defaults:
   28.6 % of pixels (> .05), alpha 39.4 %. Consumes `fieldDir` / `fieldMag` / `fieldVis`.
6. Gauss-flux edge weighting — domain-native (E.n through a surface element), no §12 row. Edge normal from the luma gradient of the four taps
   already loaded; `fluxW = mix(0.35, 1.45, |n.E|)` (mean 1.05) on the edge glow, the Laplacian corona and the advection streak. On/off at defaults:
   4.7 % of pixels (> .05), 11.3 % (> .02): it only acts on scene edges, so its footprint follows how many edges the photo has.
Formula names: LIC (§12.9 H). No saturated row used. Rows not used: speed-thinning, motion-mask.

Sliders (moving pointer, 40 frames, min -> max, % pixels > .05): edge_threshold 87.2, glow_radius 58.7, glow_intensity 65.8, color_cycle 48.8 — all live
(this sweep ran before the 8 -> 6 step trim of the filings loop).
Timing (interleaved, HEAD / HEAD-copy / NEW, box load average 35-44, so noisy): NEW paired-median 1.19, 1.41, 1.08, then after trimming the loop
1.23, 1.29, 1.28, 1.64; HEAD-copy control 0.86-1.31. About 1.2-1.3x. Borderline: re-time on a quiet box. (Cost: 13 hash12 per pixel + 2 broadcast
loads + tanh.)

## chroma-threads-gabor  (Upgraded 2026-11-15, 2026-12-06)

KEPT VERBATIM: everything in BRIEFS-forkA (kernel, three orientations, palette weights, `orient`/`grain`, vibration, split, core, highlight,
alpha, depth write). A PACKING unchanged (ACES display RGBA; C unread).
Rescues: none applied (see open call 1).
Ideas (domain-native; no §12 row; no new texture loads, no Gabor input):
3. Ply twist on a lit cord. Signed across-thread coordinate `sAcross`; cylinder shade lit from above (`/0.75` makes it mean-neutral), plus a slanted
   ply band (pitch about 3 thread widths, `smoothstep(.15, .85)` profile, +-22 %). Fades out under 5 px of thread width (`cordFade`, 2.5 -> 5 px), so
   at 384x224 it is off. On/off at 384x768 defaults (4.4 px threads): 41.0 % of pixels > .05, meanL .447 -> .441. At Thread Density .08 the bands read
   as plied yarn (`ct_new_d01_crop.png`).
4. Weft weight follows the tone. `mask = smoothstep(0.9 + k, 0.6 + k, tp)`, `k = clamp((luma - 0.42)*0.32, +-0.16)` with the luma of the sample the colour uses.
   On/off: 19.7 % of pixels > .05, alpha 18.8 %. The dark fixture (mean luma 0.33) runs thin on average (meanA .773 -> .762); a mid-tone photo is HEAD's width.
HEAD vs NEW (384x768 default): 51.0 % of pixels move > .05, meanL .457 -> .441. T0 = 600 vs 4: 0.8 % (the localised vibration).
Sliders (384x768, min -> max, % > .05): thread_density 84.7, amplitude 76.4, channel_split 69.2, gabor_response 69.0 — all live (HEAD: 78.2 / 78.4 / 73.3 / 71.8).
Timing (HEAD / HEAD-copy / NEW at 128 px, 4 rounds): NEW paired-median 1.10, 1.26, 0.88, 0.97; control 1.06, 1.03, 0.96, 1.07. About 1.0-1.1x (the 243 loads dominate).

## OPEN CALLS for the user
1. chroma-threads-gabor: the "Gabor texture analysis" is a luma detector (since the 2026-04-18 original). The kernel is `gaussian*cos(2 pi f x)` truncated
   at +-4 px and is not zero-mean: DC gain / Gaussian sum = -2.21/38.5 (0 and 90 deg), +0.82/38.5 (45 deg) at the default f = .175, sigma = 2.75, and 12.6/14.1
   at f = .05, sigma = 1.5 (a blur). Proof: a flat grey source (no texture) gives `totalResponse` > 4 at every pixel and `orient` = 0.80 rad (spread .498-.502 of
   pi/2); on the photo `orient` is the same. So Idea 1 "grain-following nudge" is a constant diagonal shift of about 0.024 uv, and the palette follows luma. A
   zero-mean kernel is one extra accumulator pair (no extra texture loads) but needs `gaborColor` gated by energy (HEAD's `+ 0.001` normaliser would turn flat
   areas black) and removes the whole-frame pastel wash that is the HEAD look. Not done. Say if you want it (a variant is a short edit).
2. edge-glow-mouse-em: the E-field and `glowFalloff` measure distance in uv (an ellipse on a 16:9 screen, 1.7x wider than tall) while `coreGlow` is
   aspect corrected. Fixing it shrinks the edge-glow disc horizontally by 1/aspect. Not done (look change).
3. edge-glow-mouse-em default look: a parked cursor loses the hue rotation / leading-edge glow HEAD showed as confetti, and the static becomes radial filings.
