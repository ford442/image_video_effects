# NOTES — f5 (chunk 2)

## cosmic-web-structure — DONE
- C read (Idea 6, shock-heated wake): `textureLoad(dataTextureC, clamp(coord, 0, res-1), 0)`, display space after ACES.
  Max-hold `max(now, prev·(0.99,0.97,0.935)·w)`; w = blue-history gate (b − max(1.1r, 0.8g)) × wall/sheath band
  (smoothstep(0.26,0.03,border)) × lead drop (1 − smoothstep(0.12,0.25,lead)). Swept walls keep a cooling blue glow.
- Idea 7: intracluster-medium X-ray halo (soft violet Lorentzian around nodes, bass/mids scaled), pre-ACES.
- A packing: unchanged ACES display RGBA + alpha; C read back as display colour.
- HEAD vs NEW (40f/4s defaults): 36.1% px>4/255; meanL 0.296→0.309 (halo alone 34.3%).
- Read alone (NOFB vs normal, 60f/1s): 0.5% defaults, 2.1% Time=1, 0% Time=0 static. Weak but nonzero.
- Frame N vs N-1 (39/40): HEAD 18.8% px>4, NEW 19.1% (no strobe/smear).
- Zero-C f1 == f2 vs HEAD (44.2%/44.4%, halo only), no fade-in. SEEDC magenta 0% at f1/3/10;
  blue seed 51.5% f1 → 14.8% f3 → 0.5% f10 (converges, no latch).
- T0=600 + audio 1,1,1: finite, meanL 0.452 defaults / 0.476 at 1,1,1,1 (HEAD 0.413).
- Sliders 0/1 each: all live (36–44% px>4 vs HEAD).
- Timing (SRC=img, mr_ab_sweep, 8×4): 256² paired-median 1.00 (control 1.09); 384² 1.12 (control 1.06).
- Gates: precommit ✅, naga-wasm ✅ (naga skipped, bindgroup ok), dead sliders 0 new, extraBuffer PASS. C-read count 1.
- JSON: one sentence appended + "temporal" in features; params untouched.
- Open calls: time = config.x × Time slider (jumps when slider moves); frame-rate-dependent decay; wake read weak (~0.5%).

## fractal-image-surf — EXCLUDED (restored to HEAD)
- Tried Idea 9 "foam lace" (white-foam history max-hold behind breaking crest) with two gate sets and two decays
  (0.988, 0.997). Read alone = exactly 0.0% at defaults, Zoom 1, Iterations 1 (60f/1s @60fps).
- Debug: ~2.3% px pass foam+lace gates, but held luma is on average 0.39 BELOW now there; foam on the still
  photo is stationary/bright, so nothing ever decays behind a moving crest at 60 fps → no native read.
- Surf-sets idea (group envelope) dropped with it (sweep is C-read-driven). File byte-identical to HEAD.
