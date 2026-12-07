# NOTES — chunk 14, fork f2

## pp-tone-map
- C read: **eye-adaptation lag** — single-texel `textureLoad(dataTextureC, (0,0))` of adaptation STATE
  (adapted log2 L, scene log2 L, 0, tag -246 - 0.99*fract(t/8), band (-247,-246]). Thread (0,0) meters the source (16 sparse taps,
  mean log2 luminance) and integrates adapted toward it in real time (τ 0.35 s brightening / 1.1 s darkening, clamped to ±3 stops of
  the scene, dt ≤ 0.5 s). Everyone applies stops = clamp(0.6·(scene − adapted), ±1.5) as a gain AFTER the slider toe (HEAD toe curve
  untouched). Not colour history: nothing can smear.
- Other idea: **Purkinje shift while dark-adapting** (stops < 0): shadows desaturate and take a relative blue gain (0.75,1,1.45).
- A packing: display RGBA except texel (0,0) = state (writeTexture keeps the real colour there).
- Default still picture: NEW vs HEAD 0.0 % (steady state stops = 0 exactly). N vs N-1 0.0 %. Frame 1 zero-C = HEAD (0.0 %).
- Read visibility (harness copy `agents/mr_render_c14f2.mjs`, `SRCCUT=frame,gain` steps source brightness; NOFB isolates the read):
  - cut ×2.5 @60 fps: +3 f 100 % px, meanAbs 0.091 (meanL 0.748→0.839); +30 f 0.028; +60 f 0.007 (<4/255); +120 f 0.
  - cut ×0.35 @60 fps: +3 f 94 % px, meanAbs 0.109 (0.202→0.092); +60 f 0.054; +120 f 0.023 (dark adaptation is slow, by design).
  - 10 fps step: same shapes (×2.5: +3 0.060, +10 0.009, +20 0; ×0.35: +3 0.098, +10 0.058, +20 0.025). No steps/strobe.
  - Purkinje alone during the dark cut (+15 f): 47.6 % px >4/255, meanAbs 0.008.
  - Stock harness / still photo: 0 % (motion/cut-only read; honest: a tone mapper has no self-moving quantity).
- Seeds: SEEDC=1,0,1,1 and warm 0.8,0.4,0.1,1 → 0.0 % at f1/3/10/20. Adversarial own-band seed (-14,8,0,-246.0, i.e. a fake
  14-stop adaptation gap): f1 meanAbs 0.27 (clamped dazzle), f10 0.039, f20 0.002 → clears in ~1.5–2 s (bounded by the ±3-stop range).
- T0=600 + audio 1,1,1: identical to HEAD (meanL 0.536, nan 0).
- Slider sweep: each param min/max moves 93–100 % px vs default (same as HEAD; read is 0 at steady state). Dead-slider gate PASS.
- Timing (noisy, load ~2–4): paired median 1.24–1.29 (256), 1.24–1.27 (384); control 1.00–1.17. Cost floor of the C(0,0) load
  alone measured 1.19–1.22; meter tap count (4/9/16) made no measurable difference, kept 16. At budget — please re-time.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, audit:extrabuffer PASS.
- Open call (HEAD, not fixed): the underexposure toe (`applyExposure`) collapses to near-white just below the middle exposure
  (exposure slider 0.49 → flat meanL 0.798, stdL 0.012; 0.45 → 0.772): toe = s(1+k)/(s+k) → 1 as k → 0. The adaptation gain is
  applied after the toe so a darkening transient cannot trigger it.

## rainbow-vector-field
- Frame graph: header says "Pass 1 of 2 — feeds prismatic-feedback-loop", but no nextShader link, no multipassRegistry entry,
  prismatic-feedback-loop.json does not name it → standalone. Procedural (no readTexture).
- C read: **crest phosphor wake** — per-texel `textureLoad(dataTextureC, coord, 0)` of held RAW crest (A.r), tag in A.a
  -247 - 0.99*fract(t/8) (band (-248,-247]); held = max(crest, prev·exp(−dt/0.22)); deficit drawn after ACES, tint cooling from
  white to the local hue, gain 0.3 + bass·0.2. Fetch gated to the phase window just behind the crest (wrapped phase > 4.6, ~27 %).
- Other idea: **crest-spoke crossing glints** (crest·spoke·(0.45+bass·0.3) white HDR before ACES).
- A packing: pure state (held crest, 0, 0, tag); writeTexture = ACES display RGBA with HEAD alpha; depth unchanged.
- NEW vs HEAD (defaults, 60 fps step): 18.5 % px >4/255, meanAbs 0.0079, meanL 0.570→0.578.
  Read alone (NOFB): 14.0 % px >4/255 @60 fps, 14.9 % @10 fps, max delta 0.022→~0.04; smooth rings behind the crest at both steps.
  Glints alone: 5.6 % px >4/255, meanAbs 0.0033. Visible with a still pointer (crest travels on its own).
- N vs N-1: 76.7 % px (HEAD 75.5 %: the field animates natively); no strobe.
- Zero-C frame 1 vs HEAD: 4.2 % (= the glints; read inert). Seeds 1,0,1,1 and 0.8,0.4,0.1,1 → 0.0 % at f1/3/10.
  Own-band seed (1,0,0,-247.0): f1 18 %, f3 12 %, f10 0.0 % (≤ 1 s).
- T0=600 + audio 1,1,1 + held pointer: meanL 0.735→0.746, nan 0, no runaway (held ≤ 1).
- Slider sweep: Frequency/Saturation/Brightness move 99–100 % px; Displacement Scale is depth-only (unchanged from HEAD).
  Dead-slider gate PASS.
- Timing: paired median 1.17 (256), 1.17 (384); control 1.01/1.01.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, audit:extrabuffer PASS.
- Open calls: none new (Displacement Scale only reaches depth, which nothing in a standalone slot reads — as HEAD).
