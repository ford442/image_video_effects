# NOTES — chunk 13, fork f4 (SRC=img, defaults 0.5×4, mouse 0.3,0.6,0, audio .3,.2,.1, 256², diffs px>1/255 (px>4/255))

## thermal-vision — band (-231,-230], tag -230 - 0.99·fract(t/8)
- Idea 3 "bolometer thermal lag" (C read): per-texel `textureLoad(dataTextureC, pixel, 0)`. A.r = lagged SCENE signal
  (blurred luma + detail, before sensitivity/noise); scene = now + (prev − now)·exp(−dt/0.12 s)·0.85, valid only in band
  and 0 < dt ≤ 0.5 s, else snaps. Sensor noise is added after (electronic, not lagged). Heat → palette/isotherms as HEAD.
  First version lagged heat incl. noise: 51% px >4/255 on a still photo (noise smoothing) → rejected.
- Idea 4 "spot-meter reticle" at the pointer: cross + open box, ink black/white by heat. Alone 0.1% px.
- A packing: (lagged scene, 0, 0, tag+clock). writeTexture colour/alpha/depth = HEAD semantics. No rescue (no extraBuffer;
  two HEAD runs identical).
- HEAD vs NEW still photo: 0.1% (0.1%) = reticle only; meanL 0.358→0.358. Read alone on a still photo: 0.0% at both steps.
- Read alone, moving source (`agents/mr_render_f5.mjs` SRCMOVE): 1 px/frame 60 fps 72.6% (65.6%) meanAbs 0.036;
  10 fps 60.9% (39.6%) meanAbs 0.014; 3 px/frame 10 fps 73.7% (63.0%). Softened trailing edges, no stepped copies.
- Frame N vs N-1: = HEAD (61.5% >4/255, noise drift). Frame 1/2 vs HEAD 0.1% (reticle). Seeds f3 (magenta, warm,
  own-band stale): 0.0%. T0=600 + loud + down: nan 0, meanL 0.432 = HEAD.
- Sliders min→max px>1/255: 97.0 / 100 / 82.3 / 4.5% (Thermal Blur weak on HEAD too); no NaN; dead-slider audit PASS.
- Timing (load 15–17, noisy): 256 1.41 (ctl 1.14), 1.03 (ctl 1.10); 384 1.31 (ctl 1.06), 1.36 (ctl 1.08), 1.26 (ctl 1.18).
  Needs quiet re-time; the only added cost is one per-texel load + reticle arithmetic.
- Open calls: read is 0% on a still photo (needs moving content / bass changes); Thermal Blur moves little (HEAD).

## sim-volumetric-fake — band (-232,-231], tag -231 - 0.99·fract(t/8)
- Idea 5 "mote glint persistence" (C read): per-texel load. HEAD motes re-roll every frame (hash includes time after the
  floor) → white-noise strobe. Hold glint = mote light above 0.1 (~top 5%): held = max(now, prev·exp(−dt/0.12 s)),
  tag + dt ≤ 0.5 s validity; draw (held − now)·falloff·2.5, warm, after ACES on writeTexture only; A keeps trace-free glint.
  First version (no threshold, τ 0.15) filled the strobe into a veil: 44% px >4/255, meanL +0.016 at 60 fps → thresholded.
- Other ideas: none (HEAD has four).
- A packing: (held glint, 0, 0, tag+clock). writeTexture alpha/depth = HEAD.
- HEAD vs NEW (10 fps step): 9.9% (3.3%), meanL 0.603→0.605. Read alone: 60 fps 38.7% (17.6%) meanAbs 0.009 meanL +0.010
  (sparkle, not a veil); 10 fps 9.9% (3.3%) meanL +0.002. Shows at defaults (motes always re-roll).
- Frame N vs N-1: HEAD 38.8%, NEW 39.3% (>4/255). Frame 1 = HEAD (0.0%); frame 2 1.5% (glint starting). Seeds f3 (magenta,
  warm, own-band stale, own-band clock-matched): 0.0%. T0=600 + loud: nan 0, meanL 0.612→0.613.
- Sliders min→max: 100 / 66.1 / 45.0 / 46.3%; no NaN; dead-slider audit PASS.
- Timing (load 15): 256 1.08 (ctl 1.01); 384 1.05 (ctl 0.91). The 32-tap march dominates.
- Open calls: HEAD motes are uncorrelated frame to frame (strobe; the glint softens but does not fix it); the glint is a
  gentle broad lift at 60 fps (meanL +0.010).

Gates (both): precommit, naga-wasm, dead sliders, extrabuffer PASS; rg count 1 each. JSON: one sentence + "temporal".
