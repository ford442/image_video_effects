# Fork C — notes (cosmic-web-structure, mycelium-network)

SwiftShader only; no real-GPU visual QA.

## cosmic-web-structure

Kept verbatim: voronoi3 / voronoi3n / fbm warp, mouse gravity well, click turbulence rings, Sobel structure tensor,
major-axis ⊕ filament-tangent blend (weight webDensity·0.5), LIC (8..24 steps), flow palette, cluster knots, void
redshift, params, A = ACES display RGBA, depth pass-through.

New ideas (comments `Idea 4` / `Idea 5`; 1–3 are earlier passes):
- Idea 4, accretion infall (domain-native): phase `26·(F3−F1) + 4·t`, so fronts travel toward knots; wall-masked.
  Disabling it: 12.8 % of pixels move >6/255 (8.6 % >24) at 768x432 defaults.
- Idea 5, morphology–density galaxies (§12.2C blackbody): one galaxy per screen-lattice cell, masked to walls; blue
  inclined n=1 disks in filaments, warmer rounder n≈2 ellipticals (more of them) near knots; 12000 K → 3600 K.
  Disabling it: 2.9 % of pixels >6/255 (1.2 % >24). Small point sources by design.

Rescues (proof on HEAD, thumbnail scene unless said):
- R1 coherency was gated only by `+0.0001`. Probe: pixels with tensor trace in [3e-4, 2e-3) (27 % of the frame, one or
  two 8-bit steps) had mean coherency 0.86 (62 % > 0.9); below 3e-4 mean 0.06. That on/off is the hard blocks and the
  black bands (flat areas). Fix: energy gate `smoothstep(0.00022, 0.0016, trace)` (just above one quantisation step).
- R2 flow hue used `atan2` of a sign-ambiguous axis: ±90° (every horizontal edge) flips t between 0.25 and 0.75 =
  purple/green speckle; the synthetic non-SCENE source shows it as square blocks. Fix: `t = 0.5 − 0.25·cos 2θ`.
- R3 NaN eigenvector on 0.11 % of pixels (`normalize(0,0)` on exactly horizontal edges), and the tensor/tangent mix
  could cancel. Fix: blend axes as double-angle vectors.
- Perf: 5x5 luma window = same tensor from 25 taps instead of 108 (probe: max abs diff 2e-5 on values to 6.7).

Loud default change: yes. Flat and near-flat image areas (smooth sky) are now dark void instead of coloured speckle;
flow colours on real edges keep the purple/teal/green range but vertical-gradient edges are now steadily green and
horizontal-gradient edges purple. meanL and moved-pixel figures below.

## mycelium-network

Kept verbatim: grid, trunk seeding and tropism rate, branch fan `trunkAngle+(i−1)·branchAngle`, 2–4 branches, nutrient
and branch pulses, tip glow, bridges + fuse hash, primordia, click packet, heartbeat, Worley thickness, palette,
params, A = ACES display RGBA, depth = glow·0.3.

New ideas:
- Idea 4, apical growth + Spitzenkörper (§12.2F soft inverse-square): 11.1 % of lit pixels (1.9 % of frame) >6/255 at
  768x432 t=4 (tip beads alone 5.8 % of lit); visibly different at t=4 / 7 / 10. Bead brightness = 4·grow·(1−grow).
- Idea 5, foxfire (domain-native): Worley colony cores glow green with a compact halo; 57 % of lit pixels (7.3 % of
  frame) >6/255.
Cost trims (output-identical unless noted): only the cell's 2–4 branches are walked (HEAD masked 5); unfused bridge
pairs skip their neighbour tip; Worley row reuses shared hashes; `trunkTip` reuses `hash22(c).y`. Breathing and spore
envelopes use triangle / parabola instead of `sin`.

Rescues:
- R1 slats: branch origin was `trunkClosest`, which varies per pixel, so a branch rasterised as trunk ⊕ segment: a flat
  parallelogram (≈ rectangle for the branch near 90°). Visible in HEAD baseline. Fix: fixed node per branch.
- R2 trunk tips could leave the cell (len up to 0.7 > 0.5) and were hard-clipped; bridges ended on invisible points.
  Tips and branch ends now stay within |0.43|; both cells measure the bridge shuttle from the lower cell.
- R3 HEAD click at screen (0.80, 0.15) lit hyphae around screen y ≈ 0.78. Now 0.19. Pointer lean y flipped the same
  way; lean no longer double-applies aspect.
- R4 `lod = log2(density·300/minRes)` → strand gain 0.25 at 224 p, 0.41 at 1080 p (default density). Now
  `mix(0.45, 1, smoothstep(10, 60, cell px))`: 1.0 at 576 p and up.
- R5 spore puffs hashed continuous time: 1.3–1.7 % of pixels jumped >24/255 between frames 1/60 s apart. Now one roll
  per ~2 s with a sin² envelope: 0.000 %.
- Floor: exact `textureLoad` of C; `max(color,0)` before ACES.

Loud default change: yes. Slats gone, strands brighter at ≥576 p, network connected, green foxfire patches.
Left as found: depth = glow·0.3 (strands read "far" under 0 = near); cells are screen-stretched; at high Pulse Speed
the lean aligns the net into a near-grid (HEAD); knots are cell-stretched ellipses.

## Verification

Timing (mr_ab, paired per-frame, shared box load 8–29, byte-identical HEAD copy as control ≈ 0.9–1.1×):
- cosmic-web-structure, 384²: new / HEAD min 0.80 / 0.93, p25 0.80 / 0.86, paired-median 0.85 / 0.91 → cheaper.
- mycelium-network, 512², 4 final rounds: min 1.26 / 1.43 / 1.46 / 1.33, p25 1.19 / 1.43 / 1.23 / 1.36,
  paired-median 1.15 / 1.18 / 1.27 / 1.33 → ~1.2–1.35×, **at the cap; re-time on a quiet box**. First draft was
  ~1.5–1.7× before the trims.

Slider sweep, % of pixels moved min→max (HEAD → new):
- cosmic p1..p4: 89.4 / 94.6 / 88.7 / 46.3 → 89.2 / 93.2 / 88.4 / 37.4.
- mycelium p1..p4: 23.1 / 21.7 / 20.5 / 1.4 → 25.0 / 3.1 / 19.7 / 8.2. Branch Angle moves far fewer pixels because
  HEAD's figure was mostly the slats sweeping; it still rotates every side hypha (leader excluded, as at HEAD).

Extreme inputs (min/max sliders, held pointer, clicks, loud/silent, t = 0 / 300 / 5000, 512², portrait, all-max +
clicks): 0 NaN, no validation errors.

Gates: precommit 2/2, naga-wasm 2/2, dead-slider 0 new, extraBuffer audit pass.

Against HEAD at the baseline settings (384x224, 30 frames): cosmic 68.9 % of pixels >6/255 (53.2 % >24), meanL
0.265 → 0.258, almost all from the R1/R2 rescues; mycelium 16.1 % (11.6 % >24), meanL 0.049 → 0.056.
Also checked: HEAD click lands mirrored / new click centroid screen (0.82, 0.18) for (0.80, 0.15); cosmic clicks move
30 % and pointer 74 % of pixels.

JSON: description appended on both; `apical-growth`, `foxfire` feature tags on mycelium; `params` and `x-meta` equal
to HEAD.

## Open calls
1. cosmic: weak gradients (smooth sky) are dimmer — at 1024x576 on the test scene the sky goes mostly to dark void
   (it was coloured speckle); at 384x224 it keeps its tint with faint horizontal banding. A lower gate brings tint and
   banding back. Resolution dependence is inherited from HEAD's per-pixel tensor.
2. cosmic: the gravity well's centre pinwheel and fold ring are HEAD behaviour, left alone.
3. mycelium: default picture is brighter and greener; cost sits at the cap; depth polarity left as HEAD.
