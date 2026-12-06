# NOTES — fork E (pixel-tornado, chroma-vortex)

Renders: 384x224, 40 frames, t=4, JSON default params, mouse (0.5, 0.5) up, audio .3/.2/.1, thumbnail scene, 0=near synthetic depth.
"Moved" = % of pixels whose max RGB difference exceeds 0.02 (display-linear PNG values). Scratch: `/tmp/claude-0/s/907437674025/scratchpad/e/`
(`abl/`, `cvabl/`, `sw/`, `cvsw/`, `st/`, `pf/`; `diff.py`, `crop.py`, `sweep.py`). HEAD sources: `<S>/headsrc/`.

## pixel-tornado   (A packing: ACES display RGBA, unchanged; no C reader; B untouched)

Files: `public/shaders/pixel-tornado.wgsl`, `shader_definitions/image/pixel-tornado.json` (description only). Header: `Upgraded: ..., 2026-12-06`.

| item | what | where in the WGSL | moved at defaults |
|---|---|---|---|
| Idea 7 | translation asymmetry: `twistA = twist * mix(0.62, 1.38, fastSide)`, fast side to the right of a meandering heading; `rotAngle` and `blurArc` use `twistA`, so the motion blur is longer on the fast side | `// ── Idea 7` after `twist` | 21.9 % alone |
| Idea 6 | three suction vortices orbiting the eye wall: Gaussian-cored extra spin of the sampling vector (`dS`, used by the 5 taps), plus a pale desaturated dust core (`satDust`) in the debris-wall look. Strength = Turbulence slider x (0.5 + Strength) | `// ── Idea 6` before the tap loop, and "Idea 6 (cont.)" after the debris mix | 3.1 % on top of Idea 7 |
| R1 rescue | `uv = (gid + 0.5) / dims` (HEAD sampled texel corners: a 2x2 blur on every pass-through pixel) | `let uv` | 16.2 % alone (sharper picture, meanL unchanged) |
| R2 rescue | debris spin and hook echo used `time * (rate + strength-slider term)`; now constant rates (0.125 / 0.165 cycles/s = HEAD's values at the default Strength) | `spin`, `hookArg` | 0 % at the default |

Proofs on HEAD (varying the input that exposes the defect):
- R2: T0 = 600, Strength 0.50 -> 0.52 moves 12.3 % of pixels on HEAD, 6.2 % now (the rest is the genuine strength change).
- Dead input: with silent audio the Turbulence slider 0 -> 1 moves 0.00 % on HEAD (treble jitter only, and `noise2` is a per-pixel hash, so its "scale" only re-rolls it) and 2.42 % now.
- Everything else on HEAD checked and found fine: atan2 uses are all periodic (`sin`, `fract(x/TAU)`), no NaN, aspect-correct pointer, audio from `plasmaBuffer[0]`, ripples read `.z` only.

Total HEAD -> new at defaults: 28.2 % moved, rgb mean luma 0.420 -> 0.425. Slider sweeps min -> max (new / HEAD, % moved):
Strength 59 / 60, Funnel Width 96 / 95, Turbulence 9.0 / 4.9 (at audio treble 0.1), Inward Pull 25 / 25. No NaN in sweeps, T0 = 600, held pointer + two ripples,
all sliders at 1 with the pointer in a corner, or loud audio. Timing new / HEAD-copy control: about 1.05-1.12 (load average ~50, noisy; coordinator to re-time).

Judgement calls worth a look on a real GPU:
- The first suction-vortex strength (spin x8, Gaussian 0.17-0.27 of the funnel width) tore angular chips out of the eye wall on the flat-colour scene, so the shipped
  strength is x4 with a 0.20 core. The idea is modest at the default (3 % of pixels); it grows with the Turbulence slider and shows more on a textured photo than on the harness scene.
- Debris no longer spins faster when Strength rises (cost of R2). If that coupling is wanted back it needs a bounded offset, not `time * slider`.

## chroma-vortex   (A packing: pre-ACES colour RGBA, A not read back, unchanged; display is ACES)

Files: `public/shaders/chroma-vortex.wgsl`, `shader_definitions/visual-effects/chroma-vortex.json` (description only). Header: `Upgraded: ..., 2026-12-06`.

| item | what | moved at defaults |
|---|---|---|
| Idea 3 | spectral fan: 5 taps across the R..B angle span per vortex, each channel integrates a triangular band (R taps 0-1, G 1-3, B 3-4); half-span 1.2x HEAD's offset so every channel centroid equals HEAD's tap; collapses to HEAD at Split 0; taps chained by angle addition (2 sin/cos pairs per vortex instead of 3); pixels with split < 0.0006 rad take one tap | 1.9 % at the default Split, larger as Split rises (hard 1-px red rim becomes a graded red -> yellow ribbon; checked at 8x and at Split 1.0, no ghost banding) |
| Idea 4 | Kelvin-wave core wobble: footprint radius `/ (1 + a*sin(m*atan2 + circ*t*0.6 + i*2.1))`, m = 3 (pointer vortex) / 2 (orbiter, partner); `a = mix(0.15, 0.035, Center Stability) * (1 + 0.8*mids)`; constant rate | 8.7 % alone; the m = 3 triangle is plain at strong settings |
| R1 rescue | Twist is -1..1 in the JSON but `clamp(zoom_params, 0, 1)` zeroed the negative half. Now clamps x to -1..1 | HEAD twist -0.8 vs 0: 0.00 % (byte-identical PNGs). Now -0.8 vs +0.8: 38.6 % (mirrored swirl). Default 0.2 and all positive values unchanged |
| R2 rescue | `uv = (gid + 0.5) / res` (texel corners) | 15.3 % alone (sharper) |

Total HEAD -> new at defaults: 21.4 % moved, mean luma 0.227 -> 0.226. Sweeps min -> max (new / HEAD, % moved): Twist (-1..1) 39 / 36, Split 13.5 / 12.5,
Radius 87 / 88, Center Stability 57 / 57. NaN 0 everywhere (sweeps, T0 = 600, loud audio, all sliders max, pointer parked at -1,-1).
Timing new / HEAD over 4 rounds on a box at load ~50: min ratios 1.08-1.35, p25 1.09-1.31, HEAD-copy control 0.95-1.48. Expected ~1.2x (15 vs 9 samples); re-time quietly.

Also: the `nParams` clamp now names every `zoom_params` field, which removes chroma-vortex from `dead_sliders_audit` "known baseline" (it was a static-analysis blind spot, the four
sliders are live). `reports/dead_sliders_audit_baseline.json` still lists the file; the coordinator can drop that entry.

Checked and left alone: the vertical dark wedge above the vortex in strong renders is the horizon being dragged by vortex 3 (vortex-by-vortex renders), not a seam; the c2 orbit adds
`bass*2` to a phase (bounded offset, the §3b form), so no change; the spiral SDF mask and spectral ramp are untouched.

## Gates (both files)
`wgsl_precommit_gate.py --files`: 2/2 (naga OK, bindgroup compatible, 0 pasted headers, 0 extraBuffer violations). `verify-naga-wasm.mjs --files`: 2/2 valid.
`audit_dead_sliders.py --files pixel-tornado chroma-vortex`: 0 new, 0 known. `audit:extrabuffer`: PASS. Gates regenerated `reports/*`; left for the coordinator.

## Not verified
No real-GPU or full-size visual QA. Frame-time ratios are from a heavily loaded SwiftShader box. Nothing was committed.
