# NOTES — chunk 13, fork f5 (SRC=img, 256², defaults, mouse .5,.5, audio .3,.2,.1 unless noted; px >1/255 (>4/255))

## halftone-reveal (band (-233,-232], A.a = -232 − 0.99·fract(t/8))
- C read, Idea 5 "drying-ink wake": per-texel `textureLoad(dataTextureC, coordI, 0)`; A.r = held reveal coverage (STATE),
  held = max(live, prev·exp(−dt/0.2 s)), valid only in band with 0 < dt ≤ 0.5 s. held replaces the live mask in the
  halftone/photo blend only (magnification, bite, alpha keep the live mask). Nothing colour is stored → no smear.
- Idea 6 "black-plate misregistration": kGrid offset (0.12, −0.08) cell. Alone: 12.5% (2.6%), meanAbs 0.0007 — the whole
  default diff vs HEAD (12.5% / 2.6%, meanL 0.549→0.549). Frame 1 equals that (no fade-in).
- Read alone (NOFB vs FB), MPATH (0.3,0.3)→(0.7,0.6): 60 fps step 30.3% (14.1%), meanL 0.539→0.536; harness 10 fps slow
  drag 1.5% (0.0%); fast drag (0.1,0.2)→(0.9,0.8) in 1 s at 10 fps 40.9% (19.8%). Still pointer: 0% (HEAD static).
- N vs N−1: 0.0% (HEAD 0.0%). Seeds f3: magenta, own-band stale (−232.5, −232.01) 0.0%.
- T0=600, audio 1,1,1, pressed moving pointer: nan 0, meanL 0.525 vs HEAD 0.526.
- Sliders min→max (>1/255): 16.5 / 9.3 / 93.5 / 35.0%, nan 0. Gates 4/4, rg 1.
- Timing (load ~18, noisy): 1.13 at 256 (control 1.07), 1.15 at 384 (control 1.03).
- Open calls (HEAD): idea comments number "Idea 1/2" twice; the read is pointer-motion-only (HEAD has no animated layer at
  defaults).

## hyb-hex-voronoi-distort (band (-234,-233], A.a = -233 − 0.99·fract(t/8))
- C read, Idea 5 "cooling crack embers": per-texel `textureLoad(dataTextureC, coord, 0)`; A.r = held raw crack (F2−F1 seam)
  heat, τ 0.18 s, same validity test; deficit × blend × 0.3 drawn as dull red (0.75,0.22,0.06) after ACES on writeTexture only.
  Shows at defaults because the Voronoi sites animate: read alone 10.0% (>4/255) at 60 fps, 8.9% at 10 fps, as warm streaks
  behind drifting seams (crop checked).
- Idea 6 "hex grout line": mortar band shaded ≤ 8% × blend. Alone 20.4% (8.4%), meanAbs 0.0027 — gentle but > 3%: please list.
- vs HEAD: 33.4% (15.7%), meanL 0.525→0.524. Frame 1 = grout only (20.4% / 8.5%), no fade-in.
- N vs N−1: HEAD 34.4% (22.1%), NEW 42.4% (24.2%). Seeds f3: magenta, warm, own-band stale 0.0%; own-format seed with a
  matching clock (−233.01) is accepted by design (79.6% at f3, 66% at f5) and gone by f8 (0.0%).
- T0=600 loud, pressed moving pointer: nan 0, meanL 0.549 vs HEAD 0.550.
- Sliders min→max (>1/255): 11.7 / 56.4 / 10.7 / 45.1%, nan 0. Gates 4/4, rg 1.
- Timing (load ~21, noisy): 1.20 at 256 (control 1.11), 1.25 at 384 (control 1.08).
- Rescues: none (no extraBuffer; two moving-pointer HEAD runs 0.0%).
