# NOTES — chunk 13, fork f2

256², SRC=img, defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless noted. Diffs are px >1/255 (>4/255).
"Read alone" = same NEW file with NOFB=1 vs normal. 60 fps step = 40 frames tEnd 0.66; 10 fps step = 40 frames tEnd 4.0.

## spec-spherical-harmonics-light — band (-227,-226], tag -226 − 0.99·fract(t/8)
- C read, Idea 4 "SH probe hysteresis": per-texel `textureLoad(dataTextureC, vec2<i32>(gid.xy), 0)`. A.rgb holds the
  SH irradiance (linear lighting state, clamped 0..4); held = max(now, prev·exp(−dt/0.35 s)), valid only in band with
  0 < dt ≤ 0.5 s. Brighter light is taken at once; lighting still multiplies the live base colour.
- First idea ("viscoelastic dent recovery") measured 0.0 %: HEAD's press normal-bend is inert (press vs no press 0.0 %).
  Replaced before commit; BRIEFS records it.
- Other idea: none (cavity AO dropped: step-ao / sdf-curvature SATURATED).
- A packing: (held SH rgb, tag+clock). writeTexture = ACES display RGBA, alpha and depth = HEAD.
- HEAD vs NEW at defaults: 0.0 % (still photo, bit-identical); frame 1 and frame 2: 0.0 %. Frame N vs N−1: 0.0 % (HEAD 0.0 %).
- Read alone, moving source (`agents/mr_render_f5.mjs` SRCMOVE): 2 px/frame: 12.9 % (2.6 %) at 60 fps, 1.0 % (0.4 %) at
  10 fps; 4 px/frame: 30.8 % (8.8 %) at 60 fps, meanL +0.003; 1.9 % (0.7 %) at 10 fps. Soft lit crescent behind the
  moving bright disc. τ 0.2 s gave 1.6 % at 60 fps; raised to 0.35 s. WEAK at the 10 fps step and 0 % on a still photo.
- Seeds at frame 3: magenta, warm, own-band stale (1,1,1,−226.5) → 0.0 %. Own-format fresh seed (2,2,2, matching clock) is
  accepted by design: f1 100 %, f6 95.8 % (meanAbs 0.13), clears in ~1–1.5 s.
- T0=600 + loud audio + mouse down: no NaN, meanL 0.325 = HEAD.
- Sliders (min→max, >4/255): 93.8 / 0.9 / 0.2 / 100 %; no NaN. Normal Scale / Specular Power are weak on HEAD too
  (synthetic depth is gentle).
- Timing (load 15–18, noisy): 1.19 at 256 (ctl 0.93), 1.18 at 384 (ctl 1.03).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer pass. rg = 1.
- Open calls (HEAD): the pressed-pointer normal bend is inert (0.0 % px); the SH coefficient wobble has a 31 s period, so
  the picture is static at defaults.

## pixel-sort-radial — band (-228,-227], tag -227 − 0.99·fract(t/8)
- C read, Idea 5 "sorted-run relaxation": per-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds HEAD's sort pressure
  (`influence`) as state; held = max(now, prev·exp(−dt/0.3 s)), same validity. `held` replaces `influence` in stretch,
  twist, active zone, runners, seam, gutter and pile; colour is re-sampled from the live photo (no colour reuse).
- Other idea: none (HEAD already has four).
- A packing: (held pressure, 0, 0, tag+clock). writeTexture = ACES display RGBA, alpha and depth = HEAD.
- HEAD vs NEW at frame 40 (t=4.0, rim expanding): 0.0 %. Frame 1/2: 0.0 %. Frame N vs N−1: 16.7 % >4/255 = HEAD.
- Read alone, still pointer, rim shrinking phase: t=2.5 15.3 % (10.2 %), t=5.3 11.9 % (7.4 %) at the 10 fps step
  (meanL +0.002); 0 % while the rim expands.
- Read alone, moving pointer: slow path (0.3,0.3)→(0.7,0.65): 35.0 % (18.0 %) at 60 fps, meanL +0.003; 0.1 % at 10 fps.
  Fast path (0.15,0.2)→(0.85,0.8): 59.2 % (35.7 %) at 60 fps (meanAbs 0.019, meanL +0.007); 4.7 % (3.7 %) at 10 fps.
  Shows as sort runs trailing the pointer's path; no stepped copies.
- Seeds at frame 3: magenta, warm, own-band stale → 0.0 %. Own-format fresh seed: f1 76 %, f6 12.5 % >4/255 (by design).
- T0=600 + loud + mouse down: no NaN, meanL 0.518 = HEAD.
- Sliders (min→max, >4/255): 41.6 / 64.9 / 88.8 / 79.3 %; no NaN.
- Timing (load 15–18, noisy): 1.17 at 256 (ctl 1.02); 384: 1.37 (ctl 1.07), 1.32 (ctl 1.14), 1.18 (ctl 1.04) — re-time.
- Gates 4/4. rg = 1.
- Open calls (HEAD): relaxing runs point toward the CURRENT pointer (the sort direction is HEAD's live field);
  per-frame jitter hash `hash22(uv·1000 + time)`.
