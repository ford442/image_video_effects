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
