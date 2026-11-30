# NOTES — sonnet/batch-64 (2026-11-30)

The ten ids first pasted for this batch had all been merged on 28–29 Nov (sonnet/batch-58, cursor/batch-60,
sonnet/batch-60), so the owner chose these ten fresh ones instead.

Per-file sections below are the forks' own notes (kept verbatim, A packing, ideas, rescues, their measurements).
`COORDINATOR_REVIEW.md` holds the verdicts, the coordinator re-timing and the open calls; where its timing differs from
a fork's, use the coordinator's.

One change was made by the coordinator after the forks finished: the stale `x-meta` descriptions for Magnet Strength and
Fluid Viscosity in `ferrofluid-spikes.json` (fork D's first open call) now describe what the shader does. Parameter ids,
names, defaults and ranges are unchanged.

| File | New ideas | A packing |
|---|---|---|
| gen-relay-psychedelia | satellite bead lace; drop-dome lamp optics | ACES display RGBA (unchanged) |
| iridescent-oil-slick | dewetted windows with retraction rim; capillary rings on the open water | pre-ACES rgb, a = 4 + push (unchanged) |
| gen-cosmic-web-filament | cluster nodes; cold-stream infall | ACES display RGBA (unchanged) |
| volumetric-cloud-nebula | interstellar reddening; blue reflection nebula around the central star | changed: rgb = star-free ACES cloud trail, a = coverage |
| gen-luminescent-silica-diatom-swarm | centric valve ornament; binary fission | ACES display RGBA (unchanged) |
| gen-celestial-quantum-glass-dragonfly | branching wing veins; Fresnel glass membrane | changed: display RGBA, except .a of texels (0..5, 0) = pointer spring |
| ferrofluid-spikes | softbox wrap; magnetic mound | pre-ACES HDR history (unchanged) |
| liquid-warp | Bernoulli surface gloss; refraction caustics | raw velocity.xy, displacement, vorticity (unchanged) |
| liquid_crystal_birefringence | Williams electroconvection rolls; Grandjean–Cano disclinations | ACES display RGBA x vignette; C now decoded to linear |
| gen-topological-phase-weave | ±1/2 defect-pair birth and annihilation; isotropic melt droplets | ACES display RGBA; C now decoded to linear |

---

# NOTES — fork A (gen-relay-psychedelia, iridescent-oil-slick)

All numbers are SwiftShader, 384x224, 40 frames, JSON defaults, audio 0.3/0.2/0.1, pointer centre unless stated. "Moved" =
pixels differing by > 2/255 in any channel. No visual-QA claim. Scratch: `<S>/a/`.

## gen-relay-psychedelia

Kept verbatim: relay chain order; frozen utilities and `finalComposite`; warp levels and curl octave; 6-fold fold; field,
ridge, seam; both palettes; oil level set (0.52), meniscus, lens rim; drag striations; trail smear and feedback weights;
param roles; held-pointer roles; saved params byte-exact. A packing: ACES display RGBA (unchanged). Depth pass-through.

New ideas in the diff (both inside the palette chunk; `// ── Idea n` comments):
- 6 satellite bead lace — `beadLace()`; screen-space staggered lattice (pitch 0.068, turns with the fold spin, ~78 % of
  cells host a bead). Only the centre goes through warp + fold + `oilEdge`, so beads are round with ~1 px soft edges
  whatever the warp does. Cost gate: only pixels with level set in [-0.108, 0.03] pay for it (against no gate: 0 / 3 of
  86016 pixels differ at t=4 / 17). Moves 4.6 % (t=4) / 3.2 % (t=17), meanAbs 0.004 / 0.003, max delta 0.43. Checked by
  eye at 4x (app gamma) at t=4, t=17, held+loud, and at 1024x576.
- 7 drop-dome lamp optics — `dropDome()`; one extra 3-octave tap toward the lamp: caustic crescent far side, shade lamp
  side. Moves 18.2 % (t=4) / 49.3 % (t=17).
`oilCells` now returns vec4 (adds the signed level set), built on the new `oilEdge()`.

Rescues (HEAD proof):
1. `animTime = time * timeScale(mids, treble, LFOs)`: speed grew with run time. One 60 fps frame apart, silent, meanAbs
   HEAD 0.003-0.006 at t=10, up to 0.029 at t=600, 0.063-0.097 at t=3600; NEW 0.002-0.012 over t=10..3600. Bass 0.30 -> 0.34
   at t=600 moved 99.8 % of HEAD pixels (meanAbs 0.064; at t=4: 29 %, 0.006). Now `time + bounded offset`
   (LFO term = integral of HEAD's swing; mids x1.2 s, treble 0.25 s). NEW same bass step at t=600: meanAbs 0.022 (t=4: 0.010).
2. Same class: `sin(time * (2.2 + 0.6*bass))` in pulse and `time * (1 + heat(bass))` in oil convection -> bounded.
3. `fract(hueSlider + drift)`: slider 0, t 2.76 -> 2.80 flashed 99.9 % of the frame (meanAbs 0.183 vs 0.0175 normal);
   NEW 0.029. fract removed (palette is continuous in t).
4. Held pointer: y mirrored for generative present, x not aspect corrected, and the fold origin was offset AFTER the spin so
   it orbited. Measured origin on screen, pointer (0.20,0.20): HEAD (0.45,0.58) / (0.41,0.49) / (0.47,0.34) at t=1/20/45;
   NEW (0.41,0.40) / (0.40,0.39) / (0.41,0.41) = the intended 35 % of the way.

Default look: head vs rescue-only moved 72.6 % (t=4) / 95.6 % (t=17), meanAbs 0.016 / 0.064, meanL .553->.559 / .623->.620 —
this is the animation clock landing on a different phase, same character. head vs final: 79.8 % / 98.2 %, meanAbs
0.029 / 0.082, meanL .553->.546 / .623->.603.
Sliders (0->1, meanAbs): x .069, y .051, z .092, w .017. NaN 0 in all runs incl. held + audio 1.5/1.2/1.0 at t=1800.
Stability with the final beads, one frame apart: meanAbs .002-.011 over t=10/600/3600; at t=601 pixels changing > 0.10
were 67 with beads, 57 without (no popping). The rescue proofs
above were measured before the bead rework; the rescue code is unchanged.
Timing (box load 10-16, 80 rounds): paired-median 1.26 and 1.21 against a HEAD-copy control of 0.99 and 0.92; p25 1.27 /
1.28 vs control 0.98 / 0.95. About 1.2-1.3x, close to the cap; rescue + idea 7 alone measured 1.05-1.06. The first
screen-space version was 1.3-1.4x, hence the gate. No real-GPU timing.

Not changed (noted): feedback mixes ACES display history into linear colour before the second ACES. Decoding it moved at most
0.013 per channel at default (0.033 at Trail 1.0), so left as HEAD. Bead limits: they swell and fade where they sit on the
dish lattice rather than travelling with the dye; where the shed band is wide they form 2-3 loose rows; at 384x224 a bead
is only ~3-5 px across.

## iridescent-oil-slick

Kept verbatim: simplex flow, 5-octave thickness, hex cells / Marangoni ridges / microlenses, 8-wavelength film, finger push +
black film + rim, surfactant fronts, sheen advection, highlight, vignette, ACES fit, param roles, pointer mapping (image
mode). A packing unchanged: rgb pre-ACES display, a = 4 + push. B unused. Depth pass-through.

New ideas:
- 6 dewetted windows + retraction rim — `holeDepth` = broad flow noise (`flowNoise.x`) + surfactant - pointer oil - bass,
  threshold 0.55; in the band around a hole the film follows a retraction profile (660 -> 140 nm, so ordered Newton rings
  ring it); the core is dim blue-grey water (97 % mix, alpha 0.72). Open water: 5.0 % (t=4), 4.7 % (t=17), 1.7 %
  held+loud, 13.4 % with two clicks. Moves 16.3 % / 16.8 %, meanAbs .029 / .026.
- 7 Marangoni-damped capillary rings — only inside windows, crests parallel to the contact line, amplitude 0 at the oil,
  +-14 % of the water colour. Moves 4.7 % / 4.2 %, max delta 0.06 (faint on purpose).
Rejected by eye: rupture from the fine thickness field (scratch slivers, near-black stickers); three plane-wave trains
(white bars / dot lattice). `fbm` is back to HEAD's signature. Checked at 4x (app gamma) at t=4, t=17, held+loud, two
clicks, and at 1024x576.

Rescue (HEAD proof): hue matrix passed row formulae as columns. Grey 0.5 -> (0.75,0.38,0.36) at 0.5 rad, (0.99,0.54,-0.03) at
90 deg, (0.40,1.26,-0.16) at 180 deg. HEAD frame mean RGB at Color Shift 0 / .25 / .5 / .75: (.54,.49,.49) /
(.74,.51,.12) / (.54,.76,.21) / (.39,.74,.50), luma .505->.628. NEW luma .476-.481 across all four, blue stays >= .41.
`transpose()` only. The time term (flowSpeed*0.1 rad/s) used the same matrix, so the default drifted into casts.

Default look CHANGES LOUDLY: rescue-only vs HEAD moved 96.8 % (t=4, meanAbs .040) and 99.7 % (t=17, meanAbs .147; HEAD's
magenta/yellow cast at that time is gone and the slick reads paler). head vs final: meanL .507->.496 / .498->.501, meanA
.998->.980 / .982.
Sliders (0->1, meanAbs): x .115, y .144, z .115, w 0 (HEAD .141 / .159 / .141 / 0) — Color Shift 0 and 1 are the same
2*pi rotation; .25/.5/.75 all differ. Window cores and rim bands do not follow Film Scale or Turbulence. NaN 0, including
held push, two clicks, t=600 loud. Loud bass and the pointer's oil close some windows.
Timing: paired-median 0.92, p25 0.95, HEAD-copy control 1.03 / 1.06 -> ~1.0x.
Aliasing in the dense fringe areas is HEAD's and is unchanged.

## Gates (both files, re-run after the review revision)
precommit 2/2, naga-wasm 2/2, dead sliders PASS (2 defs, 0 new), extraBuffer audit PASS (neither file touches it).
JSON: one sentence appended to each `description`; params, features, x-meta untouched.
Unverified: no real GPU, no app run; held-pointer fix checked only via the harness uniforms.

---

# NOTES — fork B (gen-cosmic-web-filament, volumetric-cloud-nebula)

SwiftShader harness only; no real-GPU or in-app visual QA. Saved `params` byte-exact, only `description` changed in both JSONs.
No new bindings or state. Nothing committed. Numbers below are after the coordinator revision round (voids, held vortex,
nebula edges and star copies).

---

## gen-cosmic-web-filament

A packing: ACES display RGBA (unchanged).

Kept verbatim: warp chain, Apollonian gate, striation, cosmicPalette, quasar junctions, galaxy beads, CMB/SZ backdrop,
lensing galaxies, feedback + channel-offset taps, ACES, four slider roles, click shocks. Walls kept but retuned (see R6).

Ideas (both consume F distances from the same lattice):
- 5 cluster nodes: blue halo + white-hot core where F3−F1 → 0 (§12.2F Soft inverse-square). New `voronoiNodes3D` returns F1..F3
  for the one lookup that used `voronoi3D`.
- 6 cold-stream infall: knots = wavefront of (F3−F1 + t) on the strand ridge; strand dims between knots (no §12.2 row).
- Idea 6 now rides its own lane `smoothstep(5,22,filament*0.6)` (a little wider than the ridge), window 0.10–0.80, gain 1.05.
- Visibility at defaults (768x448, t=4, disable one at a time, harness pixels >8/255 / >25/255): Idea 5 34.1 / 17.6 %,
  Idea 6 14.0 / 7.9 %. Idea 6 travel direction follows from the phase 24·d + 6t; no motion capture was made.

Rescues:
- R1 no web: mask was `smoothstep(-0.1,0.1,-voidSDF)`; HEAD debug dump had structDensity = 0.000 in every pixel at t=4 and 17
  (inverted since bb26e6f1). Sign fixed, strand term replaced by a ridge that the micro-detail modulates (sign flip alone
  saturated, meanL 0.84).
- R6 dark voids (revision): the corrected SDF mask is ≈1 almost everywhere because p.z drifts about 0.3·clock away from its
  shapes, so no fixed threshold on it works over time. Calibrated the F2−F1 thresholds that actually separate void from
  structure: ridge `smoothstep(8,30,filament*0.6)` (F2−F1 below ≈0.07), walls 0.03–0.08 rising, 0.10–0.26 falling (HEAD
  0.05–0.18 / 0.28–0.62), wall gain 0.16+0.2·voidPull → 0.10+0.12·voidPull, strand body gains 0.85 / 0.4 (HEAD 1.0 / 0.55).
- R7 held / click vortex speckle (revision): analytic footprint of the pointer pull fades ridge, wall variation, node and
  stream detail, only while held or shocked (`max(heldF, shock)`; idle frames identical). Mean |laplacian| in the vortex disc
  (held, loud, t=9, 384x224) 210.7 → 82.2 (x1000). What stays there is mostly the lensed background galaxies.
- R2 per-pixel hue confetti: age/metal hashed a continuous distance → smooth fbmDetail / mf / noise3.
- R3 late-time strobing: a drifting point was rotated. Pixels moving >0.1 per 1/60 s: HEAD 52 / 80 / 78 % at t=4/60/600,
  new 21 / 24 / 21 %.
- R4 pointer well, halo and click shocks mirrored: mouse (0.2,0.15) and ripple (0.75,0.2) landed in the lower half at HEAD, now
  at the pointer.
- R5 treble × absolute time: at t=600, treble 0.100 → 0.115 moved 63.3 % of HEAD pixels >0.1; new 0.0 %.

Numbers (384x224, 40 frames): diff vs HEAD (>8/255) 91.7 % t=4, 96.2 % t=17. meanL 0.165 → 0.215, 0.160 → 0.230. Luma stdL
0.107 → 0.225, 0.113 → 0.222. meanA 0.061 → 0.149.
Sliders 0→1 pixels moved: x 92.0, y 88.9, z 92.5, w 73.8 %. vs quiet: bass 88.8, mids 85.2, treble 68.7 %. NaN 0; t=600
renders normally. Per 1/60 s pixels >0.1 at t=4/60/600: 21.4 / 23.9 / 20.7 %. Treble 0.100→0.115 at t=600: 0.0 %.
Timing vs HEAD (192, 30 cycles, two runs): min / p25 0.96 / 1.06 and 0.94 / 0.91 (HEAD-copy control 0.89 / 1.05, 0.96 / 0.91).
Gates 4/4.

Open calls:
- Default look changes loudly (bright strands and nodes on dark voids replace rings + speckle).
- Held, the vortex now reads as a soft collapse glow with faint strands instead of fine detail.
- The void SDF mask stays effectively inert (see R6). Re-centring its input would be a design change and was not made.
- HEAD's display-colour feedback mixed in before ACES (5–8 %) is left as is.

---

## volumetric-cloud-nebula

A packing (changed in revision): rgb = ACES display colour of the star-free cloud trail (C reads it back as history),
a = coverage alpha. writeTexture = that trail plus this frame's star streaks (STAR_GAIN 0.55).

Kept: fbm field, nebulaColor and its index (still HEAD's `field − 0.3` density), 60-step march, orbit camera, echo shell,
absorbing cores, star streaks, silver lining, virga, ion flashes, advected history offset (eased at edges) and
0.82+0.05·flow persistence.

White frame at HEAD (converged meanL 0.955, stdL 0.004; stdL 0.002–0.006 at every slider extreme, 6 frames). Causes:
- N1 silver lining / virga added per step without step opacity → now inside `source`, weighted by `caught` (0.3 / 0.8).
- N2 shader pow(ACES, 0.4545) on top of the engine gamma → removed.
- N3 fbm − 0.3 filled 98 % of the volume → optical density `max(field − 0.57, 0) * 14` (palette index unchanged), EXPOSURE 0.72.
  N1+N2 alone gave a flat grey frame (meanL 0.56, stdL 0.02), and no earlier revision was a good restore target.
- N4 bass × absolute orbit time → bounded angle offset. HEAD: bass +0.1 at t=600 turns the camera 15 rad; new 0.05 rad
  (from the formula; HEAD being white, not rendered). Streak exposure still lengthens with bass.
- N5 long edge bars / combs from the history coordinate leaving the frame (clamp, and my first reflected version): the
  advection offset now eases to zero within 48 px of the edge it samples from, so nothing reads off screen. Fading or dropping
  persistence there was tried and rejected: it left a clearly visible inner frame of un-trailed cloud.
- N6 dotted star copies from the 0.85 trail: stars are no longer written to A; Idea 3's streak is the only streak.
- Old (first revision) vs new, 256x144, 40 frames, t=4/17/60: no ladders or inner frame in the new renders. Mean clipped
  |2nd difference| across the left / right edge bands (x1000): t=4 7.92 / 6.27 → 1.86 / 1.61, t=17 5.06 / 4.81 → 3.56 / 1.38,
  t=60 4.39 / 4.47 → 2.34 / 2.36 (this also reflects the removed star copies; interior fell 4.6–7.3 → 2.5–4.1 at t=4/17).
Cost: `hashX` = first channel of hash3; render with either is bit-identical (max diff 0.0).

Ideas:
- 6 interstellar reddening: per-channel Beer–Lambert, REDDEN (0.5, 1.0, 1.8), applied to deeper gas, sky, stars
  (§12.2F Fresnel/HG/Beer–Lambert row).
- 7 embedded source star: HG (g = 0.55) × soft inverse-square, blue reflection nebula + star core seen through gaps (same HG
  row; Soft inverse-square row).
- Visibility at defaults (256x144, 10 frames, app view, >8/255 / >25/255): Idea 6 55.7 / 0.0 % (t=4), 69.5 / 0.0 % (t=17) —
  a broad warm tint shift, subtle; Idea 7 90.9 / 27.0 % (t=4), 97.7 / 30.5 % (t=17).

Numbers (384x224, 40 frames): diff vs HEAD (>8/255) 100 % at t=4 and 17. meanL 0.955 → 0.159, 0.953 → 0.155. meanA
0.855 → 0.389, 0.872 → 0.244. Sliders 0→1 pixels moved: x 67.2, y 99.7, z 89.1, w 99.9 %. vs quiet: bass 60.7, mids 23.9,
treble 16.6 %. NaN 0; t=600 renders clouds with dark lanes.
Timing vs HEAD (192, 30 cycles, t=4 only): min 1.01, p25 1.03 (HEAD-copy control 1.04 / 0.97).
Gates 4/4.

Open calls:
- Default look changes completely (white → muted brown/violet clouds, blue central glow). Brightness is a judgement:
  EXPOSURE / CLOUD_FLOOR / CLOUD_GAIN are the three knobs.
- Alpha now follows coverage, which changes slot chaining.
- Stars are now single per-frame streaks without persistence; STAR_GAIN sets their brightness.

---

# NOTES — fork C (gen-luminescent-silica-diatom-swarm, gen-celestial-quantum-glass-dragonfly)

All numbers: SwiftShader harness (`agents/mr_wide.mjs`), 384x224 unless said otherwise, defaults, mouse .5,.5, audio .3,.2,.1.
"x% / y%" = pixels moved >2/255 / >12/255. Not run on real hardware or inside the app.

## gen-luminescent-silica-diatom-swarm
Kept: domain repetition, per-cell rotation, Voronoi pore shell, glowing core, ideas 1-5, HEAD camera, pointer light/warp,
click rings, 6% C trail, four param roles, 100-step march. A packing unchanged (ACES display RGBA).

Ideas (no §12.2 formula; idea 7 uses the standard SDF elongation operator):
- 6 centric valve ornament: forking radial costae, areola rows, hyaline centre, marginal knob ring; footprint-faded.
  Off-toggle: t4 37.6% / 22.7%, t17 41.7% / 19.5%.
- 7 binary fission: 45% of cells (hashed) stretch the girdle (gap 0.1 cell, radius -16%), pinch, split the core, show dark
  copulae seams, a dark furrow and amber silica on both new valves. Off-toggle: t4 63.9% / 44.0%, t17 47.0% / 33.4%.

Dark seam (reworked after coordinator review; the earlier camera-offset "fix" did not work and is reverted):
- Diagnosis (debug copy dumping t, step count, hit; reference march of 1500 face-clamped steps), HEAD, density 1, t=4:
  column 192 is 100% miss, all reaching maxD after ~90 steps, reference hits 0% (open channel on the gap plane).
  Columns 194-202 are mostly 100-step exhaustion; at 197 and 202 the reference hits 90% / 86% of the misses.
  Density 0.5: column 192 is 100% miss at maxD after only ~43 steps, reference 0%. Neighbour-cell overshoot is not
  the main cause.
- With the offset camera the seam moved ~10 px right (columns 198-204: 57.5% miss, 54.4% exhausted).
- Fix: a miss with more than 60·k steps is shaded as the silica it was skimming; fog colour goes from deep blue to a
  teal silica scatter between 40·k and 90·k steps. k = density clamped to 0.5..1, rising to 1.6 below density 0.5.
- Measure: share of rows where a column within ±14 px of centre is darker than half its flanks (HEAD → new; in brackets
  new frame's 95th percentile of all other columns), 6 frames, t = 4 / 17 / 60:
  density 1: 100/99/100 → 12/14/9 (12/13/17); density 3: 97/93/93 → 14/17/11 (13/13/18);
  density 0.5: 97/94/95 → 2/1/1 (12/11/13). Horizontal (y=0 plane) seam also falls to baseline at those settings.
  40-frame default render: 15% (t4, p95 14%), 14% (t17, p95 9%).
- Residual: a faint speckled column of far-field texture is visible when zoomed (smoother and flatter at density 0.5).
  Below density 0.5 the fill fades out; at 0.25 the channel remains (68% vs HEAD 76%) as open water. Filling it there
  put fuzzy halos around silhouettes, so it was not done.

Other rescues, proven on HEAD:
- Pointer/click mirrored: ripple at screen (0.75, 0.20 from top) → HEAD brightening centroid (0.76, 0.78); new (0.75, 0.22).
- Girdle sign: `-girdle*0.3` removed silica. Girdle-band pixels were 0.11-0.14% of silica pixels on HEAD, 10.9-12.6%
  with only the sign flipped. Idea 3's band and copulae never rendered before.
- Zero-length `normalize` at the held-pointer pixel guarded.

Numbers: meanL t4 .363→.362, t17 .358→.368; meanA .514→.532 / .515→.537; vs HEAD t4 90.2% / 70.7%, t17 89.2% / 66.2%.
vs HEAD >2/255: held t9 98.2%, (3,4,2.2,2.5, loud, held) t17 89.5%, t600 86.6%; nan 0.
Sweeps min→max: density 100%, biolum 94.1%, refraction 95.5%, audio 97.0%.
Timing new/HEAD (192², 14 cycles; density 1 at t4 and t15, density 0.5 at t4): min 0.86-1.15, p25 0.97-1.02
(HEAD-copy control min 0.84-1.21, p25 0.93-1.04).

## gen-celestial-quantum-glass-dragonfly
Kept: wing/body SDF shape, 90-degree counter-stroke, tail, vortex warp, camera, fog march, Cauchy film, caustic core,
compound eye, decoherence, pterostigma/nodus, ocelli, muscle striations, 6% trail, spring ω 8.5, bank 0.35, param roles.
A packing: display RGBA except `.a` of texels (0..5,0): sentinel 7, position, velocity, fract(time). No extraBuffer writes.

Ideas:
- 8 reticulate venation in wing-local coordinates (longitudinal veins + Voronoi F2-F1 cells, density from Fractal Density,
  footprint-faded). Off-toggle: t4 7.1% / 3.7%, t17 7.9% / 5.0% (wings are a small part of the frame).
- 9 Fresnel–Schlick glass membrane (§12.2F): F0 from Refraction Index, cells transmit the fog colour (0.92·(1−F)).
  Off-toggle: t4 5.1% / 2.1%, t17 5.4% / 2.3%. The subtlest of the four ideas.

Rescues, proven on HEAD:
- Spring/bank dead (extraBuffer zeroed each frame): HEAD vs bank=0 copy under a moving pointer 0.00%; new 27.2%.
  With 16-bit A (`A16=1`) vs 32-bit: 0.11%.
- Phase jumps: t≈600, bass .30 vs .31: HEAD 22.7% / 19.2%, silhouette XOR 7092 of 13732 hit px; new 14.2% / 4.2%, XOR 180
  of 16407. At audio 0 the stroke phase equals HEAD's (by construction).
- Pointer mirrored: new render puts the warp phantom beside the pointer in app view (HEAD: reflected).
- Fractal Density dead: 1 vs 8 moved 0.08% on HEAD; new 4.1% (sweep at 256x144: 3.2%).

Numbers: meanL t4 .267→.257, t17 .272→.284; meanA .184→.177 / .170→.197; vs HEAD 13.6% / 11.6% and 15.5% / 12.1%.
Exercised (3.5,6,2.5,4; mouse .2,.7 down; audio .9,.7,.6): vs HEAD >2/255: 91.4% (t4), 91.0% (t17), 21.0% at defaults t=600 (pointer + phase fixes).
Sweeps: wing freq 66.1%, fractal 3.2%, refraction 7.5%, glow 11.9%; nan 0.
Timing new/HEAD: min 1.13 / 0.86, p25 1.03 / 1.02 (control min 0.99 / 1.03, p25 1.14 / 1.03).

## Gates
Both files: precommit gate, naga-wasm, audit_dead_sliders, audit:extrabuffer pass. JSON: description append only; params
identical to HEAD. `reports/wgsl_precommit_report.json` rewritten by gate runs, left alone.

## Open calls
- Diatom: the seam fix paints skimming rays as surfaces and brightens the far field (HEAD showed deep blue there);
  the girdle fix, ornament and fission also change the default look.
- Diatom: dark channel still present at density 0.25 (open water).
- Diatom: amber new-valve colour is a new warm accent in a cyan scene.
- Diatom: writes depth = 1 − t/maxD (near = 1, opposite the app's 0 = near). Unchanged.
- Dragonfly (unchanged HEAD design): vortex at centre pointer inflates the head into a disc with a gold phantom nearby;
  abdomen taper is inverted (thickest at the tip, end cap faces camera).
- Dragonfly spring restarts on the pointer if another slot overwrites C; multi-slot behaviour not tested.

---

# NOTES — fork D (ferrofluid-spikes, liquid-warp), 2026-11-30

SwiftShader renders only; no visual-QA claim. "px" = share of left-panel pixels differing by more than 2 / 16 levels.

## ferrofluid-spikes
New ideas (neither claims a §12.2 row):
- Idea 3 softbox wrap: mirror direction into two strip softboxes on the file's key and fill directions, F_Schlick weighted;
  Highlight Sharpness narrows them. Alone: 5.36 / 3.67 % (384x224), 5.97 / 4.23 % (768x432).
- Idea 4 magnetic mound: analytic slope of a Gaussian dome (radius .17, height .065 x Magnet Strength) added to the normal.
  Alone: 13.45 / 5.39 % (384x224), 13.30 / 5.61 % (768x432).

Rescues, each proven on HEAD:
- Sheen overflow: NdotH < -0.001 gave a positive exponent (debug render: sheen > 1 exactly there; 100 NaN px). White dashes
  with black holes, and white crescents on click rings. Default picture CHANGES: rescue-only vs HEAD 10.27 / 5.72 %, meanL .020 -> .016.
- Dead spring in extraBuffer[133..138] removed (pixel-identical: zeroed every frame).
- plasmaBuffer[1..8] bands were dead (HEAD FFT 0 vs .8: 0.00 %); now FFT bins, interpolated across 8 columns (13.51 / 8.05 %).
- Audio multiplied absolute time. +0.01 bass / mids / treble at t=600 moved HEAD 6.11 / 4.95 / 2.79 % of px, now 0.44 / 0.00 / 0.00 %.
  Phases equal HEAD at zero audio; audio still drives amplitudes.

Defaults, t=4, 384x224: HEAD vs NEW 15.55 / 8.56 %, meanL .020 -> .021, meanA .53 -> .53.
Sliders min->max, % px >2 (HEAD): p1 27.18 (22.31), p2 14.34 (11.91), p3 10.11 (8.23), p4 27.24 (25.91).
Timing 5 rounds, 256: p25 ratio median 1.11x (paired 1.11x; HEAD-copy control 1.07x). Gates 4/4.
400 frames, loud + viscous: raw output finite, no NaN. A packing unchanged (pre-ACES HDR history RGBA). Params byte-exact.
JSON: removed the false "bounded magnet inertia" phrase and "spring-interaction" feature; appended one sentence.

Open calls (HEAD behaviour, not changed):
- x-meta param descriptions are stale (viscosity "magnet spring" never ran; bass no longer drives eruption speed). Additive-only
  rule, so left for the coordinator.
- Output is premultiplied by alpha (~.53) and the present blit ignores alpha, so the display is about half as bright.
- Depth writes spikes as larger values (far, under 0 = near).
- Normal strength falls with resolution (eps = 1.3/res.y, difference not divided by eps): spikes flatten at high res. The mound
  is resolution independent.
- Mottled backdrop comes from the noise-based "AO".

## liquid-warp
Rescue (proven on HEAD, zero audio, defaults, 384x224): median |v| .0017 (f1) -> .175 (f20) -> 3.6e7 (f60) -> 9e25 (f150);
by f300 the state is NaN and the frame is black (meanL 0). Broken since 978a8b3c; the one stable older version is a different
pointer-only effect, so nothing to restore. THE DEFAULT PICTURE CHANGES COMPLETELY after the first second.
- Principal stretch lengthens the sampling displacement (x4 reach) instead of multiplying stored velocity.
- Forcing injected against the .965 retention (currents 12, pointer 12, bass rotation 6, click rings .5); loaded velocity
  clamped to +-.12 (also guards a foreign C).
- Strain stencil constant on screen (res.y/128 texels); vorticity / anisotropy display gains re-fitted.
- Quintic value-noise fade (cubic drew boxes once strain was visible); thread gate (weak anisotropy broke them into dots);
  solid core (.05) on the bass rotation, which pinched a star at screen centre.
- plasmaBuffer[1,4,7] -> FFT bins (the "per-band-fft" tag is now true).

New ideas (neither claims a §12.2 row; Idea 3 replaced vorticity confinement, see briefs):
- Idea 3 Bernoulli surface gloss: relief eta ~ -|v|^2 from the four stored taps, upper-left glint plus soft shading.
- Idea 4 refraction caustics: brightness x clamp(|det F|^-2, .65, 1.6).

State (256x144; HEAD ran away on these):
- Defaults, frames 60 / 150 / 300 / 600: median |v| .0142 / .0133 / .0128 / .0124, max .025 / .024 / .022 / .022, no NaN.
- Held + ripples, zero audio, f400: median .0083, max .031. Start at t=600: median .0125.
- Foreign C = (1,1,1,1): f1 .161 (clamped) -> f20 .042 -> f100 .014.
- All sliders 1 + audio 1 + held, 900 frames: no NaN, median .04, max .12 (at the clamp); picture heavily distorted.
- Frames looked at: no blow-up, drift or accumulating speckle. 768 and 1024 wide look like 384.

Defaults, t=4, 384x224: HEAD vs NEW 99.98 / 96.43 % (HEAD already diverged), meanL .514 -> .470, meanA .999 -> .934.
Alone at defaults (384x224, f150): Idea 3 86.52 / 12.05 %, Idea 4 81.38 / 15.06 %, Idea 1 threads .76 / .31 %, Idea 2 eye 1.49 / .71 %.
Sliders min->max (px >2 / >16): p1 56.30 / 10.99, p2 97.09 / 45.03, p3 17.88 / 3.42, p4 62.43 / 24.51.
FFT bins 0 vs 1: 94.58 / 31.05 % (the flow field differs).
Timing 6 rounds, 256: p25 ratio median 1.08x (paired 1.09x; HEAD-copy control 0.99x). HEAD side runs on a diverging state.
Gates 4/4. A packing unchanged (raw velocity.xy, displacement, vorticity-visual; never tone-mapped). Params byte-exact.

Open calls:
- Idea 1 gate smoothstep(.18,.45) on anisotropy is a change to a named idea: HEAD's formula (footprint 7.0 %) paints dot speckle
  over the whole frame once the state is stable; gated it survives only on strongly stretched fluid (.76 %).
- Held pointer is a small local vortex (HEAD envelope radius ~.05); 10 % of px differ from not held.
- Thin ring outlines come from HEAD's depth-edge damping on the harness's synthetic depth discontinuities.

---

# NOTES — fork E (liquid_crystal_birefringence, gen-topological-phase-weave)

All numbers are SwiftShader, 384x224, 40 frames, JSON defaults, audio 0.3/0.2/0.1, pointer centre and up unless stated.
"Changed" = pixels differing by > 6/255 in any channel. No real-GPU or in-app visual QA. Scratch: `<S>/e/`.
Saved `params` and `x-meta` unchanged; no new bindings, state or ids. Nothing committed.

## liquid_crystal_birefringence

Kept: slider roles; `rotatePolarization` Mueller form; 650/530/460 nm retardation; Newton hue mix; Malus analyser;
isogyres and melatope rings; e-ray walk-off; asymmetric Frederiks lag through C; click voltage fronts; vignette; depth.
A packing: ACES display RGBA x vignette (unchanged); C is now decoded to linear (vignette divide, exact ACES inverse).

New ideas (`// ── Idea n` comments):
- 5 Williams electroconvection rolls — onset on the file's `effectiveVoltage`, pitch follows Cell Thickness, rolls lens the
  photo and leave focal lines; far above onset they break into milky dynamic scattering. Moves 5.8 % at defaults (around
  the pointer, meanAbs 0.8); spreads over the frame from Voltage ~0.3 and under clicks.
- 6 Grandjean-Cano disclinations — twist terraces toward half-turns; thin dark line with a bright flank where the zone
  jumps. Follows a slow twist (no audio-rate wobble or click fronts). Moves 66.6 % (meanAbs 9.0).

Rescues (HEAD proof):
- R1 ACES history fed back as linear: silent static frame meanL 0.356 / 0.545 / 0.546 at 3 / 40 / 200 frames (1 frame
  0.199 -> 200 frames 0.548 at another setting): grey wash with posterised magenta/yellow blobs. NEW 40 = 200 frames (0.331).
- R2 pointer spring in extraBuffer[133..134] is zeroed each frame and written by pixel (0,0) while others read it: with
  history removed HEAD shows hard 16x16 tiles. Now reads the live pointer.
- R3 fringes read plasmaBuffer[1..8] (never written). Now 8 bands of FFT slots 6..85. FFT 0 -> 0.7: HEAD 5.1 % (race
  noise), NEW 51.7 % with visible rings.
- R4 two seams left of the pointer (half-angle director and held analyser lerped across the atan2 cut). Doubled-angle blend;
  blend of the two transmissions.
- R5 negative linear colour into ACES (~122 px at defaults, frame 3) -> clamped. R6 alpha up to 1.21 -> clamped.
  R7 `pow(negative, 2.0)` in the isogyre -> product.

Default look: LOUD change. HEAD vs NEW 100 % changed, meanAbs 49.9, meanL 0.539 -> 0.351 (mostly R1: the photo is visible
again, as in the pre-wash revision fe7193f5^, meanL 0.22). The engine's gamma 1/2.2 present makes both brighter in app.
Sliders (min vs max): thickness 100 %, twist 82 %, birefringence 100 %, voltage 99.9 %. NaN 0 (defaults, t=600, high
voltage + bass, twist 0/1, held, corner held, click ripple).
Timing (SRC=img, 256, 160 cycles, 2 runs): min 1.10/1.10 (HEAD-copy control 0.86/0.87), p25 1.21/1.18 (0.93/1.00),
paired-median 1.22/1.21 (0.94/0.98). About 1.2x.
Not changed: `length(schlierenTexture())` is always 1, so the "schlieren overlay" is a constant blue lift.
JSON: description appended; dropped the now-false `spring-damper-pointer` feature.

## gen-topological-phase-weave

Kept: 8-defect orbit layout and charges; Frank anisotropy; LIC kernel; order-parameter coherence; glyphs; splay/bend tint;
iridescent map; slider roles. A packing: ACES display RGBA (unchanged); C decoded to linear before the trail mix.

New ideas:
- 6 Kibble-Zurek pairs — two +-1/2 pairs on 11 s cycles: born together, separate, close as sqrt(t_a - t), annihilate with
  a flash ring. Moves 77.7 % (t=4) / 84.9 % (t=17). Frame-to-frame change across birth and death (20.1-22.5/255) is close to
  an ordinary frame pair (19.5): no visible pop.
- 7 isotropic-nematic coexistence — REVISED after coordinator review (v1: noise-threshold blobs, flat fill, broad halo,
  merged over the centre; rejected). Now one small droplet per cell of a warped drifting lattice, periphery only, each
  nucleating, growing and shrinking on R ~ sqrt(t_end - t) over 9-16 s; the weave inside is lensed and fades to extinction;
  hair-thin meniscus; tangential anchoring; bass and the held field shrink them. Coverage at defaults 5.2-10.2 % over
  t=4..600 (mean ~7.4 %), central half-frame <= 1.1 %. Moves 13.5 % (t=4) / 16.2 % (t=17). Checked 4x crops at t=4/17/60
  and held+loud (mostly re-ordered away there) and a six-frame life strip of one droplet.

Rescues (HEAD proof):
- R1 `mix(perturbAngle, atan2(...), w)`: hard rectangular seams round the pointer at defaults (3x crop). Doubled-angle blend.
- R2 straight edge at the nearest-defect bisector (glyph/glow tint switch): both fade out there.
- R3 held pointer at (0.15, 0.20) made its defect at (0.15, 0.80) on screen (generative present is y-up). Now 1 - mouse.y.
- R4 mids x absolute time: mids 0.20 -> 0.23 changed HEAD 82.7 % / meanAbs 21 at t=4 and 87.3 % / 62 at t=600; NEW 15.9 and
  13.0 (no growth with run time). mids is now a bounded phase offset; audio 0 matches HEAD's orbit.
- R5 negative blue before ACES -> clamp; trail mixed ACES display colour into linear light -> decoded (meanL 0.328 -> 0.314,
  measured before the droplet revision).

SwiftShader quirk (verified with a probe): `atan2(-0.0, positive)` returns pi. A zero-weight nematic blend hits it and
tears the whole frame; `nematicBlend` early-outs and `pairTerm` biases the numerator. Real GPUs not checked.

Default look: HEAD vs NEW 89.8 % (t=4) / 92.1 % (t=17), meanAbs 48 / 60 (fine speckle, so small shifts flip pixels),
meanL 0.345 -> 0.316 / 0.352 -> 0.319 (droplets ~0.013-0.015, trail decode ~0.014). Same character.
Sliders (min vs max): density 89 %, mobility 89 %, perturbation 93 %, saturation 83 %. NaN 0 incl. all-max, all-min,
held, corner pointer, t=600. mids .20 -> .23: 16.0 (t=4) / 13.7 (t=600).
Noted, not changed: treble scales the LIC noise frequency, so treble changes re-seed the speckle.
Timing of the revised version (256, 100 cycles, 4 runs, box load 6-10): paired-median 1.23/1.21/1.27/1.26 (HEAD-copy
control 0.97/0.99/1.07/0.99), p25 1.34/1.24/1.23/1.25 (control 1.01/0.97/1.02/1.02), min 1.43/1.13/1.18/1.17.
About 1.25x; the same as the blob version.
JSON: description appended only.

Gates (both files, final): precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. They regenerated
`reports/*`; left for the coordinator.
