# NOTES — fork D (gen-hyperdimensional-bismuth-lattice, gemstone-fractures)

All pictures and timings are SwiftShader compute. No real-GPU or visual QA.

## gen-hyperdimensional-bismuth-lattice

- Ideas (both domain-native, no §12.2 row):
  - **Idea 11 decant drops** (`dripSite/dripPhase/undersideY/dripRings` + bead block before the stores): three sites under the
    crystal rim; a liquid-metal bead gathers, stretches, falls, and sends damped capillary rings across the bath. Only rays
    near a drip column march for the underside. 4.7–7.4 % px > 2/255, 1.8–2.8 % > 8/255 (768×448, t 4 / 11): the quieter one.
  - **Idea 12 dross rafts** (`drossRafts` + melt shading): oxide skin torn open over the hot foot, log-polar cells carried
    outward, interference colour from the existing `palette` + Iridescence slider, glowing seams, footprint fade.
    30–31 % px > 2/255, 16–17 % > 8/255.
- Changed from the first build after looking: drip sites moved from under the middle (hidden from the camera) to the rim;
  seams softened and dimmed away from the centre (read as pink paving); raft tear edge made smooth (a per-cell value cut hard
  polygons); beads given a mirror shading (read as orange eggs).
- Kept: 4–8 fold generations, hopper shells, serration, ideas 1–10, orbit camera, y-up fix, melt plane + crucible, params.
- **Rescue:** Iridescence 0 and 1 were identical on HEAD (0.0 % px; phase period 1). Palette phase is now
  `0.5 + (iridescence − 0.5)·0.8`: 0 vs 1 moves 55 % px. Identity at the 0.5 default; **saved presets away from 0.5 shift hue.**
- A packing: ACES display RGBA (unchanged). `max(col, 0)` added before ACES. Beads write their own depth and alpha 0.92.
- vs HEAD at defaults: 31–32 % px, meanL .200→.201 (t 4), meanA .606→.606. Both ideas off == HEAD exactly (max |d| 0.0).
- Sliders 0 vs 1 (% px > 2/255): 22.1 / 55.3 / 31.0 / 78.1. Complexity is still weak at this camera distance (pre-existing).
- NaN 0 across slider extremes, corners, audio 0/1, t = 0 / 300 / 3600.
- Timing 256², interleaved, 6 rounds, load ~12–17: min ratios 1.00–1.27 (median 1.17), p25 1.01–1.15 (1.07),
  paired median 0.98–1.19 (1.12); HEAD-vs-copy control about 0.99. Call it **~1.1×**. (First build measured ~1.2×.)

- **Coordinator polish round (idea 11 only):** the bead read as a detached button at 768×432. It is now a small SDF body
  (`dripSdf`: bead smooth-joined to a neck that thins and parts while it gathers; a stub draws back after release), marched
  for ≤ 24 steps in the drip column with a one-pixel soft edge; shading is one smooth crucible→sky gradient with a glint,
  horizon line and rim ring removed. Looked at before/after crops at t = 11.0–11.52: neck and waist read on the views where
  the rim root is in sight; **where a nearer facet hides the root, only the bead shows below the edge**.
- After the polish: gates pass; ideas-off still == HEAD (max |d| 0.0); idea 11 4.7 / 7.4 % px > 2/255, 1.9 / 2.9 % > 8/255
  (t 4 / 11); NaN 0 on three extreme cases. Timing 256², 5 rounds: median paired 1.22, p25 1.19, min 1.21
  (HEAD-copy control 0.98 / 0.94 / 0.92): now **about 1.2×**, replacing the ~1.1× above.

## gemstone-fractures

- Ideas:
  - **Idea 9 pavilion facets** (§12.2F Snell vector refraction): eight wedges round an octagonal table; `refract()` with the
    slider IOR offsets the picture per wedge; wedges flash/darken with the light angle; ~1 px arris. 96 % px > 2/255,
    76 % > 8/255.
  - **Idea 10 feather flash** (native): barbed, lens-shaped internal crack in some shards (share rises with Fracture Density),
    faintly milky, silver when the pointer light is square to it, midrib line, lowers alpha there. 4.2 % px > 2/255,
    3.6 % > 8/255.
- Changed from the first build: facets had a circular table and bright spokes (read as cobwebs); feathers were solid white
  leaves and their barbs faded out entirely at working size.
- Kept: Voronoi/F1/F2 starts, spin, R/G/B sampling, ideas 1–8, params and roles, depth passthrough, ACES, A = display RGBA.
  `cellFracture` and the light/crystal-frame block moved above the sampling (same expressions).
- No rescue; no new HEAD defect found.
- vs HEAD at defaults (768×448, t 4): **97 % px > 2/255, 78 % > 8/255** — the facet shift is a loud change by pixel count
  although meanL is .451→.456 and meanA .496→.492.
- Sliders 0 vs 1: 100 / 99.9 / 97.8 / 100 %. Pointer move 85 %, held 28 %, audio 0 vs 1 59 %. NaN 0 (extremes, t to 3600).
- Timing 512², `SRC=img`, 5 rounds, loaded box: p25 0.97–1.09 (median 1.02), paired median 1.00–1.12 (1.06); min ratios too
  noisy to use (0.87–1.83, control 0.66–1.72). Call it **~1.05×**.

## Gates

Per file: precommit 1/1, naga-wasm 1/1; dead sliders 0 new; extraBuffer audit pass. JSON: description appended only;
params, features untouched.
