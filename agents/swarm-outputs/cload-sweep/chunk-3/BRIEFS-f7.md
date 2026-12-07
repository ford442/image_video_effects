# BRIEFS f7 — audio-reactive-rgb-dispersion, voronoi-dynamics (opus/cload-sweep-3)

## audio-reactive-rgb-dispersion (post-processing, image input)
Frame graph: single pass, not in multipassRegistry, no chain. A = HEAD `output` (display RGBA, passthrough grade, no ACES;
alpha = input alpha). C = previous frame's A. writeTexture = same as A in HEAD; depth = passthrough.
Harness note: mr_render leaves FFT bins [5..132] at 0 → HEAD is silent (exact pass-through). Tests use a copy
`agents/mr_render_f7.mjs` with `FFT=amp,beatHz,tilt[,floor]` (kick-like 2 Hz envelope on the bins).

Idea Card 9 — THE READ: chromatic ring-down (§12.9 I per-channel lag).
- What: after a transient (a kick), the R/B fringe does not vanish at once; red's fringe lingers longest, blue's decays first
  (lower-energy light "settles" last — the temporal twin of the lateral split). Green is the dispersion's stable anchor, so it
  is never held.
- How: fringeNow = out.rb − anchor.rb; prev = textureLoad(C, coord).rb − anchor.rb (same pixel, display space); per channel
  keep the larger-magnitude of fringeNow and prevFringe×(0.88 R, 0.80 B). Validity: C.a in my tag band (-33,-32] (A.a = -32.5,
  writeTexture keeps input alpha) and |C.g − out.g| < 0.01..0.03 (same picture under the pixel; video motion rejects it).
  Lead clamp |prevFringe| ≤ 0.3.
- Static photo + steady audio: fringeNow constant ≥ held → no change (no smear). Zero / foreign C: tag rejects it.
  Bounded: k < 1, clamp.
- Formula admission: per-channel lag (§12.9 I) — domain-native (chromatic aberration in time); not saturated.

Idea Card 10: spherochromatism.
- A lens's longitudinal CA varies with the zone: off-axis the purple fringe of Idea 2026-11-22 A turns cyan-green (the blue
  halo's excess also lifts green with field radius). Cheap ALU on existing taps; only where the highlight gate fires.

## voronoi-dynamics (artistic, image input)
Frame graph: single pass, no chain. A = raw sim state (centroidPos.xy, nearestDist, nearestIdx) — internal; nothing else
reads it (multipassRegistry: none). writeTexture = ACES display RGBA, alpha = coverage. C = previous A.

Idea Card 9 — THE READ: swept-film wake (marginal regeneration).
- What: a Plateau border that sweeps over a patch of film leaves freshly drawn, thinner film behind it; it shows the border's
  interference hue for a moment and fades. Strong behind the pointer bubble and ripple bubbles, a thin trail on drifting borders.
- How: read C at the pixel. prevIdx = round(C.w) (A.w now = nearestIdx + 0.45·wake, wake 0..0.95 decodes as
  (C.w − prevIdx)/0.45 — nearestIdx still recoverable by round()). An ownership change is a real border passage only if the
  previous owner is THIS frame's second-nearest site (tracked) and |C.z − nearestDist| < 0.03; then wake = 1. Otherwise
  wake = prevWake × 0.94 if prevIdx == nearestIdx and the C.z test passes. Zero C (C.z = 0) and foreign colour C fail the
  tests → no wake.
- Shading: finalColor mixes toward edgeColor by wake × 0.45 inside the cell (pre-ACES, like the other film terms).
- Formula admission: domain-native (soap-film marginal regeneration); not a saturated row.

Idea Card 10: bubble dome magnifier.
- Each bubble's interior refracts the photo like a shallow dome: a faint (0.22) copy magnified ~1.6× about the cell's site,
  fading toward the border. One extra texture sample.
