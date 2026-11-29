# NOTES — sonnet/batch-61

Where a fork section and COORDINATOR_REVIEW.md differ (anamorphic dirt strength, final timings), the review is newer.

## optical-flow-tracer (coordinator, hygiene, `Upgraded:` not bumped)
- Kept: pyramidal LK, Shi-Tomasi gate, temporal flow carry, comet taper; A = raw flow (not tone-mapped); params byte-exact.
- Added: `aces()` (body from `_std/_std_tonemap`) on `writeTexture` only; every history-ring read goes through `historyLinear()` (`acesInverse`), because the ring holds this shader's own output. `upgraded-rgba` restored in header + JSON (reverses the 2026-11-22 drop).
- Proof (mr_hist 256, 40 frames): output matches aces(HEAD output) to mean |err| ~1e-4, ~0.2% pixels > 2/255, max ~0.1. meanL 0.306 -> 0.430. HEAD alpha reads "moving" on 2.45% of pixels on a frozen scene after 40 frames; new 3.09% (160 frames: 1.41% vs 3.06%). Moving scene: 4.74% vs 4.75%.
- Cause of that residue: bilinear filtering happens before the decode. Decoding four texels first matched aces(HEAD) exactly but cost 2.35x; a cached-window variant cost 1.5-1.7x. Shipped: filter then decode.
- Caveat (not tested): the ring stores the slot chain's final output, so in a multi-slot chain the decode assumes later slots pass this output through. HEAD already mixed in later slots' output.
- Pre-existing, untouched: Blend 0 stays black forever (the ring starts black and the shader only reads its own output).

---

# NOTES — fork A (radial-rgb, anamorphic-flare)

SwiftShader only (thumbnail scene as source). No real-GPU visual QA. Params byte-exact; only `description`
changed in the two JSON files.

## radial-rgb
Kept verbatim: k1/k2/k3 Brown model, R/B k1 split, Cauchy lateral colour, anamorphic Y stretch, tangential
astigmatism taps, spectral tint, coma tails, audio, depth composite, vignettes/cat's-eye/edge mask, alpha,
held-pointer axis, 4 params. A packing: ACES display RGBA (unchanged, C not read).
- Idea 3 longitudinal (axial) colour fringing: `axial` delta from a 4-tap R/B disc added to the lens image.
  Radius min(dispersion*0.3, 0.006) uv; rides Dispersion. Alone moves 19.6% of pixels (>8/255: 9.4%).
  A zero-extra-sample variant (pushing the astigmatism side taps apart) was tried and rejected: outline/dot
  artefacts.
- Idea 4 back-element ghost (§12.2F): c + (c - uv)*1.35, highlight-thresholded, 4-tap rotated disc, fetched
  only inside the reflection cone, added after the vignettes. Alone moves 0.9% (0.66% >8/255): at defaults it
  is one soft green disc over the hills (the sun's ghost). With no bright source near the axis there is none.
- Rescue: uv was gid/res (texel corners → 2x2 average even at lens identity); now pixel centres. Alone moves
  15.9% at 768x448 (26.4% at 384x224, incl. 1.95% of alpha at the small size).
- Micro: the centre G sample now doubles as `baseColor` (same texel, one sample saved).
Measured: HEAD→new 24.6% pixels at 768x448 (29.6% at 384x224); meanL 0.3528 → 0.3545; meanA unchanged.
Sliders min→max move 54 / 57 / 95 / 62 % of pixels; audio 0/1, held pointer, t=17, no depth, all-max: NaN 0.
Timing vs HEAD (p25 / paired median): 1.12/1.13 (384, control 0.95/1.07), 1.20/1.23 (512, control 1.02/1.04).

## anamorphic-flare
Kept verbatim: pointer light, threshold gate, streak + blue line, per-channel extent, 2:1 ghosts, glare tail,
ray web, starburst, halo, audio gain, ACES on base+flare, alpha, 4 params. A packing: ACES display RGBA.
- Idea 4 front-element dirt: `lensDirt()` static jittered ovals lit by `dirtLight` (veil + streak row), gated by
  highlightGate, scaled by Intensity. Alone moves 3.6% (2.0% >8/255), max 0.24.
- Idea 5 cylinder-element striae: pointer streak becomes core + compact gaussian bundle of hairlines
  (period 0.014 uv, spread 0.034), fading to HEAD's profile when a period spans < ~2-4 px; blue line untouched.
  Alone moves 27.2% (11.6% >8/255), max 0.09.
- Dropped: scene-highlight streaks (cost 1.7-2.2x; see BRIEFS amendment).
- Rescue: same half-texel fix. HEAD at Intensity 0 vs ACES(source): mean error 0.0135, max 0.72; new 0.0 / 0.0.
Measured at 768x448: HEAD→new 49.1% pixels (rescue alone 27.8%), meanL 0.5498 → 0.5437, alpha unchanged (1.0,
opaque photo). Sliders min→max move 37 / 94 / 29 / 90 %; NaN 0 across sweep.
Timing vs HEAD (p25 / paired median): 0.97/1.00 (256), 1.02/0.98 (512).

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 2 scanned / 0 new, extraBuffer audit PASS.

## Open calls
- radial-rgb: HEAD's radial terms are computed in raw uv (ellipses on 16:9). Not changed (default look).
- radial-rgb: at Dispersion near 1 the new fringe is a thick magenta/green outline; a ghost of a hard-edged
  bright source reads as a soft-edged rectangle.
- anamorphic-flare: HEAD's spiral ray web dominates the default (untouched). Dirt motes may read as droplets.
  Threshold still switches the pointer flare off once above the luma under the pointer (HEAD behaviour).

---

# NOTES — fork B (sonnet/batch-61): magnetic-chroma, crystalline-shatter

SwiftShader only; no visual-QA claim. Pixel % = share of pixels differing by > 2/255 (384x224 / 768x432, thumbnail scene,
defaults, mouse 0.5,0.5, audio .3/.2/.1). Timing = CPU ms per frame of the whole browser process tree, interleaved rounds
(box at load 35–45, where wall-clock min/p25 swung ±40 %); HEAD-vs-HEAD-copy control quoted. Harness:
`<scratch>/b/mr_cpu.mjs` (copy of `agents/mr_ab.mjs`, same bind groups).

## magnetic-chroma
Kept verbatim: 4 params and roles, channel offsets, RK2 + Lorentz smear, compass hue, N/S poles, filings, neon/bloom,
depth, A = raw field record (fieldStrength, influence, chromaticSep, alpha), C unread.
- Idea 6 dipole flux lines: ψ = cos α_N − cos α_S iso-contours, analytic gradient for constant width, faded where arcs pack
  tighter than a few px, pulses N → S, R/B fringe ∝ Chromatic, reach ∝ Radius, strength ∝ Field Strength. Moves 8.7 %.
- Idea 7 colour-purity error: shift = compressed log |B| (the file's own field), three guns with slightly different shift,
  channel shares sum to 1 per beam; amount ∝ Chromatic (0 at 0). Moves 32.0 %.
- Alpha adds flux coverage.
- vs HEAD: 31.5 % (t=4), 35.6 % (t=17, loud audio, pointer off-centre); meanL .439 → .440.
- Field Strength = 0: identical to HEAD (0.0 %).
- Sliders min→max: 62.5 / 75.6 / 77.4 / 5.2 % (HEAD 46.6 / 63.4 / 65.4 / 5.1). Falloff is weak at HEAD and stays weak.
- Timing 1.12× med, 1.18× min (control 1.08 / 0.89).
- Rescues: none.
- Seen but not changed: `falloff = 0` makes `smoothstep(radius, radius, dist)` (equal edges); renders without NaN here.

## crystalline-shatter
Kept verbatim: 4 params and roles, 5x5 Voronoi loop and d2−d1 edge, ribs, Cauchy split, Fresnel + flash, crack lines,
halo, branches, tint, pointer zone, bass → cell scale/refraction, alpha rule (+ star term), A = ACES display RGBA.
- Idea 6 chamfered shard edges: wall distance/normal = closest bisector among the 2nd site and 3 same-side cells (99.4 %
  of pixels identical to a full 25-site search; a numpy sim put wrong bevel-band pixels at ~0.4 %); lookup mirrored about the
  arris (reuses the 3 existing taps, so Chromatic carries), key-lit/shaded by the existing light, thin arris line. Tilt ∝
  Refraction. Moves 58.7 %.
- Idea 7 impact star at pointer: 13 kinked radials + up to 3 chord rings, per-piece refraction offset (∝ Refraction),
  gap shadow + crushed core (∝ Edge Glow); atan2 seam wrapped by arm index. Moves 4.7 %.
- Exact-output speed-ups (pixel-identical renders): cell hash computed once after the loop; the 3x3 branch layer only runs
  where nearCrack·branchSel·edgeGlow > 0.
- vs HEAD: 60.7 % (t=4), 60.9 % (t=17 loud); meanL .439 → .455. THE DEFAULT LOOK CHANGES (flat shards → bevelled glass).
- Refraction = 0 and Edge Glow = 0: identical to HEAD (0.0 %).
- Sliders min→max: 99.5 / 96.5 / 43.5 / 54.9 % (HEAD 99.8 / 92.7 / 45.0 / 53.7).
- Timing 1.09× med, 1.06× min (control 0.97 / 0.95). First drafts ran 1.7–2.4× and were reworked.
- Rescues (depth output only, colour unchanged):
  1. HEAD `textureLoad(readDepthTexture, coord)`: `depthRead` is [canvasW, canvasH] (`resources.ts`) while `coord` is in
     working size, so below render scale 1 it read a top-left crop. Now sampled at uv. Proof is by code reading; the harness
     uses equal sizes. About 240 other shaders match the same pattern (grep, unaudited).
  2. Groove sign: depth is 0 = near; HEAD subtracted the crack groove (cracks nearer than facets). Now added.
  I found no TS-renderer path that copies `writeDepthTexture` back to a reader, so both are contract-level fixes.
- Seen but not changed: alpha is 1 everywhere on opaque input (source coverage + additions) despite the semantic-alpha tag;
  bass scales the cell grid about the top-left corner, so far shards jump on loud audio.

## Gates (final files)
precommit 2/2, naga-wasm 2/2, dead sliders 2 scanned / 0 new, extrabuffer PASS. JSON: description appended only.
Off / corner states (pointer at 0.02,0.97 held, audio 1/1/1, t=31): nan 0, no validation error.

---

# NOTES — sonnet/batch-61 fork C (SwiftShader only; no visual-QA claim)

Percentages: pixels moved > 2/255 (in brackets > 12/255), 384x224, thumbnail scene, silent audio, t≈4 unless noted. All renders nan = 0.

## hyperbolic-dreamweaver-julia (A = ACES display RGBA, unchanged; C not read)

Kept: params byte-exact; 12-iteration DE; 48 steps, hit < 0.001; hyperbolic drift; hyperboloid rays; mouse orbit; photo albedo + Snell/Cauchy refraction; horocycle fog; disk mask and alpha law.

Rescues
- R1 framing. HEAD body ≈ 0.55 % of the frame; four sliders moved 0.1–1.9 %. Camera spread now × FRAMING 0.28 and aspect-corrected. Body ≈ 3.9 % (3384 px vs 478).
- R2 high Zoom. HEAD body pixels at Zoom 0.5/0.7/0.8/0.9: 478 / 222 / 97 / 0 (DE overshoot from far out). March now always at ZOOM_REF 2.75 (HEAD's default value) and Zoom scales the camera spread: same direction and 1/zoom size law, default identical to the framed version, body visible at Zoom 1.
- R3 audio phase jump: time × (1 + 0.3·bass) → drift amplitude × (1 + 0.3·bass). Silent picture unchanged by this. t=100, bass 0 → 0.05 now moves 2.7 % on a body ~7x larger (HEAD 0.6 %, i.e. its whole body).
- Cost guard: bounding-sphere reject + far exit. Forced-off comparison: 0.0 % pixels differ.

Ideas
- 5 warp-and-weft orbit-trap threads (§12.2E Orbit trap): 3.2 % (2.5) alone.
- 6 closest-approach dream halo: 8.5 % (7.0) alone. Dimmed ×0.3 on rays that stall (pinholes).

New vs HEAD default: 12.4 % (10.9); meanL 0.146 → 0.164, meanA 0.079 → 0.131.
Sliders (min/max vs default): zoom 30.8 / 12.4; morph 9.8 / 11.0; color 12.3 / 12.3; detail 12.1 / 11.1.
Mouse held 17.4 %, loud audio 11.7 %.
Timing (mr_ab 384², load avg ~35): p25 1.21, paired median 1.12, min 1.05; HEAD-copy control 0.88 / 0.92 / 0.93.

Open / unverified
- Rim speckle on crumbled parts is HEAD's step-count hue (present with threads disabled); more visible now that the body is larger.
- The disk is still an ellipse on wide frames (kept); only the 3D camera is aspect-correct.
- JSON features still lack mouse-driven / audio-reactive although both act (not added).

## volumetric-depth-zoom (display RGBA on writeTexture only; A not written, C not read)

Kept: params byte-exact; 5 slices; DOF weight × density; slice drift; focal sheet; iso-depth contour; rim glint; fog; alpha; ring and click amplitudes.

Rescues
- R1 relief stripes: normal taps were nearest samples at texel boundaries; a diffuse-only render of HEAD shows full-frame row/column stripes. Now integer textureLoad neighbours.
- R2 ring strobe: audio multiplied absolute time. t=100, treble 0.20 → 0.22: HEAD 97.1 % (82.4) → new 31.2 % (0.0), mean abs 22.1 → 1.9. "Treble speeds the rings" is now "treble shifts the ring phase", "mids cycle hue" is a hue offset.
- Silent identity check: ideas off + HEAD normal function = HEAD exactly (0.0 %).

Ideas
- 5 longitudinal chromatic aberration (one extra tap per slice, signed focus gap, red+blue shift against green): 19.2 % (5.0) alone.
- 6 focus breathing with the focal sweep (7 % magnification over a rack): 44.6 % (13.9) alone at t=4; shows as motion. Chosen over bokeh weighting (not prototyped): zero cost.

New vs HEAD default (silent): 59.5 % (16.5); meanL 0.393 → 0.396.
Sliders: fg 71.9 / 95.9; bg 18.3 / 53.5; fog 100 / 100; parallax 0 / 0 with centred pointer (by design), 59.0 / 92.6 with pointer at (0.8, 0.3).
Timing: p25 1.11, paired median 1.11, min 0.91; control 1.04 / 1.02 / 0.84.

Open calls
- The full-frame clock-ring moiré dominates the default. It is HEAD's documented look and audio carrier, so it is untouched; user call whether to quieten it.
- Fringe strength (LOCA 0.025) is visible on high-contrast edges; lower if it reads as too much.
- Breathing zooms slightly out at the near end of the rack, so a few edge pixels show ping-pong mirroring (the drift already did).

---

# Fork D notes — sonnet/batch-61

All numbers are SwiftShader, 384x224, harness `agents/mr_wide.mjs`, defaults unless said. No real-GPU visual QA.
Images / raw dumps: `<scratch>/d/out/`.

## gen-singularity-forge-blackbody

Kept: 4 params byte-exact and their roles; Keplerian Doppler; orbiting hotspots (now on the bounded shear clock); cooling jet knots; photon ring at 1.5 Rs; same radial gravity warp; ACES; A = ACES display RGBA.

Ideas (visible, measured by disabling each; % of pixels moved >0.02, after review round):
- Idea 3 lensed far-side arc: 6.1% (t=4 and t=17).
- Idea 4 Keplerian-sheared lanes: 3.3% / 3.6% (lanes damped to 0.4 strength on the arc; frame is mostly black).

Rescues (HEAD proof):
1. Photon ring summed per step through a 3-D shell → solid white ball. HEAD variant with the ring zeroed shows the hole. Now one evaluation per ray in impact parameter.
2. Jet emission per step with a 1/r tail → grey fog over the frame. HEAD jet zeroed: meanL 0.49 → 0.20. Now evaluated once at closest approach to the spin axis, occluded by shadow/disk.
3. Blackbody fit took kilokelvin where it needs hectokelvin: red below 6500 K, hard step to white at it.
4. Disk: squashed-space distance overshoot → patchy disk; conservative step + feathered graze rim; fbm only near the disk.
5. 11 clicks (`config.y`) multiplied jet glow by 1+sin(n) → jets gone (HEAD meanL .467 → .197 with 11 ripples). Factor removed; clicks still reseed the turbulence as before.
6. Audio multiplied absolute time (disk noise, camera yaw). Now a bounded offset (new: bass 0→0.1 at t=400 moves 0.24% of pixels).
7. Pointer y mirrored in generative mode, and pointer frame ignored the camera orbit. Centre pointer unchanged.
8. Hotspot differential rotation wound up without limit with run time (aliasing, by inspection of the formula, not rendered at HEAD); now two-phase bounded.

**Default picture changes completely: 100% of pixels, luma .499 → .050, meanA .522 → .168** (t=17: .493 → .049).
Sliders vs default (t=4, % pixels moved): Density 0 22.9 / 1 27.4; Jet 5.5 / 5.4; Warp 6.5 / 5.8; Time Dilation 1: 7.7.
Cost vs HEAD (interleaved, 256², HEAD-copy control 1.02): paired median 0.77, min 0.81.

Review round (coordinator):
1. Gradient: cause was the ramp (HEAD law spans radii 1..2.5; the eye only sees ~1.8..2.4, all 4800-7700 K) plus ACES paling every hue. `diskRadial` now spreads a geometric 7600 → 1300 K ramp over the visible radii (follows Disk Density), chromaticity ^1.9 before ACES, radiance 0.42 + 2.0·inward³; haze, halo and photon ring warmed. Jets stay blue-white. This replaces the "diskTemperature unchanged" statement above.
2. Arc lanes at 0.4 strength (no tree rings); under-image 0.45x width, 0.13 weight; lower half of the photon ring dimmed to 0.3; far jet lobe hidden inside the ring, emerging between impact 1.35 and 2.15.

## gen-luminescent-singularity-loom

Kept: 4 params byte-exact; fold lattice; mouse well; ray bending; shuttle beads; bass pluck; heddle shed; antinode glint; palette; fog; lensing rim; ACES+gamma; A = display RGBA.

Ideas (final):
- Idea 4 spun-yarn ply: 11.1% (t=4), 5.7% (t=17) after the review tone-down.
- Idea 5 singularity key light (soft inverse-square, §12.2F): 15.7% / 21.5%.

Rescues:
1. Overshooting march: HEAD classification at t=4 had ~19% of pixels ending deeper than −0.01 inside geometry and shaded as hits. Now relaxed step 0.7 that can step back, hits only when converged, graze rays feathered. Isolated-pixel speckle (3x3 median test): rgb 4.0→2.6% / 6.2→4.5%, alpha 8.0→5.0% / 11.1→7.1% (t=4 / t=17). **Not eliminated**: sub-pixel far threads still sparkle.
2. mids multiplied loom time in the bead phase (HEAD: mids 0→0.1 at t=400 moves 12.3% of pixels; new 5.9%, same at any run time).
3. Thread Density 0 rendered one flat colour (camera inside a thread; HEAD stdL 0). A clearing opens only while a thread engulfs the eye (0.00% change at defaults, t=4/17).
Support changes: 4-tap normal, march 100→80 steps.

Review round (coordinator):
3. Octagon: threads inside the smooth-min radius (k=0.5) pulled the core into flat sides. Fused blob capped to r ≤ 0.815 near the core (thin gap out to r≈1.03); core now round at t=4/17.
4. Speckle: cover fades with `t + 2.5·bend` (6 → 12) and with step count on far rays; stalled silhouette rays and their beads damped by facing angle; march ends once fully faded. Isolated pixels rgb HEAD 3.97 / 6.20% → **0.26 / 0.88%**, alpha 7.95 / 11.13% → 0.09 / 0.51%. Faint dim dither remains at t=17 in far grazing regions. Cost to the look: far threads are dimmer or gone (meanA .560→.436 / .673→.440).
5. Candy-cane: mostly the far shuttle beads, not the ply. Beads fade to 15% between t=3.8 and 6.2; ply amplitude .42→.30, highlight .16→.10, faster distance falloff.

Default picture vs HEAD: 50.5% (t=4) / 66.0% (t=17) pixels, luma .307→.275 / .309→.277.
Sliders were re-rendered (density 0/1, speed, glow, shift, pointer down): all live, no NaN.
Cost vs HEAD: field calls per pixel 39.4/40.5 → 49 (≈1.21x; 4-lane-max 1.12-1.16x); interleaved paired median 1.12 / 1.21 / 1.26 (HEAD-copy control 1.00-1.07). Interleaved **min** ratio reads ~1.5 because its cheapest HEAD frames are the flat ones (t≈2, camera inside a thread, 9 calls vs 18.5 new). **Coordinator: re-time on a quiet box if the min matters.**

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 2/2 (1 def scanned each, 0 new), audit:extrabuffer PASS, no NaN in any render.
JSON: description appended on both; params and features untouched.

---

# NOTES — fork E (gen-koch-snowflake-storm)

Files: `public/shaders/gen-koch-snowflake-storm.wgsl`, `shader_definitions/generative/gen-koch-snowflake-storm.json`
(description only; params byte-exact).

## Regression found
`9b5cd56e` (google-labs-jules[bot], 2026-11-09, merged via PR #1658) put this file back to its pre-batch-27 text.
It touched 22 shader files from opus/batch-27 + sonnet/batch-28 and deleted their notes; 16 of them have not been
edited since (cyber-lattice-bilateral, dimension-slicer, gen-fractal-clockwork, gen-koch-snowflake-storm,
gen-prismatic-mobius-helix, interactive-fisheye, interactive-origami-coupled, multi-fractal-compositor-lens,
murmuration-flock, murmuration-render, page-curl-interactive, quantum-fractal, spec-bicubic-crystal, voronoi-chaos,
voronoi-faceted-glass, vortex-prism). Only koch was inspected diff by diff and restored here.

## Rescues
- R0 restored `001c634d`: storm sky, parallax snowfall, rime feathers, thundersnow, prelude include.
  HEAD meanL .886 / std .027 → .262 / .214.
- R1 glow cut-outs: `edge` = |min over shapes of d/size| (continuous). HEAD and the restored file both showed
  straight-edged wedges where a child won over its parent.
- R2 pointer/click y mirrored: HEAD with held mouse at top (y .1) put flakes at storage row 93/224, at bottom (y .9)
  at row 180 (row 0 = screen bottom). Now 178 / 91. Ripple at uv (.3,.2) now centres in the upper screen.
- R3 `pow(negative, 2.0)` in `iceHalo` → multiply (SwiftShader gave no NaN; WGSL leaves it indeterminate).
- R4 thunder flicker: full-frame meanL .38↔.59 at ~5.9 Hz (bass .9) → `0.8 + 0.2*sin(9t)` (1.4 Hz).
- R5 alpha includes snow coverage (meanA .074 → .087 together with idea 7).

## Ideas
6. Koch generator frost etch — `kochEtch()` + loop block. Groove + lit lip, generations 2→4 by Recursion Depth
   (3 at default). Alone moves 1.6 % of pixels (>2/255) at 768x448, max delta .51: small area, clearly legible.
7. Parhelia — loop block after the halo. Alone moves 4.3 % rgb (3.0 % >8/255), 2.1 % alpha, max delta .66.

A packing: ACES display RGBA (unchanged); C not read. Saved params unchanged.

## Measurements (SwiftShader, no visual-QA claim)
- vs HEAD: 99.3 % pixels move (the restore); vs `001c634d`: 15.6 %. meanL .886 → .272, meanA .074 → .087.
- Sliders 0→1 (% pixels >2/255, 384x224): Turbulence 56, Recursion Depth 9.1 (def→1 only 2.6: gen 4 is near
  pixel size here), Snowflake Count 44, Dispersion 96.
- NaN 0 and no validation errors across defaults, all-0, all-1, pointer corners, ripple, t=600.
- Loud audio (1,1,1): thundersnow brightens the sky to meanL .67 (existing idea); flakes stay legible.
- Timing (mr_ab, load average 32-48): final, 150 cycles @192: paired median 1.32x HEAD (HEAD copy 1.05,
  `001c634d` 1.05); p25 1.47x (control 1.06, `001c634d` 1.13). So about 1.25x over the restored file and at or
  over the 1.3x cap against HEAD. Re-time on a quiet box.
- Gates: precommit 1/1, naga-wasm 1/1, dead sliders 1 def scanned / 0 new, extrabuffer PASS.

## For the coordinator
- `src/contracts/prelude_migration.json` still lists the id as pending (the revert re-added it) →
  `npm run verify:shaders:fix`.
- `upgrades:record --ids=gen-koch-snowflake-storm`.
