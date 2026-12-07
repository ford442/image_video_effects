# NOTES — chunk 9, fork f7

Measured at SwiftShader 256², `SRC=img`, defaults from the JSON, audio 0.3,0.2,0.1 unless noted. "read alone" = NEW vs NEW with
`NOFB=1` (C stays zero ⇒ read inactive). Box load 20–24 during timing: numbers are noisy.

## vhs-tracking-mouse (band (-157,-156], tag -156.5) — `textureLoad(dataTextureC` ×1
- **Idea 5, AGC recovery tail (C read).** Per-texel held AGC amount, `max(agcNow, prev·exp(-dt/0.35 s))`, real-time decay, valid
  only if tag in band and 0 < dt ≤ 0.5 s. The deficit (held − now) is applied after ACES in display space with HEAD's own AGC
  shape (luma mix 0.65, ×(1−0.22·d) + 0.16·d). A still band leaves no tail.
- **Idea 6, dropout compensator (1H substitution).** Dark dashes are 60 % filled with the scan line above (×0.85) instead of flat
  black; the extra fetch runs only where a dark dash is live.
- **A packing:** (held AGC, clock = time mod 8, 0, -156.5). HEAD stored a display copy nobody read. writeTexture alpha (source
  alpha) and depth unchanged. No rescues.
- **vs HEAD at defaults:** 5.0 % / 4.6 % px (>1/255 / >4/255), meanAbs 0.0079, meanL 0.492 → 0.500 — all DOC (read alone at
  defaults: 0.0 %).
- **Read alone, pointer moving vertically 0.2 → 0.8:** 60 fps step 63.8 % / 21.0 % px (meanAbs 0.0067, meanL 0.501 → 0.507);
  fast 10 fps step (6 frames over 0.6 s) 64.6 % / 25.9 %; a slow 10 fps drag (0.6 over 4 s) 4.2 % / 0.0 %. A milky trailing
  lift where the band just was; no stepped copies.
- **Frame N vs N−1:** NEW 38.1 % vs HEAD 37.4 % (HEAD's own time-hashed noise).
- **Zero-C:** frame 1 vs HEAD 4.8 % (DOC only). **Seeds** (magenta, warm, own tag + foreign clock, own tag negative values):
  0.0 % at frame 3.
- **T0=600 + loud 1,1,1 + pressed:** no NaN, meanL 0.513 (HEAD 0.512).
- **Sliders min→max:** 88 / 46 / 98 / 86 % px >1/255. Dead-slider gate PASS.
- **Timing (load ~22):** 256² 1.14 (copy 1.01); 384² 1.17 (copy 1.00).

## perspective-tilt (band (-158,-157], tag -157.5) — `textureLoad(dataTextureC` ×1 (texel (0,0))
- **Idea, hand-held card inertia (C read).** The pointer offset that drives yaw/pitch is held as uniform state in C texel (0,0)
  and follows the pointer with a first-order lag (τ 0.15 s, real time, no overshoot — deliberately not a spring, which is
  SATURATED). Invalid/stale state snaps to the pointer: no fade-in; a still pointer is exact.
- **Idea, print gloss highlight.** Blinn lobe (exponent 90, gain 0.35) of a nearby upper-left point lamp at
  (-0.35, 0.42, -0.8·dist) on the tilted plane normal, × tilt magnitude, × card-edge mask, added after ACES. An untilted card
  equals HEAD. First tries: a directional lamp washed the whole card when aligned (meanL +0.05), so it became a point lamp.
- **A packing:** uniform state (held offset xy, clock, -157.5). HEAD stored a display copy nobody read. Alpha/depth unchanged. No
  rescues.
- **vs HEAD at defaults (pointer centred):** 0.0 %. Frame 1: 0.0 %. Frame N vs N−1: 0.0 % on both.
- **Gloss alone (static tilted pointer, converged, vs HEAD):** 0.2,0.3 → 4.0 % px >4/255; 0.35,0.35 → 18.3 % (meanAbs 0.012);
  0.4,0.6 → 25.0 % (0.013); 0.3,0.7 → 28.0 % (meanAbs 0.023, meanL +0.023); 0.7,0.4 → 0.6 %.
- **Read alone, pointer 0.2,0.3 → 0.8,0.7:** 60 fps step 87.4 % / 71.2 % px (meanAbs 0.085 — the whole card is still swinging
  behind the pointer); fast 10 fps step (6 frames) 86.6 % / 69.7 %. The card lags as a whole; no ghost copies (state is a single
  pose, not a colour history).
- **Seeds:** all four 0.0 % at frame 3.
- **T0=600 + loud + pressed at 0.3,0.7:** no NaN, meanL 0.425 (HEAD 0.402: the gloss at that tilt).
- **Sliders min→max:** 99 / 84 / 91 / 100 % px. Dead-slider gate PASS.
- **Timing (load 20–24, noisy):** 256² 1.33 then 1.15 (copy 0.99 / 0.95); 384² 1.39 then 1.38 then 1.23 (copy 0.97 / 1.03).
  Attribution run at 384²: without the gloss 1.10, with it 1.23. **If the quiet re-time is over 1.3, the trim is the gloss**
  (`let gloss = 0.0`, drop the idea) — the C read itself costs ~1.1 on this cheap shader.

## Gates (both)
precommit PASS (naga skipped, bindgroup compatible), naga-wasm PASS, dead sliders PASS, extraBuffer PASS. JSON: one appended
description sentence + `"temporal"` each; params byte-exact. `reports/*` rewritten by the gates, left for the coordinator.

## Open calls (not fixed)
- vhs-tracking-mouse: the read shows only when the band moves (pointer Y, knob X, auto-track lock, click).
- perspective-tilt: the read shows only while the pointer moves; the gloss only when tilted. HEAD's pitch sign / y-flip unchanged.
