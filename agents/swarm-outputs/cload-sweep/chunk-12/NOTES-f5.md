# NOTES — chunk 12, fork f5 (origami-fold, fractal-noise-dissolve-nlm)
SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1, 256². Diffs px>1/255 (px>4/255).

## origami-fold — band (-213,-212]
- C read: Idea 5 "crease memory" — per-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds the crease mask as STATE;
  held = max(now, prev·exp(−dt/0.15 s)), valid only with the band tag and dt ≤ 0.5 s. Only the deficit (held − now) is drawn,
  after ACES on writeTexture: mix toward a light ridge tone (mountain) or black (valley), gain 0.22. First tune τ 0.35 / gain 0.3
  washed 43.8% px at a 60 fps drag (meanL +0.027) → trimmed.
- Other ideas: none (HEAD already has four; the paper ideas available would broaden the default picture).
- A packing: (held crease, 0, 0, −212 − 0.99·fract(t/8)); writeTexture = HEAD's ACES display RGB + semantic alpha; depth unchanged.
- HEAD vs NEW at defaults (still pointer): 0.0%. Frame 1: 0.0%. N vs N−1: 0.0% on both (HEAD static at defaults).
- Read alone (NOFB vs FB), drag (0.3,0.4)→(0.7,0.6): 60 fps step 34.6% (19.8%), meanAbs 0.008, meanL 0.170→0.178 — a soft
  light band trailing the crease; 10 fps slow drag 3.6% (0.0%); 10 fps fast drag (0.2→0.8 in 1.2 s) 25.1% (12.7%).
- HEAD twice: 0.0% (no extraBuffer, no race). Seeds @f3: magenta 0.0%, warm 0.0%, own band stale clock 0.0%; own band with a
  matching clock is accepted by design: 90.4% (0.0% >4/255) at f3, 0.0% by f6.
- T0=600, audio 1,1,1, all params 1, pressed drag, ripple: nan 0, meanL 0.154 = HEAD.
- Sliders min→max (px>1/255): 5.4 / 76.8 / 99.8 / 4.1%, nan 0. Dead-slider audit: pass.
- Timing paired median (control): 1.18 (0.99) at 256, 1.18 (1.02) at 384, 12 rounds; an earlier 8-round run at load 17 gave
  1.30/1.29 (control 1.17/1.02).
- Open call: JSON keeps `"feedbackPacking": "A/C = ACES display RGBA"`, now stale (JSON diff limited to description + temporal).

## fractal-noise-dissolve-nlm — band (-214,-213]
- C read: Idea 4 "cooling char embers" — per-texel `textureLoad(dataTextureC, pixel, 0)`. A.r holds burn heat edge·(1−mask)
  as STATE; held = max(now, prev·exp(−dt/0.25 s)), same validity test. Deficit × ember sites (smoothstep(0.4,0.7, dissolve
  noise)) × 0.9 is added after ACES, orange → dull red with heat. A flat-glow first version (no sites, τ 0.3–0.35) read as an
  orange sheet (meanL +0.025) → spotted.
- Idea 5 "scorch halo": survivor within radius+0.9..1.3·edgeW of the front pulled 30% toward sepia, before ACES (relative
  luma-based tint; bounded). Alone: 14.1–14.2% px >4/255, meanAbs 0.0037, meanL 0.642→0.638 — broad but gentle; please list.
- A packing: (held heat, 0, 0, −213 − 0.99·fract(t/8)); writeTexture/alpha/depth = HEAD's.
- HEAD vs NEW (20 f, 2.0 s): 19.5% (14.2%), meanL 0.642→0.639 — the scorch. Frame 1: 18.8% (13.7%) = scorch (no fade-in).
- Read alone: still pointer 10 fps 1.7% (0.5%) (noise front jitter); drag (0.35,0.45)→(0.65,0.55): 60 fps 24.1% (20.3%),
  meanAbs 0.010, meanL +0.011 — glowing char flecks behind the moving hole; 10 fps 8.1% (4.0%).
- N vs N−1: HEAD 14.1% (8.4%), NEW 19.6% (9.6%) (noise front moves every frame on HEAD). HEAD twice 0.0%.
- Seeds @f3: magenta, warm, own band stale: 0.0%.
- T0=600 loud + pressed drag + ripple: nan 0, meanL 0.785 vs HEAD 0.786.
- Sliders min→max (px>1/255): 23.2 / 94.2 / 45.5 / 9.0%, nan 0. Dead-slider audit: pass.
- Timing: 1.07 (control 0.97) at 256, 6 rounds × 3 frames (HEAD is a ~1500-tap NLM; one load is noise). 384 not run (≈3 s/frame).

Gates (both): precommit pass, naga-wasm valid (naga CLI absent, skipped), dead sliders 0 new, audit:extrabuffer PASS.
Open calls (HEAD): fractal noise is `uv*scale + time` (front jitters every frame; Noise Scale changes scroll speed);
origami alpha clamps to 0.2 floor at defaults (dihedral·foldAlpha small); origami JSON feedbackPacking now stale.
