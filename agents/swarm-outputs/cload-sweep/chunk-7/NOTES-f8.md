# NOTES — chunk 7 fork f8 (harness copy: agents/mr_render_c7f8.mjs, adds RIPABS=1 absolute ripple start and BEAT=<Hz> audio envelope)

## gen-abyssal-ferrofluid-singularity
- C read: per texel `textureLoad(dataTextureC, id.xy)` → draining film (Idea 5); `(0,0)` → remanent spike field (Idea 6). A = state.
- Read alone (NOFB vs normal), defaults: 60 fps step 12.5 % px >1/255 (11.4 % >4/255); 10 fps step 11.0 % (9.5 %). meanL 0.036→0.048 @60 fps.
  After trimming FILM to (0.22,0.40,0.56) and the off-silhouette film ×0.6 the look is a teal wet sheen behind ridges and a thin rim glint.
- NOFB NEW vs HEAD: 0.0 % (ideas are history-only).
- Remanent field: stock constant audio 0.0 %; BEAT=2.2 bass 1: 32.3 % @60 fps, 28.7 % @10 fps (vs same file without hysteresis).
- Frame N vs N-1 (39/3.9 vs 40/4.0): 28.5 % (HEAD animates). Zero-C: additive deficit only, cannot darken/fade in. SEEDC 1,0,1,1 /
  0.3,0.5,0.7,-118.5 / 0.9,0.9,0.9,-118.2 at frame 3: 0.0 % vs zero-C (clock mismatch rejects).
- T0=600 mouse down audio 1,1,1: NaN 0, max 1.0, read-alone 14.6 %. Bounded: held ≤ 1, gain exp(-dt/τ) < 1.
- Timing (load 26, NOISY): 256² 0.67 (copy 1.03); 384² 1.06 (copy 1.29). Two extra texel fetches in a 100-step raymarcher.
- Gates: rg 2; precommit OK; naga-wasm OK; dead sliders PASS; extraBuffer PASS.
- JSON had no "description": added one with a single sentence; "temporal" added.
- Open calls (not fixed): Pulse Speed is time*slider (jumps when dragged); breath uses raw sin(time).

## paper-cutout
- C read: `textureLoad(dataTextureC, coord)` only when rippleCount > 0 → pressed dent memory (Idea 8). Lamp pool (Idea 9) no C.
- Defaults NEW vs HEAD (lamp pool only): 76.6 % >1/255, 34.3 % >4/255, meanAbs 0.011, meanL 0.325→0.332 (a ±6 % light pool).
- Read alone without clicks: 0.0 % (still photo untouched). With RIPABS click at (0.5,0.5): 60 fps step 8.6 % (7.8 % >4/255);
  10 fps 29.6 % (27.0 %); t=2.0 80.1 % >1/255 but 10.3 % >4/255 (wide faint dent tail — the ring has crossed most of the frame).
- N vs N-1 during a click: 19.8 %. SEEDC 1,0,1,1 and 0.9,0.1,0,-119.5 frame 3 with a click: 0.0 % vs zero-C. T0=600 loud+down: NaN 0.
- Timing (load 26, NOISY): 256² 1.10 (copy 0.96); 384² 0.87 (copy 1.10). The fetch is gated on clicks.
- Gates: rg 1; precommit OK; naga-wasm OK; dead sliders PASS; extraBuffer PASS.
- Open calls: none new (HEAD already notes its exposure choice).
