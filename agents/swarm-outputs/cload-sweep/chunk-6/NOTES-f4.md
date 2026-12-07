# NOTES f4 — chunk 6: hyperbolic-dreamweaver, rgb-distance-split

All renders 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1. "px" = share of pixels differing by > 4/255.
The read is measured alone as NOFB=1 vs feedback at the 60 fps step (40 frames, tEnd 0.66) and the 10 fps step (tEnd 4.0).

## hyperbolic-dreamweaver (band (-91,-90], tag -90.5)
- **Idea 7 (THE READ): luminous thread persistence.** Same-texel `textureLoad(dataTextureC, gid, 0)`, skipped where lodFactor = 1
  (rim band / outside the disk: no threads there). Held thread glow W = max(now, W_prev·exp(−dt/0.2 s)), real time from a clock in
  A.g; now = (weave·0.6 + seam·0.8)·(1 − lodFactor) inside the disk. Only the deficit glows: smoothstep(0.05, 0.6, W − now) ×
  (0.25 + 0.5·Glow) as a pale violet add in display space after ACES, writeTexture only.
- **Idea 8: circle at infinity.** Thin soft limb glow at r ≈ 0.93–0.99 (the disk's ideal boundary), brighter with Glow. No taps.
- **A packing:** A = (W, clock mod 8 s, 0, −90.5) state; nothing else reads A. writeTexture packing, alpha and depth unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 10.7 % px, meanL 0.485 → 0.496 (limb + afterglow) |
| Read alone, 60 fps / 10 fps | 3.6 % / 2.9 % px — soft violet tails behind seam threads and weft rings, no stepped copies |
| Frame N vs N−1 | HEAD 26.6 % → NEW 28.3 % (the tiling turns every frame; no strobe) |
| Frame 1 vs HEAD | 7.9 % (limb only; the read adds nothing on zero C) |
| Seeds at frame 3 vs none (magenta, warm, in-band −90.5, other band −91.5) | 0.0 % each |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.492 → 0.503 |
| Sliders 0→1 (px moved) | 65 / 74 / 76 / 67 %, no NaN; dead sliders PASS |
| Timing (paired median; HEAD-copy control) | noisy box (load 20–28): 1.38 (0.86), 1.42 (1.02), 1.50 (1.21), 1.12 (0.96) at 256; 0.90 (0.88), 1.31 (1.44), 1.19 (1.34), 1.08 (0.99) at 384. A variant without the fetch read 0.94. Please re-time on a quiet box. |

## rgb-distance-split (band (-92,-91], tag -91.5)
- **Idea 7 (THE READ): optical-axis glide.** The split is centred on the pointer = the optical axis of a decentred element; it now
  eases to the pointer with τ = 0.12 s in real time. Uniform state → every texel reads `textureLoad(dataTextureC, vec2(0,0), 0)`
  (A = axis.xy, clock mod 8 s, −91.5). Invalid tag / dt > 0.5 s / axis off-canvas → axis = pointer (frame 1 = HEAD). No colour reused.
- **Idea 8: natural cos⁴ vignetting** about the gliding axis: tanθ = 1.1·dist, gain mix(1, cos⁴θ, 0.35·effectFactor) before ACES.
- **A packing:** A = glide state (was finalOut, write-only); writeTexture (ACES display, Beer-Lambert alpha) and depth unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 34.8 % px, meanL 0.500 → 0.488 (vignette; the read is 0 % with a still pointer) |
| Read alone, pointer moving (0.25,0.4)→(0.75,0.6) | 31.6 % px at 60 fps (0.9 uv/s); 0.6 % at 10 fps (the same path over 4 s = 0.15 uv/s, lag ≈ 0.02 uv) |
| Frame N vs N−1 (still pointer) | 0.0 % → 0.0 % |
| Frame 1 vs HEAD | 34.8 % (vignette only) |
| Seeds at frame 3 vs none | 0.0 % each (magenta, warm, both in-band tags) |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.500 → 0.487 |
| Sliders 0→1 | 77 / 0 / 37 / 87 %, no NaN. Angle Offset 0 and 1 map to 0 and 2π: identical endpoints (HEAD). Dead sliders PASS |
| Timing | 1.03 (1.18) at 256, 1.12 (0.99) at 384 — noisy box |

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders PASS, extraBuffer PASS. rg `textureLoad(dataTextureC`: 1 and 1.
JSON: one description sentence each + `"temporal"`; params byte-exact.

## Open calls (not fixed)
- rgb-distance-split: Angle Offset endpoints identical (full period); the read only shows with pointer motion (by design).
- hyperbolic-dreamweaver: `uv = gid / resolution` (not pixel centres) as HEAD; timing needs a quiet-box re-time.
- reports/* were rewritten by the gates; left for the coordinator.
