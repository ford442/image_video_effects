# NOTES — chunk 7, fork f9

Harness: `agents/mr_render.mjs`, plus the copy `agents/mr_render_c7f9.mjs` (gitignored). In the copy, a 4th RIPPLES field is a birth time after T0: the ripple only exists from that time on, so a click can happen mid-run. 256², SRC=img, JSON default params. Box load was 20–29 during the timing runs, so every timing number is noisy.

## chroma-shift-grid — band (−121,−120], tag −120.5

**C read.** `textureLoad(dataTextureC, global_id.xy, 0)` reads STATE. A = (held pointer wake, clock = time mod 8 s, held press, −120.5). History counts as valid only when C.a is in the band and dt ≤ 0.5 s. writeTexture keeps HEAD's display RGBA and alpha; depth is untouched.

**Idea 8: pointer wake.** `pointer = max(pointerNow, held·exp(−dt/0.45))` feeds HEAD's lens and chroma gain.
- Visible only when the pointer moves (MPATH (0.2,0.3)→(0.8,0.7)). Measured NOFB-isolated:
  - 60 fps step (40 frames, 0.66 s): 19.0 % px >1/255, 6.6 % >4/255, max Δ 0.39.
  - 10 fps step at the same pointer speed (7 frames, 0.7 s): 19.6 % / 6.9 %.
  - Stock 10 fps step (40 frames, 4.0 s, pointer 0.15 uv/s): 0.0 %. At that speed the wake hides inside the current pointer Gaussian.
  - T0=600, audio 1,1,1, fast path: 31.5 % / 12.3 %.
- The trail lies along the path (gw_view.png).

**Idea 9: finger-press dimple.** While the mouse is down, k is multiplied by (1 − 1.8·press·pointer), so the cells under the pointer turn barrel. The press eases in and out through C.b (τ 0.12 s).
- Held press vs HEAD: 25.6 % / 8.3 %.

**Defaults.** Pointer still, not pressed:
- NEW vs HEAD: 0.0 %, meanL 0.438 → 0.438.
- Frame 1 NEW vs HEAD: 0.0 %.

**Seed checks.** SEEDC 1,0,1,1 and 0.8,0.4,0.1,1 at frame 3: 0.0 %.

A forged in-band seed (C.a = −120.5) is accepted as this shader's own state: 41.6 % px for a few frames, then it relaxes. Only this shader writes that band.

**Runaway check.** T0=600, loud audio, moving and pressed pointer: no NaN, meanL 0.443 vs HEAD 0.441. The wake is ≤ 1 and the press is ≤ 1, so it is bounded.

**Slider sweep (min→max, % px moved).** p1 87 %, p2 88 %, p3 59 %, p4 94 %. Dead-slider gate PASS.

**Timing.** Paired median NEW/HEAD, with the HEAD-copy control in brackets:

| Size | Run | NEW/HEAD | Control |
|---|---|---|---|
| 256 | 1 | 1.44 | 0.98 |
| 256 | 2 | 1.56 | 1.08 |
| 256 | 3 | 1.00 | 1.06 |
| 256 | 4 | 0.97 | 1.03 |
| 384 | 1 | 0.99 | 1.20 |

These are noisy. The change is one per-texel load on a shader that does about 60 noise evaluations; please re-time.

**Gates.** Precommit ✓, naga-wasm ✓, dead sliders PASS, extraBuffer PASS.

## mouse-voronoi-mosaic — band (−122,−121], tag −121.5

**C read.** Same form. A = (held lead coverage, clock, solder heat, −121.5).

**Idea 8: ghost came.** `cameMem = max(lead, held·exp(−dt/0.35))`. The deficit (cameMem − lead) is drawn as a fading dark seam, scaled by Glass Opacity.

**Idea 9: hot solder.** `newSeam = max(lead − prevLead, 0)`. `heat = max(newSeam, heat·exp(−dt/0.5))`, drawn amber → dull red on the lead.
- Lead depends only on click positions. An unchanged tessellation therefore draws nothing:
  - Defaults (no clicks): 0.0 % vs HEAD.
  - Four static ripples: 0.0 % vs HEAD.
  - Frame N vs N−1 is the same as HEAD (0.0 %; the harness fixes ripple ages).
- Ripple born at 0.5 s, NOFB-isolated:
  - 60 fps step: 6.2 % / 5.5 % px, max Δ 0.73. The old seam fades inside the new pane, and the new seams glow amber (mb_view.png).
  - 10 fps step: 6.1 % / 5.3 %.
- 2.5 s after the click (T0=600, loud): 1.9 % >1/255, 0.0 % >4/255, so it has cooled fully.

**Zero-C.** Frame 1 NEW vs HEAD: 0.0 %. Invalid C resets the held values to the current frame, so there is no false heat on the first frame.

**Seed checks.** SEEDC magenta and warm: 0.0 %. A forged in-band seed is accepted, as on the grid.

**Runaway check.** T0=600, loud, pressed: no NaN, meanL 0.490 = HEAD.

**Slider sweep.** p1 95 %, p2 32 %, p3 99.9 %, p4 99.6 %. Gate PASS.

**Timing.** Paired median, control in brackets:

| Size | Run | NEW/HEAD | Control |
|---|---|---|---|
| 256 | 1 | 1.23 | 1.14 |
| 256 | 2 | 1.17 | 0.99 |
| 384 | 1 | 0.84 | 0.98 |

These are noisy; please re-time.

**Gates.** 4/4.

## Header and JSON (both files)
- Ideas appended to `Ideas:`.
- `A packing:` rewritten to describe the state layout.
- `Upgraded:` already ended in 2026-12-07, so I did not add a duplicate.
- JSON: one sentence appended to the description, plus "temporal" in features. Params are untouched.

## Open calls (not fixed)
- mouse-voronoi-mosaic with no clicks: the cell centre is (0,0) and elapsed = time, so the whole frame spins about the top-left corner and there is no lead.
- Both reads show only with interaction (pointer move, press or click). At defaults they move 0 px.
