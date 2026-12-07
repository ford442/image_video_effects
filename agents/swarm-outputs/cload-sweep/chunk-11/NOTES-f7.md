# NOTES — chunk 11, fork f7 (flux-core, digital-compression)
SRC=img, 256², JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless noted. Diffs px >1/255 (px >4/255).

## flux-core — band (-197,-196], tag a = -196 − 0.99·fract(t/8)
- C read (Idea 4, ionized channel afterglow): `textureLoad(dataTextureC, coord, 0)`, same texel. A.r = held arc emission
  (bolt·attenuation); held = max(now, prev·exp(−dt/0.1 s)), valid only in band and dt ≤ 0.5 s. Deficit × 0.22 added
  after ACES on writeTexture only, violet (0.55,0.45,1.0). First version τ 0.15 / gain 0.35 washed the frame at 60 fps
  (meanL +0.02); trimmed.
- Idea 5, dart-leader restrike: bolt edge threshold lowered by 0.03·heldPrev. Alone: 5.7 % (2.9 %) at 10 fps,
  13.5 % (6.0 %) at 60 fps.
- A packing: (held arc, 0, 0, tag+clock). Previously ACES display RGBA, read by nothing. Alpha and depth unchanged.
- HEAD vs NEW: 24.3 % (13.4 %) at the 10 fps step, meanL 0.703→0.708; at 60 fps 32.8 % (21.2 %), 0.704→0.715. All from the
  read (NOFB isolation gives the same numbers). It sits as soft violet halos beside the moving bolts; no stepped copies at 10 fps.
- N vs N−1: HEAD 29.1 % (27.9 %), NEW 49.2 % (38.5 %) (before the trim) — bolts re-draw every frame.
- Frame 1 vs HEAD: 0.0 %. SEEDC magenta, violet, own-band stale clock, neighbour band: 0.0 % at frame 3.
  Own-band seed at frame 1: 0.0 % (clock gap > 0.5 s rejected). Two runs bit-identical.
- T0=600, sliders 1,1,1,1, audio 1,1,1, pressed moving pointer: nan 0, meanL 0.745 → 0.753 (HEAD → NEW).
- Sliders min→max px >1/255: 38.2 / 50.4 / 84.8 / 12.0 %; no NaN.
- Timing (paired median NEW/HEAD, copy control), load 11–20, noisy: 256² 1.22 (0.98), 1.14 (1.04), 1.30 (1.08);
  384² 1.03 (0.92), 1.33 (1.01).
- Gates 4/4 (precommit, naga-wasm, dead sliders, extrabuffer).
- Open call: whole-frame `energy` flicker uses sin(time·10) (HEAD).

## digital-compression — band (-198,-197], tag a = -197 − 0.99·fract(t/8)
- RESCUE (focus spring): HEAD kept the spring in extraBuffer[133..138], rewritten by the engine every frame; thread (0,0)
  wrote it mid-dispatch. Three identical HEAD runs with a still pointer at (0.3,0.6) differ 18.3 % (15.5 %) and 24.0 %
  (20.7 %): a torn vertical seam (`<S>/c11f7/look1.png`, left). At the default pointer two HEAD runs at frame 40 differ 22.0 %
  (18.2 %). NEW keeps the spring in C texels (0,0) = (pos.xy, vel.x, tag) and (1,0) = (vel.y, 0, 0, tag); every thread
  integrates the same state (HEAD's ω 10, dt clamp 0.001–0.05). Two NEW runs: 0.0 %. NEW vs HEAD at defaults
  21.2 % >4/255, which is the HEAD race.
- C read (Idea 3, progressive refinement lag): per-texel `textureLoad(dataTextureC, coord, 0)` only where influence < 0.999
  (outside the window the crush is already 1). A.r = held crush; influence = max(influence, prev·exp(−dt/0.35 s)).
  Blocks the window newly uncovers refine over a few frames; the trailing edge re-crushes at once. State only.
  Alone with a moving pointer: 6.0 % (2.5 %) at 10 fps, 16.1 % (9.8 %) at 60 fps. Still pointer: 0 %. The harness gives ripples
  a fixed age, so the click case shows 0 %.
- Idea 4, DCT basis ringing: in busy crushed blocks, cos(πkx)·cos(πly) (k,l ∈ 1..3 hashed per block) × Artifacts × 0.08.
  Alone: 10.1 % (2.0 %) on the smooth photo, 51.3 % (22.6 %) on SRC=tex.
- A packing: (held crush, artifactStrength, blocks·0.01, tag+clock); spring texels as above. Previously a diagnostic that
  nothing read; HEAD's alpha copy in A.a is replaced by the tag. writeTexture colour, alpha and depth unchanged.
- Frame 1 vs HEAD: 10.2 % (2.0 %) — the DCT basis.
- N vs N−1: HEAD 91.0 %, NEW 85.2 % — codec noise every frame on both.
- Seeds: magenta, yellow, out-of-band: 0.0 % at frame 3. An own-format seed with a matching clock (a = −197.01) is accepted
  by design: the spring starts from it and converges. Its gap from the unseeded run is 24 % / 14 % / 5 % / 0.3 % px >4/255
  at frames 3 / 20 / 40 / 80; the block grid is a hard quantiser, so small spring residuals show.
- T0=600, sliders 1,1,1,1, audio 1,1,1, pressed moving pointer: nan 0, meanL 0.501 → 0.507.
- Sliders min→max px >1/255: 90.1 / 92.3 / 96.3 / 98.5 %; no NaN.
- Timing (paired median, copy control), load 11–17, noisy: before gating 256² 1.25 (0.97), 384² 1.37 (0.98);
  after gating 256² 0.88 (0.92), 384² 1.21 (1.07).
- Gates 4/4.
- Open calls: the spring dt clamp (≤ 0.05 s) makes the window glide slower at low frame rates (HEAD behaviour, kept);
  the JSON still lists `spring-cursor`, which now actually works.
