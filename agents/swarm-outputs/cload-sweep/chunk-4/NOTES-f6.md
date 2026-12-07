# NOTES f6 — chunk 4: temporal-feedback-zoom-tracer, gen-molten-planetary-core

Harnesses:
- Tracer: `agents/mr_render_f8.mjs`, which has a real 8-layer ring (the stock harness's dummy ring cannot recurse), SRC=img, defaults 0.5,0.625,0.71,0.29.
- Core: a scratch copy of `mr_render_f2.mjs` with two additions:
  - `TBEAT=1`, so BEAT also envelopes treble;
  - `RIPABS=1`, which fixes the ripple start time so the fronts actually move. Stock RIPPLES keeps the age constant per frame.

Steps: 60 fps = 40 frames over 0.66 s; 10 fps = 40 frames over 4.0 s. "% px" means the share of pixels where max |Δrgb| > 2/255.

## Deviations from BRIEFS
- **Tracer Idea 10:** the screen-door moiré was dropped.
  - Its fringes move with the history flow along the zoom, so the recursion smeared them into a mean darkening rather than a lattice.
  - Its bright central fringe also pushed the loop gain at the focus toward 1.
  - It was replaced by the **refresh hum bar**. This is a dark bar in the monitor's rows (the warped y) rolling at 0.11 screen/s in real time. It is darken-only, so the loop gain can only fall. Nested copies show the bar where it was when they were filmed.
- **Tracer hold:** retuned to k = (0.94, 0.90, 0.80) per frame with a luma gate of 0.3..0.65. The brief's 0.88/0.45 setting was inert at 60 fps.
- **Core held heat:** it now includes the bass-pumped plume heads: `heat = plume·(1+0.8·bass)·0.6 + crack·(treble+quake)·0.7`. The crack mask alone covers only a few pixels at crustThick defaults, so the read was 0%. The idea name is unchanged.

## temporal-feedback-zoom-tracer
- **Frame graph:** the ring holds the presented output (frame.ts copies blitReadTex). In HEAD, C equals ring age 1, so A only feeds C.
- **Read:** Idea 9, monitor phosphor persistence.
  - An exact clamped same-pixel `textureLoad(dataTextureC)`, in display space.
  - Output is `shown = max(out, mix(out, C·k, gate))`.
  - A.rgb = shown (the phosphor state). A.a = −52 − 0.99·alpha, band (−53, −52]. The writeTexture alpha is HEAD's.
- **HEAD → NEW at defaults:**
  - 60 fps: 35.1% px, meanL 0.281 → 0.269.
  - 10 fps: 45.0% px, meanL 0.293 → 0.272.
  - Almost all of it is the hum bar (26–35% alone).
- **NOFB-isolated read:**

  | Scene | 60 fps | 10 fps |
  |---|---|---|
  | static | 0.0% | 4.6% |
  | ripples | 0.2% (maxd 0.06) | 8.7% (maxd 0.53) |
  | FLICK | 2.7% | 7.0% |
  | moving focus | 4.5% | 7.1% |

  Warm tails trail the click fronts, the bezel ticks and moving highlights.
- **Frame N vs N−1:** 63.7% for NEW vs 63.4% for HEAD (the tunnel itself moves), so no added strobe.
- **Seeds:** SEEDC magenta 1,0,1,1 and a same-hue seed 0.8,0.9,0.6,1 at frames 1/3/10 are both rejected (0.0%). A tagged white seed decays: meanL +0.77 at f1, +0.06 at f10.
- **T600 loud (1,1,1):** bounded at every slider corner. At 1,1,1,0 meanL is 0.152 for NEW vs 0.161 for HEAD.
- **Slider sweep vs HEAD:** 32–42% px, meanL −0.01 (the hum bar).
- **Timing** (f8 timer, quiet run, paired median; control = HEAD copy):
  - 256: 1.26 (control 1.09).
  - 384: 1.31 (control 1.10).
  - Net about 1.15–1.2. The added cost is one C textureLoad plus one exp.
- **Gates:** 4/4 (precommit, naga-wasm, dead sliders, extrabuffer).

## gen-molten-planetary-core
- **Frame graph:** single pass. HEAD wrote A = writeTexture and nothing read it.
- **Read:** Idea 5, quench cooling.
  - H = max(heatNow, H_prev·0.93), stored in A.a = −53 − 0.99·H, band (−54, −53].
  - The fetch is gated to crack or plume pixels on the disc.
  - The deficit H − heatNow is drawn as an orange → deep-red tint, in display space after ACES, to writeTexture only. A.rgb stays the clean ACES colour.
- **Idea 6, geodynamo dipole field lines:** 5 log-spaced L shells of a dipole tilted 10°, drawn outside the limb. The line width comes from the analytic ∇log L.
  - At defaults this accounts for 5.9% px and meanL 0.337 → 0.340.
  - This is the whole HEAD → NEW diff on stock audio, at both 60 and 10 fps.
- **NOFB-isolated read:**

  | Harness | 60 fps | 10 fps |
  |---|---|---|
  | stock | 0.0% | 0.1% |
  | ripples | 0.0% | 0.1% |
  | BEAT 0.45 (bass + treble envelope) | 0.7% (maxd 0.08) | 38.2% (maxd 0.23, meanL +0.006) |

  Stock audio is constant, so a ~0% read there is expected.
- **Frame N vs N−1:**
  - Stock: 0.0% for both HEAD and NEW.
  - Beat: 0.5%.
- **Seeds:** SEEDC magenta and a same-hue seed (1,0.5,0.1,1) give 0.0% at f1/3/30. A tagged full-heat seed: 45% at f1, decaying to a 0.051 maxd tail by f30.
- **T600 loud (1,1,1) + beat:** bounded at every slider corner (meanL 0.22–0.41, no NaN).
- **Timing** (paired median; control = HEAD copy):
  - 256: 1.27 (control 1.00).
  - 384: 1.05 (control 0.94).
- **Gates:** 4/4.

## Open calls
- Both holds use a per-frame k. There is no spare A channel: the tracer's A.rgb is the phosphor state, the core keeps A.rgb clean, and an rgba16float tag cannot carry a clock.
  - Tracer at 10 fps: 0.94/frame gives a τ of about 1.6 s, versus about 0.27 s at 60 fps.
  - Core: 0.93/frame gives about 1.4 s versus about 0.23 s.
  - The 10 fps tails are therefore long; this over-persistence is frame-rate dependent by construction.
- Tracer timing is at the ~1.3x ceiling at 384, from the C fetch.
- Field lines enter the rim halo slightly near the limb. This is intended (field lines are anchored to the surface).
- The reports/ files were rewritten by the gates and left untouched.
