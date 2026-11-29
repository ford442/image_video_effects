# NOTES — fork A (gen-cyber-organic-void-mycelium-pulsar, gen-radiant-quantum-crystalline-forge)

SwiftShader only. No real-GPU visual QA. Scratch: `<scratch>/a/`. Briefs: `BRIEFS-forkA.md`.
Measurements: see the block at the end.

## gen-cyber-organic-void-mycelium-pulsar
Kept verbatim: cell repetition, twist, three tubes + node + anastomosis + root fans + sine displacement, `sporePulse`,
electroplaque rings (now brighter in a firing cell), obsidian + Fresnel sheen, Rayleigh fog, camera path, march, 4 slider
roles, ACES, depth, saved params. A packing: ACES display RGBA, C unread.

Added
- Idea 5, pulsar dipole beams (`dipoleAxis`, closest-approach block in the march, surface band): two-sided tilted beam per
  junction, kept inside its own cell, counted only once the march has reached it (an earlier "hide after the loop" version
  punched black shards into near beams). Spore Glow scales them, bass brightens.
- Idea 6, action-potential wavefront (`actionPotential`): a plane wave fires cells in order; drives node glow, beads, rings,
  beams and a faint electric sheen.
Rescues (change the default picture)
- Node bioluminescence + spore bloom were dead: `mat == 2` on 0.00 % of pixels (t = 4 / 9 / 17). Now weighted by distance to
  the node sphere, veined, at far lower gain than HEAD's never-run constants (HEAD's would flood the frame), eased off when
  the camera skims a junction.
- Rays that ran out of steps (5.4–5.8 % px) were lit with AO = 1; now AO = 0.

JSON: description sentence; features `mouse-driven`, `upgraded-rgba`; `x-meta.upgrade.params` added. `params` identical.

Open (not touched)
- Hard seam planes / cut tubes where the twisted cell contents do not match across repetition walls (visible as a vertical
  line + spokes). Fixing it changes what Twist does.
- `-u_vec * uv.y` presents the lattice upside down in Generative mode, held-pointer pitch with it (same class as magmatic /
  abyssal; user call).
- At Density 3 the camera skims through junctions and most of the frame is one blurry surface (HEAD too).
- Beam shafts can show a few small gaps where one march step jumps across a beam.

## gen-radiant-quantum-crystalline-forge
Kept verbatim: fold loop, twist offsets, march, camera dolly, fog + seam fog, twin parity/tint/flash, cleavage glints,
strike front, 4 slider roles, alpha base terms, depth, saved params. A packing: ACES display RGBA, C unread.

Added
- Idea 7, hammer spall (`spall`, §12.2E golden-angle layout): 20 flakes per blow on a golden-angle fan, straight flight,
  needle streaks cooling down the existing blackbody ramp, hidden behind the mass, add coverage alpha.
- Idea 8, cavity incandescence + quenched arrises (§12.2E SDF curvature): Laplacian from the six `calcNormal` taps (spacing
  0.001 → 0.008, no extra `map` calls); pits glow, convex tips catch a cold rim.
Rescues (loud default change)
- Weld seams covered the body: seam min over six fold levels ≈ 0 (median 0.027), weld > 0.5 on 77–84 % of hit px → cream
  blob. Now only the three coarse levels weld (factor 18 → 24); twin tint, glints, flash are visible again.
- Pointer well mirrored vertically in Generative present (HEAD: pointer y 0.15 changed displayed rows ~0.63, 0.85 → ~0.34).
- Chroma > ~2.2 gave negative colour into ACES (4 % px, min −0.22 at p2 = 5, t = 9) → clamped.

JSON: description sentence. `params`, features, x-meta untouched.

Open
- Sparks read clearly against the void, less over the bright body; they are absent in the last ~30 % of each 4.5 s blow.
- The strike point is not guaranteed to lie on the surface (HEAD `strikeSetup`), so a burst can start just off the mass.
- The always-on pointer well leaves a ring at frame centre at defaults (HEAD behaviour).

## Measurements (final code, 512x288, defaults, audio .3/.2/.1; "px" = % pixels > 2/255 rgb)
Pulsar: HEAD→NEW 64 % / 59 % px (t = 4 / 17), meanL .115→.136, .120→.144, meanA .702→.707. Rescue-only 23 / 25 % px
(meanL .109 / .113). Idea 5 alone 19 / 30 % px; idea 6 alone 53 / 40 % px. Sliders min→max 100 / 61.6 / 90 / 100 % px
(HEAD 100 / 41.1 / 88 / 100). NaN 0 at extremes.
Forge: HEAD→NEW 69 / 31 / 37 % px (t = 5.6 / 9 / 17; body covers 66 / 31 / 36 %), meanL .574→.414, .284→.217,
.334→.260, meanA ≈ unchanged. Rescue-only 66 / 31 / 36 %. Idea 8 alone 7.8 / 4.0 / 4.7 % of frame (veins, ~12 % of body).
Idea 7 alone 2.7 / 6.6 / 1.5 / 0.1 % px at blow phase .06 / .23 / .50 / .69. Normal spacing change alone ≈ 8 % px.
Pointer: new displayed change centroid 0.34 for pointer y .15 and 0.63 for .85. Sliders 64 / 30.7 / 29.3 / 30 % px
(HEAD 64 / 30.6 / 29.3 / 30). NaN 0 at extremes.
Timing (`agents/mr_ab_forkA.mjs`, 256², min / p25 / paired-median, HEAD-copy control)
- pulsar 1.17 / 1.28 / 1.30 (control 1.00 / 1.01 / 0.99), load ~7–10 → **≈1.28×, at the cap**. First version 1.33–1.43;
  rescue alone 1.02; a half-rate beam loop was slower (1.34–1.41) and was dropped.
- forge near view (t from 3.8) 0.93 / 1.07 / 1.07 (control 0.96 / 1.01 / 0.97); far view (t from 9.5) 1.06 / 0.99 / 1.05.
Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer 0 new.

## Coordinator trim (2026-11-29, forge, idea 7)
Quiet-box re-time put the forge at 1.4-1.5x (variant timing: all of it in `spall`; with sparks off 0.99-1.08x). Trimmed:
30 → 20 flakes, one-sphere early-out per ray, trig replaced by golden-angle vector rotation, `age` test before
`normalize`, Gaussian tail cut at ~3 widths. After the trim: min 1.13-1.29x, p25 1.13-1.27x, paired median 1.17-1.37x
(HEAD-copy control 0.91-1.05x). Flake count in the text above is superseded by this block. Sparks re-checked visually.
