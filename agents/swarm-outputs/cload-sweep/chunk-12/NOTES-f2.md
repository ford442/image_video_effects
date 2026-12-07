# NOTES — chunk 12, fork f2 (pp-bloom, chroma-threads-gabor)
256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless noted. Diffs: px>1/255 (px>4/255).

## pp-bloom — band (-207,-206], tag -206 - 0.99·fract(t/8)
- C read: Idea 5 "vidicon comet-tail lag" — same-texel `textureLoad(dataTextureC, coord, 0)`. A.rgb holds the display-space
  bloom (acesToneMap of the bloom spread, 0..1) as state; held = max(now, prev·exp(−dt/0.18 s)), accepted only in band with
  dt ≤ 0.5 s. Deficit × 0.35 added to writeTexture after ACES (min 1). Never fed into HDR. First tune (gain 0.55) lifted a
  60 fps pan by meanL +0.020 → trimmed to 0.35.
- Other ideas: none (C-read idea only).
- A packing: (held bloom rgb, tag+clock). writeTexture = HEAD's ACES display RGB + translucency alpha. Depth unchanged.
- HEAD vs NEW at defaults (still photo): 0.0% — bloom is constant, so the deficit is 0. Frame 1: 0.0%. N vs N-1: 0.0% (HEAD 0.0%).
- Read alone (NOFB), moving source (`agents/mr_render_f5.mjs` SRCMOVE=2 px/frame): 60 fps step 44.5% (27.0%), meanAbs 0.013,
  meanL 0.564→0.577 — comet tails behind the bright disc and the anamorphic streak trailing across the dark disc; 10 fps step
  4.3% (1.1%). Beat (`mr_render_c9f2.mjs` BEAT=2, audio 1,.5,.5): 13.6% (0.0%) at 60 fps — weak.
- Seeds at frame 3 (magenta, warm grey, own band stale/fresh): 0.0%.
- T0=600, params 1,1,0.1,1, audio 1,1,1, mouse down: nan 0, identical to HEAD (meanL 0.952).
- Sliders min→max (px>4/255): 81.1 / 75.6 / 100 / 1.0% (Quality was 1.0% on HEAD too); no NaN.
- Timing (load 12–28, noisy): 256 0.97 (ctl 1.02); 384 1.01 (ctl 0.98).
- Gates: precommit, naga-wasm, dead sliders, extraBuffer pass.
- Open calls: none new. The read needs a moving or dimming source (video / beat); on a still photo it is invisible by design.
  JSON description lacked a final period; the new sentence starts after one.

## chroma-threads-gabor — band (-208,-207], tag -207 - 0.99·fract(t/8)
- C read: Idea 5 "string ring-down" — one `textureLoad(dataTextureC, vec2(0, y), 0)` per row (thread influence is row-uniform).
  A.r holds the row's vibration amplitude (influence·activeAmp); held = max(now, prev·exp(−dt/0.3 s)), clamped ≤ 0.6, in band,
  dt ≤ 0.5 s. The thread displacement uses the held amplitude: rows the pointer left keep shivering and settle. Geometry only.
- Other ideas: none (C-read idea only).
- A packing: (held amp, 0, 0, tag+clock), every texel of a row the same. writeTexture = HEAD's ACES display RGBA; depth HEAD.
- HEAD vs NEW at defaults (still pointer): 0.0%. Frame 1: 0.0%. N vs N-1: 16.1% (8.2%), identical to HEAD.
- Read alone (NOFB), pointer path 0.2→0.8 vertical: 60 fps step 21.0% (8.2%); pressed drag 33.1% (18.3%), meanAbs 0.012;
  10 fps step slow drag 1.0% (0.1%), faster drag (0.1→0.9 over 1 s) 22.5% (7.3%). No stepped copies.
- Seeds at frame 3 (magenta, red, own band stale/fresh): 0.0%.
- T0=600, params 1,1,1,1, audio 1,1,1, pressed moving pointer: nan 0, meanL 0.488 (HEAD 0.488).
- Sliders min→max (px>4/255): 94.0 / 86.6 / 83.9 / 79.4%; no NaN.
- Timing (load 18–30, noisy): 256 1.04 (ctl 1.01); 384 0.96 (ctl 1.09). Three 81-tap Gabor kernels dwarf one row load.
- Gates: precommit, naga-wasm, dead sliders, extraBuffer pass.
- Open calls: pointer-driven only (0% with a still pointer). HEAD's vibration phase uses `time * 10` (fixed, no slider jump).
