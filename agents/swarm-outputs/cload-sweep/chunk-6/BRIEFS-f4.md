# BRIEFS f4 — chunk 6: hyperbolic-dreamweaver, rgb-distance-split

## Frame graph
- **hyperbolic-dreamweaver**: A = the ACES display RGBA (same as writeTexture); alpha = displacement/edge/depth "advanced alpha"
  (unchanged); depth = input depth × hyperbolic modulation (unchanged). No other definition or multipassRegistry entry names it,
  no nextShader: standalone. C = this slot's previous A, never read by HEAD.
- **rgb-distance-split**: A = finalOut (ACES display RGBA, alpha = Beer-Lambert transmission), write-only. Depth = passthrough.
  Standalone (only its own JSON names it). C never read by HEAD.
Neither A is read by anything else, so both A textures become STATE (documented in the header); writeTexture keeps HEAD's packing.

## Idea Card — hyperbolic-dreamweaver
- **Idea 7 (THE READ): luminous thread persistence.** The woven warp/weft threads and seam threads are glowing filaments that slide
  (the rings drift outward, the disk translates and turns). A held thread-glow W = max(now, W_prev·exp(-dt/τ)), τ ≈ 0.2 s, real time
  (frame clock in A.g); only the deficit W − now is drawn, as a pale violet afterglow added in display space after ACES, to writeTexture
  only. A = (W, clock mod 8 s, 0, tag -90.5), band (-91,-90]. Zero/foreign C or a stale clock → W = now: frame 1 = HEAD, no fade-in.
  Same-texel exact `textureLoad`. Gain < 1, max-form → bounded; the deficit only exists where a thread just left.
- **Idea 8: circle at infinity.** The Poincaré disk's ideal boundary (r = 1) is drawn as a thin soft limb glow just inside the cut
  (r ≈ 0.97–0.99), brighter with Glow Intensity — the horizon every geodesic runs to. Arithmetic only.
- §12.1: subject-native (filaments of a weave; the ideal boundary of the hyperbolic plane), no new params, no extra texture taps
  beyond the one C load. Formula admission: max-hold + exp decay (sweep standard), smoothstep ring — none SATURATED.

## Idea Card — rgb-distance-split
- **Idea 7 (THE READ): optical-axis glide.** The split is centred on the pointer (the optical axis of a decentred element). Glass has
  mass: the axis eases toward the pointer with τ = 0.12 s in real time instead of teleporting. The state is uniform, so every texel
  reads C at texel (0,0): A = (axis xy, clock mod 8 s, tag -91.5), band (-92,-91]. Valid only if the tag is in band, dt ≤ 0.5 s
  and the axis is in [0,1]²; otherwise the axis starts at the pointer (no glide, no fade-in). No colour is reused → no smear/strobe.
- **Idea 8: natural (cos⁴) vignetting about the optical axis.** Off-axis field points are dimmed by cos⁴θ of the field angle measured
  from the (gliding) axis, softly and only with the effect (× effectFactor), max ~12 % far out. Arithmetic only.
- §12.1: native lens physics; no new params; one extra load (single texel). Not SATURATED (cauchy/beer-lambert already used by HEAD,
  not re-used).
