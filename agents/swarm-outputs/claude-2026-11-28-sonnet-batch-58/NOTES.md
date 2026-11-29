# sonnet/batch-58 — NOTES (forks A–E concatenated)

---

# NOTES — fork A (gen-crystalline-nebula-weaver-forge, gen-chromodynamic-glass-labyrinth)

SwiftShader renders only (384x224, t = 4 unless said, defaults, audio .3/.2/.1). No real-GPU visual QA.
"px" = % pixels differing > 2/255 in rgb. Scratch: `<scratch>/a/`.

## gen-crystalline-nebula-weaver-forge
Kept verbatim: KIFS folds/rotations/iteration mapping, 1.5 void, forge core + `coreState()`, threads, refraction + Cauchy exit, fold-count tint, step AO, four param roles.
Added
- Idea 7, Strömgren ionisation zoning (`stromgrenR`, `ionZones`, `zoneColor`): teal [O III] inside, H-alpha rose at the front, HEAD blue outside; applied to the existing nebula accumulator and the facets' "internal glow" mix. Radius ∝ cbrt(core output)/density^(2/3). Alone moves 36 / 41 / 53 % px (t = 4 / 1.3 / 17).
- Idea 8, piezoluminescent pressure front (`pressureFront`, `frontBand`): one shell per core beat (same rate, launched at the peak), flashes crystals and the gas. Alone moves 30 / 12 / 12 % px.
Pure optimisation: the two loop-invariant KIFS rotations hoisted. With both ideas disabled the file renders identical to HEAD (0.0 % px at all three times).
Rescue: none (sweeps, held pointer, 500-step march check all clean).
A packing: ACES display RGBA, unchanged; C unread.
HEAD → new: meanL .169→.189 / .177→.182 / .183→.191. All sliders live; max sliders + max audio is washed at HEAD too (meanL .418→.450).
Cost: wall A/B 256² paired median 0.95x; CPU-time 1.04x (HEAD-copy control 1.04x), one earlier CPU-time sample 1.18x.

## gen-chromodynamic-glass-labyrinth (trimmed after coordinator review, 2026-11-29)
Kept verbatim: warp/repetition/smax SDF, parity spin and per-cell ior/hollow, interior march + Beer-Lambert, Cauchy, Schlick entry/exit, reflection march, camera rescue, four param roles.
Added
- Idea 7, colour-confinement flux tubes (`cell_frame`, `cell_local`, `edgeGlow`, `fluxTubes`): filaments on the cube-frame edges, one charge colour per axis (parity swaps), travelling pulses, seen along the refracted interior rays. One candidate edge per family (quadrant of the green ray's middle); red/blue measured at the same ray fraction. Screen-weighted by `1 - luma` so bright bands are not bleached; mids brighten. Alone moves 32 / 40 / 13 / 39 % px (t = 4 / 11 / 1 / 11.3).
- Idea 8, SDF-curvature bevel flash (§12.2E): ONE tap of `map()` along the inward tangent (toward the cell centre); convex rims/bevels glint along `refl`; treble lifts. Alone moves 16 / 20 / 6 / 17 % px.
Trim from the first version (review: 1.25-1.48x, meanL +25 %): curvature 4→1 tap; 4-corner search → 1 edge (4→1 was pixel-identical at the 2-corner and 1-corner steps against the previous 4-corner build); cos wave → smooth triangle and rational Beer-Lambert for the tubes; thinner skirt (x^3) and lower gains; pure reuse of march samples (camera march → primary march, primary-hit normal, interior exit normal). With both ideas disabled the file renders identical to HEAD (0.0 % px at t = 1, 4, 11, 11.3).
Rescue (held pointer only): `warp_p` scales the domain by 0.5+mouseY, `map()` did not divide. Now `d * warp_inv` (private, set in main; exactly 1.0 unheld). Output after the trim is identical to the first rescue build (0.0 % px at all three held positions).
- hits with d < -0.002: (0.8,0.9) 16.8 → 1.6 %; (0.5,1.0) 35.3 → 3.7 %.
- (0.2,0.1), scale < 1: unconverged rays 8.5 → 2.7 % (negative-d 5.3 → 6.0 %).
- Held picture changes loudly: 94-98 % px, meanL .250→.227, .148→.177, .290→.250 (rescue alone).
A packing: ACES display RGBA, alpha unchanged.
HEAD → new default: meanL .251→.281 (+12 %, t=4), .251→.288 (+15 %, t=11), .298→.309 (+4 %, t=1), .144→.187 (+30 %, t=11.3, a dark frame). 20-55 % px. 0 NaN.
Cost: wall `mr_ab` 384, interleaved, 48 cycles x2: min 1.09/1.26, p25 1.27/1.20, paired 1.22/1.22 (HEAD-copy control 0.95-1.10). Process-tree CPU time 1.23/1.27 (control 1.05). Control-adjusted about 1.15-1.25. Three 20-cycle runs under rising load swung p25 1.28-1.48 with control 1.01-1.23.

## Formula rows used
§12.2E SDF curvature (labyrinth only). All other new ideas are domain-native.

## Open
- Labyrinth: ~1.5 % of rays still exhaust 100 steps (HEAD behaviour; alpha 0.3 dots when composited) — now slightly more noticeable beside the brighter filaments.
- Labyrinth cost about 1.2x; shared box, coordinator may re-time.
- Forge default is more coloured (gas no longer uniformly blue). Labyrinth tubes and rims are subtler than in the first version.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2/2), extraBuffer audit 0 new.
JSON: description sentence appended on both; params / features / x-meta untouched.

---

# NOTES — fork B (gen-biomechanical-neural-mycelium, neural-raymarcher-gabor)

Harness: `agents/mr_wide.mjs` / `agents/mr_ab.mjs`, SwiftShader, box shared (load 4–25). Scratch `<scratch>/b/` (`sheet_m.png` HEAD vs NEW at t=4 and t=5.5, `sheet_g.png` HEAD / NEW / each idea off, `sheet_tex.png`). Mycelium sheets are flipped to app orientation. No real-GPU visual QA.

## gen-biomechanical-neural-mycelium

**Kept:** lattice, camera/twist, hyphal jitter, packets, synapse firing, bridge placement (hash > 0.7, anti-diagonal, radius 0.03), septa, sine distortion, march (0.7, 110 steps), 4 slider roles, ACES, alpha, depth, saved params. **A packing:** ACES display RGBA, C unread (unchanged).

**Rescue R1 (proved on HEAD):** pointer pull and synapse point mirrored vertically in the app. Held vs idle, displayed-row change centroid (0 = screen top): HEAD pointer y=0.1 → 0.73, y=0.9 → 0.27; NEW 0.1 → 0.25, 0.9 → 0.72. Idle default picture is not affected by this.

**Ideas:**
- Idea 6 apical tip growth. **Deviation from card:** the one-sided grow-from-origin version (separate apex sphere, flash on the receiving node) cost 1.5–1.8×. Shipped tip-to-tip anastomosis instead: apices leave both nodes, swell (capsule radius +0.05, ×0.3–1 by distance from the lens), meet at the midpoint as a fusion bulb, hold, autolyse back. Amber = shaded hit colour plus a saturating blend toward amber from the march accumulator (never additive, eased off near the lens). 9.1 % px > 2/255 at 768x448 t=4.
- Idea 7 cytoplasmic streaming: stretched grains (vesicles bright, organelles dark) advected along each strand's axis on hit surfaces; faded far away and dimmed near the lens. 10.1 % px at 768x448 t=4. Sub-pixel on far strands by design.
- Plumbing: surface attributes now come from one extra `mapScene` at the hit point (replaces loop-carried `hitAlong` / `hitPacket`).

**Default look change:** 18.8 % px > 2/255, meanL 0.152 → 0.156 (ideas; bridges are now at varying growth stages).
**Sliders** min→max % px: 100 / 51.2 / 91.2 / 88.8 (HEAD 100 / 52.8 / 91.3 / 89.3; measured before the review colour/size edits). NaN 0 at extremes (re-run after review).
**Timing** vs HEAD after review (128 px, load 5–10): min 1.31/1.25/1.23/1.20/1.27/1.30/1.97/1.28, paired-median 1.27/1.35/1.24/1.32/1.29/1.28/1.40/1.15 → ≈ **1.28×**, at the cap and noisy (coordinator read 1.14–1.15 on the pre-review file). The lens-size term shows no measurable cost. The march accumulator for the apex halo is ≈ 0.1 (removable if a quiet-box run exceeds 1.3×).

## neural-raymarcher-gabor

**Kept:** march/chroma/fog/rim, bank orientations + pointer/camera rotation, freq, sigma/gain on mouse, Ideas 1–4, activationVis blend, ACES, alpha, depth, saved params. **A packing:** A unused, C never read (unchanged). **Rescue:** none.

**Ideas (both scaled by Activation Visualization, so p2 = 0 is pixel-identical to HEAD: measured max diff 0):**
- Idea 5 contour spike trains: only the dominant orientation conducts; the contour is parameterised by x (flatter than 45°) or y (steeper) from the energy doubled-angle vector, so directions never cross. Short dashes, energy- and coherence-gated, one muted palette hue per orientation, mix ≤ 0.75 (no additive white). Phase is in screen pixels (not pointer-anchored). 2.4 % px at 768x448 t=4.
- Idea 6 junction somata: coherence low AND energy high → warm (dimmer) cell body at line ends, corners, blobs. 1.7 % px (point-like by design). §12.2A Structure-tensor orientation row, applied to the Gabor energies (also gates Idea 5).
- Review history: v1 thresholds (0.06..0.5) painted a full-frame bar grid (bank energies run 0..18); v2 (four channels at once, near-white additive) read as white zigzag scribbles; v3 used the live pal0..pal135 tint and sparkled rainbow because those cycle with raw energy. Current version is v4.

**Default look change:** 3.9 % px > 2/255 at 768x448, meanL 0.317 → 0.321. Flat source and Activation = 0: pixel-identical to HEAD (re-measured after review).
**Sliders** min→max % px: 11.6 / 100 / 100 / 99.0 (HEAD 12.2 / 100 / 100 / 99.2; measured before the review edits). NaN 0 at extremes (re-run after review).
**Timing** (192 px, after review, 2 rounds): min 1.00 / 1.06, p25 0.95 / 1.27, paired 0.96 / 1.11 → ≈ **1.0–1.1×**.

## Gates (both files)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer 0 new. JSON: description appended only; params byte-exact; features unchanged. `reports/*` churn from the gates left for the coordinator.

## Open calls / unverified
1. Gabor: both ideas now cover little area (2.4 % / 1.7 %); the subtlety is the price of removing the glitch look. A dash can jump axis where a contour crosses 45° (or as the pointer rotates the bank).
2. Gabor: fog polarity and the layer-zoom sawtooth pop from batch-53 are still open; `atan2(mouse - 0.5)` makes the bank rotation jump when the pointer crosses the left half-line (HEAD, not changed).
3. Gabor Network Depth (p1) is weak (≈12 % px), as at HEAD.
4. Mycelium: thin-strand break-up (sine distortion vs 0.02 radius) and 3–10 % unshaded exhausted rays are HEAD behaviour, not changed. Amber tips are deliberately restrained at range.
5. Only synthetic photo / grating sources used for the image file.

---

# NOTES — fork C (accretion forge, supernova core). SwiftShader only; no real-GPU visual QA.

Scratch: `<scratch>/c/` (`sweep.sh`, `contrib.sh`, sheets s1..s17). Saved `params` and `x-meta` byte-identical for both files.
Percentages = pixels with any channel moving > 2/255 at 384x224.

## gen-astral-plasma-accretion-forge

Kept: torus SDF + fbm + two-phase shear + flare smin, volumetric march, dust lanes, redshift, Rossby knots, Doppler, bloom / flare glow, reconnection knots, photon ring, auto + drag orbit, slider roles, ACES. A = ACES display RGBA (C unread).

Ideas (both domain-native, no §12.2 rows):
- Idea 8, Schwarzschild ray bending: `vel += -1.5 rs h² p / r⁵ dl`, symplectic Euler (conserves h), rs = HEAD's 0.2; capture replaces the straight-ray sphere; shadow radius = HEAD's photon-ring 0.5196. Disabling the bend alone moves 15.1 % (t 4), 15.7 % (t 33).
- Idea 9, plunging-region inspiral streams: log-spiral filaments with infalling clumps, evaluated at the bent ray's midplane crossing, reddened by `redshift_g`. 3.3 % of pixels (2.5 % > 8/255): bright arcs hugging the shadow.

Rescues:
- Camera never aimed at the hole (disk centre 87 % down the storage frame at t 0/15/40; half off screen). View basis now looks at the origin.
- HEAD march skipped most of the far side of the disk (y-squashed torus SDF overstates distance up to 4x; shown by an aim-only render, `s7.png`). Step limited by height over the annulus.
- `pow(negative, 2.0)` in Rossby knots -> square (SwiftShader squares it, so no change there).
- Core Density moved 3.7 % of pixels (extinction only); now also scales emission, factor 1.0 at 0.5. Sweep: 14.0 %. Accretion Spin 6.5 -> 13.6 %; Flux, Core Temp 100 %.

Performance changes to HEAD code (visible only as slightly different disk grain):
- fbm 5 -> 4 octaves (mean of the 5th added back); noise only for d_torus < 0.25 (was both layers < 1.2, one layer always); min step 0.05 -> 0.075 with emission weighted by 0.075/max(d, 0.05).
- exact-identity: dust early-out and reuse of map()'s two sheared frames (verified max diff 0.0).
- `wound` weight fades light bent > ~70° (removed a dotted sub-pixel ring at the shadow edge).

Default picture: 61.7 % of pixels differ from HEAD, meanL 0.036 -> 0.042 (t 4); mostly the framing rescue.
Cost: ~1.15x HEAD after coordinator review (was ~1.4x). mr_ab 384^2, 4 rounds x 30 cycles interleaved, load 8-12: min 1.17 / 1.13 / 1.14 / 1.05, p25 1.22 / 1.12 / 1.20 / 1.03; HEAD-copy control min 0.98-1.06, p25 0.96-1.04. One quieter round (load 2.6): min 1.26, p25 1.17.
Fix is bit-identical to the reviewed picture (max float diff 0.0 at t 4, 33, 97 drag/max sliders, 36011): snoise computes the 6 wrapped lattice coordinates once per cell instead of 24 (`corner()`), and both sheared frames share one atan2/pow/twist (`kepler_frames`). Far-side rescue untouched.
Sweeps/extremes: no NaN (t 0, 4, 33, 100, 36011; drag views; all sliders min/max). min sliders is black, as HEAD's `get_color(0)`.

## supernova-core

Kept: Sedov r~t^0.4 constants, four shells, RT fbm, reverse shock, light echoes, shadow cone, convection cells, rays, click rings, cobalt flare, fog, ACES + gamma + dither, premultiplied alpha, slider roles. A = premultiplied ACES display RGBA (C unused).

Ideas:
- Idea 4, limb-brightened O III / S II filament shell (near and far hemispheres, counter-drifting). Disabled alone: 43.8 % (t 4), 71.1 % (t 14). Strong; gain was lowered once.
- Idea 5, pulsar lighthouse (soft inverse-square §12.2F, row C): tilted rotating twin cones lighting ejecta, core flash once per turn (0.39 Hz at default, <= 0.64 Hz). 20.3 % (t 4), 31.8 % (t 14).

Rescues (proof on HEAD):
- atan2 seam in RT fingers: visible horizontal step left of centre at every t. Periodic noise, 19 cells.
- Companion spring in zeroed `extraBuffer[133..134]`: pointer never reached; now stateless. Pointer and click y flipped for generative present (HEAD click at screen top-left drew bottom-left in flipped view).
- Exposed by that: HEAD's `(1+dot)³` rim becomes a half-disc white-out once the pointer works -> restricted to outer ejecta facing the star, brightest near it. Pointer now moves 6.8-9.0 % at t 14 (shadow cone + local light); sweep at t 10 reads lower (1.6 % at 0.85,0.25, before the last rim broadening).
- Rays read `plasmaBuffer[1..8]` (never uploaded): HEAD FFT 0.9 vs 0 moves 0.00 %; now 8 bands of `extraBuffer[5..132]` (read only), 9.3 %.
- Unbounded blast radius (T 600/1500: only noise fingers, shells gone): 25 s epoch, ejecta fade in the last 3 s. t < 22 s timed as HEAD. NEW at T 1514 shows the full composition.
- `pow(negative, 2.0)` x2 -> squares.
- Chromatic Shift moved 0.2 % across its range: now also splits shock fronts (quadratic, ~sub-pixel at default 0.2); 14.1 %.

Sweep NEW (t 10): Expansion 88.5 %, Ray Count 5.4 % (HEAD 3.5; rays are faint at HEAD, left), Shockwave 94.2 %, Chromatic 14.1 %.
Default picture: 61.0 % differ (t 4), 83.7 % (t 14); meanL 0.078 -> 0.154, 0.104 -> 0.217.
Cost: ~1.15x (60-cycle run: p25 1.16, paired 1.18; noisier 40-cycle runs 0.96-1.69).
JSON: description appended; `mouse-driven` added (true now).

## Gates (per file)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass.

## Open calls
1. Accretion drag orbit keeps HEAD's pitch sense (generative flip not applied to camera drag).
2. Supernova ray shimmer is still HEAD's per-frame hash (flicker); untouched.
3. Supernova keeps gamma after ACES, so the new filament colours read pastel.

---

# NOTES — fork D (parallax_depth_layers, soft-vignette-bloom)

Scratch: `<scratch>/d/` (`q_sheet.png`, `q_rim.png`, `f_sheet.png`, `f_crop.png`, `g_sheet.png`, `ev_p.sh`, `tim_p.txt`, `tim_v.txt`, `scene_depth.png`, `mrd.mjs` = `mr_wide.mjs` + env `DEPTHPNG`, `diff.py`). Renders use the thumbnail scene with a hand-made scene-matched depth map (0 = near) unless stated. SwiftShader only; no real-GPU visual QA.

## parallax_depth_layers

ADD (both findable, `// ── Idea n:` comments + header `Ideas:`):
- Idea 7 — multiplane mist cels: 3 panes (depth 0.30/0.55/0.80), depth-tested per slice sample, density = Fog. One drifting bank field per pixel reused by all panes (middle pane takes its complement). Alone (512², t = 4): **76.8 % px > 4/255, 55.7 % > 16/255**, meanL 0.304 → 0.349.
- Idea 8 — head-lamp rim catch: where the map one step toward the pointer lamp is farther (`gO > gC`), the slab's facing rim lights warm; opposite polarity of the contact shadow, reuses its probe (0 extra fetches). Alone: **1.60 % px (1.15 % > 16/255)** at centred lamp, 3.0 % with lamp at (0.15, 0.15) 768×448. Edge-local and subtle (`q_rim.png`).
- REPLACED after review: the back-light wrap (extra probe + colour fetch) kept the file over the cost cap.
- Orientation checked against app depth 0 = near, 1 = far: mist shows where sample depth > pane depth (behind it); rim where lamp-side neighbour is farther; shadow where centre is farther.

RESCUES
- Phase jump: HEAD, 384², 0.8 ms step across w0 = 0.5 (t = 0.5): **12.4 % px > 4/255, 5.8 % > 16/255**. New: **0.54 % / 0.00 %** (next step on the same slope 0.58 % / 0.00 %). Edge/shadow/rim blend over w0 0.42–0.58.
- Stair-stepped silhouettes (point-sampled depth magnified 1–5×): bilinear depth via `textureGather`; edge gradient comes from the same footprint (windowed 6f(1−f)), so HEAD's two extra gradient probes are gone.

KEEP VERBATIM held: slider roles, 5-slice composite, two-phase crossfade, sliceColor taps, rack focus, Beer-Lambert, head shear, contact shadow constants, extraBuffer[10] spin + mouseDown, ACES. Slice 0 now skips its jitter noise (it was multiplied by layer depth 0: identical output).
A PACKING: unchanged display RGBA mirror (C unread). Alpha: HEAD slab alpha, raised by mist × 0.5.
Diff vs HEAD at defaults (512²): scene depth 77.1 % px (58.2 % > 16/255), meanL 0.300 → 0.349, meanA 0.523 → 0.560; stock two-disc depth 69.6 %, 0.332 → 0.369. Fog 0 (rescues + rim only) 3.98 % px. **With no depth map (all 0) output is identical to HEAD** (0.00 %).
Sliders 0→1 (% px > 4/255, 256², t = 4.3; integer t aliases x/y): Parallax 51.4, Layer Density 37.0, DoF 50.1, Fog 100. NaN 0.
Timing (`mr_ab` 384, 50 cycles, 5 rounds, alternating order, load 4–6): **within cap** — ratio to HEAD min 0.94/1.02/1.18/1.00/1.31, p25 1.03/1.09/1.08/1.14/1.08, paired 1.02–1.10. HEAD-copy control min 0.77–1.20, p25 0.84–1.07 (the one 1.31 min sat next to a 1.20 control). Previous version: p25 1.35–1.44.

## soft-vignette-bloom

ADD:
- Idea 4 — highlight-priority vignette (reworked after review): the tight bloom scale accumulates a quadratic knee above luma 0.86, tapered over its 5×5 grid; a near-white ember of at most 0.15 scene-linear is added in the darkened border, fading with distance past the iris edge. Measured in HEAD-black pixels (768×448): **max +0.127 display luma**, 1.9 % of frame. Alone: **7.0 % px (3.1 % > 16/255)** at 512², 4.3 % (1.5 %) at 768×448. Zero at Strength 0.
  - Rejected first version (relaxed the vignette from source luma): hard-edged near-source-brightness cut-outs.
  - Residual: tap spacing shows as faint horizontal striation on the far-corner title embers at 3× zoom (`f_crop.png`).
- Idea 5 — optical-axis ghost chain (§12.2F): 3 mirrored image-based ghosts through the vignette centre, per-channel Cauchy scale, 2 aperture taps per channel (18 taps), flux bright-pass, × Bloom Intensity, added after the vignette. Alone: **7.4 % px (4.9 % > 16/255)**.

RESCUE
- Vignette Strength 0 left pure-black edges (HEAD pixels (2,112), (381,112) = 0,0,0). Superellipse factor fades out below 0.5; ≥ 0.5 unchanged. At strength 0 the frame is bright/washed: that is HEAD's bloom + falloff gain with no vignette.

KEEP VERBATIM held: bloom pyramid, streak, halation, lensFlare, starburst, dirt, bokeh, haze, split tone, CA, grain, ACES, slider roles.
A PACKING: unchanged; alpha rule now also includes ghost light (`max(src α, bloom×vignette×2, ghost)`).
Diff vs HEAD at defaults (512²): 14.3 % px (8.0 % > 16/255), meanL 0.225 → 0.237, meanA 1.0. With both ideas disabled: **0.00 %**.
Sliders 0→1 (256²): Strength 91.6, Radius 53.3, Haze 42.4, Intensity 58.2. NaN 0.
Timing (`mr_ab` 256, 40 cycles, 5 rounds, load 5–10): **within cap** — min 0.89/1.13/1.36/1.19/1.13, p25 1.03/1.10/1.17/1.30/1.16, paired 1.05–1.18. Control min 0.75–1.23.

JSON: descriptions appended (updated for the reworked ideas); `x-meta.upgrade.params` added to soft-vignette-bloom (additive). `params` and `features` unchanged.

Gates (re-run after the fixes): precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. (Gate runs regenerated `reports/*`; left for coordinator.)

## Open calls
1. Rim catch is subtle (1–3 % of px); gain is the `vec3(0.36, 0.21, 0.07)` term.
2. Mist is the big default-look change (Fog 0.2). Strength = the `1.5` in `paneA`.
3. soft-vignette haze weights `(1 − depth)` = strongest on NEAR pixels under the app's map. Not changed (flip would kill the slider with no depth map).
4. soft-vignette `lensFlare` "ghosts" are three concentric blobs on the light, not ghosts. Left in place.
5. Parallax speed 0/0 still shows a 3× zoom (HEAD crossfade design).

---

# NOTES — fork E (vhs-chroma-bleed, gen-neon-lotus)

All measurements on SwiftShader; no real-GPU visual QA. Probe renders in `<scratch>/e/`.

## vhs-chroma-bleed

**Rescue.** HEAD per-row `microJitter` was a vertical offset of ±0.5·Noise·(1+treble) UV (±11 % of frame height at the default 0.2), turning the picture into row garbage; Noise 0.2 → 0 changed 67.6 % of pixels. Now ×0.02 (the original 9cebb6af used ×0.02 on its line jitter). **Default picture changes loudly** (HEAD → rescue-only 62.4 % of pixels > 8/255, meanL 0.365 → 0.364). Noise slider scales jitter, grain, head-switch skew and the new flag, bar and dropout strength (Noise 0 = no bar, faint flag, few dropouts).

**Ideas (all in main path, `// ── Idea n` comments; header numbering continues from the five HEAD ideas, whose comments are unchanged):**
1. Top-of-field flagging (§12.2B sync-pulse timing): exponential PLL-recovery skew on the first ~17 tape lines, whole-line (`timeBase`).
2. Rolling mistracking bar (§12.2B sync-pulse timing): band rolls at a rate set by Jitter Amount, saw-tooth tear, FM snow dashes, chroma killed 65 %.
3. Dropout comets + 1H compensator (§12.2B dropout bursts): sparse tape-line segments with exponential tail; picture underneath repeats the line above; bass raises the rate.

**Kept verbatim:** 4 params and roles, colour-under taps, cross-colour, chroma-drop rows, head-switch band, peaking, CA/tracking/scanline/vignette/warmth/roll-off/block/band helpers, ACES, source alpha, depth passthrough, pointer push.
**A packing:** ACES display RGB + source alpha (never read), unchanged. No history, no extraBuffer.

## gen-neon-lotus

**Rescues.**
- Petals were circular arcs (`cos(localTheta·0.5 + phase)` with localTheta only ±π/nP): flat disc with hue wedges. Outline now `base + (tip − base)·sqrt(1 − |lat|)` over the petal's own sector; shared notch radius; hue blends across the notch.
- Pointer lean and click rings were vertically mirrored in Generative present. Ripple at screen (0.25, 0.2): HEAD diff centroid y = 0.68, new 0.32.
- Bead seed taken from the wrapped sector (HEAD split a bead at the atan2 cut).
Flower/pad sizes, whorl scales and all colours unchanged.

**Ideas:**
1. Apex-converging venation (domain-native): veins at constant fraction of local half-width; faded below ~2 px spacing.
2. Cupped petals + Fresnel–Schlick margins (§12.2F): across/along cup normal → side shading + grazing neon rim.
3. Imbricate whorls (domain-native): each upper petal occludes (0.62) and contact-shadows (0.6) what lies beneath, pad included.

**Kept verbatim:** receptacle, beads/Cauchy rims, drop field, pad, nyctinasty, hue wheel, midline vein, edge glow, click rings, ACES, alpha and depth formulas, 4 params.
**A packing:** ACES display RGBA, unchanged.

## Measurements (384x224 lotus, 512x288 VHS; pixels > 8/255; NaN 0 in every render)

| | vhs-chroma-bleed | gen-neon-lotus |
|---|---|---|
| HEAD → new at defaults | 65.2 % (rescue-only 62.4 %) | 5.7 % of frame, 92 % of the central flower disc (rescue-only 4.6 % of frame) |
| meanL HEAD → new | 0.365 → 0.368 | 0.080 → 0.075 |
| idea 1 alone | 2.0 % (t 4), 0.9 % (t 7.3) | 0.9 % frame / 15.9 % disc |
| idea 2 alone | 6.8 % (t 4), 0 % at t 7.3 (bar is off-screen ~13 % of its cycle) | 1.4 % / 23.5 % |
| idea 3 alone | 1.4 % (t 4), 0.5 % (t 7.3) | 4.9 % / 84.7 % |
| slider 0→max, % moved (x,y,z,w) | 32 / 72 / 17 / 24 | 6 / 19 / 8 / 8 |
| SwiftShader cost vs HEAD (load 15-25) | paired-median 1.03-1.09 | paired-median 1.12-1.33 (median 1.28), p25 1.08-1.52 (median 1.17); borderline, re-time on a quiet box |

Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extrabuffer audit PASS (neither file touches extraBuffer).
JSON: description sentence appended on both; features, params, x-meta unchanged.
Lotus pointer/ripple orientation relies on the verified Generative-present Y flip (harness PNGs viewed flipped); not re-checked in the built app.

## Open calls
- Lotus whorl radius scales by layerScale² (HEAD), so whorls 2 and 3 mostly sit under the seed pod and stamens; resizing is a taste change, not made.
- Lotus flower is small against the pad (HEAD sizing), so frame-level pixel % are small although the flower itself changes completely.
- VHS: the "Jitter Amount" slider still only sets drift speed (plus now the bar roll rate); names vs roles are HEAD's.
