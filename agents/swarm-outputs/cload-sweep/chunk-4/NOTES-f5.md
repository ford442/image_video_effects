# NOTES f5 — chunk 4: anisotropic-kuwahara-nlm, gen-bismuth-citadel-crystal

Pixel percentages are the share of pixels whose RGB changed by more than 4/255.

## anisotropic-kuwahara-nlm (band (−51, −50])

**Read (Idea 3): wet-paint stroke relaxation.**
- C is read as last frame's stroke field: sign-aligned to this frame's flow, then held with `mix(flow, prev, 0.8)`.
- A = (flowUsed.xy, |flow|, −50.5), the same data HEAD stored with a tag added. No colour is ever carried.

**Idea 4: canvas tooth through thin paint.**
- A ±4.5 % linen weave, gated by NLM similarity (flat, thin paint).

**Results.**
- **HEAD vs NEW:** 18.9 %, all from the canvas weave; meanL 0.409 → 0.409. At f1: 19.1 %.
- **Read alone (NOFB vs FB):**
  - still photo: 0.0 %;
  - moving cursor at 60 fps: 5.5 %;
  - moving cursor at 10 fps: 5.4 %.
- **Seeded C:**
  - magenta seed: 0.0 %;
  - in-band seed: 53 % at f3, overwritten as the field converges.
- **T600 loud** (sliders 0 and 1): no NaN.
- **Timing (paired median vs HEAD-copy control):**

  | size | HEAD copy | NEW |
  |---|---|---|
  | 256² | 1.01 | 1.15 |
  | 384² | 0.94 | 0.96 |

- **Gates:** precommit, naga-wasm, dead sliders and extraBuffer all pass.
- **Rescues:** none.
- **Open calls:** none new.

## gen-bismuth-citadel-crystal (band (−52, −51])

HEAD never wrote A, so the A packing is free: A = (tempering E, frame time, ray t, −51.5).

**Read (Idea 4): torch tempering.**
- The cursor-aimed torch is a Gaussian in view uv around the cursor. The cursor y is flipped because generative storage is Y-up. Facing is `n·−rd`. Hover gives 0.35 heat; a held button gives the full 1.0.
- The exposure E is held per world point:
  - the hit is reprojected exactly through last frame's camera (ro.y = 2·speed·t_prev, where t_prev is read once from C(0,0).g; the camera basis is constant);
  - a ray-distance mismatch drops disoccluded history.
- E decays in real time: `E = E_prev·exp(−dt/3) + heat·dt·1.6`, clamped to 1, with dt ≤ 0.25 s. On frame 1, or when C is foreign, dt = 0, so the picture never fades in from black.
- The film thickens by `+260 nm·E`. This changes the film's HDR state, not its colour, so no C colour is ever fed into the HDR chain.

**First attempt was dropped.** Heating from HEAD's world-space mouse light gave heat = 0 everywhere: the light sits more than 6 units from every hit, and `dif_mouse` was 0. The torch is now aimed in screen space.

**Idea 5: hopper growth striations.**
- 1/8 of the tread pitch on the oxide, ×(1 − 0.22·line).
- Faded out when the band period is under ~8 px, so it is invisible at 192² and subtle at 384²; no scanline aliasing.

**Results.**
- **HEAD vs NEW at 0.66 s:**
  - 192²: 35.5 %, meanL 0.215 → 0.209;
  - 384²: 25.2 %, meanL 0.216 → 0.215;
  - f1: 0.0 % (dt = 0, and the striations are faded out at 192²).
- **Read alone (NOFB vs FB):**
  - default cursor (hover at centre), 60 fps: 15.8 %;
  - default cursor, 10 fps: 16.6 %;
  - default cursor, 60 fps over 4 s: 17.3 %;
  - dragged cursor, 60 fps: 23.4 %;
  - dragged cursor, 10 fps: 15.3 %.
- **60 fps vs 10 fps at t = 4 s:**
  - static cursor: 5.5 %, meanAbs 0.002;
  - dragged cursor: 12.3 %. The tempered patch is the same shape; only the phase of the interference fringes shifts.
- **N vs N−1:** 74.9 % (HEAD 75.3 %; the camera always moves), so it does not strobe.
- **Seeded C:**
  - magenta seed: 0.0 %;
  - in-band seed: 11.2 %, which decays with τ = 3 s.
- **T600 loud** (sliders 1 and 0, mouse down, audio 1): no NaN, meanL 0.196.
- **Slider sweep** (0000, 1111, 0101, 1010): no NaN; meanL within 0.002 of HEAD.
- **Timing (paired median vs HEAD-copy control):**

  | size | HEAD copy | NEW |
  |---|---|---|
  | 256² | 1.07 | 0.82 |
  | 384² | 0.92 | 0.65 |

  The machine was noisy, with other forks running.
- **Gates:** precommit, naga-wasm, dead sliders and extraBuffer all pass. The JSON already had `temporal`, so only a description sentence was added.
- **Rescues:** none.
- **Open calls:**
  - HEAD's world mouse light is effectively dead at defaults (`dif_mouse` = 0): it sits behind the faces.
  - The camera uses `time*speed`, so it jumps when the speed slider moves (a batch-42 time*slider jump).
