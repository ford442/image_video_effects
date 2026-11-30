# sonnet/batch-63 — per-shader notes (kept verbatim, A packing, ideas in the diff)

---

# NOTES — fork A (gen-sentient-aether-plasma-nebula-moth, parallax_depth_layers)

SwiftShader only; no real-GPU visual QA. Scratch: `<S>/a/` (`mn_sheet.png`, `mn_big_flip.png`, `mn_crop.png`, `pf_sheet.png`,
`pf_sd.png`, `moth_eval.py`, `par_eval.py`, `scene_depth.png` = batch-58's 0 = near map for the thumbnail scene). Private
harness: `agents/mr_wide_forkA.mjs` (= `mr_wide.mjs` + env `DEPTHPNG`).

## gen-sentient-aether-plasma-nebula-moth

KEEP VERBATIM held: SDFs (body, wing, antenna radii and sway), billow, venation, eyespots, cilia, flap wake, hemolymph bead,
rami paint, camera position and orbit, four slider roles.

RESCUES (loud: the default picture changes)
- R1 upside down in Generative mode. Removed `uv.y = -uv.y`. Proof: HEAD with only that line removed equals HEAD mirrored
  vertically (0.000 % px > 4/255, one-row offset). Head and antennae are now at the top, and the pointer's y offset is upright.
- R2 antennae were hidden under the thorax (HEAD rotated the sample point, swinging both shafts together below the body).
  Removing them from HEAD moved 0.08 % of px. They now leave the head forward, up and apart (same radii, length ~ same, sway kept).
- R3 batch-60 pectinate rami never rendered: removing the paint term from HEAD changed 0.000 % px (checked at t = 4, 4.03, 17,
  31.7 and two pitches). Two causes: R2, and `g_rami` was read after the `map(p + l*0.2)` subsurface probe overwrote it.
- Rescues alone vs HEAD (512×288): 38–42 % px > 4/255 (almost all the mirror).

ADD (`// ── Idea n:` comments, header `Ideas:`; figures = px > 4/255 / > 16/255 moved by that idea alone, 512×288, t = 4)
- Idea 7 hyaline forewing windows: 0.88 % / 0.86 % (the moth covers a small part of the frame). Alpha falls to 0.84 inside.
- Idea 8 storm decay vertices: 3.54 % / 1.41 %. Storm Intensity 0→2 now moves 22.2 % of px (HEAD 0.17 %); 0 draws no tracks.
- Idea 9 tergite abdomen + thoracic pile (body only, antennae excluded): 1.22 % / 0.85 %.
- Formulae: none from §12.2.

A PACKING: unchanged, ACES display RGBA (C unread).
Diff vs HEAD at defaults: 42 % px (22 % > 16/255), mostly R1. meanL 0.089 → 0.091 (t = 4), 0.082 → 0.085 (t = 17); meanA
0.832 → 0.833.
Sliders min→max (% px > 4/255): Flutter 38.6, Storm 22.2, Glow 91.3, Rift 28.5. NaN 0 (loud/quiet audio, four pointer
positions, t = 3611, all-min, all-max).
Timing (`mr_ab` 256, 14 cycles, 4 rounds, load 18–37): paired median 0.97 / 1.10 / 1.22 / 1.17 vs HEAD-copy control 0.87 /
1.06 / 1.14 / 1.14 → about 1.05× HEAD.

## parallax_depth_layers

KEEP VERBATIM held: all 8 earlier ideas and both rescues, slider roles, composite, crossfade, ACES, A mirror, FFT spin.

ADD (final state)
- Idea 9 ripple glass under the top level: slices 1–4 are sampled through a creeping ridged sheet (offset 0.0085 uv in x, 45 %
  of that in y, ~29 px ridge spacing at 288 rows); slice 0 is steady. Three sines per pixel, no extra taps, independent of
  Fog. Alone (512×288, t = 4.3): 4.22 % / 0.56 % scene depth, 5.25 % / 0.88 % stock px > 4/255 / > 16/255. It reads on
  contours (wavy card edges, ridge lines); flat gradients do not change in a still. A ridge brightness term moved nothing
  past 4/255 and was dropped.
- Idea 10 cut-card side walls on the two front cels: lit core + shaded backing on the vanishing-point side of each near
  silhouette. Alone: 2.85 % / 1.85 % scene, 2.24 % / 1.62 % stock.
- REMOVED prototypes for idea 9: head-lamp mist shafts (14 gathers, generic warm blob); lamp-lit pane dust (read as a dot
  overlay; coordinator timed the file at 1.31–1.45× HEAD, later 1.25–1.35×, dust off 0.94–1.15×, ~0.3 % px).

RESCUES: none new.
Both ideas disabled: 0.00 % vs HEAD (rgb and alpha), also at Fog 0. With no depth map: ≤ 0.006 diff (slice 0 carries almost
all the weight).
A PACKING: unchanged display RGBA mirror.
Diff vs HEAD at defaults: 5.91 % / 2.09 % scene depth, 6.04 % / 2.12 % stock; mean luma and alpha unchanged.
Sliders 0→1 (% px > 4/255): Parallax 52.0, Layer Density 40.3, DoF 33.0, Fog 100. NaN 0 (loud, held, corner pointer,
t = 3611, all-min, all-max, portrait, 1280×720).
Continuity (dt 0.0008): midpoint HEAD 0.36 % / new 0.28 % px > 4/255; reset t = 2.0 0.01 % both; 0.00 % > 16/255.
Timing (`mr_ab_coord`, 256, 40 cycles, T0 = 9, SRC=img, 5 rounds, load 2–5): paired median 1.25 / 1.11 / 1.12 / 1.00 / 1.04
(middle 1.11), min ratio 1.20 / 1.14 / 1.07 / 1.07 / 1.00; HEAD-copy control paired 1.05 / 1.00 / 1.06 / 1.04 / 1.02.

JSON: one sentence appended to each description; `params`, `features`, `x-meta` byte-exact.
Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass.

## Open calls
1. Moth orientation flip is the loud change. It also changes how it looks in a non-generative (image) input mode slot, where
   storage row 0 is at the top.
2. Moth pointer: the x offset stays mirrored and the camera still flips when the pitch passes overhead (pointer low on the
   screen). Both are HEAD behaviour, not changed.
3. Moth Time Rift near 1.0 tears the wings with black patches (HEAD). Not changed.
4. Parallax: the ripple glass is an always-on change to the background (no slider); amplitude is the `0.0085` in
   `glassBend`. Moving shimmer was not judged in the live app.

## Review round (coordinator: dust and storm tracks read as pasted-on overlays) — supersedes the idea 8 / idea 9 figures above

- Moth idea 8, rewritten: two drifting showers gate which cells fire (read at each event's birth, so no mid-life popping); two
  turned grids; three event types (short heavy alpha stub, long curling beta, decay with 2–3 unequal daughters); varied
  length, bend, opening angle, rate and brightness; ends taper; vapour widens and fades with age; mostly white-blue with a
  faint tint on daughters. Sparser by default. Alone: 1.95 % / 0.90 % (t = 4), 1.34 % / 0.62 % (t = 17) px > 4/255 / > 16/255.
  Storm Intensity 0→2 moves 3.9 % (t = 4), 4.5 % (t = 17) (HEAD 0.17 %; the first version's 22 % was the even confetti).
  Storm 0 = identical to idea-off. Timing (`mr_ab` 256, 4 rounds, load 7–10): paired median 1.10 / 1.03 / 1.12 / 1.12 vs
  control 0.99 / 1.01 / 1.02 / 1.02 → about 1.1×. NaN 0 (t = 3611, all-max).
- Parallax idea 9: dust rewritten here, then removed on re-timing; the parallax section above gives the final state.
- Final gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass.

## Coordinator tune (after the fork's last report)
- parallax ripple glass: the 62 rad / 0.0085 bend tore the synthetic scene's ring edges into ragged double lines. Now
  `ridge = uv.y*30 + 1.4*sin(uv.x*5 + 0.23t) - t`, bend `(sin(ridge), 0.3*sin(0.57*ridge + 8*uv.x)) * 0.0065`.
  Glass alone moves 3.23% of pixels >4/255 (0.84% >16/255) at 768x432, t=9, thumbnail scene. Precommit + naga-wasm pass.

---

# NOTES — fork B (sonnet/batch-63): gen-alien-flora-ecosystem, gen-kimi-nebula

SwiftShader only; no real-GPU visual QA is claimed. Scratch (renders, variants, HEAD copies): `<S>/b/`, `<S>/headsrc/`.
Neither file claims a §12.2 row; all four ideas are domain-native. No spring, ripple overlay, IQ palette, extraBuffer use or
new param. Saved `params` and `x-meta.upgrade.params` untouched; JSON change = one sentence appended to each `description`.

## gen-alien-flora-ecosystem

Kept: 4 sliders and roles; terrain, lattice, stem/cap/primordia shapes (at density ≤ ~0.8), sway, camera path and mouse
mapping, species colours, hygrophanous front, guttation, allelopathy ring, spokes, primordia, SSS/rim/fog/alpha.
A packing: pre-ACES display RGBA (C unread). ACES on writeTexture. Unchanged.

Ideas (marked `── Idea:`):
- **Foxfire gill light** — `discViewFactor()` (exact element-to-parallel-disc view factor) lights soil (per cell, faded
  before the cell edge), stem and primordia; the flat cap underside shows glowing lamellae. Scaled by Glow, lifted by mids.
- **Pellucid-striate margin** — `lamellae()` (integer gill count + lamellulae, pixel-footprint anti-alias) shows through the
  water-soaked side of the existing drying front as dark lines with foxfire between.

Rescues (**default picture changes completely** — it is now the right way up):
1. Upside down in the app. HEAD flipped `uv.y` (added 2026-10-18 from unflipped harness PNGs). `makeBlitWGSL(false)`
   (`ShaderTemplates.ts`) maps NDC bottom to texture row 0, and HEAD stored the sky in row 0, so soil hung on the ceiling.
2. Ray overshoot into caps: `length(p*(1,2,1)) - R` overestimates up to 2x. Debug render of HEAD: 3.3 % of pixels were
   "hits" with SDF < -0.01 (exactly the bright half-moon on every cap). Now an ellipsoid distance with the same zero set.
3. Only the current cell's plant is evaluated, so rays landed inside neighbour caps (sliced caps, horizontal stripes at
   density 1; a stray triangle on one cap at default). Step capped at cell border + neighbour clearance; cap radius clamped to
   0.4 cell (bites only above density ≈ 0.81).
Cost offset: hit epsilon `0.001 + 0.0003 t` (below one pixel).

Measured (384x224): idea 1 moves 52 % / 61 % of pixels (t=4 / t=17), idea 2 5.3 % / 7.9 %. meanL 0.134→0.146 (t=4),
0.136→0.152 (t=17); meanA 0.99 unchanged; NaN 0. Rescues-only vs vertically mirrored HEAD: 16–18 % of pixels.
Cost (mr_ab_coord, 384, load avg 12–21): first version 1.24–1.41x → trimmed (looser clearance, epsilon) → p25 1.01 / 0.91,
paired median 1.01 / 1.12 (min 1.21 / 1.26; HEAD-copy control min 1.04 / 1.25) ≈ **1.1x**.

## gen-kimi-nebula (public/shaders/gen_kimi_nebula.wgsl)

Kept: everything on the previous `Ideas:` line, 4 sliders, fbm/warp/palette, ripples, wind swirl, star cutoff/twinkle/colour/
spikes, input mix, chromatic offset, depth. A packing: ACES display RGBA (C unread). Unchanged.

Ideas:
- **Herbig–Haro jets** (`hhJet`) — two protostars at fixed aspect-scaled positions: precessing bipolar beam, outward knots
  (Speed slider; static at Speed 0), bow-shaped working surfaces with [OIII] apex, dark edge-on disc (also adds to alpha),
  outflow cavity; coordinates bent by the existing domain warp.
  Review round (v1 read as ruled vector art with twin clean crescents): two shared `noise3` taps now wander the axis, mottle
  width/brightness, vary knot spacing and tear the bow shocks; the lobes differ in reach, brightness, curvature and which
  wing trails, differently on each jet; foreground attenuation (existing `dustRaw` + `density3`, wavelength dependent) hides
  and reddens stretches. Crops: `<S>/b/J3_4_jets.png`, full frame `<S>/b/J3_17_full.png` (v1: `<S>/b/n_kimi_hdcrop.png`).
- **Photoevaporation streamers** — one `noise3` on (direction vector, radius + time) inside the ionized bubble; strands
  advect toward the star, gated by `ionized` and the mid-scale density.

Rescues:
1. Pointer and click shells mirrored in Generative presentation: `p` is built from storage rows (row 0 = screen bottom) but
   the pointer was used top-down. Now `1 - y` for both. At default pointer (centre) no change. Image-input chaining would see
   the opposite mapping (same trade-off as the batch-57/58 gen fixes).
2. Faint stars boiled: `hash3(cell, time*0.01)` re-rolls the hash each frame (and since 2026-11-21 also the dot's jitter and
   colour). HEAD, two frames 1/60 s apart: 0.32 % of pixels change > 20/255, only 352 of 474 point pixels shared. Constant z:
   0 %, all shared. NEW: 0 % > 20/255, 603 of 607 shared. Faint star positions therefore differ from any given HEAD frame.

Measured (384x224): jets move 3.5 % / 3.6 % of pixels (1.0 / 1.2 % by > 20/255), streamers ≈ 2 % (the bubble is small; visible in crop
`<S>/b/C_kstream4.png`). Rescue-only vs HEAD 0.4–0.5 %. meanL 0.572→0.573 (t=4), 0.584→0.584 (t=17); meanA +0.003; NaN 0
(also sliders all 0 with silence at t=60, and sliders all 1 + loud audio + held pointer + click).
Cost after the jet rework (mr_ab_coord, 384, T0=4, load avg ~14): min 1.19, p25 1.06, paired 1.08 (HEAD-copy control 1.07 /
1.00 / 1.02) ≈ **1.1x**.

## Not changed / open
- kimi: the pointer "wind swirl" rotates noise space about the origin, so a pointer near a corner smears the gas into long
  streaks (pre-existing).
- flora: held-pointer "nurture" maps the pointer to world x/z, not to the ground point under the cursor (pre-existing).

## Gates
wgsl precommit gate 2/2, naga-wasm 2/2, dead sliders 2 defs / 0 new, extraBuffer audit PASS.

---

# NOTES — fork C (supernova-core, interactive_neural_swarm)

All renders and timings are SwiftShader (`agents/mr_wide.mjs`, `mr_ab.mjs`, private `agents/mr_multi_forkC.mjs`: one frame per
job, valid because neither file reads C). No real-GPU visual QA. Evidence in `<scratch>/c/`. "moved" = share of pixels whose RGB
differs by more than 2/255; supernova at 384x224, defaults, audio .3/.2/.1, mouse centre.

## supernova-core

Kept: every HEAD line (additions only): epoch, shells, RT fingers, ideas 1–5, rays, click rings, fog, ACES + gamma + dither,
premultiplied alpha, slider roles. A = premultiplied display RGBA, C unread.

Ideas (domain-native, no §12.2 row)
- Idea 6, circumstellar string of pearls: tilted fixed ring (radius .43, 19 knots), faint teal until `blastRadius` reaches it,
  then knots ignite on hashed delays. Alone: 4.3 % (t .4), 6.3 % (t 2), 11.5 % (t 4), 13.0 % (t 17).
- Idea 7, ejecta bullets: 7 clumps (const table) at 1.12–1.31 x blast radius with parabolic bow shocks and wakes, added after
  the fog, with their own coverage in alpha and depth. Alone: 4.6 % (t 1), 4.1 % (t 4), 2.2 % (t 7), 0.3 % (t 10), 0 (t 17):
  by design they leave the frame; they return every 25 s epoch.

Rescues: none.

Whole diff vs HEAD: 8.3 % (t 1), 15.5 % (t 4), 14.5 % (t 7), 13.0 % (t 17). meanL .154 -> .171 (t 4), .186 -> .202 (t 17);
meanA .234 -> .252.
Sweep NEW (t 4): Expansion 87.6, Ray Count 4.4, Shockwave 78.7, Chromatic 14.4 % (HEAD 86.4 / 4.5 / 76.7 / 14.4).
Cost: 1.26–1.27x (p25 and paired median, HEAD-copy control 0.94–1.01); one earlier run before the last trim read 1.32–1.35x.

Fixed during review, before report: first bullets read as a ring of identical outlined petals; cull box cut a visible line
through the pulsar beam (now windowed, light added after fog); per-pixel clump hashes replaced by a table.

## interactive_neural_swarm

Kept: placement, drift, topology, threshold gate, slider roles, signal ring, wavefronts, ideas 1–5, A = display RGB + max
activation in A.a, C unread.

Ideas (domain-native, no §12.2 row)
- Idea 6, growth cones: each soma's nearest partner (j > i) that is not yet wired gets a wavy neurite from both ends with three
  filopodia; reach grows as the gap closes; fades when the nearest partner changes. Alone: 2.0–2.4 % (t 2–17).
- Idea 7, back-propagating action potential: after an excitatory arrival a tapered streak in the neuron's own hue runs
  soma -> tip on each spine, narrowing and fading with distance, each branch with a hashed lag. Alone: 0.42 % (t 4),
  0.33 % (t 10) at 384x224; readable at 768x448, subtle in the pixel count.
Coordinator review round: the first version (round cream beads, 1.4–1.9 %) read as ornaments around each soma and was
replaced. Same round: growth-cone tip halos were cut at the pair midline (visible diagonal edge); now faded there.

Rescue
- R9 `maxActivation` (one number for the whole frame) was part of `signalField`: HEAD empty corners had alpha .22 (quiet, pointer
  in a corner), .48 (quiet, centre), .53 (default), .65 (loud), and depth ~.41 over nothing. Now per-pixel activation
  (activation x soma glow) plus a visible-brightness coverage term. Corner alpha .15, corner depth = input depth.
  Default: meanA .565 -> .237 (RGB untouched by this fix). Alpha by HEAD brightness band: dark .54 -> .16, mid .69 -> .65,
  bright .88 -> .91. The present blit ignores alpha, so only slot-chain compositing changes.

Also: `smoothFalloff` now squares instead of `pow(k, 2.0)` (same curve, cheaper).

Whole diff vs HEAD (RGB): 2.45 % (t 4), 2.46 % (t 10). meanL .079 -> .082 (t 4), meanA .565 -> .236.
Sweep NEW (256x144, t 6): Threshold 5.6, Signal Speed 18.3, Glow Radius 62.2, Density 87.9 % (HEAD 3.0 / 18.1 / 62.2 / 87.9).
Cost after the review rework: paired median 1.26x (HEAD-copy control 1.01); p25 1.34x with the control at 1.14 (loaded box).
First two versions were 2.2x (a neurite for every near pair) and ~1.35x; both discarded.

## Extremes (both)
Sliders all 0 / all 1, loud audio + FFT, held pointer, ripples, t = 0 / 600 / 3601, input depth 1, supernova epoch wrap
(t 24.9 / 25.05): 0 non-finite values, 0 validation errors.

## Gates (per file)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. Saved `params` identical; JSON: description only.

## Open calls
1. Supernova depth write rises with ejecta density (empty sky = 0 = "near" under the app convention). HEAD behaviour, unchanged.
2. Supernova still applies gamma after ACES (present blit applies gamma again) and the per-frame ray shimmer hash. Unchanged.
3. Supernova bullets are only on screen for roughly the first 8–9 s of each 25 s epoch at default sliders.
4. Swarm background mist is a 24x24 block grid, faint squares visible on the dark field. HEAD behaviour, unchanged.
5. Swarm growth cones jump when a pair crosses the wiring gate (axon replaces the two neurites in one frame).

---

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

---

# NOTES — fork E (gen-auroral-ferrofluid-monolith, gen-biomechanical-neural-mycelium)

Harness: `agents/mr_wide.mjs`, `agents/mr_ab.mjs`, `agents/mr_ab_coord.mjs`, SwiftShader, shared box (load 4–42).
Both shaders are stateless (C unread), so renders are single frames. Pictures judged flipped to app orientation.
Scratch `<S>/e/`: `g5_sheet.png` / `m3_sheet.png` (HEAD | NEW), `g5_crop.png`, `m3_crop.png`,
`myc_extremes.png`, `verify.py`. No real-GPU visual QA.

## gen-auroral-ferrofluid-monolith

**Kept:** SDF + 2026-11-28 march/normal rescue, glyph/chaos response, mouse pole, all four slider roles, aurora volume
(all ideas), corona, mirrored aurora (now a `mirrorSky()` function, same math), flux-line glyphs, ACES + HEAD gamma,
alpha, depth, saved params. **A packing:** ACES display RGBA, C unread (unchanged).

**Rescue (proved on HEAD):** substorm breakup phase was `time * (6 + 5*bass)`. Bass 0.30 → 0.31 moved HEAD 4.2 % of
pixels at t=4 but 24.8 % at t=600 (6.9 % > 8/255, mean abs .0050); NEW 0.0 % at both (mean abs .000036). Rate is now
6.0 and bass brightens the bands (`1 + 1.2*bass`). At silence the output is identical to HEAD (ideas off: max abs
6e-6); at bass 0.3 the rescue alone changes 9.9 % of pixels (band positions/brightness).

**Ideas**
- Idea 10 flux-chain droplets: 7 prolate beads + 7 satellites on dipole loops r = L sin²θ (axis of the flux glyphs,
  twisted field frame), analytic ellipsoids after the march. Dark liquid metal with the pillar's two lights, a
  noise-trembled skin and a soft mirrored aurora; silhouette coverage = gap-to-ellipsoid over the pixel footprint;
  veiled by the share of aurora in front (squared); count for depth and alpha. The dipole is held within 1.4 of the
  axis (`dropAnchor`) and radius shrinks near the lens. Alone: 1.0–1.7 % px at 256x144 (small, local).
- Idea 11 capillary ripples: pinch-off and re-entry of each loop launch a dispersive packet over the liquid (normal
  tilt, darker troughs, modest lip, faintly carried through the veil; no added light). Alone: 5–21 % px (3–13 %
  > 8/255) at 256x144.

**Review round (coordinator: droplets read as pasted glass marbles, young ring as a white arc):** removed the rim
term and rainbow curtain stripes from the bead material, added the coverage AA, scene lights and skin tremble; removed
the additive white ring glint, ramped young packets in over 1.1 s, made the ripple trough-weighted shading. 9 → 7
loops for cost. 512x288 / 3–4x crops (`g5_sheet.png`, `g5_crop.png`, `rip_off1.png` / `rip_on1.png`, `g6_sheet.png`):
no pale outline, no stripes, no white arc seen.

**Card change:** the carded Rosensweig hex lattice was built, rendered and removed (it hid the flux-line glyphs and did
not read as a lattice under the aurora). Capillary rings replaced it; see BRIEFS.

**Default look:** 6–23 % px > 2/255 (256x144; low end t=23 with loops behind the veil), 22–40 % at 512x288;
meanL within .005 of HEAD.
**Sliders** min→max % px (256x144): 56 / 76 / 67 / 33 (HEAD at 384x224: 57 / 79 / 69 / 33).
**Extremes:** held pointer + loud audio, far-corner pointer positions, all sliders 0, t=3600: NaN 0, no validation
errors. All sliders 0: beads render matte like the pillar; the ripples are hard to pick out there.
**Cost** vs HEAD (min / p25 / paired-median; HEAD-copy control in brackets): default, quiet box (load 2–5)
1.22 / 1.24 / 1.22 (0.94 / 1.09 / 1.10) and 1.15 / 1.11 / 1.14 (0.95 / 1.01 / 1.01); held + loud
1.02 / 1.13 / 1.08 (0.95 / 0.96 / 0.95). ≈ **1.15×**. The first review rework with 9 loops read up to 1.35 min
under load, hence 7.

## gen-biomechanical-neural-mycelium

**Kept:** lattice, camera/twist, hyphal jitter, packets, synapse firing, bridges + tip growth, septa, streaming, sine
distortion, march (0.7, 110 steps), four slider roles, ACES, alpha, depth, 2026-11-28 pointer rescue, saved params.
**A packing:** ACES display RGBA, C unread (unchanged). **Rescue:** none. The held-pointer domain pull moved verbatim
into `pulled()` so the hit shading addresses the same cell as the march. With both ideas off the output equals HEAD
exactly (silent and audio .3, pointer up).

**Ideas** (hit shading only; nothing added to `mapScene` work)
- Idea 8 calcium relay wave: every 4 wave-seconds a node ahead of the camera fires and neighbours follow one lattice
  hop at a time (Manhattan distance + per-cell delay), cyan-white front cooling to violet, filling soma and strand
  stubs, saturating blend (never additive). Clock follows Pulse Speed; off at 0. Alone: 14–26 % px at 384x224.
- Idea 9 bio-metal ferrule collars: two ridged steel rings with copper seats and a gap where a strand meets a node,
  sized with the cell, ridges flattened with distance. Alone: 12–13 % px.

**Default look:** 23–32 % px > 2/255; meanL .152 → .158.
**Sliders** min→max % px: 100 / 57 / 92 / 87 (HEAD 100 / 50 / 91 / 87; measured before the last collar size/colour
tweak). NaN 0 including held + loud, corners, all sliders 0, t=3600.
**Cost** vs HEAD (min / p25 / paired; control): 1.07 / 0.95 / 1.13 (0.98 / 1.00 / 1.07) quiet box; held + loud
1.18 / 1.06 / 1.09 (1.04 / 1.05 / 0.98); one run under load ~40 read 1.41 / 1.26 / 1.29 (1.10 / 0.98 / 1.10).
≈ **1.05–1.1×** (on top of batch-58's ≈1.28× over its own base).

## Gates (both)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer 0 new. JSON: only `description` appended; params
byte-exact; features unchanged. `reports/*` churn left for the coordinator.

## Open calls / unverified
1. Ferrofluid ripples are subtle in stills against the speckled surface (clear in an on-minus-off difference);
   motion not watched.
2. Droplets are still free-floating glossy beads and could read as separate objects; they are not mirrored in the
   column and cast no shadow. Where much aurora lies in front they fade to ghosts. With the pointer far out they stay
   by the pillar while the flux glyphs follow the true pole.
3. Mycelium collars read as bold stripes on near strands at Network Density 1.
4. HEAD behaviour not changed: ferrofluid surface speckle, mycelium thin-strand break-up and unshaded exhausted rays.
