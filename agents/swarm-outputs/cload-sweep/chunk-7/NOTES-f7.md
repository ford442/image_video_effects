# NOTES — chunk 7, fork f7

Harness copies (gitignored):
- `agents/mr_render_c7f7.mjs`: `MOVE=<uv/s>` scrolls the source each frame. `RING=<n>` gives an n-layer ring fed like frame.ts, with writeT copied to layer head, head++, and extraBuffer[4] = head.
- `agents/mr_ab_sweep_c7f7.mjs`: `RING=<n>` layers.

## temporal-slit-scan (band (-118,-117])

**HEAD defect (rescue).** The app's history ring holds this effect's own past output (frame.ts copies blitReadTex = writeTex). The slit therefore recursed on itself:

| HEAD render | meanL |
|---|---|
| Static source, real 8-layer ring, 60 frames | 0.212 vs the source's 0.504 |
| T0=600 + loud audio | 0.227 |

- The left ~2/3 of the frame stayed black permanently (`<S>/c7f7/head_ring8.png`, `head_r8m.png`).
- History was also re-ACESed every lap.

**Rescue:**
- Display-space taps: age 0 = aces(current), with no final ACES.
- Leaky refresh: `mix(scan, current, 0.35*smoothstep(0,1,ageF))`. This is per-frame, like the ring itself.

**Rescue results:**

| Check | Result |
|---|---|
| Stock 1-layer harness vs HEAD | 0.0 % px, bit-identical |
| Static source, 8-layer ring, 180 frames | 0.5 % px > 4/255 vs the source display. The residue is HEAD's Idea 4 neighbour mix, which becomes a mild diffusion on a real ring. |
| Ring warm-up from zero | 30 frames: meanAbs 0.019; 45 frames: 0.006 |

The ring warm-up (~0.75 s to converge) is the ring's own fill-in; HEAD never filled in.

**Idea 5 — C read: long-exposure light trails.**
- A.rgb holds the highlight excess above display 0.55, with a real-time τ of 0.35 s. A.a holds the clock tag.
- Deficit only, so a still highlight adds nothing.

NOFB-isolated read, 8-layer ring:

| Step | MOVE | % px > 1/255 | % px > 4/255 |
|---|---|---|---|
| 60 fps | 0.15 | 16.6 | 9.6 |
| 60 fps | 0.5 | 42.6 | 31.1 |
| 10 fps | 0.15 | 39.7 | 14.8 |
| 10 fps | 0.5 | 70.6 | 35.1 |

- With a static source the read shows 0 %.

**Idea 6 — Harris-shutter channel stagger** (no fetches; static content stays neutral), 8-layer ring:

| Step | MOVE | % px > 1/255 | % px > 4/255 |
|---|---|---|---|
| 60 fps | 0.15 | 46.0 | 1.3 |
| 60 fps | 0.5 | 69.5 | 9.8 |
| 10 fps | 0.5 | 85.4 | 14.1 |

**Safety:**
- Zero-C start: no fade; the read cannot darken the frame.
- SEEDC (frame 3 vs zero C), 8-layer ring, MOVE 0.5: 0.0 % for magenta 1,0,1,1 and 0.0 % for an in-band seed 0.9,0.9,0.9,-117.5. The clock is rejected, dt > 0.5.
- T0=600, loud audio, 8-layer ring, 120 frames: meanL 0.521, NaN 0.
- Ripple + mouse + all sliders non-default run: NaN 0.

**Timing** (paired median, NEW / copy control):

| Setup | NEW | Copy control |
|---|---|---|
| 8-layer ring, 256 | 1.04 | 0.89 |
| 8-layer ring, 384 | 0.93 | 0.96 |
| 1-layer ring, 256 | 1.19 | 0.96 |

The 1-layer case is the extra C fetch on an otherwise texture-light path.

**Gates:** precommit, naga-wasm, dead sliders and extraBuffer all PASS.

**Open calls:**
- The 10 fps fast-motion render shows discrete ring echo copies. That is the ring's per-frame cadence, now visible because HEAD's columns were black.
- SLIT_LEAK is per-frame (frame-rate dependent), like the ring.

## gen-solar-wind-ribbons (band (-117,-116])

**C read: oxygen green-line afterglow**, with a real-time τ of 0.7 s held in A.r.

**Second idea: quenched red-line afterglow**: excite², τ 2.2 s, held in A.g, drawn only above the green hold.

A = (heldG, heldR, clock, -116.5). writeTexture is unchanged in form: ACES display, with HEAD's alpha formula applied to the shown colour.

Results at defaults (0.4, 0.3, 0.3, 0.4):

| Measurement | % px > 1/255 | % px > 4/255 | meanL |
|---|---|---|---|
| HEAD → NEW, 60 fps step (= NOFB-isolated read) | 24.1 | 20.1 | 0.164 → 0.176 |
| HEAD → NEW, 10 fps step (= NOFB-isolated read) | 35.1 | 31.7 | 0.174 → 0.191 |
| Red line alone, 10 fps | 34.0 | 30.8 | meanAbs 0.008 |

**Safety:**
- Frame 1 (zero C) is identical to HEAD (0.0 %).
- SEEDC frame 3 is 0.0 % for both magenta and an in-band seed.
- T0=600, loud audio, mouse down: meanL 0.336 vs HEAD 0.321, NaN 0.
- Visually it is a faint green/crimson wake behind the moving sheets.
- At the 10 fps step the wake shows faint stepped copies (the frame cadence; hold 0.87 per 0.1 s frame).

**Timing:** paired median 0.95 at 256 (control 1.15). The shader is ALU-bound at ~300 ms per frame here; one textureLoad is negligible.

**Gates:** precommit, naga-wasm, dead sliders and extraBuffer all PASS.

**Open calls:** none new.
