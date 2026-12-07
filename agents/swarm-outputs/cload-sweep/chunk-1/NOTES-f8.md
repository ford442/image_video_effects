# NOTES — fork f8 (opus/cload-sweep-1)

Shared mechanism: history lives in A.a as a NEGATIVE value (−trace − 1e-4), A.rgb = display colour. C.a < 0 is the
validity sentinel, so zero C and another effect's C (alpha ≥ 0) read as "no trace": proven, SEEDC=1,0,1,1 render is
bit-identical to the unseeded one (both files). writeTexture rgb/alpha/depth semantics unchanged; only A.a changed meaning.
Decays are per frame → length scales with frame rate (open call, as batch-42 #4). Harness frame step is 0.1 s, so judge
the trails with 60 fps-equivalent renders (240 frames / 4 s); at 10 fps they show as stepped copies.

## neural-raymarcher-gabor (image input)
Kept verbatim: Ideas 1–6, 5-layer march, sliders, writeTexture alpha (dominant orientation) and depth.
In the diff:
- Idea 7 axonal calcium tail (THE READ): prev = −C.a at the same texel (exact textureLoad, sentinel-validated);
  calcium = max(spike, 0.85·prev·conduct), conduct = Idea 5's drive·coherence gate (only conducting contours keep
  history; the photo is never blended with C, still image stays sharp). Tail = calcium − spike, drawn green-cyan-shifted
  spike tint, ≤ 0.45 mix.
- Idea 8 integrate-and-fire somata: 4 exact C taps (±5 px, clamped) average incoming calcium; junction somata (Idea 6
  gate) add a warm flash when it arrives.
- HEAD never wrote A; now A = (display rgb, −calcium − 1e-4).
Renders (384², 40 fr, img, defaults): meanL 0.379 → 0.381, 2.1 % px moved (tails along the disc contours). Gratings
source at 60 fps-eq (256², 240 fr): 36 % px (tails behind every travelling dash band), Idea 8 alone 2.7 %.
Frame 1 (zero C): bit-identical to HEAD. T0=600 + audio 1,1,1: nan 0, meanL 0.388. Bounded (trace ≤ 1, k < 1).
Sliders (128², min→max % px): 24.6 / 100 / 100 / 99.8. Timing 256²×10×4 interleaved: NEW paired-median 1.08
(min 0.93, p25 1.18) vs HEAD-copy control 1.45 (box very loaded — coordinator re-time).

## poincare-tile (image input)
Kept verbatim: Ideas 1–6, Möbius motion, ripples, sliders, writeTexture alpha/depth, outside-disk branch.
In the diff:
- Idea 7 isometry wake of the {p,q} net (THE READ): prev = −C.a at the texel; wake = max(net, 0.88·prev); tail drawn as
  faint blue-grey ink under the live net (≤ 0.6). Only the net carries history; tiles/photo never blended with C.
- Idea 8 tile-generation steps: colour × (0.90, 0.92, 0.96)^min(folds, 6) (Idea 5's inversion count) — discrete,
  cooler generations toward the rim (Circle-Limit diminution).
Renders (384² 60 fps-eq): meanL 0.456 → 0.434, ~85 % px moved (mostly the generation steps); wake alone 31.5 % px
(256², 120 fr / 2 s), generation steps alone 84 % (meanL −0.03). Frame 1: differs from HEAD only by Idea 8 (stateless).
T0=600 + loud: nan 0, meanL 0.459. Sliders: 100 / 99 / 98.9 / 91.7 % px. Timing: paired-median 1.01 (control 0.99).

Gates: precommit 2/2, naga-wasm 2/2, dead sliders PASS, extraBuffer PASS. JSON: description sentence + "temporal".
Open calls: frame-rate-dependent decay (both); at very low fps (SwiftShader) the poincaré wake shows stepped copies.
