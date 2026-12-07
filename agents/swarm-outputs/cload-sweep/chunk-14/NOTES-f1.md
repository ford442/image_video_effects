# NOTES — chunk 14 fork f1

## chromatographic-separation (band (-245,-244])
- Ideas added: drying wet band (C read, `textureLoad(dataTextureC, clamp(coord…))`, state space: A.r wetness), coffee-ring tide mark.
- Read alone (NOFB vs normal, still pointer): 60 fps step 4.4 % px > 4/255 (meanAbs 0.0008); 10 fps step 8.1 % (meanAbs 0.0037).
- Tide mark alone (10 fps): 3.4 % px > 4/255.
- HEAD vs NEW (defaults, 10 fps, 40 fr): 8.1 % px > 4/255, meanL 0.503 → 0.500. Frame N vs N-1: 10.1 % (front travels; HEAD also animates).
- Zero-C: frame 1 identical to HEAD (0.0 %); frame 2 1.1 % (band starting). Seeds (1,0,1,1), (0.8,0.4,0.1,1), own-band
  (1,0,0,-244.5), other band (1,0,0,-245.5): frame 3 vs unseeded 0.0 % each.
- T0=600, audio 1,1,1, pointer down: meanL 0.507 (HEAD 0.503), nan 0. Bounded: wetness clamped 0..1, decay gain < 1.
- Sliders min→max: p1 69.7 %, p2 0.0 % (>4/255; rotation 0..6.28 is a full turn — endpoints coincide, open call), p3 0 % rgb
  (depthWeight drives alpha only, as HEAD), p4 55.8 %. Dead-slider gate PASS.
- Timing (noisy, load ~3.5): 256² paired median 1.16 (copy 1.00); 384² 1.04 (copy 1.18).
- Open calls (not fixed): rotation slider full-turn endpoints; JSON param names (viscosity/temperature) do not describe the
  shader's actual controls (separation/rotation/depth weight/mode).

## neon-flashlight (band (-246,-245])
- Ideas added: glow-in-the-dark charge (C read, state space: A.r charge), phosphor decay hue.
- Read alone with a moving pointer (MPATH 0.25,0.3 → 0.75,0.7): 60 fps 15.4 % px > 4/255 (meanL 0.030 → 0.037); 10 fps 3.6 %.
  Still pointer at defaults: 0.0 % (motion-only read — HEAD's own movers are too slow to leave a tail). First draft charged
  from the whole emission incl. the unbeamed sweep rings → 65 % wash under motion; restricted to beam-gated terms.
- Decay hue alone (motion, 60 fps): 8.6 % px > 4/255.
- HEAD deterministic (two moving-pointer runs 0.0 %) → no rescue. HEAD vs NEW still pointer 10 fps: 0.2 %.
- Zero-C: frame 1 0.0 %, frame 2 0.0 % (>4/255). Seeds as above: frame 3 0.0 % each.
- T0=600 loud: meanL 0.020 (HEAD 0.020), nan 0.
- Sliders min→max: p1 48 %, p2 4.2 %, p3 0 % rgb (threshold drives alpha only, as HEAD), p4 95.8 %. Dead-slider gate PASS.
- Timing (noisy): 256² 1.22 (copy 1.04); 384² 1.21 (copy 1.06).
- Open calls: none new.

Gates both: precommit 0, naga-wasm pass, dead sliders PASS, audit:extrabuffer PASS. rg `textureLoad\(dataTextureC` = 1 each.
