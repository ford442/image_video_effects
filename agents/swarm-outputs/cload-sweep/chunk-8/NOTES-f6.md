# NOTES — chunk 8, fork f6

Harness: SwiftShader 256², SRC=img, saved defaults, audio 0.3,0.2,0.1. Moving pointer MPATH [[0.2,0.45],[0.8,0.55]].
"read" = NEW vs NOFB=1 (C held at zero → history invalid). Timing at load ~22–24 (other forks running): noisy.

## knitted-fabric (band (-135,-134], tag -134.5)
- C read: Idea 8 stretch bagging, `textureLoad(dataTextureC, pix, 0)` per texel, state not colour. Other: Idea 9 slub yarn.
- A packing: (held strain, clock, 0, -134.5). writeTexture alpha/depth and B masks unchanged.
- HEAD vs NEW, still pointer: 30.0 % px >1/255, 11.5 % >4/255, meanAbs 0.0054, meanL 0.303→0.302 — all slub (read adds 0).
- Read alone, moving pointer: 60 fps step 22.9 % / 11.8 % px (meanL 0.301→0.297); 10 fps step fast sweep (7 frames, 0.66 s)
  22.8 % / 12.3 %; 10 fps slow sweep (0.15 uv/s) 3.9 % / 0.2 % (pull radius is wide, a slow pointer leaves no lag).
- Frame N vs N-1 (still): 0.0 % NEW = HEAD → no static smear. Frame 1 vs HEAD = slub only (no fade-in).
- Seeds at frame 3 vs unseeded: magenta 0.0 %, foreign band -135.5 0.0 %. A contrived seed carrying THIS file's tag (-134.5)
  is accepted as state (94.6 % px for a few frames, then decays τ 0.6 s); only this shader writes that band.
- T0=600 + loud audio + mouse down + moving: nan 0, meanL 0.326 (HEAD 0.327).
- Sliders (0→1): p0 99.0 %, p1 18.4 %, p2 97.9 %, p3 94.5 % px; dead-slider gate PASS.
- Timing paired median (control): 256² 1.63 (1.01), 384² 1.55 (1.12) at load 24; 20-round re-run 256² 0.93 (0.73). NOISY.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS; rg 1.

## interactive-rgb-split (band (-136,-135], tag -135.5)
- C read: Idea 3 lens-element inertia, `textureLoad(dataTextureC, vec2(0,0), 0)` (uniform state). Other: Idea 4 decentred-element
  lateral colour (relative to green).
- A packing: (axis.x, axis.y, clock, -135.5) at every texel. writeTexture display/alpha/depth unchanged.
- HEAD vs NEW, still pointer: 0.0 % (both ideas need motion). Frame 1 vs HEAD 0.0 %.
- Moving pointer: read (NEW vs NOFB) 60 fps 53.5 % / 10.5 % px, meanAbs 0.0055; 10 fps fast sweep 45.3 % / 6.8 %; 10 fps slow
  sweep 1.0 % / 0.2 %. Alone: inertia 32.6 % / 2.6 %, decentring 45.4 % / 4.7 % (60 fps); meanL unchanged (0.499→0.500).
- Frame N vs N-1 (still): 0.5 % = HEAD (jitter). Seeds magenta / -134.5 / -135.5: 0.0 % at frame 3.
- T0=600 + loud + moving: nan 0, meanL 0.499 = HEAD.
- Sliders: p0 74.8 %, p1 72.5 %, p2 76.6 %, p3 0.0 % (Angle Offset only acts in directional mode; same on HEAD). Gate PASS.
- Timing paired median (control): 256² 1.38 (1.22), 384² 1.60 (1.10) at load 24; 20-round re-run 256² 1.06 (0.99). NOISY.
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS; rg 1.

## Open calls (not fixed)
- interactive-rgb-split: Angle Offset is inert in the default radial mode (HEAD behaviour).
- Both reads show only with pointer motion (by design: a still pointer renders as HEAD).
