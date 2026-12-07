# NOTES — fork f9 (opus/cload-sweep-1)

## gen-singularity-forge-blackbody
Kept verbatim: 4 header ideas, both 2026-11-29 rescues, march, params, alpha recipe, depth pass-through.
In the diff:
- Idea 5 synchrotron-cooling jet outflow (THE READ): inside this frame's jet column (jetMask from the beam), exact
  `textureLoad(dataTextureC, clamp(pixel − 2px·jetSide upstream), 0)`, display space, × lag (0.92, 0.84, 0.72) × mask,
  `col = max(col, held)` after ACES. Knots are standing shocks; plasma streams through them, so each knot sheds a reddening
  downstream plume. First form (same-pixel hold) moved only 0.1 % px because the knot pattern barely moves → advected form.
- Idea 6 Doppler-boosted photon ring: ring × (1 + 0.32·cosφ)³ / 1.15 with φ between the orbital velocity at the ray's closest
  approach and the line of sight.
A packing: ACES display RGBA (unchanged); C read as display colour. Alpha recomputed from the (maxed) display colour as HEAD did.
Renders 256², 40 fr, t=4: defaults meanL 0.079 → 0.078, 5.4 % px moved (Idea 6 ≈ 4.1 %, Idea 5 alone 1.0 % at Jet 1.0: red
plume core above the ring). Frame N vs N-1: 7.6 % vs HEAD 7.5 % (no strobe). Zero-C 1/2 frames: meanL 0.080 (steady 0.082).
SEEDC magenta: 3.8 % px (jet column only) → 2.1 % (3 fr) → 1.5 % (6 fr), geometric decay, no latch. T0=600 + audio 1,1,1: no NaN,
meanL 0.081. Slider min→max: 53 / 18 / 47 / 19 % px. Timing 256² (box load ~35): paired-median 0.85 (control 0.95).
Gates: precommit 1/1, naga-wasm 1/1, dead sliders PASS, extraBuffer PASS.
Open call: afterglow/outflow decays per frame (frame-rate dependent, plume length in px fixed per frame); Time Dilation multiplies
absolute time (pre-existing time*slider jump, not changed).

## gen-radiant-quantum-crystalline-forge
Kept verbatim: 8 header ideas, R1–R5, params, alpha, depth convention (near = 1).
In the diff:
- Idea 9 cooling spall streaks (THE READ): within this blow's spall reach (spallReach: same sphere test as spall()), exact
  `textureLoad(dataTextureC, pixel, 0)`, held = C × (0.90, 0.78, 0.58) × warm(C) × reach, `max(disp, held)` after ACES.
  warm = r>g>b incandescent gate → crystal (teal/violet) and foreign history are never held.
- Idea 10 temper-colour bands: on hits behind the strike front, tx = (front − r)/(0.9·massR) → straw→bronze→purple→blue oxide
  chart, lit by diff + spec, weight 0.55, fades with the blow envelope. Branch-gated (it cost ~0.2x on SwiftShader ungated).
A packing: ACES display RGBA (unchanged).
Renders 256², 40 fr, T0=11 (blow active): meanL 0.229 → 0.232, 12.1 % px (temper 11.3 %, spall streaks 0.9 %: ember tails
behind each flake). N vs N-1 32.2 % vs HEAD 32.0 % (HEAD motion). SEEDC magenta: 0.0 % difference at frames 1/3/6 (rejected).
T0=600 + loud: meanL 0.176 (HEAD 0.174), no NaN. Slider min→max: 87 / 22 / 22 / 24 % px.
Timing 256², 16×3, box load 35–49: paired-median 1.23 / 1.14 (controls 1.05 / 1.20) — under cap, noisy; please re-time.
Gates: precommit 1/1, naga-wasm 1/1, dead sliders PASS, extraBuffer PASS.
Open call: streak length is per-frame (shorter in px at 60 fps than in the 10 fps harness); dolly/strike timing on absolute time (HEAD).
JSON (both): one description sentence + "temporal" feature; params byte-exact.
