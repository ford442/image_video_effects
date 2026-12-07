# NOTES f11 — chunk 4 extras: scan-distort-gpt52 (A.a band (-63,-62])

All renders: 256², SRC=img, defaults 0.6,0.35,0.4,0.5, mouse 0.5,0.5,0, audio 0.3,0.2,0.1.

## Idea 6 — P22 phosphor decay of torn lines (THE READ)
- Exact same-texel `textureLoad(dataTextureC, pixel, 0)`.
- A = state: rgb = held torn picture H (display, before scanlines/grain/grade, trace-free); a = -62 - 0.99·fract(t/8) (band tag + frame clock; rgba32float).
- H_c = max(pic_c, H_prev_c · exp(-dt/τ_c)), τ = R 0.2 / G 0.15 / B 0.06 s, real time. Valid only for a tag in (-63,-62] and dt in (0, 0.5] s; otherwise H = picture now.
- Only the deficit (thresholded smoothstep(0.01, 0.12)) is added after ACES/toSrgb, warm-tinted, writeTexture only.
- First version (τ 0.12/0.09/0.04, threshold 0.02–0.2, gain 0.5+0.9·SI) was weak: 0.8 % px at 60 fps, 0.3 % at 10 fps. Strengthened.
## Idea 7 — beam-current spot growth
- The scanline profile is pow(scan, mix(3.0, 0.3, picture luma)), blended in by Scan Intensity: highlights fatten, shadows thin. No extra fetches.
- The picture sample (`pic`) was hoisted above the scan boost so its luma can drive the spot; colour maths otherwise identical to HEAD.

## Results
| Check | Result |
|---|---|
| HEAD vs NEW @40 (10 fps step) | 13.9 % px>4, meanL 0.608→0.603 (idea 7 alone 12.5 %) |
| Idea 7 alone @60 fps (HEAD vs NOFB) | 13.3 % px>4 |
| Read isolated (NOFB vs FB) @60 fps | 2.2 % px>4, meanL 0.593→0.595 (warm wedges trailing torn edges) |
| Read isolated @10 fps | 1.5 % px>4, meanL 0.602→0.603 |
| N vs N−1 | HEAD 85.0 % → NEW 84.9 % (the raster itself rolls every frame; no added strobe) |
| Frame 1 (zero C) | read adds nothing (pOk false) |
| SEEDC magenta / warm 0.9,0.5,0.2 / tag -62.5 (stale clock) @3 | identical to the zero-C run (2.1 % = own warm-up) |
| Forged in-band seed 1,1,1,-62.99 | 8.9 % at frame 3, 1.1 % at frame 10 (decays, no latch) |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.604 (HEAD) → 0.601 |
| Slider sweep p1..p4 0→1 | 92 / 92 / 81 / 92 % px moved, NaN 0 |
| Timing paired median (copy control) | 256: 1.11 (1.01); 384: 1.09 (1.00) |
| Gates | precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS |

JSON: one description sentence + "temporal" in features. Params byte-exact.

## Open calls (not fixed)
- HEAD's in-shader toSrgb after ACES on top of the present blit's gamma (batch-42 double gamma).
- The header's idea comments number "Idea 1/2" twice (HEAD); new ones continue as 6 and 7.
- The 1000+ line raster aliases at 256²–1080p (HEAD), so spot growth reads as a tonal/texture change, not visibly fatter lines at small sizes.
