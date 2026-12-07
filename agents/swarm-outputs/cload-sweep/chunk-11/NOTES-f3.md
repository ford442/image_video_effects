# NOTES — chunk 11, fork f3 (cross-stitch, halftone)
256², SRC=img, defaults, mouse .5,.5,0, audio .3,.2,.1. Diffs: px >1/255 (>4/255). MPATH (0.25,0.35)→(0.75,0.65).

## cross-stitch — band (-189,-188], tag −188 − 0.99·fract(t/8)
- C read, Idea 6 "unravel wake (re-stitching lag)": `textureLoad(dataTextureC, vec2(0,0), 0)` (uniform state). A.rg = a
  re-stitch needle that trails the pointer in real time (τ 0.6 s, valid only in band and dt ≤ 0.5 s, else snaps to the
  pointer). Influence = max(live unravel, capsule pointer→needle × exp(−2t)), feeding HEAD's own grid jitter. State only,
  never colour. First version (per-texel held influence, τ 0.3 s) looked similar but cost 1.32–1.34x (ctl 1.01) → reworked.
- A packing: (needle.xy, 0, tag+clock) in every texel. writeTexture unchanged ACES display RGBA; alpha/depth unchanged.
- No other idea (C-read idea is the one new idea; cells are ~5 px at defaults, so thread-scale ideas would not show).
- HEAD vs NEW defaults (still pointer): 0.0%. Frame 1: 0.0%. N vs N−1: 24.5%/22.5% both (HEAD's per-frame jitter).
- Read alone, moving pointer: 60 fps step 20.4% (17.1%), meanAbs 0.036, meanL 0.360→0.360; 10 fps step 3.8% (2.2%).
- SEEDC magenta, warm, own-band stale: 0.0% at frame 3. T0=600 loud+pressed: nan 0, meanL 0.464 = HEAD.
- Sliders: 90.9 / 99.0 / 90.6 / 0.0% (>4/255). p3 "Unravel Chaos" only drives alpha/depth on HEAD (RGB unchanged; the present
  blit ignores alpha) — open call, pre-existing; dead-slider audit passes (0 new).
- Timing (load 10–17, noisy): paired median 1.26/1.27 at 256 (ctl 0.98/1.05), 1.35 at 384 (ctl 1.10); earlier 1.12/1.30 (256),
  1.27 (384, ctl 0.93). Gates 4/4.

## halftone — band (-190,-189], tag −189 − 0.99·fract(t/8)
- C read, Idea 5 "wet-ink ghosting": per-texel `textureLoad(dataTextureC, coords, 0)`. A.r = held ink coverage (1 − luma of
  the inked sheet before paper grain) = max(now, prev·exp(−dt/0.15 s)), valid in band and dt ≤ 0.5 s. Only the deficit × 0.22
  darkens writeTexture after ACES. (First tune τ 0.2 / gain 0.35 dropped meanL 0.155→0.133 while moving — trimmed.)
- Idea 6 "plate hickeys": sparse (2.5% of 22-row cells) ink speck in a white doughnut, fixed on the plate. Alone 0.3% px.
- A packing: (heldInk, 0, 0, tag+clock). writeTexture alpha = HEAD's; depth pass-through unchanged.
- HEAD vs NEW defaults: 0.3% (0.3%), meanL 0.151→0.153 — hickeys only; read on a still pointer 0.0%.
- Read alone, moving pointer: 60 fps 21.3% (18.1%), meanL 0.155→0.142 (inside the focus lens while it moves);
  10 fps 10.7% (8.3%), meanL 0.155→0.151. N vs N−1: 6.9%/3.5% both (HEAD's drifting registration).
- SEEDC magenta: 0.0% at frame 3. T0=600 loud+pressed: nan 0, meanL 0.136→0.133.
- Sliders: 81.0 / 91.0 / 70.2 / 0.0% (>4/255). p3 "Screen Angle" 0 vs 1 = rotation by π, which maps every dot grid onto
  itself (pre-existing; intermediate values do change). Dead-slider audit 0 new.
- Timing (load ~22, noisy): 1.15 at 256 (ctl 0.97), 1.14 at 384 (ctl 0.99). Gates 4/4.

## Open calls
- cross-stitch: "Unravel Chaos" never touches RGB (alpha/depth only); its JSON name does not match what it drives.
- halftone: Screen Angle endpoints coincide (π period); default picture is very dark (meanL 0.15); Ideas comments on HEAD
  number "Idea 1" twice.
- cross-stitch timing is near the budget on noisy numbers; please re-time on a quiet box.
