# NOTES — fork f8 (opus/cload-sweep-3)
Tools: `agents/mr_render_f8.mjs` = the c2f10 ring harness (8-layer history ring fed from writeTexture, head in extra[4])
plus `NOISE=<amp>` (per-frame white sensor noise on the input). `agents/mr_ab_sweep_f8.mjs` = mr_ab_sweep with the same
8-layer ring (HEAD's real cost includes 2–7 ring layers × 9 taps; the stock timer's 1-layer dummy ring skips them).
Box load average was ~25 on 4 cores during timing: HEAD-copy controls ranged 0.80–1.29, so ratios are ±0.3 noise.

## spatio-temporal-3d-conv — DONE (defaults 0.4,0.5,0.0,0.7 = Denoise, SRC=img)
Frame graph: A = writeTexture = ACES display; ring is copied from writeTexture (unchanged); A only feeds C.
- Idea 7, THE READ: neighbourhood-clamped recursive history (TAA-style, §12.9 I), Denoise mode. `textureLoad(dataTextureC,
  coord, 0)` (exact texel), clamped to the live 3×3 envelope through the same ACES curve, blended `mix(display, hist,
  0.5·strength)` after ACES (display space). Valid only when C.a = −34.25 (A.a tag; band (−34.5,−34]); writeTexture keeps
  the real alpha so the ring is untouched.
- Idea 8: range-weighted (cross-bilateral, Lorentzian 1/(1+|Δ|²/0.12²)) live 3×3 in Denoise mode only (MB/sharpen keep
  HEAD's kernel so live and ring kernels match there). One extra centre fetch.
- Rescues: none. Params byte-exact; JSON = one sentence (already had `temporal`).
- Still photo (60 fps, 40 f): HEAD vs NEW 1.6 % px >4/255 (Idea 8 sharper edges); read isolated (NOFB) 0.0 % — no smear.
- Noisy input (NOISE 0.08, per-frame): read isolated 4.1 % px >4/255 (69 % >1/255). Error vs own clean render / frame-to-frame
  flicker RMS: HEAD 0.0111 / 0.0149; NEW 0.0108 / 0.0109 (−27 % flicker); NEW without the read 0.0151 / 0.0200 (the
  bilateral alone keeps heavy noise as "edges"; the read more than pays it back).
- Moving content (FLICK travelling band + disc): read isolated 2.3 %, no ghost at the band edges (clamp).
- Zero C: f1 1.4 %, f2 1.7 % vs HEAD (= Idea 8 only). SEEDC magenta: identical to no seed (0.0 %). Same-tag foreign seed
  (0.5,0.5,0.5,−34.25): 0.7 % px >4/255 at f3 (clamped to the envelope). T0=600 + audio 1,1,1 (±noise): nan 0, meanL 0.504–0.505.
- Sliders min→max (noise 0.04): p0 17.4 %, p1 0.1 % (HEAD trait: temporal depth barely moves a converged ring), p2 9.6 %,
  p3 9.9 %; dead-slider audit PASS.
- Timing (ring timer, 16 rounds): 0.82 / 0.99 at 256²/384² (copy 1.01/1.00); earlier runs 1.21/1.27 (copy 1.11/0.80). ≤1.3.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS.

## hyperbolic-dreamweaver-julia — DONE (defaults 0.5×4, SRC=img)
Frame graph: A = writeTexture = ACES display RGBA (alpha coverage/fog/halo); no chain.
HEAD's frame-to-frame change is sub-pixel shimmer on the Julia skin (threads/relief alias as c morphs): 1.9 % px >4/255 at 60 fps.
- Idea 7, THE READ: temporal resolve of the Julia skin. Where this ray hits the body and C.a = −34.75 (hit tag, band
  (−34.9,−34.6); writeTexture keeps the real alpha) → `mix(display, C.rgb, 0.45)` in display space. Read at the exact texel.
- Idea 8: hyperbolic distance contours — pale circles every 0.35 hyperbolic units around the drifting (Möbius-translated)
  centre, crowding toward the rim, faded where rings come closer than 5–10 px; background only.
- Rescues: none. Params byte-exact; JSON = one sentence + `temporal`.
- HEAD vs NEW @40 (60 fps): 12.3 % px >4/255, meanL 0.196→0.205 (rings). Read isolated: 2.2 % (60 fps), 4.6 % (10 fps).
- Shimmer (mean |frame N − N−1|): 60 fps 0.0011 → 0.0009; 10 fps 0.0048 → 0.0036 (−20–25 %).
- Fast mouse orbit (MPATH sweep): read isolated 5.4 %, confined to the body (softened skin), no ghost outside it.
- Zero C: f1 read 0.0 %, f2 1.6 % (history kicks in on frame 2, no fade-in). SEEDC magenta: 0.0 % at f3 and f6. Same-tag
  magenta seed: 4.3 % at f3 → 0.0 % >4/255 at f6. T0=600 + loud + mouse down: nan 0, meanL 0.211.
- Sliders min→max: 41.9 / 4.8 / 16.9 / 17.9 % px; dead-slider audit PASS.
- Timing (20 rounds, very noisy box): 256² 0.99–1.40 (copy 0.97–1.04), 384² 0.88–1.31 (copy 1.05–1.12); after trimming the
  ring term (no palette cos, inline dist, background-only branch) last runs 0.99 / 0.88.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS.

## Open calls (not fixed)
- julia: per-frame EMA (0.45) is frame-rate dependent by construction; the morph/rotation rates themselves are absolute.
- conv: temporal-depth slider (p1) moves <0.2 % px on a converged ring (HEAD behaviour). The ring holds writeTexture (the
  output), so all modes are already recursive; Idea 7 adds the clamp, which the ring path lacks.
- A.a tags used: conv −34.25, julia −34.75 (both inside f8's band (−35,−34]; fp16-exact).
