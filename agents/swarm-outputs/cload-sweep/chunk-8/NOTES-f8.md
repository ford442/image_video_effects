# NOTES — chunk 8, fork f8 (gravity-well, chromatic-swirl)

All renders: SwiftShader 256², SRC=img, saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. "Read alone" = NEW vs
NEW with NOFB=1 (C stays zero). Moving pointer MPATH [[0.3,0.45],[0.7,0.55]]; 60 fps step = 40 frames over 0.66 s, 10 fps step =
40 frames over 4.0 s. Timings were taken at load average ~20 and are noisy.

## gravity-well (band (-139,-138], tag -138.5) — `textureLoad(dataTextureC` ×1
- Idea 5 **orbital hot-spot afterglow**: per-texel read of state. A.r holds the hot part of disk + halo emission (display units,
  1−exp(−max(L−0.35,0))); held = max(now, prev·exp(−dt/0.3 s)); valid only with the tag in band and dt ≤ 0.5 s. The deficit is
  drawn after ACES as a 2600 K glow (constant precomputed), gain 0.5, outside the shadow.
- Idea 6 **photon-ring ring-down**: A.b holds bass (τ 0.5 s); each texel computes the same value from its own load. The deficit
  re-lights the photon ring (10500 K constant) after ACES. Beat-driven.
- A packing: (heldHeat, clock = time mod 8 s, heldBass, -138.5). writeTexture alpha and depth exactly as HEAD.
- No rescues. First version held all disk light (gain 0.7): a broad warm smear when the hole moved (meanAbs 0.052, meanL +0.05);
  trimmed to the hot part, gain 0.5.
- NEW vs HEAD, still pointer: 0.3 % px >1/255, 0.1 % >4/255 (streak afterglow); meanL 0.523 → 0.523.
- Read alone, still pointer: 0.5 % / 0.2 %. Moving pointer: 61.5 % / 57.5 % at 60 fps (meanAbs 0.022, meanL 0.525 → 0.547;
  a warm cooling-gas trail behind the dragged hole); 19.1 % / 10.5 % at 10 fps.
- Ring-down (harness copy `agents/mr_render_c7f8.mjs`, BEAT=2.2 Hz): 3.2 % / 1.8 % px at bass 0.3; 5.8 % / 4.4 % at bass 1.
- Frame N vs N−1: 3.0 % both HEAD and NEW. Frame 1 vs HEAD 0.0 %. Seeds (magenta; in-band tag with a foreign clock): 0.0 % at
  frame 3. T0=600 + loud audio + mouse down: nan 0, meanL 0.528 = HEAD.
- Sliders min→max: 99.9 / 31.1 / 5.4 / 51.5 % px (Flare Gain is beat-dependent, as on HEAD). Dead-slider gate PASS.
- Timing (paired median, control in brackets): first run 1.63 (0.98) / 1.85 (1.07); after replacing two per-pixel
  blackbodyRGB(constant) calls with constants: 1.06 (0.85), 1.23 (1.04); 1.01 (1.14), 1.24 (1.11).
- Gates: precommit, naga-wasm, dead sliders, extraBuffer PASS.

## chromatic-swirl (band (-140,-139], tag -139.5) — `textureLoad(dataTextureC` ×1
- Idea 3 **vortex spin-down wake**: per-texel read of state. A.r holds the STATIC twist (percent²·strength, ×2 while pressed);
  held = larger of (now, prev·exp(−dt/0.5 s)), clamped ±40, valid only with tag + dt ≤ 0.5 s. The image is sampled with the held
  twist, so the region the pointer left keeps twisting and unwinds; a click release spins down. The Animate spin (time × …) is
  added on top and never held, so it cannot unwind hundreds of radians at T0=600.
- Idea 4 **spin-down scatter haze**: (|held| − |now|) gives a faint λ⁻⁴ blue haze (the file's Rayleigh tint) after ACES.
- A packing: (heldTwist, clock, 0, -139.5) (was telemetry, read by nothing). writeTexture alpha and depth exactly as HEAD.
- No rescues.
- NEW vs HEAD at defaults: 0.0 %. Read alone, still pointer: 0.0 %. Moving pointer: 57.6 % / 52.5 % px at 60 fps (meanAbs 0.054,
  meanL 0.186 → 0.179), 18.8 % / 9.2 % at 10 fps (meanAbs 0.003). Haze alone (moving, 60 fps): 54.0 % / 42.8 %, meanAbs 0.014,
  meanL +0.013.
- Frame N vs N−1: 69.1 % both HEAD and NEW (HEAD's time twist). Frame 1 vs HEAD 0.0 %. Seeds: 0.0 % at frame 3.
  T0=600 + loud audio + mouse down: nan 0, meanL 0.155 = HEAD.
- Sliders min→max: 86.5 / 99.9 / 98.7 / 88.2 % px. Dead-slider gate PASS.
- Timing (paired median, control): 1.56 (1.08) / 1.30 (0.89); 1.13 (1.01) / 1.72 (1.70 — load only). Please re-time.
- Gates: precommit, naga-wasm, dead sliders, extraBuffer PASS.

## Open calls (not fixed)
- chromatic-swirl: the held and live twist fields meet in a sharp fold (max of two cone-shaped fields) while the pointer moves fast;
  it relaxes within ~0.5 s.
- chromatic-swirl: the whole picture is dark at defaults (meanL 0.19) on the synthetic source; HEAD behaviour.
- gravity-well: the per-frame-fixed audio in the stock harness shows no ring-down; it needs a beat.
- JSON: chromatic-swirl had no `description`; one was added holding the single new sentence.
