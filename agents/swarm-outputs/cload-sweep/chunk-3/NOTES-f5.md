# NOTES — fork f5 (chunk 3)

## chromatic-focus (artistic; SRC=img; defaults 0.4,0.45,0.35,0.35)

**Idea 6, THE READ: rack-focus lag (§12.9 I, motion-masked history).**
- A is a mask record, not colour. The read is an exact `textureLoad(dataTextureC, gid, 0)` of last frame's displayed focus mask (C.x).
- Each frame it moves 22% of the way toward this frame's target (about 0.2 s to settle at 60 fps). All downstream focusMask/blurMask uses take the lagged pair.
- **Validity.**
  - C.z must equal this frame's spectralSpread*40, with an f16-tolerant check (|Δ| < 0.002), because A may be rgba16float on that tier.
  - C.w must lie in HEAD's alpha range (0.059, 0.981).
  - Zero C or a foreign C is ignored, and the target is used at once: no fade-in.
- **Behaviour.** It is a convex mix, so it is bounded and monotone: no strobe, no runaway.

**Idea 7: Petzval swirl.**
- Each bokeh tap loses up to 55% of its radial component about the frame centre (aspect-corrected), growing toward the edges. Off-axis discs become tangential ellipses that swirl round the middle.

**A packing.** A.x / A.y now hold the displayed (lagged) focus and blur masks. A.z and A.w are unchanged. There is no other reader.

**Measurements** (256², 60 fps step):

| Check | Result (% px > 4/255) |
|---|---|
| HEAD vs NEW, still cursor | 18.7% (all Petzval) |
| Isolated read (NOFB vs normal), still cursor | **0.0%**: a still photo is as sharp as HEAD |
| Isolated read, cursor moving (MPATH 0.25,0.3 → 0.75,0.7), 60 fps | 21.3% |
| Same, 10 fps | 22.0% |

- **Frame N vs N-1:** HEAD 5.0%, NEW 5.0%.
- **f1 with zero C:** isolated read 0.0%.
- **Foreign seeds at f1:** magenta, grey, and (0.2, 0.8, 0.014, 0.9) are all identical to zero C (0.0%).
- **Own-format seed** (an all-blurred mask with a valid z): racks back over about 12 frames (f1 31.9%, f6 26.7%, f12 8.2%), as designed.
- **T600 with loud audio:** meanL 0.312 for both HEAD and NEW; NaN 0. The slider sweep is NaN-free.

**Timing** (paired median; the box is very noisy with 10 forks running):

| Size | NEW | HEAD-copy control |
|---|---|---|
| 256² | 1.00 | 1.19 |
| 384² | 0.87 | 1.00 |

Earlier 8-round runs gave 1.30 / 1.10. The added work is one load and about 4 ALU ops per tap.

**Gates.** precommit, naga-wasm, dead sliders and extraBuffer all PASS.

**JSON.** One description sentence and `temporal`; params untouched.

**Open call (HEAD):** finalAlpha premultiplies writeTexture RGB while the present blit ignores alpha. This is pre-existing.

## gen-luminescent-singularity-loom (generative; defaults 0.5,0.5,0.5,0.0)

**Idea 8, THE READ: weft afterglow.**
- The excitation E comes from shuttle-bead packets (a slightly wider window than the visible bead core) and the pluck antinode. It is kept in A.a = -28 - E, in band (-29,-28].
- **Deficit form.** `trail = E - excite`, only on thread pixels (`threadMask * beadNear * facing * cover`). It is added in display space after ACES+gamma, in the bead's palette colour. writeTexture carries the trail; A does not.
- **Decay is in time, not frames.**
  - A.b stores the frame clock (time mod 4 s), so `dt = clock - C.b`.
  - E decays as exp(-dt / 0.11 s) - 0.9·dt. The floor means f16 storage cannot stall the decay.
  - If dt ≥ 0.5 s (a pause, a slot switch, or a stale seed) there is no history.
  - Without this, the 10 fps step washed 62% px (+0.13 meanL) during the opening shot. With it there is no wash.

**Idea 9: yarn sheen (Kajiya–Kay).**
- The fibre tangent is the gradient of the thread-axis coordinate, taken along two in-plane directions (2 extra `threadField` calls). It is used only on near-weave pixels where `threadMask * fade > 0.02`, and faded where the nearest thread changes inside the stencil.
- The highlight is (1 - cos²(T,H))^24, a thin warm-white line along each thread.

**A packing.** A.rg = display RG; A.b = clock; A.a = band-encoded E. writeTexture = display RGBA with the trail, and HEAD's semantic alpha is unchanged. There is no other reader.

**Measurements** (256², % px > 4/255):

| Check | Result |
|---|---|
| Isolated read, 60 fps, opening shot (t 0–0.66; the camera sits inside huge near threads) | 23.0%, meanL 0.678 → 0.713, a soft glow on the giant thread behind its beads |
| Isolated read, 60 fps, later (T0 2.5 / 8 / 20 / 60; 128²) | 0.5 / 0.0 / 0.2 / 0.1% |
| Isolated read with bass 0.8 (T0 8 / 20) | 2.2 / 0.4% |
| Isolated read, 10 fps | 0.0% |
| Sheen alone, opening / T0 = 20 | 5.2% / 2.5% |
| HEAD vs NEW at T0 = 20 | 2.6% |

- **Read strength:** visible during the opening and under bass; **weak** at defaults after that. Beads exist only on the near weave, which is rare once the camera clears. I tried once to strengthen it natively (a wider packet window plus the pluck antinode).
- **Frame N vs N-1** (T0 = 20): HEAD 8.3%, NEW 8.4%.
- **Seeds at f1:** magenta and grey give 0.0%. An own-band seed (E = 0.5) gives 0.0%: its clock is stale, so dt > 0.5 and it is rejected.
- **T600 with loud audio:** meanL 0.485 → 0.487; NaN 0. The slider sweep is NaN-free.

**Timing** (paired median, NEW / HEAD; very noisy box):

| Run | 256² | 384² |
|---|---|---|
| Final (12 rounds) | 1.28 (copy 1.26) | 1.08 (copy 1.19) |
| Earlier, with 3 sheen taps | 1.17 | 1.53 |

The 3 taps were trimmed to 2 and gated to the near weave.

**Gates.** precommit, naga-wasm, dead sliders and extraBuffer all PASS.

**JSON.** One description sentence and `temporal`; params untouched.

**Open calls:**
- The read is weak after the opening shot (see above).
- A.b carries a clock, so A is no longer pure colour (it is documented in the header).
