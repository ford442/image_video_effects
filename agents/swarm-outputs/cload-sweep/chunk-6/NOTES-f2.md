# NOTES f2 — chunk 6: pixel-tornado, gravity-lens

All renders 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. "px" = px > 4/255.
Moving-source tests use fork c4f4's gitignored `agents/mr_render_f4.mjs` (DISC=hold,speed). The box ran at load 7–26.

## pixel-tornado (band (-87,-86])
- **Idea 8, debris dust pall (THE READ):** same-texel `textureLoad(dataTextureC, coord, 0)`. D = max(debris coverage now,
  D_prev·exp(−dt/0.5 s)), real time (clock packed in A.a). Only the deficit D − now draws a pale brown dust veil
  (smoothstep 0.02–0.45, ×0.65) in display space after ACES. Spinning chunks/hook drag dust tails; a moving funnel
  leaves a settling damage path.
- **Idea 9, funnel translation lag (C read of texel (0,0)):** the eye eases to the pointer with τ 0.25 s, real time.
  Zero / foreign / stale C starts the eye at the pointer.
- **A packing:** (D, eye.x, eye.y, −86 − 0.99·fract(t/8)). HEAD's A (display copy) had no reader. writeTexture
  colour gains the dust only; alpha and depth unchanged.
- **Tuning:** the first dust (τ 0.35 s, pale colour, threshold 0.05–0.6) read 2.3 % / 1.7 % px; browner colour, lower
  threshold and τ 0.5 s gave the numbers below.

| Check | Result |
|---|---|
| HEAD vs NEW @40 (10 fps step) | 5.5 % px, meanL 0.508 → 0.507 (all dust) |
| Read alone (NOFB), still pointer | 6.3 % at 60 fps, 5.5 % at 10 fps |
| Read alone, pointer sweep 0.3→0.7 | 76.7 % at 60 fps, 37.1 % at 10 fps (eye lag + dust path) |
| Frame N vs N−1 | HEAD 10.8 % → NEW 11.2 % (the debris already spins) |
| Frame 1 vs HEAD | 0.0 % |
| Seeds @3 vs no seed | magenta, warm, in-band stale clock (−86.5), foreign band: 0.0 % |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.519 → 0.519 |
| Sliders min→max (NEW) | 94 / 99 / 12 / 53 % px, NaN 0 |
| Timing (paired median, control) | 1.11 (1.01) / 1.12 (1.03) and 1.20 (1.08) / 1.17 (1.06) at 256 / 384; an earlier run at load 26 read 1.52 at 384 (noise) |

## gravity-lens (band (-88,-87])
- **Idea 8, Shapiro time-delay counter-image (THE READ):** A holds a real-time delay line of the UNLENSED source,
  L = mix(L_prev, src, 1 − exp(−dt/0.4 s)). Inside θE the inverted counter-image adds (L(β) − src(β))·gain, read with an
  exact `textureLoad(dataTextureC, βpx, 0)` at the lensed source texel (offset coord) and `textureLoad(readTexture, βpx)`.
  Exactly 0 on a still picture; dragging the lens adds 0; a moving source shows its delayed copy only in the counter-image.
- **Cost rescue:** keeping L everywhere cost 1.29–1.38x at 384². The counter-image only looks up β within
  θE²/r_photon + 0.03 of the lens, so L is kept only there; outside, A stores an invalid tag (0) and both loads are
  skipped. A texel entering the zone restarts at its source (no fade-in).
- **Idea 9, Kerr D-shaped shadow:** shadow and photon-ring radius × (1 − 0.22·max(2·approaching − 1, 0)^1.5): flattened
  on the Doppler-bright approaching limb, turning with it. Domain twist for frame dragging was rejected (SATURATED).
- **A packing:** (L.rgb, −87 − 0.99·fract(t/8)) inside the zone, 0 outside. HEAD's raw lens fields in A had no reader.
  writeTexture alpha and depth unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 0.8 % px, meanL 0.507 → 0.507 (all Kerr D) |
| Read alone, still photo | 0.0 % (by design) |
| Read alone, lens dragged 0.3→0.7 | 0.0 % (by design: L is unlensed) |
| Read alone, moving disc | 0.6 % at 60 fps, 2.7 % at 10 fps (delayed disc ghost in the counter-image) |
| Frame N vs N−1 | HEAD 0.4 % → NEW 0.6 % (the D turns with the limb) |
| Frame 1 vs HEAD | 0.8 % (Kerr D only; the read adds nothing at frame 1) |
| Seeds @3 vs no seed | magenta, warm, in-band stale clock, foreign band: 0.0 % |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.511 → 0.511 |
| Sliders min→max (NEW) | 99.6 / 12 / 22 / 71 % px, NaN 0 |
| Timing after the cost gate (control) | 0.99 (0.97) / 1.11 (1.01) and 1.22 (0.95) / 1.14 (1.00) at 256 / 384 |

## Gates (both files)
rg `textureLoad(dataTextureC`: 2 / 2. Precommit 2/2, naga-wasm 2/2, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.
JSON: one description sentence + `temporal` each (gravity-lens had no description key; one sentence added). Params byte-exact.

## Open calls (not fixed)
- gravity-lens: the read only shows with a moving source (video / animated input); still photos and lens drags are
  untouched by design. HEAD's Doppler "approaching" limb rotates with time (not a physical spin axis); the Kerr D follows it.
- gravity-lens: HEAD uses `uv = gid/resolution` (not pixel centres); `deflectMag` is now unused (it only fed A).
- pixel-tornado: the eye lag is invisible with a still pointer; dust is per-frame-rate independent (real time).
- reports/ were rewritten by the gate scripts; left for the coordinator.
