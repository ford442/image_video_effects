# Notes — sonnet/batch-59 (per-fork notes; coordinator verdicts in COORDINATOR_REVIEW.md)

---

# NOTES — fork A (conv-structure-tensor-flow, spec-cooperative-edge-linking)

All renders/timings SwiftShader. No real-GPU visual QA. Timings taken at load average 15–25.

## conv-structure-tensor-flow
- Idea 3 brush-fibre noise LIC (`fibreNoise`, `licTap`, apply block): 3 px cells, same taps/weights, contrast-equalised by
  sqrt(arm), gated by boosted coherency and gradient energy (`orientAt` now also returns the trace); phase rides Flow Speed.
- Idea 4 flow-aligned DoG ink: 6 taps along `o.xy`, sigma 1 vs 1.6, negative lobe, gated by raw coherency.
- Formulae: none new from §12.2 (structure-tensor orientation already in the file).
- Kept verbatim: tensor window, eigenvector, disturb, rotation, arm length, midpoint re-orientation, palette, tint, alpha,
  ACES, A = display RGBA, params.
- Diff vs HEAD at defaults (thumbnail scene 384x224): 62.7 % of pixels (>8/255: 21.1 %). Ideas alone: fibre 62.3 % (19.3 %),
  ink 6.6 % (5.8 %). meanL .364 -> .353, meanA .188 -> .188.
- Cost: p25 1.00–1.12x, paired median 0.86–1.17x vs HEAD (3 runs, HEAD-copy control p25 0.92–1.01).
- Tuning: first pass read as dark scratches / black outlines; fibre and ink strength reduced after viewing crops.
- Rescues: none. Left as HEAD: orientation-hue patches where 8-bit quantisation steps in a smooth sky read as structure;
  mouse vortex is not aspect-corrected.

## spec-cooperative-edge-linking
- Idea 6 Canny hysteresis: weak = ridge pixel (axis NMS + peak prominence) above `thr * mix(0.78, 0.32, LinkRadius)`;
  joins the union; per-root atomic `chainStrong`; kept only on a flagged chain AND with 2 linked neighbours (1 at a tile
  border); drawn at 0.65 presence; terminals only on strong pixels.
- Idea 7 contrast polarity: bright side of each edge lifted, dark side deepened (from the Sobel taps); glow mode lights the
  bright side. REVISION vs brief: the briefed NMS "ridge core" was built, rendered, and dropped — on diagonal edges it
  read as dotted/braided speckle (both axis and directional NMS).
- Rescue R1 data race (HEAD read neighbours' labels while they were written): numpy sim, defaults, 6 passes — lockstep
  order leaves 20.7 % of edge pixels non-converged, sequential 0.1 %; double buffer + pointer jump 0.2 %. SwiftShader runs
  sequentially, so this changes nothing visible here; on a real GPU chain colours/sizes now match the converged result.
  Implemented as one 512-entry array, 10 passes, one barrier per pass; bit-identical to the two-array version.
- Rescue R2: Edge Glow was dead in colour modes 0/1 (HEAD p4 0 and 1 move 0.0 %). Now scales chain colour, exactly 1.0 at
  the 0.5 default: 8.9 % each.
- Rescue R3: Link Radius upper half was dead (HEAD p2=1.0 moves 0.0 %). It now also lowers the weak floor: p2=0 8.0 %,
  p2=1 2.5 %.
- Kept verbatim: gradient, strong threshold, link neighbourhoods and pass count, bridge pixels, size confidence, strobe,
  chain pick, 3 modes, hot-only ACES, A = (gradMag, chainId/256, isEdge, alpha) — isEdge now means "kept edge", nothing in
  this shader reads C.
- Diff vs HEAD at defaults 8.1 % of pixels (all >8/255). Ideas alone: hysteresis 1.8 %, polarity 8.0 %. meanL .340 -> .341,
  meanA .362 -> .365.
- Cost: p25 1.03–1.16x vs HEAD (HEAD-copy control 0.92–1.01). Was 1.2–1.35x before the barrier consolidation.
- Seams: no 16 px blocking seen from hysteresis; linking stays tile-local (HEAD), so a faint run whose strong anchor is in
  the next tile is dropped.

## Open calls
1. Edge linker looks different at a glance: edges read as a lighter/darker two-tone seam, a little paler than HEAD's flat band.
2. On grainy sources the extra links merge chains, so more of a tile shares one hue (id/256 colouring, HEAD formula).
3. Banded specular highlights show recovered ring fragments (they are real steps in the source). Lower Link Radius reduces both.

## Gates
naga-wasm 2/2; wgsl_precommit_gate 2/2; dead sliders 0 new; extrabuffer PASS. Extreme sweep (min/max sliders, held pointer,
ripples, loud/silent audio, t=0, t=600, 512x512, 256x144, glow/colour modes): 0 NaN, 0 validation errors, repeat run
identical, all four sliders move both shaders.
JSON: descriptions appended (both); `x-meta.upgrade.params` added to spec-cooperative-edge-linking; saved params untouched.

---

# Fork B notes — complex-exponent-warp, vortex (2026-11-29, SwiftShader only; no real-GPU visual QA)

Renders 384x224 unless said, defaults, audio 0.3,0.2,0.1, thumbnail scene, 0=near synthetic depth.
Percentages are pixels whose max RGB difference exceeds 2/255 (and 10/255).

## complex-exponent-warp
Kept verbatim: 4 params and roles; mouse → w, mids → Im w; sheet crossfade weight; conformal brightness law; grid
spacing / width / colour; mirrored repeat; dispersion δ; FBM pre-warp; Julia glow; Newton overlay; cardioid; fog and
alpha formulas; ACES; A = ACES display RGBA (alpha as before). No C read, no B, no extraBuffer.

New ideas (domain-native, no §12.2 row):
- Idea 6 phase-portrait relief — `evalSheet`, `col *= 1 + 0.18·relief`. Alone: 65% (1.5%) at defaults.
- Idea 7 mirror-joint bevel — `evalSheet` / `col *= 1 + 0.28·bevel`. Alone: 17.5% (8.1%) at defaults.
  First version (hairline seam + hard side flip) read as black cracks in the photo; replaced with a rounded
  profile that is zero on the fold.

Rescues (proved on HEAD):
1. Branch-cut step. HEAD blended only the sampled colour across the cut; fog, brightness, blur radius, grid, alpha and
   dispersion came from the principal sheet. Worst row-to-row luminance step in the left quarter near mid height:
   mouse (0.75,0.4) 0.180 → 0.021; mouse (0.2,0.7) 0.091 → 0.040 (row median 0.027); extreme sliders 0.179 → 0.025.
   HEAD showed a hard black half-plane there. All sheet-dependent terms now share the one weight.
2. Sparkle under strong exponents. HEAD's blur radius ignored |w|, Scale and output scale and stopped at 6 texels.
   Footprint now comes from the Jacobian; blur starts above 2 texels/pixel, eases in, and past ~14–72 texels the
   sample converges to a four-tap picture mean. HEAD extreme renders were TV noise; new ones are smooth.
3. The blur averaged one channel-split tap with four unsplit ones, washing out Idea 5 wherever it ran (including part
   of the frame at DEFAULTS) with a step at its onset. It no longer runs at the default footprint (~2 texels/pixel).

Default picture change: 82% (26%) of pixels, meanL .354 → .354. Visible parts: joints, tile relief, and colour fringes
now present over the whole frame (rescue 3). Alpha differs >2/255 on 27% (sheet blend), meanA .856 → .856.
Mouse off centre: meanL .229 → .249 (the black half-plane is filled).
Sliders min→max: p1 99.97%, p2 98.6%, p3 88.2%, p4 99.98%. Extreme inputs and T0=3000: 0 NaN, 0 validation errors.
Cost (mr_ab 256², byte-identical HEAD copy as control, load average 23–28): p25 new/HEAD 1.10, 1.30, 1.74 with the
control at 1.02, 1.04, 1.42; paired median 1.01, 1.11, 1.24 (control 1.02, 1.04, 1.28). Estimate ~1.0–1.25x.
Needs a quiet-box re-time.

## vortex
Kept verbatim: 4 params and roles (positional mapping, no `mapping` field — `mapOrderedParamsToSlotParams` order);
four vortices, orbits, Lamb-Oseen velocity/vorticity, confinement, FBM turbulence velocity, local swirl, billows,
dimple refraction, LIC streaks, tint, core darkening, caustic colour and gain, ACES, alpha, depth write;
A = ACES display RGBA. No pointer or ripples added.

New ideas (domain-native, no §12.2 row):
- Idea 6 differential-rotation winding — in the swirl loop, `wind`. Alone: 21.9% (8.5%).
- Idea 7 funnel-wall light — dimple-gradient normal, slope shading + tight glint. Alone: 9.8% (1.5%); quiet at
  default, clearer at high strength.

Rescues (proved on HEAD):
1. Every axis carried a 3–6 px ring/dot: the caustic's slope band was crossed again inside each core. Ring is now
   gated to r > 0.7–1.4 rc. Where two funnels' slopes cancelled, the ring had a dark elliptical hole; a fraction of
   the steepest single slope keeps it continuous.
2. Turbulence slider near dead: 0→1 moved 3.25% (0.28%). Added an eddy displacement ∝ turbulence², confined to
   moving water: now 26.0% (8.8%).

Default picture change: 29.3% (10.9%), meanL .481 → .483 — the swirl is now visibly a vortex (edges wound into spiral
arms). Peak extra angle at default ≈1.1 rad, ≈2.4–2.6 rad at max strength with loud bass.
Sliders min→max: p1 67%, p2 83%, p3 59%, p4 26%. Extremes, T0=3000, no depth, 512²: 0 NaN, 0 validation errors.
Cost: p25 new/HEAD 1.09, 1.12, 1.20, 0.93 (control 0.87, 0.88, 1.19, 0.86) under load 22–28 → ~1.0–1.15x.

## Gates (both files)
wgsl_precommit_gate 1/1, naga-wasm 1/1, dead sliders 0 new, extraBuffer audit PASS.

## JSON
Params byte-identical. complex-exponent-warp: description appended, `x-meta.upgrade.params` added.
vortex: had no description — one added; `x-meta.upgrade.params` added. `features` unchanged on both.
vortex.json has no `category` field and lives in `distortion/` while its header says image (HEAD; untouched).

## Open / unverified
- complex-exponent-warp fog uses `0.6 + 0.4·depth`, i.e. near (0) is dimmed — likely authored for 1=near. Left as HEAD.
- Neither shader writes warped depth for complex-exponent-warp (HEAD writes screen-space depth). Left as HEAD.
- Vortex glints are soft small highlights; judge on a real display whether they read as water or as spots.

## Review round: vortex funnel glint (supersedes the Idea 7 numbers and the glint open item above)
- Finding: the specular collapsed into round soft white spots (lens dirt).
- Change (glint only; winding and wall light untouched, complex-exponent-warp untouched): the half-vector `pow`
  specular and the `offAxis` field are gone. `dimpleField` now returns `glint`: a Gaussian across the radius
  (0.62 rc, width 0.12 rc) x a smooth angular lobe on the lower-right wall, weight clamped to 1, amplitude 0.065.
- Glint contribution alone, 512x288, defaults t=4/9/17 and sliders 0.85 t=4 (blobs >6/255): peak 0.30-0.38 ->
  0.097-0.115; main blob area at t=4 1014 -> 289 px; PCA length/width 1.1-1.2 -> 2.6-3.0 for the main blobs
  (old 0.85 state had one large 3.2 patch). Looked at t=4/9/17, 0.85 at t=4/9/17 and mouse-down: thin faint arcs
  along the wall, no isolated round spot seen.
- Idea 7 alone (wall light + glint), 384x224 t=4: 9.45% >2/255 (0.75% >10/255); sliders 0.85: 28.7% (3.7%).
  Glint alone: 0.47% (0.19%), so the idea is now carried mostly by the wall light.
- Default diff vs HEAD: 29.14% (10.05%), meanL .481 -> .481. All-1 and all-0 extremes: 0 NaN, no validation error.
- Gates re-run: precommit 1/1, naga-wasm 1/1, dead sliders 0 new, extraBuffer audit PASS.
- Not re-done: cost timing (a per-vortex exp + smoothstep replaced one pow/normalize). SwiftShader only.

---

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

---

# NOTES — fork D (sonnet/batch-59)

All numbers are SwiftShader, 384x224 unless said; defaults, audio .3/.2/.1. No real-GPU visual QA.

## gen-showcase-crystalline-pulse

Why it read as soft pills (HEAD, proved with variants):
- R1 history sampled with a filtering sampler at the pixel CORNER (uv = id/dims) → half-pixel diagonal drift + blur.
- R2 history is the ACES display colour, mixed into pre-ACES colour and tone-mapped again (×audio gain).
  y → 0.84·ACES(0.79·y) is almost neutral between 0.2 and 0.35, so grey never decays. At 120 frames / 2 s the HEAD
  picture is a near-solid grey disc (meanL .218; a single frame is meanL .009; a no-history variant shows only
  small rings). Exact-load alone (R1 only) still gives flat grey blobs → both needed.
  Fix: exact textureLoad, blend in display space, audio gain applied after history. Exposure 1.1 → 1.45.
- R3 pointer mirrored vertically: HEAD held-diff centroid at storage row 68/224 for mouse.y .15. New: screen
  centroid (.35,.34) for cursor (.30,.25). Push also eased to 0 at the pointer (a unit push drew a radial fan once
  facets were crisp); normalize(0) removed.
- R4 phase = time × bass (wavefront + diamond pulse). bass .30→.33, pixels >6: HEAD 0.00% at t=.4 vs 2.33% at t=300;
  new 7.45% vs 7.16% (same at any time; response is now a bounded phase push).
- R5 facet light azimuth was offset from the real sector by a per-cell random angle; now follows the face, light
  from upper-left on screen (+y in generative present).

New ideas (disable-one pixel share >6 levels, t=1 / t=9):
- Idea 4 euhedral habit (n-gon silhouette = the existing 5–7 facets; table + rim in the same metric): 27.9 / 27.3 %.
- Idea 5 oscillatory growth zoning (face-parallel shells, growth lines, per-shell tint): 25.7 / 23.8 %.
- Idea 6 longitudinal phonon strain along k at the existing front: 13.0 / 21.8 %.
No §12.2 row used. Kept: voronoi + chaos warp, facet count + pyramid shading, front, Laue glints, diamond overlay,
palette, edge ring (now polygonal), vignette, chroma offset, 0.25/0.96 blend, 4 params.
A packing: ACES display RGBA history, pre audio gain; C exact load; alpha = presence.

LOUD default change: ~60 % of pixels differ; grey diagonal blobs → separate faceted gems. meanL (t=1/2/4)
.186/.218/.123 → .119/.118/.116; meanA .41–.60 → .35.
Cost vs HEAD (512², 40 cycles, p25 / paired-median over 8 rounds with HEAD-copy control): ~1.0–1.19× (control .77–1.13).
Left as HEAD: held blue disrupt glow is overwritten by the background mix (only tints crystals);
x-meta.upgrade.params defaults (Shard .3, Chaos .2) disagree with params (.5) — not edited (additive only).
In low-frame-rate harness runs the moving front leaves short trails; at 60 fps cadence it is crisp.

## gen-quantum-resonance-lattice

HEAD rescues:
- R1 wave offset (up to ±9) against a 4.25 cell → nodes sliced / gone. HEAD meanL amp 0 .23 vs amp 3 .089 (mostly
  black); flat-cut node at t=9.3; debris. Fix: node's y cell chosen after the column shift (same node positions, exact
  repetition); audio bob clamped to the free half-cell. New amp 3 meanL .195.
- R2 halo and node colour were measured from the unshifted lattice site; halo now uses the node frame.
- R3 held gravity well mirrored vertically and applied in the node's rotated frame: HEAD held at screen top changed
  18 % of upper third vs 55 % of lower third. Now a domain warp under the cursor (falloff exp(−.35d)·9, eased to 0 at
  the well; was exp(−.2d)·5).
- R4 halo beat/split rate = time × bass/mids → at t=300 a .03 bass step moved phase 36 rad (analytic). Now bounded.
- R5 camera inside a node: Travel Speed 0 painted a flat colour (HEAD meanL .739, std 0) and ~1.1 % of flight frames
  did the same. Rays now walk out of that node first (one extra map() per pixel).
- Probability-cloud gain .28+.35·bass → .19+.24·bass: the restored nodes feed the cloud and washed out the voids.

New ideas (disable-one share >6, t=4 / t=9.3):
- Idea 7 face eigenstates: Lamé modes 1 and 2 of the equilateral triangle on |q|/|q|₁ barycentrics, quantum beats,
  neighbour parity in antiphase, faded t=8→19: 15.7 / 14.6 %.
- Idea 8 persistent edge currents on the three square loops, sense by parity, locked to the phonon: 9.3 / 8.1 %.
(shares measured before the final cloud trim). No §12.2 row used.

Cost: first version 1.27–1.33× (more march steps now that nodes exist: 49→54–57 per channel). Paid back by taking
depth from the centre-channel march (HEAD marched a 4th time), analytic face normal (finite differences only while
held; image diff 0.1 %), cheap cell lookup for the cloud tint. Final: p25 1.00–1.14×, paired-median 1.02–1.07
(HEAD-copy control .96–1.05), 4 rounds at 256².

Kept: octahedron SDF, all four slider mappings, wave/bob/dislocation/chaos, 3-channel dispersion march (100 × 0.8),
camera path, halo bands, nodal sheets, interference, phonon crest, probability cloud.
A packing: ACES display RGBA (C not read). Default change vs HEAD: ~81–84 % pixels >6 (nodes present where they were
sliced, new face/edge detail); meanL .192→.197 (t=4), .169→.213 (t=9.3).
JSON: description appended; `features` added (was missing); `x-meta.upgrade.params` added; `params` byte-exact.
Left as HEAD: spacing is double-mapped (slider .5..3 → 1.75..8); the "nodal sheets" read as blobs; the dark vertical
seam is real channelling past the node column (400-step render identical, so not step exhaustion); very close passes at
Spacing 3 can still fill half the frame with one face.

## Gates (both files)
wgsl_precommit_gate 2/2 · naga-wasm 2/2 · dead sliders 0 new · extraBuffer 0 new · extreme sweeps (min/max sliders,
held, loud, t=0/300): 0 NaN, 0 validation errors.

---

# Fork E notes — sonnet/batch-59

SwiftShader harness only; no real-GPU or in-motion visual QA. Nothing committed. A packing on both: ACES display RGBA
(C unused), unchanged. `params` untouched. Pixel % = pixels moving >6/255 on the RGB panel.

## gen-fractal-neuro-mycelium-lattice

HEAD at defaults: flat cyan wash with stair-step bands at every time and slider setting tried (closed Voronoi-wall foam,
bisector distance 2x over-scaled, camera inside it).

Ideas
1. Saltatory conduction — runner phase quantised per internode, flash in each node-of-Ranvier gap. Off: 15.6% (t4), 8.6% (t9).
2. Anastomosis knots — fibres swell toward junctions and discharge amber. Off: 58.4% / 57.7%.
   Changed from the brief: the knot beats on its own spatially continuous phase, not on the arriving fibre spike. Fibre
   phases disagree where edges meet and painted hard wedge-shaped seams across every junction.

Rescues
- Voronoi walls -> true edges (spread of F1..F3, one 27-site pass; HEAD ran 27 + 125).
- Runner/bead phase used wall distance (constant on the surface) -> coordinate along the edge (height over the site triangle).
- Pointer mirrored: the earlier `uv.y = -uv.y` is wrong for generative present. Probe (pull zone coloured): HEAD pointer
  y 0.8 -> zone at screen y 0.03; HEAD 0.38/0.62 -> 0.52/0.50; new 0.38 -> 0.42, 0.62 -> 0.57. Reverses a batch-25 "HEAD fix".
- Near-lens: fibres thin to nothing and knots burn lower close to the camera. Step-exhausted rays are misses.
- Loud audio at high Audio Reactivity washed the frame: audio radius capped, emission saturates.

Rescue tuning beyond the brief (look changes)
- Light z flipped to face the camera; diffuse dimmed (dif^2), rim added; runner/tail/flash gains rebalanced.
- Node spheres (now visible) restyled: violet membrane, warm nucleus, per-node beat.
- Alpha on hits fades with distance; meanA .403 -> .639.
- Fog distance min(30, 7/density); MAX_STEPS 100 -> 64; filament radius clamp(0.012/density, 0.008, 0.028) lattice units.
- Site drift uses a parabolic sine, half HEAD's amplitude, jitter compressed to 0.8 so the 27-cell search stays valid.

Measured (384x224, 30 frames, t4): 100% moved; meanL .562 -> .225; meanA .403 -> .639.
Timing (mr_ab 128, HEAD copy control): quiet box paired 1.05 / 1.10, min 1.18 / 1.19, p25 1.08 / 1.46 (control 0.93-1.31);
loaded box 0.77-0.92. Call it 0.8-1.2x.
Sweep 192x112: all sliders move 97-100%; no NaN, no verr at min/max/loud/t=300/held pointer; 512x512 looked at.

## gen-quantum-mycelial-neural-web

HEAD at defaults: three lone fibres (axis cross). map()'s comment says domain repetition; there was none.

Ideas
1. Calcium waves — slow green front from each crossing along both sides. Off: 4.2% (t4), 5.3% (t9). Subtle but legible.
2. Growth tips — hyphae taper and end in a rounded, breathing amber apex. Off: 1.9% / 2.0% (small on screen).

Rescues
- Bounded colony (radius 2.1) of meandering hyphae around the unchanged central axons; central axons keep HEAD phases.
- Held pointer attractor mirrored: mouse (0.30, 0.20) lands on screen at y 0.80 on HEAD, 0.20 new.
- Rays out of steps shaded as hits: 5.8% of HEAD "hit" pixels at defaults had d > 0.03.

Cost / look changes beyond the brief
- Three `noise` calls for the warp -> one `noise3` lattice pass (same kind of warp, different pattern, so axons bend a
  little differently from HEAD). Displacement noise only near a surface; x0.55 on hyphae.
- Warp eased at high density x entanglement; cell size shrinks only above density 0.5.
- March (after review): starts at t=1, step (0.9 - 0.4*ent) at defaults, x0.82 near hyphae (longer steps there tore
  combs into them), exit once leaving the colony and receding from the axons. Tetrahedral normals. Volumetric glow
  .02 -> .014. Alpha adds calcium and tips.

Measured (final): 16.0% moved vs HEAD; meanL .051 -> .107; meanA .065 -> .127.
Timing at defaults (final file; mr_ab 256, 32 cycles, 7 rounds, load 3-8): paired median per round 1.16 / 1.42 / 1.21 /
1.35 / 1.28 / 1.20 / 1.22 (median 1.22), p25 1.15-1.43 (median 1.23), min 1.06-1.35. HEAD-copy control paired
0.99-1.09. Under the 1.3x cap by median, but single rounds exceed it: borderline, re-time on a quiet box / real GPU.
Sweep 192x112 (final): no NaN / verr at default (meanL .107), density .1 (.051) / 2 (.229), entanglement .5 (.112) /
1 (.139), density 2 + ent 1 (.438), max (.538), min (.026), t=300 (.104). Slider response (first round): 16-41%;
held pointer 5-6% (local attractor).

### Review round (web only)

1. Flat tan block. Cause was the world-space bounding ball slicing warp-carried bulbs flat (not the nearest-branch id).
   Fix: each hypha also ends radially, in its own rounded cap, before the ball. Two real hard seams found on the way:
   per-fibre breathe seed (now a spatial phase) and calcium switching between near-equal fibres (now x `apart`). Tip
   tint is a continuous field. Count of >0.35 jumps between adjacent hit pixels, 12 frames: tip 4 -> 1, calcium
   565 -> 19 (counted before the march trim; shading unchanged since). T0 = 0, 5, 9, 13, 19 looked at.
2. Static at high settings. Cause: march overshoot (a 800-step fine march renders smooth ribbons). Fix: `stress` =
   max(ent / spacing - 0.3, 0), zero at defaults; it shortens steps and raises iterations 64 -> at most 184.
   At params 1.715,4.265,1.7,0.85, held (.72,.3), audio .8/.6/.5, T0=8, 512x288 — grain (|px - 3x3 median| > 25):
   HEAD 1.25% (only 6.4% lit), before fix 7.35%, final 1.74%, fine reference 1.31%; isolated speckle .48 / 1.44 /
   .34 / .29%.

Default cost: the review fix measured about 1.4x HEAD, so trimmed — step 0.82 -> 0.9 at zero stress (back to 0.82 by
stress .25, high settings pixel-identical), outbound exit radius R+.45 -> R+.35 and gate t>4.5 -> 3.8, tighter far-field
noise bound (.12 -> .05, noise never exceeds .47). Mean steps (max over 4-pixel groups, 256x256, t4 / t30): HEAD
23.2 / 21.4, final 23.4 / 22.1. Default look vs pre-review: 2.9-3.9% moved (rounded ends), the trim adds 0.4-0.7%.
Low-entanglement check (ent 0-.4, density .5-2): error vs fine march up at most 0.7 points; no new combs by grain.
Tried and dropped: splitting hit classification out of map(), distance-only march function, forward-difference normals,
cheaper trig — no measurable gain.

High-setting cost: 4.5x and 5.6x HEAD in two runs at the settings above (pre-review 1.8x). Capping iterations lower saves
10-20% and brings grain back to about 2.6%.

## Gates (each file 4/4)
wgsl_precommit_gate, verify-naga-wasm, audit_dead_sliders, audit:extrabuffer — all pass.

## Open calls
- Both default pictures change completely or substantially (rescues).
- Lattice: pointer pull zone is barely visible near screen edges (HEAD moves the camera with the pointer).
- Lattice: Audio Reactivity 3 with loud audio is very bright cyan, structure still reads.
- Web: high-setting frame cost (4.5-5.6x HEAD) is the price of the static fix; some grain remains above the fine march.
- Web: JSON lists `subsurface-scattering`; no such term in the shader (pre-existing, left alone).
- Web: miss pixels pass readDepthTexture through (HEAD behaviour, left alone).
