# NOTES — fork f6 (opus/cload-sweep-1)

## gen-magnetic-storm
Kept verbatim: all 10 header ideas + 2026-11-29 rescues, sliders, ACES display RGBA packing, alpha recipe, pole/ripple y flip.
In the diff:
- Idea 11 westward-surge afterglow (THE READ): exact textureLoad(dataTextureC, coord) at the same pixel (a rotated/advected
  read smeared the static rays in a frozen frame, so it was dropped). Gate = aurora hue (max(G,R) − B, rejects cyan field lines,
  white flares and a magenta foreign C) × auroral zone (|radial| < ~0.2); per-channel decay (0.955, 0.84, 0.88) → green
  quenches first, red lingers; capped at 1.35·now + 0.02 per channel; max() in display space after ACES, before alpha.
- Idea 12 transpolar (theta) arc: sun-aligned arc inside the oval (capIn), drifting dawn↔dusk (sin(t·0.07) + bounded mids
  offset), beaded, Storm Power gain.
A packing: ACES display RGBA (unchanged), C read back as display colour.
Renders (384², 40 fr, t=4, defaults, centre pole): meanL 0.402 → 0.404; 4.2 % px moved vs HEAD (arc 3.8 %, afterglow 0.4 %
at defaults — weak: the aurora changes slowly; 1.6 % px with Flow 1, Storm 1, held pointer, audio 0.6 — visible as embers
trailing round the oval). Frame N vs N−1: 90.0 % (HEAD 89.9 %) — no added static smear. Zero C (1–2 frames) fine. SEEDC
magenta: 0.0 % at frame 1 (hue-rejected); SEEDC green (worst case, passes the hue gate): 17 % px frame 1 → 1.6 % px
(meanAbs 0.0003) by frame 3. T0=600 + audio 1,1,1: meanL 0.468, no NaN, no runaway. Sliders min→max: 94/96/78/97 % px.
Timing 256/10×4: paired-median 1.05 (control 0.89); box load ~27.
Gates: precommit 1/1, naga-wasm 1/1, dead sliders 0, extraBuffer PASS. JSON: description sentence + "temporal".
Open call: decay is per frame (frame-rate dependent afterglow length).

## vhs-chroma-bleed
Kept verbatim: all 8 header ideas + 2026-11-28 rescue, sliders, sample geometry, source alpha, display packing.
In the diff:
- Idea 9 recursive chroma noise reducer (THE READ): exact textureLoad(dataTextureC, gid) → YCbCr; motion = max(smoothstep on
  |ΔY| 0.05..0.14, smoothstep on |ΔCbCr| 0.10..0.22); k = 0.55·(1 − motion) on CbCr ONLY, in display space after ACES. A still
  photo stays sharp (luma, grain, edges never recursed); dropout-row colour loss and the oscillating CA fringe settle;
  slow motion leaves lagging colour ghosts.
- Idea 10 luma streaking after highlights: 4 exp-weighted luma taps 3/6/12/24 px to the left; Y −= k·(mean − Y_here),
  k = 0.08 + 0.12·clamp(bleedStrength, 0, 2) (Chroma Shift + bass).
A packing: ACES display RGB + source alpha (unchanged), C read as display colour.
Renders (SRC=img, 384², 40 fr, defaults 0.5,0.2,0.3,1): meanL 0.437 → 0.436; 69.8 % px > 1/255 but only 13.3 % > 4/255
(streak 5.9 % > 4/255, DNR 7.5 % > 4/255). Frame N vs N−1: 59.2 % > 4/255 (HEAD 61.8 %) — DNR calms chroma flicker, does not
smear. Zero C fine (C=0 reads as motion). SEEDC magenta: 1.3 % at frame 2, 0.3 % at frame 4 vs a clean start. SEEDC
luma-matched grey (worst case): 29 % > 4/255 at frame 2 → 0 % > 4/255 by frame 4 (geometric 0.55^n). T0=600 + audio 1,1,1:
meanL 0.425 (= HEAD), no NaN. Sliders min→max: 98/98/78/97 % px.
Timing 384/16×4 (load ~27): paired-median 1.10, min ratio 0.98 (control 0.78); 256/10×4 run gave 1.30 (very noisy) —
coordinator re-time advised.
Gates: precommit 1/1, naga-wasm 1/1, dead sliders 0, extraBuffer PASS. JSON: description sentence ("temporal" already present).
Open call: DNR recursion is per frame (frame-rate dependent lag).
