# NOTES — chunk-2 fork f7 (opus/cload-sweep-2)

## vortex (Clean Vortex; distortion, image input)
Chain check: id `vortex` → shaders/vortex.wgsl; the Tier-B `vortex-pass1 → vortex-pass2` chain is separate files/ids. Nothing chains in/out.
Kept verbatim: all 7 header ideas, Lamb-Oseen field, 4 vortices/orbits, params, A packing (ACES display RGBA, alpha 0.2..1).
In the diff:
- Idea 8 dye-trace wake (THE READ): 2 exact textureLoads of C — same pixel (motion mask + validity) and one step upstream along
  this pixel's velocity (≤ 6 px, clamped). mix(display, clamp(C_up, display ± 0.2), 0.55·flowMask·streakMix·motion·valid).
  Display space; zero C (a = 0) rejected (this shader writes a ≥ 0.2); clamp bounds what a foreign C can do; k < 1.
- Idea 9 entrained air bubbles: 5 bubbles per vortex on inward spirals (angular speed rising inward), specular dots before ACES.
Renders (256², defaults; 60 fps step = 40 frames / 0.66 s): HEAD vs NEW 1.3 % px > 4/255, meanL 0.567 → 0.568; read alone (NOFB) 1.0 %
(2.6 % at Strength 1 / Speed 1); bubbles alone 1.3 %. Visible: bright bubble specks circling each throat with short wakes.
Zero C frame 1: only the bubbles differ (1.2 %). Foreign C magenta: 51 % px at f1 (bounded ±0.2·0.55), 27 % at f3 (meanAbs 0.0095),
decays ×0.55/frame. Grey seed: 10 % at f3. T0=600 + loud + params max: meanL 0.625 (HEAD 0.621), no NaN.
Sliders min→max: 79 / 90 / 50 / 26 % px. Timing (box load 22–34, noisy): paired median 1.03 at 256² and 384² (controls 1.04 / 1.01).
Gates: precommit 1/1, naga-wasm 1/1, dead sliders PASS, extraBuffer PASS. rg C reads: 2.
JSON: description sentence + `temporal`.

## multi-fractal-compositor (advanced-hybrid, image input; Droste zoom tunnel)
Kept verbatim: all 8 header ideas, 5 staggered octaves, params, A packing (ACES display RGBA, volumetric alpha ~0.16..0.86).
In the diff:
- Idea 9 monitor-feedback zoom trails (THE READ): C at the same pixel (motion mask + validity) and C one zoom step (÷1.02) toward the
  zoom centre; mix(display, C_in, 0.35·motion·valid). Validity: both C.a in 0.15..0.87 (zero C and opaque foreign pictures rejected).
- Idea 10 inner-frame drop shadow: inside each octave's box but outside the box slid (0.011, 0.014) down-right → ×(1 − 0.38·shadow).
Renders (60 fps step): HEAD vs NEW 10.4 % px > 4/255, meanL 0.620 → 0.617; read alone 7.6 % (trails along frame edges and disc rims;
it also softens HEAD's stair-step fold jaggies as they move); shadow alone 6.9 %. Static frame (both layer speeds 0, no audio):
read alone 0.0 % — no smear. Zero C / magenta C: identical (alpha-rejected). Grey seed with a valid alpha (worst case): meanAbs 0.044 at
f1, 0.007 at f3. T0=600 + loud + params max: meanL 0.245 (HEAD 0.256; shadow), no NaN.
Sliders min→max: 91 / 77 / 41 / 100 % px. Timing (box load ~30): paired median 1.07 at 256², 1.11–1.15 at 384² (controls 0.96–1.10);
one noisy 384² round read 1.49 — please re-time.
Gates: precommit 1/1, naga-wasm 1/1, dead sliders PASS, extraBuffer PASS. rg C reads: 2.
JSON: description sentence + `temporal`.

## Open calls
1. Both reads decay per frame (frame-rate dependent); the compositor's ÷1.02 zoom step assumes ~60 fps at default layer speeds.
2. multi-fractal-compositor: `clickIntensity = extraBuffer[10]` reads an engine FFT bin as a "click" (it is audio); `mousePos` divides a
   uv by resolution (unused). HEAD behaviour, left.
3. vortex: bubbles ride `t1 = time·speedScale + …` like the vortices themselves (HEAD's time × slider jump when Rotation Speed moves).
