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
