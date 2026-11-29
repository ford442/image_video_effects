# NOTES — fork B (ferrofluid pair)

SwiftShader only; no real-GPU visual QA.

## gen-aethereal-ferrofluid-chrono-core

RESCUE (changes the default picture heavily: 48% of pixels, meanL .157 -> .178 at 384x224)
- HEAD sampled its 3D Voronoi at `p`; feature points hovering off the sphere grew detached beads. A 512-step,
  0.15-factor march showed the same beads, so it was geometry, not march noise.
- Fix: cells sampled on the free surface (`root = p * 1.62/|p|`). The "bubble cluster" becomes rooted needles.
- Needles are steep, so stride 0.35 within d <= 0.5 (0.55 beyond); AO step count rescaled to HEAD's stride.
  Strides of 0.55 with a 0.2 threshold truncated tips; 0.5 threshold differs from all-0.35 on 0.6% of pixels.

IDEAS (visible-pixel share measured by disabling each, 480x272, t 0.5, before the final lobe gain increase)
1. Escapement field hand — `makeClock` hand direction, `lobe` in map(): taller/sharper needles and brighter seams
   under the lit hour; dwells, then snaps. 5.6% of pixels before the gain was raised.
2. Strike droplet pinch-off — `ck.dropPos/dropRad` smin'd into the SDF, amber shading. 2.8% (small, obvious).
3. Studio softbox reflections — strip + overhead panel on `reflect(rd, n)`. 8.7%.
Per-frame clock trig moved out of map() into `struct Clock`.

KEPT: all five earlier ideas, four params and roles, held orbit + dipole, ACES, alpha, depth. A = ACES display RGBA, C unread.
LEFT AS IS: yellow/magenta dotted fringe on silhouettes is HEAD's grazing iridescence.
COST (256^2 A/B): default 0.77-0.82x; held pointer 1.0-1.3x; held + magnetic 1 + bass 1 about 1.3-1.4x.

## gen-auroral-ferrofluid-monolith

RESCUE (default: 31% of pixels, meanL .344 -> .319; held+loud: 51%, .536 -> .457)
- HEAD stepped 0.5*d on a very steep field and accepted d < 0.002 including deep negatives: static-like surface
  (held pointer + bass: solid white noise). A 0.1-factor 800-step march showed smooth liquid metal.
- Fix: safe jump to the spike shell (`boxD - spikeReach()`), clamp(0.3d, .008, .07) inside it, 5-step bisection,
  150 steps; normal epsilon = max(.005, pixel footprint).

IDEAS
1. Aurora mirrored in the metal — HEAD's Fresnel sheen now mixes toward the reflected sky (tint, folded curtains,
   red arc latitude) plus a small direct mirror term; replaces the flat pale cyan.
2. Dipole flux-line glyphs — level sets of rho^2/r^3 (axis x, twisted field frame) about the mouse pole: dark
   grooves, tinted ridges; deepest when bass forms glyphs. Clearest on the held-pointer and low-aurora renders;
   at default the aurora in front partly veils it.

KEPT: SDF, glyph/chaos response, pole, sliders, whole aurora volume, corona, ACES + HEAD gamma. A = ACES display RGBA, C unread.
No new §12.2 rows (HEAD's Schlick term reused in place).
COST (256^2 A/B, noisy box): default 0.93-1.2x (one run min-ratio 1.31); held + loud 0.72-0.87x.

## Gates (both)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extrabuffer pass. NaN 0 in every render
(defaults, held pointer, loud audio, all sliders 0 / max).
