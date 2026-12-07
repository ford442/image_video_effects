# NOTES f4: tone-histogram-apply, temporal-rgb-ghost

**Harness.**
- Renders used agents/mr_render_f4.mjs, a gitignored copy of mr_render.mjs with two extra switches:
  - `STEPF=frame,gain`: source gain steps from that frame onward;
  - `DISC=holdSec,speed`: a white disc that is held still, then moves.
- The stock harness has a static source and a 1-layer ring, so in it both C reads show 0% (by design: no smear on a static frame).
- All renders: 256 px, SRC=img.

## tone-histogram-apply (pass 2/2, histogram built in-pass)

**Chain.**
- Nothing reads A, and nextShader is null.
- C is this slot's own stats from the previous frame, so the chain is not affected.

**Idea 6 (the read): light/dark adaptation lag.**
- `textureLoad(dataTextureC, (0,0))` in the `lidx==0` reduction. Every workgroup reads the same texel, so there are no seams.
- The exposure is chased in log space with real-time τ:
  - 0.15 s when the scene brightens;
  - 0.6 s when it darkens.
- The adapted exposure drives the white point, the levels and the anchor.
- A packing: (adaptedExp/3.5, meanLuma, peakBinNorm, −48 − 0.99·fract(t/16)). The saturation slider copy was dropped from A.w (unread).
- Snap conditions (no fade-in): the tag falls outside (−49,−48], dt is outside (0, 0.5] s, or the exposure is out of range.

**Step tests.**

| Test | Rate | Measurement | NEW meanL | NOFB / settled meanL |
|---|---|---|---|---|
| STEPF=20,0.35 (darken) | 60 fps, isolated read | frame +1 | 0.369 | 0.469 |
| | | frame +2 | 0.373 | |
| | | frame +4 | 0.382 | |
| | | frame +8 | 0.399 | |
| | | px moved | 95% | |
| STEPF=20,0.35 (darken) | 10 fps | +0.1 s | 0.391 | |
| | | +0.3 s | 0.434 | |
| | | +0.6 s | 0.471 | |
| | | +1.2 s | 0.474 | 0.469 |
| STEPF=20,1.8 (brighten) | 10 fps | +0.1 s | 0.574 | 0.554 |
| | | +0.3 s | 0.559 | |

- The response is frame-rate independent.
- The ~+0.005 residual after a darken is the HEAD `reachA` anchor term (exposure below the metered value pulls the anchor less). It decays with the exposure gap. It is not a latch.

**Idea 7: film-shoulder highlight desaturation.**
- Mix toward luma by up to 60% as the max channel rises from 0.8 to 1.0.
- 32.3% px (>1/255) alone at defaults on a static frame, meanL 0.499 → 0.500.

**Stability.**
- Static NEW vs NOFB: 0.0%.
- N vs N−1: 0.0%.
- SEEDC magenta and in-band foreign (0.2,0.3,0.4,−48.5): 0.0% vs unseeded.
- T0=600, audio 1,1,1, held pointer: N vs N−1 0.0%, NaN 0.
- Slider sweep (STEPF): no NaN, sane meanL.

## temporal-rgb-ghost (already reads history from the ring)

**Idea 10 (the read): tube target burn-in.**
- This is distinct from the ring's ≤7-frame lag: a seconds-scale per-texel integrator.
- `textureLoad(dataTextureC, coord)` (same texel: the target is fixed to the frame).
- The burn charge:
  - charges toward the highlight level (smoothstep 0.55..0.75 of the ACES luma) with τ 1.2 s;
  - discharges with τ 2.2 s;
  - runs in real time (clock = t mod 64 in A.y).
- Gain = 1 − 0.45·max(charge − hl, 0)·blend.
- It is applied to the live camera signal (`current`) before the ghost composite, so the ring never compounds it.
- A packing: (charge, clock, 0, −49.5). writeTexture is unchanged, so the ring still copies display RGBA.

**Burn-in test results.**

| DISC setting | Rate | Isolated read (NOFB) | vs HEAD |
|---|---|---|---|
| 0.3 s hold, 0.5 uv/s | 60 fps | 2.7% | 5.5% |
| 1.5 s hold, 0.3 uv/s | 10 fps | 10.4% | 11.7% |
| 2.5 s hold | 10 fps | 6.6% | |

- Static photo: 0% (no smear).

**Idea 11: image-orthicon dark halo.**
- 4 live diagonal taps on a ring of radius 2.5% of height (6 taps cost too much; see Timing).
- Darkens by up to 25%·blend where the ring sees a highlight 0.1–0.3 brighter than the pixel.
- 1.8% px at defaults on a static frame (default image highlights reach only ~0.74 display luma).
- Also applied to `current`, so there is no ring compounding.

**Stability.**
- Static NEW vs HEAD: 1.8% (Idea 11 only); NOFB vs NEW 0.0%.
- N vs N−1: 0.0%.
- SEEDC magenta: 0.0%.
- SEEDC in-band fully charged (1,0,0,−49.5) decays and does not latch:

  | Time | meanL | px vs unseeded |
  |---|---|---|
  | 0.66 s | 0.408 | |
  | 4 s | 0.482 | |
  | 10 s | 0.502 | 0.0% >1/255 |

- T0=600, audio 1,1,1, held: N vs N−1 0.0%, NaN 0. The 10 fps DISC run at T0=600 is also clean.
- Slider sweep: no NaN. The G/B delay and displace sliders are inert in this harness (no ring); that is stock behaviour.

## Timing (mr_ab_sweep, paired median; HEAD / HEAD-copy control / NEW)

| Shader | Size | Rounds | Control | NEW |
|---|---|---|---|---|
| tone | 256 | 8×4 | — | 1.08 |
| tone | 384 | 8×4 | — | 1.03 |
| ghost (6 taps) | 256 | 8×4 | — | 1.54 |
| ghost (6 taps) | 384 | 8×4 | — | 2.07 |
| ghost (4 taps) | 256 | 8×4 | 1.10 | 1.89 |
| ghost (4 taps) | 384 | 8×4 | 1.02 | 0.89 |
| ghost (4 taps) | 256 | 16×4, run 1 | 1.09 | 1.43 |
| ghost (4 taps) | 256 | 16×4, run 2 | 1.18 | 1.21 |

- The 6-tap halo was cut to 4 taps after the first ghost runs.
- In the harness the ghost's HEAD is artificially cheap: with a 1-layer ring, every `frameAt` tap returns early, so 4 taps + 1 load is a large fraction of the kernel. In the app, HEAD pays ~10 ring samples.
- Borderline against the ~1.3× budget at 256 px.

## Gates
- precommit 2/2;
- naga-wasm 2 valid;
- dead sliders pass;
- extrabuffer pass.

reports/wgsl_precommit_report.json was restored to its pre-run state.

## Open calls (not fixed)
- ghost cost: 1.21–1.43× at 256 px in a ring-less harness. If over budget, drop the halo to 2 taps or remove Idea 11.
- tone: Dynamic Hue Mode still uses `time*0.9` (a time×param jump class: none here, since the slider is a toggle).
- ghost: the halo is weak on the default image because ACES caps display luma near 0.8; the highlight thresholds were lowered to 0.55–0.75 to compensate.
- ghost: `blendAmt` still has bass modulation in HEAD. The new gains use `zp.z` without bass, to avoid audio strobe.
