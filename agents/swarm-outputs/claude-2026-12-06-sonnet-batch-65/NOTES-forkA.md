# NOTES — fork A (gen-bioluminescent-mycelial-nexus, gen-quasicrystal-iridescence)

Measured on SwiftShader, 384x224, JSON default params, audio 0.3/0.2/0.1, mouse up, `agents/mr_wide.mjs`; "% px" = pixels whose
max channel differs by > 6/255 (idea disabled in a scratch copy, same frame). Cost = `mr_ab_coord.mjs` interleaved, T0=4, with a
HEAD-vs-HEAD-copy control (box load 39–47, control itself read 0.85–1.16).

## gen-bioluminescent-mycelial-nexus  (A = ACES display RGBA, unchanged; generative orientation kept)
Ideas (header `Ideas:` extended, `Upgraded: …, 2026-12-06`)
- Idea 5 rhizomorph cords — one tube line in five (hash of the line's own warped cell id, constant along the line) is a 2.3x cord with
  a dark melanised rind and a wet sheen; fine hyphae unchanged. Domain-native (Armillaria); no §12.2 claim. Moves 52.5 % px at t=4, 46.0 % at t=604
  (6–53 % over t = 1..20 with the first 1-in-6 threshold; raised to 1-in-5 for consistency).
- Idea 6 foxfire — steady 525 nm self-emission on the fine hyphae x Glow Intensity, per-hypha slow breathing, dimmed in crevices and
  on lit faces; independent of audio. Domain-native; no §12.2 claim. 51.4 % px at t=4, 38.4 % at t=604.
Rescues (proved on HEAD)
- R1 held pointer dead: pull centre was a fixed world point at z = 0 while the camera flies along +z. HEAD held vs up: 39.8 % px at t=3,
  2.2 % at t=603 (sub-pixel noise). Fix: centre = point 3 units down the pointer's camera ray (aspect corrected, same y sense). Pointer up: byte-identical.
- R2 colour seam: `fract(p.z*0.2)` sawtooth cut a hard blue/green edge at every plane z = 5k (flat-colour debug render: straight vertical edges).
  Now periodic cosine ramp, same mean. 30.7 % px at t=4 (the near tube at z 4..5 goes from green to cyan), 61.9 % at t=604. LOUD but intended.
- R3 Glow Intensity moved 0.000 % px in silence on HEAD (33 % at default audio): cured by Idea 6 (glow sweep 0→3 now 83.5 %).
- R4 Subsurface Scattering dead: max change 5/255 across 0→1 (term is smoothstep(0,w,map≈0.1)·w ≈ 0.03). Now wrap diffuse
  (w = 0 hard Lambert); sweep 0→1 moves 75 %; 44.7 % px at default. Also drops one map() call per hit pixel.
Other sliders (JSON min→max, t=4): branching density 66.6 %, glow 83.5 %, mutation speed 59.7 %, subsurface 75.1 %.
Whole edit vs HEAD: 86.8 % px at t=4 (meanL 0.108 → 0.141, meanA .591 → .598), 96.0 % at t=604 (0.332 → 0.301). NaN 0. T0=600 checked.
Cost: ≈ 1.05x (interleaved paired-median 1.05, control 0.98; first run 1.06 / 0.94 / 1.13). Gates: precommit 1/1, naga-wasm 1/1, dead sliders 0, extraBuffer 0.
Not rescued / unverified: `hashLattice` = `fract(sin(n)*43758)` with n up to ~5e5 at t=600 (accurate on SwiftShader, may degrade on a
GPU with a coarse sin); `time * zoom_params.z` multiplies absolute time (a user slider, not per-frame audio); `uv` has no +0.5 (half texel).
Cords at the default look dark-brown/grey at distance (fog mixes them to the void) — worth a real-GPU look.

## gen-quasicrystal-iridescence  (A = ACES display RGBA, unchanged; slot effect, row 0 = top, pointer direct)
Ideas (header extended, `Upgraded: …, 2026-12-06`)
- Idea 3 STM-style relief — `quasicrystalG()` returns the sum and its analytic gradient (same cos loop + one sin per wave); the gradient is the
  normal (relief 0.12), lit by one lamp (upper left; the held pointer drags it), flank shading + tight specular, plus a bead of light on the
  n-fold sites (smoothstep(0.55, 0.9, qc)²). Domain-native; analytic-derivative trick in the spirit of §12.9 G (no saturated row). 57.8 % px.
- Idea 4 Penrose inflation — a third wave sum at 1/phi scale, its zero set drawn as a constant-width engraved dark-bronze seam (|qcS|/|∇qcS|) with a
  bright shoulder, minimum 1.3 px wide (the fixed width broke into dots at 256 px). Domain-native; no §12.2 claim. 46.7 % px (mostly the soft shoulder).
  Reads as nested closed contours with a ring at every n-fold centre of the coarse level (pentagonal at symmetry 5); it is not a tile web.
Rescues
- R1 film hue cast: a flat spectrum through `wavelengthToRGB` is (0.511, 0.377, 0.241) → film orange-yellow, no blue (blue-dominant px 0.00 %, mean RGB .60/.56/.32;
  function unchanged since 2026-04, so no earlier version to restore). Fix = luminance-preserving per-channel balance ×(0.737, 0.998, 1.560): 5.0 % px,
  mean B .321 → .351 at the default (gold base still dominates at the 25 % film weight). One constant: `vec3(1.0)` restores HEAD.
  OPEN CALL: the full energy normalisation ×(1.96, 2.65, 4.15) was tried and reverted — it also lifts the film's ~0.4 ceiling, but at the 0.35–0.9 µm
  thicknesses used here (optical path ~1.7 µm, high order) it washes the frame silver (saturation .46 → .33, meanL .49 → .52). Not shipped.
- R2 held-pointer bump: HEAD's `exp(-d²·800)` bump is a 74x40 px ellipse and changes at most 4/255 (0.07 % px > 2): the pointer did nothing visible on HEAD.
  Now round (aspect corrected, visually no change: max diff 5/255). The pointer now acts through the lamp of Idea 3: 72.7 % px held vs up.
Checked, not defects: frame noise (`hash12`) is smooth in time and mild grain; 30 % px move > 6/255 per 1/30 s with turbulence 0 too (0.05 rad/s rotation on sharp edges);
Projection Angle 0→1 compares 0 and 2π (same picture, 0.8 %); 0.25 vs 0.75 moves 98 %. Orientation: slot effect (advanced-hybrid list), so
row 0 = top, as the Nov drainage comment says; if it is ever run as the generative source the gravity would flip with the present (not touched).
Sliders (0→1): symmetry 98.4 %, density 98.2 %, colour cycle 95.7 %, projection angle 98 % (midpoint test).
Whole edit vs HEAD: 83.3 % px (meanL 0.493 → 0.500, stdL .075 → .107, meanA .126 → .154). NaN 0. T0=600 identical stats.
Cost: ≈ 1.06–1.10x after the control (longest run: min 1.06, p25 1.29, paired-median 1.23, control .85/1.15/1.16; earlier rounds 1.09/0.75/1.35 min). Gates: precommit 1/1, naga-wasm 1/1, dead sliders 0, extraBuffer 0.
