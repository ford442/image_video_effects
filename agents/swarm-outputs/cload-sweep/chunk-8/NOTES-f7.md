# NOTES — chunk 8, fork f7

Harness: stock `agents/mr_render.mjs`, SRC=img, defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1. Moving pointer
MPATH [[0.2,0.3],[0.8,0.7]]; fast path = 8-leg zigzag over 4 s. Read-alone = NOFB vs normal.

## rainbow-cloud — PASS
- C read: fallstreak-hole refill; per-texel `textureLoad(dataTextureC, gid.xy, 0)`; state packing (held punch, clock, 0, -136.5).
- Other idea: virga plume (sparse filaments, hash per crystal column).
- NEW vs HEAD at defaults (still pointer): 0.0 % px. Frame 1 and frame 3 vs HEAD: 0.0 %.
- Read alone, moving pointer: 60 fps step 25.5 % / 21.8 % px (>1/255 / >4/255), meanL 0.574→0.562 (the channel thins the
  bright iridescent veil); 10 fps slow path 4.9 % / 1.7 %; 10 fps fast path 7.5 % / 1.6 %. No stepped copies.
- Seeds (frame 3 vs unseeded): magenta, warm, own tag with stale clock (-136.5 / g 1.0), in-band -136.2 g 3.0: all 0.0 %.
- T0=600 + loud audio + mouse down + fast path: nan 0, meanL 0.543 (HEAD at T600 still: 0.542).
- Sliders (0→1, others default): 93.0 / 91.7 / 100 / 91.2 % px. Dead-slider gate PASS.
- Timing (load 18–23, noisy): 256² 1.08 (copy 1.17); 384² 1.04 (copy 1.07).
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS; rg count 1.
- Open calls: read is pointer-driven (0 % at a still pointer). HEAD's A param pack is gone (nothing read it).

## hybrid-chromatic-liquid — PASS
- C read: cursor wake ripples; per-texel `textureLoad(dataTextureC, ci, 0)`; state (held pull, clock, 0, -137.5).
- Other idea: churned foam in the fresh wake.
- First version (amp 0.012, τ 0.4, foam > 0.15) moved only 6.1 % px >4/255 at 60 fps; doubled the ripple and lowered the foam
  threshold.
- NEW vs HEAD at defaults: 0.0 % px. Frame 1 / frame 3 vs HEAD: 0.0 %.
- Read alone, moving pointer: 60 fps 30.8 % / 15.7 % px, meanAbs 0.008; 10 fps slow path 3.1 % / 0.4 %; 10 fps fast path
  6.4 % / 1.6 %.
- Seeds: magenta, warm, own tag stale clock, in-band: all 0.0 % at frame 3.
- T0=600 + loud audio + pressed fast path: nan 0, meanL 0.759 (= HEAD).
- Sliders: 99.9 / 100 / 99.3 / 99.6 % px. Dead-slider gate PASS.
- Timing (load ~20, noisy): 256² runs 1.73 (copy 0.86), 1.41 (1.39), 1.25 (1.06); 384² 1.18 (copy 1.08). Added work at a still
  cursor is one textureLoad + a few ALU (both branches skipped) — please re-time.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS; rg count 1.
- Open calls: read is pointer-driven only. HEAD's photo is not tone-mapped (only the glint is) — left as is.
