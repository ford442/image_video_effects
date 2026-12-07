# NOTES — f10 (chunk 2)

Neither file is an intermediate pass. Both are single-pass and write their final picture to writeTexture.

## temporal-frequency-decomposition: DONE

**Changes from BRIEFS-f10.md.** The read changed during testing. It no longer decodes energy from HEAD's alpha:
- **A.a now holds the tone level.** It stores −(held tone level) − 1e-4, so it is always ≤ 0.
- **The hold only applies to this shader's own history.** It runs only when C.a < 0, so a foreign C (opaque, a ≥ 0) and a zero C are both ignored.
- **The writeTexture alpha is unchanged.** It keeps HEAD's coverage recipe, with energy replaced by the held energy.
- **Why the brief's version failed.** In the alpha-decode design, a C with a = 0.8 gave a 100% px change. It also held the 8-frame broadband flash that HEAD shows while the ring fills.

**Idea 8, THE READ: analyser peak-hold.**
- One clamped `textureLoad(dataTextureC, coord, 0)` per pixel: heldE = C-level × 0.92 per frame, then energy = max(energy, heldE).
- The stored level is energy × smoothstep(0.7, 0.95, purity). A step through the window (a scene cut, a slot switch or the ring filling) has mid purity, so it is not held. A clean tone is.

**Idea 9: isochrone contours.** Dark lines (×0.4) mark equal DFT phase at the odd eighths of the cycle, gated by purity and energy. The ±¼ zero-crossing tick is skipped.

**Measurements** (8-layer ring harness `agents/mr_render_c2f10.mjs`, SRC=img, 256²):
- **Flicker disc at 0.1625 cyc/frame (FLICK, STOP=40), HEAD vs NEW:**
  - stop+10: 15.8% px > 4/255. HEAD's disc goes dark; NEW keeps a pale glow that fades.
  - stop+16: 13.4%.
  - stop+30: 0.0%. The fall takes about 0.5 s.
- **Ring warm-up, no seed:**
  - f10: 15.1% px > 4/255 (meanAbs 0.006).
  - f16: 10.1% (0.0035).
  - f30 and f45: 0.0%.
  - Some warm-up energy still passes the purity gate and fades within about 0.5 s. It is a residue of HEAD's own warm-up flash, not a fade-in from black.
- **Seeds:** magenta and (0.5, 0.5, 0.5, 0.8) give the same result as no seed at f3 and f10. A foreign C is ignored.
- **Loud audio:** T0=600 with audio (1,1,1) has no NaN.
- **Sliders:** the dead-slider audit passes.
- **Timing:**
  - 256²: paired median 1.30 (the HEAD copy measured 1.04).
  - 384²: 1.18 (the HEAD copy measured 1.27).
  - So the cost is within noise, under 1.3×. The timing harness has no history ring, so most of the DFT cost is missing from both sides. The added work is one load and a few ALU ops.

## conv-structure-tensor-flow: DONE

**Idea 7, THE READ: IBFV dye advection (van Wijk).**
- C is this shader's own ACES display RGB, read with a clamped `textureLoad` 1.5 px upstream. It is blended in display space after ACES.
- **Changes from the brief:**
  - The step runs along the contour tangent (flowDir, signed toward the rotating animatedDir), not along animatedDir itself, so photo edges are not crossed. The two directions measured the same; I chose flowDir for real photos.
  - k is 0.35, not 0.45.
  - The similarity gate is |ΔL| 0.03..0.10, not 0.08..0.25. The brief's values cost 15% of the gradient energy (fine texture).
- **Other gates:** out-of-range C is rejected, inked contours are excluded via (1 − ink), and coherency is gated.
- **Measurements, read alone (NOFB=1 vs normal) at 40 frames, tEnd 0.66:**

  | Source | px > 4/255 | meanAbs |
  | --- | --- | --- |
  | img | 69.5% | 0.023 |
  | tex | 42.3% | 0.010 |

- **Sharpness on tex:**

  | Measure | NOFB | NEW |
  | --- | --- | --- |
  | mean \|∇L\| | 0.106 | 0.101 |
  | p99 | 0.509 | 0.507 |

  The loss is about 5%, all of it in the animated fibre fine texture. The photo's edges stay sharp.
- **Seeds:** magenta and a same-hue seed (0.4, 0.35, 0.5) differ at f2 and converge to 0.0% by f6.
- **Other checks:** T0=600 with loud audio and sliders 0 and 1 has no NaN. The dead-slider audit passes.

**Idea 8: Shi–Tomasi corner pins.**
- λ2 = trace·(1 − coherency)/2, taken from the tensor already computed (no new taps).
- pin = smoothstep(0.004, 0.03, λ2) × (1 − smoothstep(0.25, 0.55, coherency)), mixed toward warm white by 0.55 after the dye, so pins do not trail.
- About 5% of tex pixels are covered (checker corners and speckle). Almost none are on the smooth img source, which is intended: the extra coherency gate keeps pins off the jagged circle edges, where high trace alone made dashes.
- **Timing:** paired median 1.04 at 256² (HEAD copy 1.31) and 0.94 at 384² (HEAD copy 1.00), so within noise.

## Gates (both files)
- `wgsl_precommit_gate`: ✅
- `verify-naga-wasm`: ✅
- `audit_dead_sliders`: PASS
- `audit:extrabuffer`: PASS
- `reports/` is left for the coordinator.
- JSON:
  - TFD has one sentence appended (features already include `temporal`).
  - CSTF has one sentence appended and `temporal` added.
  - Params are unchanged.

Open calls: none touched.
