# NOTES — chunk 12, fork f3 (velvet-vortex, posterize-neon-edges)
256², SRC=img, JSON defaults, audio 0.3,0.2,0.1. Diffs: px>1/255 (px>4/255). "Read alone" = NEW vs NEW with NOFB=1.

## velvet-vortex — band (-209,-208], A.a = -208 − 0.99·fract(t/8)
- C read: Idea 3 "crushed-pile track" — per-texel `textureLoad(dataTextureC, coord, 0)`; A.r = held pile crush =
  max(softFactor, prev·exp(−dt/0.3 s)), valid only in band with dt ≤ 0.5 s. Deficit (held − now) mixes the display colour
  toward a lighter, cooler laid-pile tint (×0.92/0.90/1.0 + 0.15/0.12/0.19, weight 0.85·deficit) after ACES, writeTexture only.
  State only, no colour reused.
- Other ideas: none (one-idea chunk entry; HEAD already has two).
- Rescue: none. extraBuffer[133..138] spring is dead (engine zeroes it) but deterministic: two HEAD runs, still pointer (0.3,0.6)
  and moving MPATH, 0.0 % → open call. Side effect on HEAD: springVel = 0, so Idea 2 (speed-thinned radius) never engages.
- A packing: (held crush, 0, 0, tag+clock); was ACES display RGBA (unread). writeTexture, alpha, depth unchanged.
- vs HEAD at defaults (still pointer): 0.0 %, meanL 0.510 → 0.510. Frame N vs N−1: 0.3 % (0.1 %), same as HEAD.
- Read alone, moving pointer MPATH (0.2,0.3)→(0.8,0.7): 60 fps step 44.9 % (23.3 %), meanL 0.505 → 0.511, a soft lighter wake
  behind the vortex, no stepped copies; 10 fps fast drag (10 frames / 1 s) 36.8 % (12.5 %); 10 fps slow drag (40 frames / 4 s)
  2.2 % (0.0 %) — a slow drag never outruns the 0.3 s recovery. Still pointer: 0.0 % (pulse at default speed is too slow).
- Zero-C frames 1–2: 0.0 % vs HEAD. SEEDC magenta, stale own band (-208.3), white in band (1,1,1,-208.5): 0.0 % at frame 3.
  Own-format seed with a matching clock (0.9,0,0,-208.0) is accepted by design: 46 % >4/255 at f3, 0.0 % >4/255 by f5.
- T0=600, sliders 1,1,1,1, audio 1,1,1, pressed moving pointer, ripple: no NaN, meanL 0.560 = HEAD 0.560.
- Sliders min→max (px>4/255): 100 / 58.4 / 64.4 / 32.7 %, no NaN; dead-slider audit PASS.
- Cost trim: HEAD sampled the same depth texel twice; depthOut now reuses `depth` (output bit-identical, 0.0 %).
- Timing (paired median NEW/HEAD, control copy): before trim 1.31 / 1.48 at 256/384 (ctl 1.06 / 1.10, load 31);
  after trim 1.14 at 256 (ctl 0.92), 1.19 at 384 (ctl 1.09), load ~37 — noisy, please re-time.
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — 4/4.
- Open calls: dead extraBuffer spring (deterministic) and therefore inert Idea 2; read is pointer-driven only.

## posterize-neon-edges — band (-210,-209], A.a = -209 − 0.99·fract(t/8)
- C read: Idea 5 "neon tube afterglow" — per-texel `textureLoad(dataTextureC, coords, 0)`; A.r = held neon emission
  e = (ridge + 0.35·celEdge)·glow, held = max(e, prev·exp(−dt/0.1 s)); A.g = held hue (hue of the stronger term). Deficit drawn as
  neonHue(heldHue)·deficit·0.25 added after ACES, clamped, writeTexture only.
  First tune τ 0.15 / gain 0.35 gave 56 % >4/255 and long striped streaks into the dark disc on a 1 px/frame pan → trimmed.
- Other ideas: none.
- Rescue: none (HEAD deterministic, no extraBuffer).
- A packing: (held emission, held hue, 0, tag+clock); was ACES display RGBA (unread). writeTexture alpha, depth unchanged.
- vs HEAD at defaults: 0.0 % (still photo: neither the Sobel ridge nor the cel filament moves — the FBM wobble only changes the
  posterised fill; the pointer only scales intensity). Frame N vs N−1 5.9 % (2.2 %), identical to HEAD.
- Moving content (harness copy `agents/mr_render_f5.mjs`, SRCMOVE = px/frame pan, used unmodified): read alone
  1 px/frame at 60 fps 59.0 % (34.9 %), meanL 0.552 → 0.564, short neon trails behind every moving edge; 1 px/frame at 10 fps
  9.7 % (3.8 %); 4 px/frame at 10 fps 18.5 % (6.4 %).
- Zero-C frames 1–2: 0.0 % vs HEAD. Seeds (with SRCMOVE=1): magenta, stale own band (-209.3) 0.0 % at f3 and f8; own-format
  seed with matching clock (1.5,0.2,0,-209.0) accepted by design, 72.5 % at f3, 0.0 % by f8.
- T0=600, sliders 16,1,3,10, audio 1,1,1, pressed moving pointer, 2 px/frame pan: no NaN, meanL 0.574 vs HEAD 0.569 (bounded).
- Sliders min→max (px>4/255): 97.5 / 25.2 / 20.7 / 0.0 % (Hue Shift 0 and 10 = one full hue turn, same picture; HEAD too);
  dead-slider audit PASS.
- Timing: 1.16 at 256 (ctl 0.98), 1.19 at 384 (ctl 1.01), load ~31 — noisy.
- Gates: 4/4.
- Open calls: read needs moving content (video) — 0 % on a still photo and with pointer motion alone; Hue Shift endpoints coincide
  (HEAD); HEAD's comments number "Idea 1"/"Idea 2" twice.
