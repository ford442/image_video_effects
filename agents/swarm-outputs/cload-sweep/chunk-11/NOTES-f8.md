# NOTES — chunk 11, fork f8 (data-stream, ring_slicer)
256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless noted. Diffs px>1/255 (px>4/255).

## data-stream — band (-199,-198], tag -198 - 0.99·fract(t/8)
- C read, Idea 3 "phosphor glyph decay": per-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds the green-stream
  emission (lum·1.5 + bright·head + clickGlow·0.65)·glow; held = max(now, prev·exp(−dt/0.15 s)), valid only in band and
  dt ≤ 0.5 s. Deficit ×0.35 drawn green after ACES on writeTexture only. Falling bright runs leave short tails above them;
  blinking glyphs fade out.
- Idea 4 "white-hot lead glyph": lit characters' lead row whitens (head³), pre-ACES. Alone 0.3% (0.2%) at defaults,
  1.0% (0.7%) with loud audio — sparse by design (bright chars are ~2% of cells).
- A packing: (held emission, 0, 0, tag+clock). writeTexture keeps ACES display RGBA and HEAD's alpha; depth pass-through.
- HEAD vs NEW @40: 2.0% (1.2%), meanL 0.397→0.398. Frame 1 vs HEAD: 0.1%.
- Read alone (NOFB): 60 fps step 1.9% (1.1%); 10 fps 1.7% (0.9%); moving pointer 2.1% / 1.6%. Modest: the test photo is
  soft, so tails show only behind strong highlights. A first version holding only `bright` glyphs was 0.5%.
- N vs N−1: HEAD 90.1% (67.4%), NEW 91.1% (67.7%) — the strips flow every frame; no smear of a still photo possible.
- SEEDC magenta / warm / own-band stale / neighbour band at f3: 0.0%. T0=600 + 1,1,1 + pressed path: nan 0, meanL .415→.416.
- Sliders: 100 / 89 / 13.7 / 99.9% px>4. Timing (load 22, noisy): 1.35 (ctl 1.12) @256, 0.99 (ctl 0.85) @384.
- Gates 4/4. Open call: none new (HEAD's JSON still lists "spring-cursor" though the header says the spring is gone).

## ring_slicer — band (-200,-199], tag -199 - 0.99·fract(t/8)
- C read, Idea 3 "cooling kerf": per-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds seam²·seamStrength;
  held = max(now, prev·exp(−dt/0.12 s)), same validity. Deficit ×0.3 drawn after ACES in ember colour (dull red → orange
  with heat). First version (seam, τ 0.25, gain 0.4) washed 54% px >4/255 on a drag at 60 fps; trimmed.
- Idea 4 "turned-groove sheen": anisotropic lathe streak (cos(newAngle−0.8)^6 × circumferential grooves), ×0.06 pre-ACES,
  turns with each ring. Alone 12.5% (1.8%) px, meanAbs 0.0014, meanL 0.494→0.495 — gentle.
- A packing: (held heat, 0, 0, tag+clock). writeTexture keeps ACES display RGBA and HEAD's alpha; depth pass-through.
- HEAD vs NEW @40: 12.5% (1.8%) (all sheen), meanL 0.494→0.495. Frame 1: 13.3% (2.6%) — sheen, no fade-in.
- Read alone: still pointer 0.0% at both steps (default chaos 0.1 → seams barely drift). Moving pointer
  (0.3,0.35→0.7,0.65): 60 fps 46.4% (16.2%), meanAbs 0.003; 10 fps 6.6% (1.6%). Small drag: 38.8% (13.1%) / 4.5% (1.0%).
  At 60 fps the trail is a fan of 1-px seam copies (one per frame, continuous in the app).
- N vs N−1: HEAD 82.6% (62.4%), NEW 82.6% (62.3%).
- SEEDC magenta / warm / own-band stale / neighbour band at f3: 0.0%. T0=600 + loud + pressed path: nan 0, meanL .499→.501.
- Sliders: 72.5 / 99.9 / 93.9 / 99.0% px>4. Timing (load 22–23, noisy): 1.27–1.29 (ctl 1.00–1.24) @256/384;
  after pow→squaring 1.30 (ctl 1.16) @256, 1.43 (ctl 1.20) @384 — net ~1.15–1.2; please re-time.
- Gates 4/4. Open call: read is pointer-driven only (0% with a still pointer at defaults).
