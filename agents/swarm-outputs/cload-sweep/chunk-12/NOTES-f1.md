# NOTES — chunk 12, fork f1 (SRC=img, defaults, mouse .5,.5,0, audio .3,.2,.1, 256 px; px >1/255 (>4/255))

## neon-contour-drag — band (-205,-204]
- C read, Idea 5 "neon gas afterglow wake": same-texel `textureLoad(dataTextureC, coord, 0)`. A.rgb = held tube light
  (display space) = max(display, prev·exp(−dt/0.15 s)), accepted only with the band tag and 0 < dt ≤ 0.5 s; the deficit
  (held − display) × 0.5 is added after ACES on writeTexture only. A stores the trace-free held light (never display+trail),
  so it cannot feed back. Output is emission only (no photo), so there is nothing to smear.
- Tuning history: v1 held max-channel display peak → 0 % (display is saturated in most channels); v2 held compressed
  glow/(1+glow) → 0 % still, 0.2 % moving at 10 fps. v3 (per-channel held light) shipped.
- No other idea (HEAD already has six). No rescue (no extraBuffer; two moving-pointer runs identical, 0.0 %).
- HEAD vs NEW at defaults: 0.0 % at frame 40 (10 fps) — the read shows only where light falls between frames.
- Read alone (NOFB vs normal): still pointer 16.4 % (11.7 %) at the 60 fps step, 2.2 % (1.4 %) at 10 fps (runner tails);
  moving pointer 46.2 % (38.0 %), meanL 0.583→0.595 at 60 fps; 4.8 % (3.1 %) at 10 fps. Smooth wake behind the warp/core.
- Frame N vs N−1: HEAD 96.2 % (90.8 %), NEW identical at the 10 fps step (runners re-roll each frame).
- Zero-C: frame 1 = HEAD (0.0 %). SEEDC magenta, warm 0.8,0.4,0.1 and own-band stale (-204.5): 0.0 % at frame 3.
- T0=600, audio 1,1,1, pressed moving pointer: no NaN, meanL 0.898 vs HEAD 0.897.
- Sliders (min→max, >4/255): 97.0 / 96.2 / 97.4 / 0.0 %. Color Shift 0 and 1 coincide (hue period 1) — HEAD behaviour; dead-slider audit passes.
- Timing (load ~28, noisy): 1.08 at 256 (control 0.97), 1.25 at 384 (control 1.03).
- Gates 4/4. Open call: Color Shift endpoints coincide (open on HEAD).

## dynamic-halftone — band (-206,-205]
- C read, Idea 6 "blanket recovery wake": single-texel `textureLoad(dataTextureC, vec2(0,0), 0)`. Texel (0,0) of A holds a
  lagged pointer that trails the live pointer (exact exponential step, τ 0.25 s, real time; valid only with the tag and
  0 < dt ≤ 0.5 s, else it snaps to the pointer). Every dot (all 9 neighbour evaluations) uses
  influence = max(live, 0.85 · influence at the lagged pointer), so swollen dots stay fat behind a moving pointer and shrink
  back. Geometry only (no colour reused).
- A packing: HEAD's premultiplied display RGBA everywhere except texel (0,0) = (lag.xy, 0, tag/clock). Nothing reads A.
- No other idea. No rescue (no extraBuffer; two moving-pointer runs identical).
- HEAD vs NEW at defaults (still pointer): 0.0 %; frame 1 0.0 %; N vs N−1 identical to HEAD (21.2 % / 6.9 %, plate spin).
- Read alone, moving pointer: 11.1 % (8.9 %), meanL 0.120→0.135 at the 60 fps step; 3.3 % (1.9 %) at 10 fps.
- SEEDC magenta, warm and own-band stale: 0.0 % at frame 3.
- T0=600, audio 1,1,1, pressed moving pointer: no NaN, meanL 0.336 = HEAD 0.336.
- Sliders (min→max, >4/255): 73.5 / 77.2 / 96.7 / 37.1 %.
- Timing (load ~28, noisy): 1.21 at 256 (control 1.09), 1.04 at 384 (control 0.92).
- Gates 4/4. Open calls: HEAD picture is dark (meanL 0.13); the paper grain and dither follow `time` (shimmer each frame).
