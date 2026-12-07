# Coordinator review — opus/cload-sweep-4 (LIST rows 71–93, files 61–80 of 267)

Rows 72 (quantum-foam-pass1), 83 (sph-fluid-force) and 87 (anisotropic-kuwahara) were excluded when the list was frozen, so this chunk has 20 files. Rows 91–93 were missed in the first pass and added later (forks f10 and f11, on top of a merge of origin/main 74a15b1); see "Extras" at the end.

**Method.** This is the same review as chunks 2 and 3. Every file was rendered at HEAD and at NEW (SwiftShader, 256²) with `agents/mr_render.mjs`, at the saved defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1:
- frames 40 vs 39 at a 0.1 s step;
- frame 1 with zero C;
- a magenta foreign seed in C at frame 3;
- T0 = 600 with loud audio (1,1,1) and mouse down.

Where the stock harness can't exercise the read, flagged files were also checked with the read isolated (NOFB=1 keeps C zero), at a 60 fps step and a 10 fps step, using the forks' harness copies (moving disc, steps, beats). Where seeded frame 3 differed from zero-C frame 1 (citadel, mycelium, origami), NEW was rendered at frame 3 with and without the seed: 0.0% difference in all three. The gap is each read warming up, not latching.

**Timing.** All 17 files were re-timed after the review, on a quiet box, with `agents/mr_ab_sweep.mjs`: interleaved, 10 rounds × 4 frames, paired median vs HEAD, with a byte-identical HEAD copy as the noise control. The control read 0.95–1.08.

## Verdicts

| # | file | C-read idea | other idea | rescue | verdict |
|---|---|---|---|---|---|
| 71 | radial-rgb | shift-element glide: the decentred lens axis eases to the pointer and back in real time (τ 0.12 s); A = state, never colour | Petzval field curvature | none | PASS. Invisible with a still pointer (open call 3) |
| 73 | gen-neuro-kinetic-bloom | afterdepolarisation glow: a fired node keeps a fading teal afterpotential, real-time 0.3 s, deficit only, same-surface gate | Schwann cell nuclei | none | PASS (weak at defaults: 0.6% px) |
| 74 | gen-sentient-bismuth-hypercrystal | fresh-cleave oxidation: newly exposed crystal starts silver and blooms back to rainbow; A.a is a real-time oxide birth clock | synaptic ledge pulse | none | PASS |
| 75 | anamorphic-flare | sensor image lag: the flare energy's deficit lingers as a faint streak (A.a holds the flare energy only) | veiling-glare black lift | none | PASS |
| 76 | hex-lens | viscoelastic lenslet relaxation: the pointer's bulge is held per cell and sinks back | Shack-Hartmann spot field | none | PASS. Per-frame decay (open call 1) |
| 77 | gen-ethereal-neon-bismuth-origami | neon crease persistence: a fold that turns away leaves a fading violet crease line, deficit only | mountain/valley fold colouring | **coordinator: real-time fade** | PASS after fix |
| 78 | tone-histogram-apply | light/dark adaptation lag: exposure chased in log space with real-time τ (0.15 s up, 0.6 s down); one texel read per workgroup | film-shoulder highlight desaturation | none | PASS (cut tests by fork f4) |
| 79 | temporal-rgb-ghost | target burn-in: a highlight held for seconds leaves a dark imprint that recovers in real time | image-orthicon dark halo | **coordinator: halo 4 → 2 taps (cost)** | PASS after fix |
| 80 | anisotropic-kuwahara-nlm | wet-paint stroke relaxation: cursor-swirled strokes relax back instead of snapping | canvas tooth through thin paint | none | PASS. Per-frame decay (open call 1) |
| 81 | gen-bismuth-citadel-crystal | torch tempering: the cursor torch's exposure is held per surface point by exact camera reprojection, decays in real time and thickens the oxide film | hopper growth striations | none | PASS |
| 82 | temporal-feedback-zoom-tracer | monitor phosphor persistence: an unwarped same-pixel hold, gated by luma (the ring already holds the presented output) | refresh hum bar | none | PASS. Cost 1.24/1.10 here (fork measured 1.31 at 384) |
| 84 | gen-molten-planetary-core | quench cooling of re-sealed cracks and plume heads; deficit only, on writeTexture | geodynamo dipole field lines | none | PASS. Read needs beats (0.7% / 38% px at 60 / 10 fps on a beat envelope) |
| 85 | audio-voronoi-displacement | elastic dome hysteresis: domes inflate at once on bass and relax in real time | lens caustic | fork: real-time decay | PASS |
| 86 | temporal-decay-multiresolution | recursive ultra band: an IIR ultra-slow luma that remembers past the 7-frame ring (fast rise, real-time fall) | retinal afterimage | fork: asymmetric rise/fall | PASS. 0% on a still frame by design |
| 88 | volumetric-depth-zoom | focal-scan sonar echoes: per-pixel age since the swept focal plane crossed it, sub-frame exact and real-time; two ghost contours trail the scan | depth-of-field dust motes | fork: two earlier designs | PASS (see note) |
| 89 | gen-symbiotic-cyber-mycelium | cytoplasmic afterglow: packet excitation held on the fibre by reprojection with a depth gate, real-time decay | clamp connections | none | PASS |
| 90 | pixel-sort-glitch | sticky threshold release: spans that leave the interval keep sorting and relax back | hue-keyed sort lines | none | PASS. Per-frame decay; needs motion (open calls 1, 3) |

## Coordinator fixes

### gen-ethereal-neon-bismuth-origami

**Problem.** The crease hold decayed ×0.8 per frame. At a 10 fps step the isolated read covered 37.5% of pixels (against 5.0% at 60 fps): about six stepped ghost copies of each crease line.

**Fix.** A frame clock goes in A.b (A.rg keeps the trail-free colour; nothing else reads this A). The hold decays as exp(−dt / 0.12 s). τ = 0.0747 s (the exact ×0.8 at 60 fps) left nothing at 10 fps, because one step decays to 0.26, which is below the trail threshold.

**Result.**
- Isolated read: 8.7% at 60 fps and 10.1% at 10 fps, with meanL flat (0.730 → 0.729 and 0.734 → 0.733).
- Foreign seed: 0.0%. T600 loud: no NaN.
- Cost: 1.04 / 1.05.

### temporal-rgb-ghost

**Problem.** The cost was 1.33 at 256² and 1.36 at 384², over the ~1.3x budget. The orthicon halo's 4 live ring taps were the main extra cost.

**Fix.** The halo now uses 2 opposite-diagonal taps.

**Result.**
- Cost: 1.24 / 1.24 (control 1.00 / 1.04).
- The halo is still visible: 1.2% px at defaults, against 1.6% with 4 taps.
- The burn-in read is unchanged: 6.9% px isolated at 10 fps on fork f4's moving disc (the fork measured 6.6–10.4%).

## Notes on specific files

- **volumetric-depth-zoom, N vs N−1.** The fork's harness showed 58% (against HEAD's 8.7%). The echo bands move with the focal sweep, which already moves every frame. They are wide on the synthetic gentle depth ramp. The age is sub-frame exact and real-time, so the band is continuous at any frame rate and never one stripe per frame. Not a strobe.
- **temporal-feedback-zoom-tracer.** HEAD vs NEW is 30.5% px with meanL 0.374 → 0.356. Almost all of it is the hum bar (Idea 10), which only darkens. The phosphor read alone is 0.0% on a static frame.
- **anamorphic-flare and tone-histogram-apply.** The frame-1 differences equal the frame-40 differences: the new non-read ideas (veiling glare, film shoulder) are there from frame 1. Both reads are inert on a still frame by design and were exercised by the forks with moving and stepped sources.
- **gen-sentient-bismuth-hypercrystal.** A seed of exactly −44.95 ("all background last frame") flashes the whole crystal silver for about 0.9 s. That is a cleave the seed asks for, not a zero-C start. A zero C reads as fully oxidised, which is HEAD's look.

## Timing (paired median vs HEAD; columns are HEAD, HEAD-copy, NEW)

| file | 256² | 384² |
|---|---|---|
| radial-rgb | 1.00 1.02 1.17 | 1.00 1.00 1.20 |
| gen-neuro-kinetic-bloom | 1.00 1.02 1.06 | 1.00 0.97 1.01 |
| gen-sentient-bismuth-hypercrystal | 1.00 1.02 0.90 | 1.00 1.01 0.92 |
| anamorphic-flare | 1.00 1.04 1.10 | 1.00 0.95 1.11 |
| hex-lens | 1.00 1.01 1.19 | 1.00 0.97 1.04 |
| gen-ethereal-neon-bismuth-origami | 1.00 0.96 1.04 | 1.00 1.03 1.05 |
| tone-histogram-apply | 1.00 0.98 1.04 | 1.00 1.00 1.02 |
| temporal-rgb-ghost (after fix) | 1.00 1.00 1.24 | 1.00 1.04 1.24 |
| anisotropic-kuwahara-nlm | 1.00 0.96 1.01 | 1.00 1.02 0.93 |
| gen-bismuth-citadel-crystal | 1.00 1.01 0.98 | 1.00 0.98 0.97 |
| temporal-feedback-zoom-tracer | 1.00 1.04 1.24 | 1.00 1.00 1.10 |
| gen-molten-planetary-core | 1.00 1.02 1.08 | 1.00 1.01 1.09 |
| audio-voronoi-displacement | 1.00 1.03 1.12 | 1.00 0.98 1.14 |
| temporal-decay-multiresolution | 1.00 1.01 1.17 | 1.00 1.00 1.15 |
| volumetric-depth-zoom | 1.00 1.04 1.23 | 1.00 0.96 1.24 |
| gen-symbiotic-cyber-mycelium | 1.00 1.02 0.96 | 1.00 1.01 0.97 |
| pixel-sort-glitch | 1.00 0.98 1.07 | 1.00 1.00 1.08 |

All files are at or below 1.24. Before the fix, temporal-rgb-ghost measured 1.33 / 1.36.

## Review measurements (HEAD vs NEW, 256²)

Each pixel figure is the share of pixels that differ by more than 4/255.

| file | @40 | N-1 vs N (HEAD → NEW) | frame 1 | foreign seed f3 | T600 loud meanL (HEAD → NEW) |
|---|---|---|---|---|---|
| radial-rgb | 0.0% | 0.0 → 0.0 | 0.0% | 0.0% | 0.54 → 0.54 (NaN 0) |
| gen-neuro-kinetic-bloom | 0.6% | 54.0 → 54.0 | 0.0% | 0.0% | 0.204 → 0.206 (NaN 0) |
| gen-sentient-bismuth-hypercrystal | 4.0% | 76.9 → 77.2 | 1.5% | 2.7% | 0.404 → 0.406 (NaN 0) |
| anamorphic-flare | 12.1% | 0.0 → 0.0 | 12.1% | 12.1% | 0.627 → 0.633 (NaN 0) |
| hex-lens | 2.3% | 19.9 → 19.9 | 2.3% | 2.3% | 0.402 → 0.403 (NaN 0) |
| gen-ethereal-neon-bismuth-origami (fixed) | 16.4% | 62.3 → 67.3 | 1.6% | 6.6% | 0.725 → 0.724 (NaN 0) |
| tone-histogram-apply | 29.0% | 0.0 → 0.0 | 29.0% | 29.0% | 0.455 → 0.457 (NaN 0) |
| temporal-rgb-ghost (fixed) | 1.2% | 0.0 → 0.0 | 1.2% | 1.2% | 0.504 → 0.503 (NaN 0) |
| anisotropic-kuwahara-nlm | 19.1% | 50.7 → 50.6 | 19.0% | 19.0% | 0.409 → 0.409 (NaN 0) |
| gen-bismuth-citadel-crystal | 19.4% | 94.6 → 95.0 | 0.0% | 7.1% | 0.199 → 0.196 (NaN 0) |
| temporal-feedback-zoom-tracer | 30.5% | 86.8 → 87.5 | 34.0% | 33.9% | 0.375 → 0.357 (NaN 0) |
| gen-molten-planetary-core | 5.4% | 1.8 → 1.8 | 5.4% | 5.4% | 0.33 → 0.336 (NaN 0) |
| audio-voronoi-displacement | 20.9% | 16.2 → 17.0 | 21.1% | 21.2% | 0.627 → 0.639 (NaN 0) |
| temporal-decay-multiresolution | 0.0% | 0.0 → 0.0 | 0.0% | 0.0% | 0.508 → 0.508 (NaN 0) |
| volumetric-depth-zoom | 14.8% | 97.2 → 97.5 | 5.1% | 6.8% | 0.602 → 0.608 (NaN 0) |
| gen-symbiotic-cyber-mycelium | 12.7% | 92.2 → 92.9 | 1.5% | 13.5% | 0.796 → 0.796 (NaN 0) |
| pixel-sort-glitch | 1.8% | 0.0 → 0.0 | 1.8% | 1.8% | 0.521 → 0.522 (NaN 0) |

Seed vs no-seed at frame 3 (NEW): 0.0% for origami, citadel and mycelium.

## Open calls (not fixed here, per LAW)

1. **Frame-rate-dependent decay.** These files still use per-frame holds:
   - hex-lens (×0.95);
   - anisotropic-kuwahara-nlm (×0.8);
   - pixel-sort-glitch (×0.9);
   - temporal-feedback-zoom-tracer (phosphor);
   - gen-molten-planetary-core (×0.93).
   The tracer and the core have no free A channel for a clock. At 10 fps their tails last about 1.5 s, against 0.25 s at 60 fps. Every other file in this chunk decays in real time.
2. **Cost near the ceiling:** temporal-feedback-zoom-tracer (fork 1.31 at 384, coordinator 1.10), temporal-rgb-ghost 1.24, volumetric-depth-zoom 1.24.
3. **Invisible at defaults, by design (needs motion, audio or a cut):**
   - radial-rgb: needs a press or drag;
   - hex-lens and kuwahara: need pointer motion;
   - pixel-sort-glitch: needs interval motion;
   - tone-histogram-apply: needs a cut;
   - temporal-decay-multiresolution: needs flicker;
   - gen-molten-planetary-core: needs beats;
   - temporal-rgb-ghost burn-in: needs a held, then moving, highlight.
4. **temporal-decay-multiresolution:** the afterimage tint is faint, and with sliders at 1,1,0,0 and flicker, meanL is 0.596 against HEAD's 0.557.
5. **New A conventions, each documented in its header. Nothing else reads these A textures:**
   - radial-rgb: A = lens axis state;
   - origami: A.b = frame clock;
   - temporal-rgb-ghost: A = burn field;
   - volumetric-depth-zoom: A = scan age and clock;
   - audio-voronoi-displacement and temporal-decay-multiresolution: A.b = clock.
6. **HEAD behaviour, unchanged:**
   - origami: double tone map (ACES+gamma, then ACES again);
   - gen-neuro-kinetic-bloom: double gamma, and can start inside tissue;
   - citadel: the world mouse light is effectively dead at defaults, and `time*speed` jumps when the slider moves;
   - volumetric-depth-zoom: the header names a "PASS 1 of 2 → parallax-glow-compositor" with no registry entry;
   - gen-symbiotic-cyber-mycelium: bass changes the lattice density but not cellSpaceEye, so the geometry jumps with bass;
   - gen-sentient-bismuth-hypercrystal: the "TAA" reads readTexture, not history.
7. **Stale thumbnails** for all 17 files: `npm run thumbs:generate -- --stale`.

## Extras — rows 91–93 (added after the first review)

Reviewed with the same method; HEAD is origin/main 74a15b1 (ink-dispersion-guided includes cursor/batch-71's 2026-12-06 upgrade, kept verbatim).

| # | file | C-read idea | other idea | rescue | verdict |
|---|---|---|---|---|---|
| 91 | gen-radiant-chrono-glass-nautilus | plasma recombination afterglow: held glow in A (state), real-time τ 0.12 s, deficit drawn violet-blue after ACES | pallet-drop plasma surge (replaces a planned tooth-tip flash that could not show at defaults) | none | PASS |
| 92 | ink-dispersion-guided | wet-ink dry-down: newly laid ink is darker and glossy, wetness dries in real time (τ 0.45 s); A = (coverage, wetness, clock, tag) | dot gain | none | PASS. 0% on a still photo by design (needs a changing picture) |
| 93 | scan-distort-gpt52 | P22 phosphor decay of torn lines: per-channel real-time hold (τ 0.2/0.15/0.06 s) of the pre-scanline picture, thresholded deficit as a warm tint | beam-current spot growth | fork: first version too weak (0.8% px) | PASS |

| file | @40 | N-1 vs N (HEAD → NEW) | frame 1 | foreign seed f3 | T600 loud meanL (HEAD → NEW) | timing 256² | timing 384² |
|---|---|---|---|---|---|---|---|
| gen-radiant-chrono-glass-nautilus | 42.8% (landing frame) | 99.5 → 99.5 | 0.0% | 24.1% | 0.441 → 0.448 | 1.00 1.01 1.01 | 1.00 1.04 0.99 |
| ink-dispersion-guided | 35.8% (dot gain) | 0.0 → 0.0 | 35.8% | 35.8% | 0.385 → 0.375 | 1.00 1.03 1.08 | 1.00 1.01 1.03 |
| scan-distort-gpt52 | 13.9% | 85.0 → 84.8 | 12.8% | 13.9% | 0.604 → 0.601 | 1.00 1.02 1.12 | 1.00 0.99 1.11 |

- The nautilus's seeded frame 3 vs NEW frame 3 without the seed: 0.0% (the gap is the afterglow warming up, not latching).
- Fork-measured isolated reads: nautilus 15.0% / 14.2% px at 60 / 10 fps; ink 4.1% / 1.2% with a moving disc; scan-distort 2.2% / 1.5%.
- Gates for the extras: rg 3/3 ≥1, precommit 3/3, naga-wasm 3/3, dead sliders and extraBuffer PASS, verify:shaders:fix 11/11, 3 ledger entries.
- Open calls (HEAD behaviour): the nautilus's septum colouring is never the nearest surface at defaults (dead), and its ticks are time-locked, so landing frames dominate diffs; scan-distort-gpt52 has a double gamma (toSrgb after ACES, then the present blit) and its 1000+ line raster aliases at small sizes. Stale thumbnails for these three too.
