# NOTES — fork B (sonnet/batch-61): magnetic-chroma, crystalline-shatter

SwiftShader only; no visual-QA claim. Pixel % = share of pixels differing by > 2/255 (384x224 / 768x432, thumbnail scene,
defaults, mouse 0.5,0.5, audio .3/.2/.1). Timing = CPU ms per frame of the whole browser process tree, interleaved rounds
(box at load 35–45, where wall-clock min/p25 swung ±40 %); HEAD-vs-HEAD-copy control quoted. Harness:
`<scratch>/b/mr_cpu.mjs` (copy of `agents/mr_ab.mjs`, same bind groups).

## magnetic-chroma
Kept verbatim: 4 params and roles, channel offsets, RK2 + Lorentz smear, compass hue, N/S poles, filings, neon/bloom,
depth, A = raw field record (fieldStrength, influence, chromaticSep, alpha), C unread.
- Idea 6 dipole flux lines: ψ = cos α_N − cos α_S iso-contours, analytic gradient for constant width, faded where arcs pack
  tighter than a few px, pulses N → S, R/B fringe ∝ Chromatic, reach ∝ Radius, strength ∝ Field Strength. Moves 8.7 %.
- Idea 7 colour-purity error: shift = compressed log |B| (the file's own field), three guns with slightly different shift,
  channel shares sum to 1 per beam; amount ∝ Chromatic (0 at 0). Moves 32.0 %.
- Alpha adds flux coverage.
- vs HEAD: 31.5 % (t=4), 35.6 % (t=17, loud audio, pointer off-centre); meanL .439 → .440.
- Field Strength = 0: identical to HEAD (0.0 %).
- Sliders min→max: 62.5 / 75.6 / 77.4 / 5.2 % (HEAD 46.6 / 63.4 / 65.4 / 5.1). Falloff is weak at HEAD and stays weak.
- Timing 1.12× med, 1.18× min (control 1.08 / 0.89).
- Rescues: none.
- Seen but not changed: `falloff = 0` makes `smoothstep(radius, radius, dist)` (equal edges); renders without NaN here.

## crystalline-shatter
Kept verbatim: 4 params and roles, 5x5 Voronoi loop and d2−d1 edge, ribs, Cauchy split, Fresnel + flash, crack lines,
halo, branches, tint, pointer zone, bass → cell scale/refraction, alpha rule (+ star term), A = ACES display RGBA.
- Idea 6 chamfered shard edges: wall distance/normal = closest bisector among the 2nd site and 3 same-side cells (99.4 %
  of pixels identical to a full 25-site search; a numpy sim put wrong bevel-band pixels at ~0.4 %); lookup mirrored about the
  arris (reuses the 3 existing taps, so Chromatic carries), key-lit/shaded by the existing light, thin arris line. Tilt ∝
  Refraction. Moves 58.7 %.
- Idea 7 impact star at pointer: 13 kinked radials + up to 3 chord rings, per-piece refraction offset (∝ Refraction),
  gap shadow + crushed core (∝ Edge Glow); atan2 seam wrapped by arm index. Moves 4.7 %.
- Exact-output speed-ups (pixel-identical renders): cell hash computed once after the loop; the 3x3 branch layer only runs
  where nearCrack·branchSel·edgeGlow > 0.
- vs HEAD: 60.7 % (t=4), 60.9 % (t=17 loud); meanL .439 → .455. THE DEFAULT LOOK CHANGES (flat shards → bevelled glass).
- Refraction = 0 and Edge Glow = 0: identical to HEAD (0.0 %).
- Sliders min→max: 99.5 / 96.5 / 43.5 / 54.9 % (HEAD 99.8 / 92.7 / 45.0 / 53.7).
- Timing 1.09× med, 1.06× min (control 0.97 / 0.95). First drafts ran 1.7–2.4× and were reworked.
- Rescues (depth output only, colour unchanged):
  1. HEAD `textureLoad(readDepthTexture, coord)`: `depthRead` is [canvasW, canvasH] (`resources.ts`) while `coord` is in
     working size, so below render scale 1 it read a top-left crop. Now sampled at uv. Proof is by code reading; the harness
     uses equal sizes. About 240 other shaders match the same pattern (grep, unaudited).
  2. Groove sign: depth is 0 = near; HEAD subtracted the crack groove (cracks nearer than facets). Now added.
  I found no TS-renderer path that copies `writeDepthTexture` back to a reader, so both are contract-level fixes.
- Seen but not changed: alpha is 1 everywhere on opaque input (source coverage + additions) despite the semantic-alpha tag;
  bass scales the cell grid about the top-left corner, so far shards jump on loud audio.

## Gates (final files)
precommit 2/2, naga-wasm 2/2, dead sliders 2 scanned / 0 new, extrabuffer PASS. JSON: description appended only.
Off / corner states (pointer at 0.02,0.97 held, audio 1/1/1, t=31): nan 0, no validation error.
