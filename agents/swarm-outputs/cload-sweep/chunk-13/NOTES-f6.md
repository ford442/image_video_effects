# NOTES — chunk 13, fork f6 (SRC=img, defaults, mouse .5,.5,0, audio .3,.2,.1, 256 px; diffs px>1/255 (px>4/255))

## engraving-stipple — band (-235,-234], tag -234 − 0.99·fract(t/8)
- C read: Idea 3 "fresh-cut copper gleam" — same-texel `textureLoad(dataTextureC, coordC, 0)`. A.r holds the normalised burin
  cut (pointer tool packet × pressure + click rings) as STATE; held = max(now, prev·exp(−dt/0.18 s)), valid only in band with
  0 < dt ≤ 0.5 s. Deficit × 0.3 added as copper (0.98,0.62,0.38) after ACES, on writeTexture only. No other idea.
- A packing: (held cut, ink, 0, tag+clock); HEAD's telemetry A was read by nothing. Alpha and depth unchanged.
- HEAD vs NEW @40f/4.0 s: 19.5% (9.7%), meanL 0.246→0.249 — all from the read (NOFB vs FB identical numbers).
  Faint warm diagonal streaks trail the travelling tool packets under the pointer (crop checked).
- Read alone: 10 fps 19.5% (9.7%); 60 fps 31.3% (19.4%), meanL +0.006; moving pointer 60 fps 42.1% (20.5%);
  pressed pointer 60 fps 36.9% (28.9%), meanL +0.017.
- Frame N vs N−1: HEAD 52.5% (47.8%), NEW 65.6% (54.3%) — hatch runners move every frame on HEAD; no strobe.
- Zero C: frame 1 = HEAD (0.0%). Seeds @f3 (magenta, warm, stale own band): 0.0%. Own-format seed with a matching clock is
  accepted by design (100% at f3) and fades: 57.1% >4/255 at f6, 0.0% at f9. Two runs identical.
- T0=600, audio 1,1,1, mouse down: nan 0, meanL 0.150 → 0.153 (bounded).
- Sliders min→max: 51.6 / 58.5 / 90.6 / 0.0% (>4/255). Light Rotation endpoints coincide (w·2π, full turn) — HEAD too.
- Timing (load ~20, noisy): 1.05 @256 (ctl 0.92), 1.15 @384 (ctl 1.17).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg 1.

## pp-ssao — band (-236,-235], tag -235 − 0.99·fract(t/8)
- C read: Idea 3 "temporal kernel accumulation" — same-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds the raw
  (pre-intensity) AO estimate, A.g the centre depth. Blend toward the current estimate with w = 1 − exp(−dt/0.3 s); history
  valid only in band, 0 < dt ≤ 0.5 s and |prevDepth − depth| < 0.02 (disocclusion reject). Colour is re-shaded from the live
  source every frame, so nothing smears. τ 0.12 s first: read too weak; raised to 0.3 s. No other idea.
- A packing: (accumulated raw AO, centre depth, 0, tag+clock); HEAD's A was an unread ACES copy. writeTexture, alpha, depth unchanged.
- HEAD vs NEW @40f: 2.2% (0.2%), meanL 0.486→0.486. WEAK at defaults: the synthetic depth is smooth, so AO itself is small.
  Read alone: 60 fps 2.8% (0.2%), 10 fps 2.2% (0.2%); Intensity 1: 15.6% (1.0%) / 10.3% (0.7%); SRC=tex the same as img;
  pressed moving pointer 3.3% (0.3%).
- Frame N vs N−1 @60 fps: HEAD 17.8% (4.8%), NEW 17.5% (4.8%) — slightly steadier.
- Zero C: frame 1 = HEAD. Seeds @f3 (magenta, warm, stale own band): 0.0%. Own-format seed with a matching clock is accepted
  by design (14.8%) and is 0.0% >4/255 by f10. Two pressed moving-pointer runs identical.
- T0=600 loud, mouse down: nan 0, meanL 0.483 = HEAD.
- Sliders min→max: 12.6 / 92.4 / 1.7 / 48.8% (>4/255); no NaN.
- Timing (load ~18, noisy): 1.42 @256 vs ctl 1.17, re-run 1.09 vs ctl 1.23; 1.19 @384 (ctl 0.91).
- Gates: 4/4 pass. rg 1.

## Open calls
- pp-ssao read weak at defaults (0.2% px >4/255): honest; it shows more with real scene depth or high Intensity.
- engraving-stipple Light Rotation endpoints coincide (HEAD). pp-ssao Quality steps are discrete (4/8/16 taps), so most
  slider positions match (HEAD).
