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
