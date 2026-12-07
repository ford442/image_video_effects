# NOTES f1 — chunk 4: radial-rgb, gen-neuro-kinetic-bloom

## radial-rgb (A.a band (-43,-42], tag -42.5)
- **Idea 5 — shift-element glide (THE READ).**
  - Same-texel `textureLoad(dataTextureC, gid, 0)` of the lens STATE: A = (axis xy, clock = time mod 64, -42.5).
  - The decentred axis eases to the pointer on press and back home on release, with τ = 0.12 s in real time (dt from the clock).
  - Valid only if the tag is in band, dt ≤ 1 s and the axis is in [0.1, 0.9]². Otherwise the axis starts at its target.
  - No colour is reused: a still photo cannot smear and nothing can strobe.
- **Idea 6 — Petzval field curvature.**
  - A 3-tap triangle plus the centre (disc blur), radius ∝ r²·(0.5 + Lens Curvature).
  - Only in the outer field (r² > 0.16, feathered) and only where the radius is over half a texel. It was trimmed from 4 taps over the whole field for cost.
- **A packing:** A is now state (nothing else reads the slot). writeTexture (ACES display, alpha = transmission) and depth are unchanged.

| Measurement | Result |
|---|---|
| HEAD vs NEW, defaults, still pointer, SRC=img | 0.0% px>4 (Petzval is invisible on the smooth default photo) |
| HEAD vs NEW, defaults, still pointer, SRC=tex | 9.2% px>4 (meanL 0.374→0.374) |
| Read isolated (NOFB) on drag, 60 fps step | 63.7% |
| Read isolated (NOFB) on drag, 10 fps step | 1.2% |
| Press glide, 11 / 14 / 15 frames after press | 59 / 50 / 36% (matches τ) |
| Still pointer, N vs N−1 | 0% |

- **Seeds and stability:**
  - Zero C: frame 1 = HEAD.
  - SEEDC magenta: 0%.
  - In-band seed with a stale clock: 0%.
  - A forged in-band seed with a matching clock moves frame 1 only, and is gone by frame 3.
  - T0=600 with loud audio 1,1,1 and held mouse: 1.7% px>4 vs HEAD, no NaN.
- **Sliders:** 53 / 56 / 95 / 67% px>4 min→max. Dead sliders: 0.
- **Timing at 256², 10×4:** paired median 1.22, min 1.13. The copy control was 1.15 (box load 12–23).
- **Gates:** precommit, naga-wasm, dead sliders and extrabuffer all PASS.
- **Open calls:** none new (none fixed).

## gen-neuro-kinetic-bloom (A.a band (-44,-43], tag -43.5)
- **Idea 9 — afterdepolarisation glow (THE READ).**
  - A = (E_held, hit t, clock, -43.5), where E = action potential at the hit, clamped 0..2, × nearFade.
  - C is read with a same-texel textureLoad, on hits only.
  - E_held = max(E_now, E_prev·exp(−dt/0.3 s)) in real time.
  - Valid only if the tag is in band, dt ≤ 1 s and |t_prev − t| < 0.25 (same surface).
  - Only the deficit (E_held − E_now)·presence is drawn: a teal screen-add after ACES, on writeTexture only.
  - A stays trace-free state.
- **Idea 10 — Schwann cell nuclei.**
  - A `tissueFrame()` copy of map's transforms runs once after the march, only where myelin > 0.01.
  - Each sleeve gets one lavender gaussian oval at its midpoint, at a hashed angle.
  - Alone it moves 2.1% px>4 (t≈6 s).
- **writeTexture:** alpha and depth are unchanged.

| Measurement | Result |
|---|---|
| HEAD vs NEW @ t=4 | 0.6% px>4 (meanL 0.087→0.088) |
| Read isolated (NOFB), 10 fps, over t = 1/2/3/5/6 s | 0 / 0.6 / 1.4 / 0.5 / 2.2% px>4 |
| Read isolated (NOFB), 60 fps, same times | 0.8 / 0.9 / 1.9 / 0.6 / 2.4% px>4 |
| N vs N−1 | 49% (the scene animates) |

- The 10 fps and 60 fps read numbers are consistent, which shows the real-time decay works.
- In the crop, the glow is a soft teal fade on the node or bouton that just fired.
- **Seeds and stability:**
  - Zero C: frame 1 = HEAD (0%).
  - SEEDC magenta: 0%.
  - In-band seed (2, 0, 0.2, −43.5): 0% at frame 1 and frame 3 (rejected by the clock and the surface gate).
  - T0=600 with loud audio and held mouse: 0.4% px>4 vs HEAD, no NaN, no runaway (gain < 1, E clamped).
- **Sliders:** 31 / 66 / 100 / 100% px>4. Dead sliders: 0.
- **Timing at 256², 8×4:** paired median 1.02, control 0.96.
- **Gates:** precommit, naga-wasm, dead sliders and extrabuffer all PASS.
- **Open calls (unchanged from HEAD):**
  - The first frames can start with the camera inside tissue (dark).
  - The in-shader double gamma (ACES then present pow) is left as is.
