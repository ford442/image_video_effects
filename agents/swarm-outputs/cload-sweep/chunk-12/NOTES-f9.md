# NOTES — chunk 12, fork f9 (SRC=img, defaults, mouse .5,.5,0, audio .3,.2,.1, 256 px; diffs px>1/255 (px>4/255))

## interactive-ripple — band (-221,-220], tag −220 − 0.99·fract(t/8)
- C read: Idea 3 "whitecap foam persistence" — same-texel `textureLoad(dataTextureC, coord, 0)`; A.r = held foam
  (max(now, prev·exp(−dt/0.3 s)), valid only in band with dt ≤ 0.5 s). Deficit drawn after ACES as laced white film ×0.35.
- Idea 4 "capillary ripples ahead of the ring front": fine fringe just outside each click ring (inside the ripple loop).
- A packing: (held foam, ripple height, 0, tag+clock). HEAD's raw A (offset, height, alpha) was read by nothing.
  writeTexture, alpha and depth unchanged.
- HEAD vs NEW defaults: 1.7% (0.5%), meanL 0.534→0.534 — all foam behind the traveling packet's peak. NOFB vs HEAD 0.0%.
- Read alone (NOFB): defaults 1.7% (0.5%) @10 fps, 2.0% (0.8%) @60 fps; pressed moving pointer 7.8% (3.5%) @60 fps,
  2.5% (0.8%) @10 fps — a whitish lace trailing the pointer packet, no stepped copies.
- Capillary alone (2 clicks, ages 0.6/1.2 s): 5.0% (0.7%). Click rings are faint in this effect overall (HEAD clicks 4.1% >4/255).
- Frame N vs N−1: HEAD 13.8% (0.9%), NEW 14.2% (1.1%). Frame 1 = HEAD (0.0%); frame 3 0.6% (0.3%).
- Seeds f3 (magenta, white, warm, own band with stale clock): 0.0%. T0=600 + audio 1,1,1 + pressed path + ripple: nan 0,
  meanL 0.542 = HEAD.
- Sliders (min→max, >4/255): 16.2 / 10.3 / 10.6 / 0.0%. Damping only acts on click rings (HEAD too); dead-slider audit passes.
- Timing (load 17–26, noisy): paired median 1.29 @256 (control 1.07), 1.30 @384 (control 0.84).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass.

## cross-spec-alpha-spectral-bloom — band (-222,-221], tag −221 − 0.99·fract(t/8)
- C read: Idea 4 "sensor glare lag" — same-texel textureLoad; A.rgb = held exposed returned bloom light (+ bass halo), linear,
  clamped ≤ 4, max(now, prev·exp(−dt/0.18 s)), same validity test. Deficit added after ACES as 0.6·(1 − exp(−deficit)).
- Other idea: aperture diffraction spikes tried and dropped (flat lift inside the extended disc, 12.5% px >4/255, not a star).
- A packing: (held bloom rgb, tag+clock). HEAD's A was an unread ACES display copy. writeTexture, alpha, depth unchanged.
- HEAD vs NEW at defaults: 0.0% (a still exposure adds nothing). N vs N−1: 0.0% both (HEAD static).
- Read alone: moving source (`agents/mr_render_f5.mjs` SRCMOVE=2 px/frame) 27.1% (8.4%) @60 fps, 1.2% (0.1%) @10 fps;
  beat (`mr_render_c9f2.mjs` BEAT=2, audio 1,.5,.3) 1.3% (0.0%) @60 fps; moving lamp 0.0% (HEAD's lamp itself moves only
  0.3% px >4/255 between two pointer positions).
- Zero-C frames 1/3 = HEAD; seeds f3 (magenta, white, warm, own band stale): 0.0%. In-band fresh seed is live (meanL 0.507→0.856
  at frame 1, NOFB), proving the read path. T0=600 loud: nan 0, meanL 0.507 = HEAD.
- Sliders (>4/255): 0.5 / 0.0 / 89.9 / 0.0% (Dispersion and Chromatic Shift move only 0.0–0.2% px on HEAD's plate too).
- Timing: paired median 0.96–1.03 (control 0.98–1.00) — the 121-tap bloom loop dominates.
- Gates: pass.

## Open calls
- interactive-ripple: Damping inert without clicks; click rings faint overall (HEAD).
- bloom: read shows only on moving highlights (video) or beats; 0% on a still photo by design. Dispersion / Chromatic Shift
  barely move the default plate (HEAD).
