# NOTES — fork D

## supernova-core
Kept verbatim: all 7 header ideas, sliders, alpha recipe, 25 s epoch, premultiplied gamma display packing.
In the diff:
- Idea 8 shock-heated afterglow (THE READ): exact textureLoad(dataTextureC, pixel); held = C·(0.86,0.74,0.58,0.80)·epoch·hot
  (hot = smoothstep on C luma 0.18..0.45, so dim filaments don't fill holes); out = max(now, held). Blue decays first →
  redward cooling. First try (k=0.93/0.88/0.80, no gate) muddied the whole remnant brown; trimmed.
- Idea 9 pulsar wind nebula: tilted synchrotron torus + outward wisps (bass) + polar jet around the core.
- Rescue: ray shimmer hash21(rf, time) re-rolled every frame (white-noise strobe) → value noise at ~3 Hz.
A packing: premultiplied gamma-encoded ACES display RGBA; C read back in the same space (no tone-map compounding).
Renders (384², 40 fr, t=4, defaults): HEAD meanL 0.239/meanA 0.346 → 0.246/0.352; 9.6 % px moved (afterglow alone 6.4 %,
rescue+PWN 3.2 %). t=600 + loud audio: meanL 0.255, no NaN, no runaway. 1-frame (zero C) render fine.
Timing 512/14: min 1.23 (noisy), p25 0.99, paired-median 1.00.
OPEN CALL: shader applies pow(1/2.2) itself on top of the present blit's gamma (double encode, §3b 9). Not changed: fixing it
darkens the whole picture and re-tunes every earlier idea.

## gen-alien-flora-ecosystem
Kept verbatim: all header ideas, cells, ecosystem, sliders, pre-ACES HDR A packing.
In the diff:
- Luminous spore fall: 3 ray slices before the hit, a falling 0.35-unit spore lattice in each cell's plant frame, only in the
  column under the cap; foxfire hue × Glow, treble raises density. (A per-pixel slice jitter gave confetti; removed.)
- Luciferin afterglow (THE READ): exact textureLoad(dataTextureC); only foxfire-hued (green-dominant) C light lingers,
  max(now, 0.86·C). C is HDR pre-ACES = same space as A.
Renders: meanL 0.154 → 0.155; 1.1 % px moved (spores ~0.9 %, afterglow alone only 0.2 % at harness frame step —
short wake behind falling spores / swaying lit gills; weak, honest). No NaN.
Timing 512/14: min 0.99, p25 1.07, paired-median 1.13.
Pre-existing (not changed): Sway slider multiplies absolute time (phase jump when it moves) — saved-param role.
Gates: precommit gate 2/2, naga-wasm 2/2, dead sliders PASS (0), extraBuffer violations 0.
JSON: description appended, `temporal` feature added; params untouched.
