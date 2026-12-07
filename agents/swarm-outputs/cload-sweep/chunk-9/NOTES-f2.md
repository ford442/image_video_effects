# NOTES — chunk 9, fork f2 (hex-mosaic, galaxy-compute)

Harness copy: `agents/mr_render_c9f2.mjs` (gitignored; = c7f8 copy with MPATH / BEAT / RIPABS). All renders SwiftShader 256²,
`SRC=img`, JSON defaults, audio 0.3,0.2,0.1 unless noted. Diffs are `mr_cdiff.py` (px > 1/255 / > 4/255).

## hex-mosaic (band (-147,-146], tag -146.5) — rg count 1
- **Idea 3 (C read) closing-window hysteresis:** per-texel `textureLoad(dataTextureC, coords, 0)` of STATE
  (held clear amount, clock = time mod 8 s, 0, tag). `clearHeld = max(1-mask, prev·exp(-dt/0.35 s))`, valid only for an
  in-band tag and dt ≤ 0.5 s; mosaic mask = min(mask, 1 - clearHeld). The window the pointer leaves stays clear (the sharp
  original photo, not a smear) and closes in ~0.35 s.
- **Idea 4 hand-blown pane thickness:** per-pane transmission 0.94–1.06 (hash of the cell centre).
- A packing: state; writeTexture keeps HEAD display RGB, alpha and depth. No rescues.
- Diff vs HEAD at defaults (still pointer): 35.0 % / 4.7 % px, meanAbs 0.0038, meanL 0.453 → 0.453 — all pane thickness.
- Read alone (NOFB vs NEW, pointer 0.2,0.4 → 0.8,0.6): 60 fps step 34.3 % / 22.3 % px (meanL 0.452 → 0.462), a clear wake
  trailing the reveal disc; 10 fps step 6.3 % / 1.7 %, smooth, no stepped copies.
- Frame 1 vs HEAD: only the pane thickness (35.1 % / 4.7 %). Seeds magenta, warm, own tag with stale clock, neighbour band:
  0.0 % at frame 3.
- N vs N-1: 58.0 % / 20.9 % — HEAD's per-frame grain (HEAD itself re-hashes grain every frame).
- T0=600, loud audio, pressed diagonal sweep: no NaN, meanL 0.458.
- Timing (load 25, noisy): 1.20 at 256² (control 1.08), 1.15 at 384² (control 0.98).
- Sliders min→max: 78.8 / 98.7 / 32.1 / 74.0 % px; dead-slider gate PASS.

## galaxy-compute (band (-148,-147]) — rg count 1
- Triage: single pass; no plasmaBuffer/extraBuffer state, no graph, not in multipassRegistry, no chain references. A was a
  display copy read by nothing → in scope.
- **Idea 3 (C read) core-flare light echo:** ONE texel `textureLoad(dataTextureC, vec2(0,0), 0)` = (bass EMA τ 0.25 s,
  flare energy, flare age s, tag+clock -147 - 0.99·fract(t/8)). Onset = bass − EMA; an onset > 0.08 that outshines the
  decaying flare restarts it. A ring of radius 0.9·age (p units), width 0.06 + 0.1·age, brightness E·exp(-age/0.9 s), lights
  the dust/halo (dustScattering, integratedDensity, halo) blue-white, added AFTER ACES, scaled by Pattern Opacity, kept off the
  core (smoothstep on r). Every thread computes the same state from the same C texel and stores it in its own A texel.
- **Idea 4 HII star-forming knots:** pink H-alpha knots on the arm crests (one value-noise lookup × armDensity × (1-bulge)).
- A packing: uniform state; writeTexture keeps HEAD display, alpha, depth. No rescues.
- Defaults: NEW vs HEAD 0.2 % / 0.0 % px (knots only: the galaxy is small at the default zoom). Constant audio: no onset,
  so the echo is 0 — **beat-only by construction**.
- Read alone (NOFB vs NEW, `BEAT=2.2`, bass 0.6): defaults 0.7 % / 0.6 % (60 fps step), 4.0 % / 2.7 % (10 fps step);
  zoom 1, opacity 1: 2.9 % / 2.3 % at t 0.66 and 5.7 % / 4.7 % at t 0.8 (ring lighting the inner arms, then widening).
- Frame N vs N-1: 0.2 %, same as HEAD. Frame 1 vs HEAD: 0.2 % (knots). Seeds magenta / warm / foreign tag / stale own clock:
  0.0 %. A contrived seed with this file's own tag, a fresh clock and flare energy 1 is accepted as its own state (1.2 % px,
  decays within ~1 s); only this shader writes that band.
- T0=600 loud: meanL 0.500 = HEAD, no NaN; with `BEAT=3`, loud, zoom 1: no NaN, bounded.
- Timing (load 25, noisy): 1.04 at 256² (control 0.96), 1.14 at 384² (control 1.01).
- Sliders min→max: 41.5 / 23.9 / 24.7 / 94.8 % px; dead-slider gate PASS.

## Gates (both)
precommit ✅ (naga skipped, bindgroup compatible), naga-wasm 2/2 valid, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.

## JSON
One appended description sentence + `"temporal"` each; params byte-exact.

## Open calls (not fixed)
- galaxy-compute: the params are labelled Gravity / Damping / Star Size / Pattern Opacity but drive zoom / pan x / pan y /
  opacity; the galaxy is small at the default zoom; the echo is beat-only.
- hex-mosaic: the read shows only with pointer motion.
