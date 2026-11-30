# NOTES — sonnet/batch-61 fork C (SwiftShader only; no visual-QA claim)

Percentages: pixels moved > 2/255 (in brackets > 12/255), 384x224, thumbnail scene, silent audio, t≈4 unless noted. All renders nan = 0.

## hyperbolic-dreamweaver-julia (A = ACES display RGBA, unchanged; C not read)

Kept: params byte-exact; 12-iteration DE; 48 steps, hit < 0.001; hyperbolic drift; hyperboloid rays; mouse orbit; photo albedo + Snell/Cauchy refraction; horocycle fog; disk mask and alpha law.

Rescues
- R1 framing. HEAD body ≈ 0.55 % of the frame; four sliders moved 0.1–1.9 %. Camera spread now × FRAMING 0.28 and aspect-corrected. Body ≈ 3.9 % (3384 px vs 478).
- R2 high Zoom. HEAD body pixels at Zoom 0.5/0.7/0.8/0.9: 478 / 222 / 97 / 0 (DE overshoot from far out). March now always at ZOOM_REF 2.75 (HEAD's default value) and Zoom scales the camera spread: same direction and 1/zoom size law, default identical to the framed version, body visible at Zoom 1.
- R3 audio phase jump: time × (1 + 0.3·bass) → drift amplitude × (1 + 0.3·bass). Silent picture unchanged by this. t=100, bass 0 → 0.05 now moves 2.7 % on a body ~7x larger (HEAD 0.6 %, i.e. its whole body).
- Cost guard: bounding-sphere reject + far exit. Forced-off comparison: 0.0 % pixels differ.

Ideas
- 5 warp-and-weft orbit-trap threads (§12.2E Orbit trap): 3.2 % (2.5) alone.
- 6 closest-approach dream halo: 8.5 % (7.0) alone. Dimmed ×0.3 on rays that stall (pinholes).

New vs HEAD default: 12.4 % (10.9); meanL 0.146 → 0.164, meanA 0.079 → 0.131.
Sliders (min/max vs default): zoom 30.8 / 12.4; morph 9.8 / 11.0; color 12.3 / 12.3; detail 12.1 / 11.1.
Mouse held 17.4 %, loud audio 11.7 %.
Timing (mr_ab 384², load avg ~35): p25 1.21, paired median 1.12, min 1.05; HEAD-copy control 0.88 / 0.92 / 0.93.

Open / unverified
- Rim speckle on crumbled parts is HEAD's step-count hue (present with threads disabled); more visible now that the body is larger.
- The disk is still an ellipse on wide frames (kept); only the 3D camera is aspect-correct.
- JSON features still lack mouse-driven / audio-reactive although both act (not added).

## volumetric-depth-zoom (display RGBA on writeTexture only; A not written, C not read)

Kept: params byte-exact; 5 slices; DOF weight × density; slice drift; focal sheet; iso-depth contour; rim glint; fog; alpha; ring and click amplitudes.

Rescues
- R1 relief stripes: normal taps were nearest samples at texel boundaries; a diffuse-only render of HEAD shows full-frame row/column stripes. Now integer textureLoad neighbours.
- R2 ring strobe: audio multiplied absolute time. t=100, treble 0.20 → 0.22: HEAD 97.1 % (82.4) → new 31.2 % (0.0), mean abs 22.1 → 1.9. "Treble speeds the rings" is now "treble shifts the ring phase", "mids cycle hue" is a hue offset.
- Silent identity check: ideas off + HEAD normal function = HEAD exactly (0.0 %).

Ideas
- 5 longitudinal chromatic aberration (one extra tap per slice, signed focus gap, red+blue shift against green): 19.2 % (5.0) alone.
- 6 focus breathing with the focal sweep (7 % magnification over a rack): 44.6 % (13.9) alone at t=4; shows as motion. Chosen over bokeh weighting (not prototyped): zero cost.

New vs HEAD default (silent): 59.5 % (16.5); meanL 0.393 → 0.396.
Sliders: fg 71.9 / 95.9; bg 18.3 / 53.5; fog 100 / 100; parallax 0 / 0 with centred pointer (by design), 59.0 / 92.6 with pointer at (0.8, 0.3).
Timing: p25 1.11, paired median 1.11, min 0.91; control 1.04 / 1.02 / 0.84.

Open calls
- The full-frame clock-ring moiré dominates the default. It is HEAD's documented look and audio carrier, so it is untouched; user call whether to quieten it.
- Fringe strength (LOCA 0.025) is visible on high-contrast edges; lower if it reads as too much.
- Breathing zooms slightly out at the near end of the rack, so a few edge pixels show ping-pong mirroring (the drift already did).
