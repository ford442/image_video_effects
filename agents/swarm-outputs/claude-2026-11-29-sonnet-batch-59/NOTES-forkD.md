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
