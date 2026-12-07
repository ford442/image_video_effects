# NOTES — chunk 10, fork f6 (virtual-lens, signal-modulation)

## virtual-lens — band (-175,-174]
- C read: Idea 5 "hand-held loupe drag" — `textureLoad(dataTextureC, vec2<i32>(0,0), 0)` (uniform state, single texel).
  Lens centre lags cursor, real-time τ 0.1 s; Idea 6 "focus hunting" eases focal depth (A.z) τ 0.3 s. Held xy clamped
  [-0.5,1.5], z [0,1]. Valid only with tag in band and dt ≤ 0.5 s; else snap (no fade-in).
- A packing: (held xy, held focus depth, −174 − 0.99·fract(t/8)) in every texel; writeTexture unchanged (ACES display RGBA).
  State is geometry only, never colour, so nothing smears.
- HEAD vs NEW defaults (still cursor): 0.0% px. Moving pointer 60 fps: 34.6% px>4 (meanL .353→.363); NOFB=1 → identical
  to HEAD (read is alive). 10 fps step: 32.6%. N vs N-1: 0.0% >4/255 (= HEAD). Zero-C/SEEDC (4 seeds) frame 3: 0.0%.
  T0=600 audio 1,1,1: 0.0% vs HEAD. Slider sweep 0/1 with loud audio + moving pressed pointer: no NaN, alpha in range.
- Timing: paired-median 1.06 (control copy 1.09); earlier noisy run 1.17 vs control 1.04–1.12.
- Gates 4/4 pass; C count 1.

## signal-modulation — band (-176,-175]
- C read: Idea 3 "phosphor persistence" — per-texel `textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0)`, held trace in
  A.r, held = max(now, prev·exp(−dt/0.15 s)); only the deficit drawn after ACES in phosphor green ×0.35 ×depthAtten, clamped.
- Idea 4 "beam writing-rate intensity": glow × mix(0.55, 1.05, 1/√(1+slope²)), slope = amp·am·cos(phase)·freq (analytic).
- A packing: (held trace, 0, 0, −175 − 0.99·fract(t/8)); writeTexture unchanged ACES display RGBA.
- HEAD vs NEW defaults: 3.4% px>4 (meanL .423→.424); NOFB=1 vs HEAD 0.0% >4 (Idea 4 alone is sub-4/255 at defaults),
  so the read carries the 3.4%. Moving pointer 10 fps: 5.7%. N vs N-1: 4.9% (HEAD 2.7%; carrier scrolls, wake follows).
  Zero-C/SEEDC frame 3: 0.0%. T0=600 loud: 6.6% px, meanL .440→.442 — bounded. Sweep: no NaN; at 1,1,1,x +0.017 meanL
  (fast carrier wake, bounded ≤ 0.35·held).
- Timing: paired-median 1.14 (control copy 1.05); min ratio 0.93.
- Gates 4/4 pass; C count 1.
- Open call: extraBuffer[133..138] spring is dead and deterministic (two HEAD runs with a moving pointer identical) — the
  buffer is reset per frame so every workgroup sees springPos = mouse. Not rescued.
