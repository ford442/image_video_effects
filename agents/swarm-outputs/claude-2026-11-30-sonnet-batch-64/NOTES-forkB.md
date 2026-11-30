# NOTES — fork B (gen-cosmic-web-filament, volumetric-cloud-nebula)

SwiftShader harness only; no real-GPU or in-app visual QA. Saved `params` byte-exact, only `description` changed in both JSONs.
No new bindings or state. Nothing committed. Numbers below are after the coordinator revision round (voids, held vortex,
nebula edges and star copies).

---

## gen-cosmic-web-filament

A packing: ACES display RGBA (unchanged).

Kept verbatim: warp chain, Apollonian gate, striation, cosmicPalette, quasar junctions, galaxy beads, CMB/SZ backdrop,
lensing galaxies, feedback + channel-offset taps, ACES, four slider roles, click shocks. Walls kept but retuned (see R6).

Ideas (both consume F distances from the same lattice):
- 5 cluster nodes: blue halo + white-hot core where F3−F1 → 0 (§12.2F Soft inverse-square). New `voronoiNodes3D` returns F1..F3
  for the one lookup that used `voronoi3D`.
- 6 cold-stream infall: knots = wavefront of (F3−F1 + t) on the strand ridge; strand dims between knots (no §12.2 row).
- Idea 6 now rides its own lane `smoothstep(5,22,filament*0.6)` (a little wider than the ridge), window 0.10–0.80, gain 1.05.
- Visibility at defaults (768x448, t=4, disable one at a time, harness pixels >8/255 / >25/255): Idea 5 34.1 / 17.6 %,
  Idea 6 14.0 / 7.9 %. Idea 6 travel direction follows from the phase 24·d + 6t; no motion capture was made.

Rescues:
- R1 no web: mask was `smoothstep(-0.1,0.1,-voidSDF)`; HEAD debug dump had structDensity = 0.000 in every pixel at t=4 and 17
  (inverted since bb26e6f1). Sign fixed, strand term replaced by a ridge that the micro-detail modulates (sign flip alone
  saturated, meanL 0.84).
- R6 dark voids (revision): the corrected SDF mask is ≈1 almost everywhere because p.z drifts about 0.3·clock away from its
  shapes, so no fixed threshold on it works over time. Calibrated the F2−F1 thresholds that actually separate void from
  structure: ridge `smoothstep(8,30,filament*0.6)` (F2−F1 below ≈0.07), walls 0.03–0.08 rising, 0.10–0.26 falling (HEAD
  0.05–0.18 / 0.28–0.62), wall gain 0.16+0.2·voidPull → 0.10+0.12·voidPull, strand body gains 0.85 / 0.4 (HEAD 1.0 / 0.55).
- R7 held / click vortex speckle (revision): analytic footprint of the pointer pull fades ridge, wall variation, node and
  stream detail, only while held or shocked (`max(heldF, shock)`; idle frames identical). Mean |laplacian| in the vortex disc
  (held, loud, t=9, 384x224) 210.7 → 82.2 (x1000). What stays there is mostly the lensed background galaxies.
- R2 per-pixel hue confetti: age/metal hashed a continuous distance → smooth fbmDetail / mf / noise3.
- R3 late-time strobing: a drifting point was rotated. Pixels moving >0.1 per 1/60 s: HEAD 52 / 80 / 78 % at t=4/60/600,
  new 21 / 24 / 21 %.
- R4 pointer well, halo and click shocks mirrored: mouse (0.2,0.15) and ripple (0.75,0.2) landed in the lower half at HEAD, now
  at the pointer.
- R5 treble × absolute time: at t=600, treble 0.100 → 0.115 moved 63.3 % of HEAD pixels >0.1; new 0.0 %.

Numbers (384x224, 40 frames): diff vs HEAD (>8/255) 91.7 % t=4, 96.2 % t=17. meanL 0.165 → 0.215, 0.160 → 0.230. Luma stdL
0.107 → 0.225, 0.113 → 0.222. meanA 0.061 → 0.149.
Sliders 0→1 pixels moved: x 92.0, y 88.9, z 92.5, w 73.8 %. vs quiet: bass 88.8, mids 85.2, treble 68.7 %. NaN 0; t=600
renders normally. Per 1/60 s pixels >0.1 at t=4/60/600: 21.4 / 23.9 / 20.7 %. Treble 0.100→0.115 at t=600: 0.0 %.
Timing vs HEAD (192, 30 cycles, two runs): min / p25 0.96 / 1.06 and 0.94 / 0.91 (HEAD-copy control 0.89 / 1.05, 0.96 / 0.91).
Gates 4/4.

Open calls:
- Default look changes loudly (bright strands and nodes on dark voids replace rings + speckle).
- Held, the vortex now reads as a soft collapse glow with faint strands instead of fine detail.
- The void SDF mask stays effectively inert (see R6). Re-centring its input would be a design change and was not made.
- HEAD's display-colour feedback mixed in before ACES (5–8 %) is left as is.

---

## volumetric-cloud-nebula

A packing (changed in revision): rgb = ACES display colour of the star-free cloud trail (C reads it back as history),
a = coverage alpha. writeTexture = that trail plus this frame's star streaks (STAR_GAIN 0.55).

Kept: fbm field, nebulaColor and its index (still HEAD's `field − 0.3` density), 60-step march, orbit camera, echo shell,
absorbing cores, star streaks, silver lining, virga, ion flashes, advected history offset (eased at edges) and
0.82+0.05·flow persistence.

White frame at HEAD (converged meanL 0.955, stdL 0.004; stdL 0.002–0.006 at every slider extreme, 6 frames). Causes:
- N1 silver lining / virga added per step without step opacity → now inside `source`, weighted by `caught` (0.3 / 0.8).
- N2 shader pow(ACES, 0.4545) on top of the engine gamma → removed.
- N3 fbm − 0.3 filled 98 % of the volume → optical density `max(field − 0.57, 0) * 14` (palette index unchanged), EXPOSURE 0.72.
  N1+N2 alone gave a flat grey frame (meanL 0.56, stdL 0.02), and no earlier revision was a good restore target.
- N4 bass × absolute orbit time → bounded angle offset. HEAD: bass +0.1 at t=600 turns the camera 15 rad; new 0.05 rad
  (from the formula; HEAD being white, not rendered). Streak exposure still lengthens with bass.
- N5 long edge bars / combs from the history coordinate leaving the frame (clamp, and my first reflected version): the
  advection offset now eases to zero within 48 px of the edge it samples from, so nothing reads off screen. Fading or dropping
  persistence there was tried and rejected: it left a clearly visible inner frame of un-trailed cloud.
- N6 dotted star copies from the 0.85 trail: stars are no longer written to A; Idea 3's streak is the only streak.
- Old (first revision) vs new, 256x144, 40 frames, t=4/17/60: no ladders or inner frame in the new renders. Mean clipped
  |2nd difference| across the left / right edge bands (x1000): t=4 7.92 / 6.27 → 1.86 / 1.61, t=17 5.06 / 4.81 → 3.56 / 1.38,
  t=60 4.39 / 4.47 → 2.34 / 2.36 (this also reflects the removed star copies; interior fell 4.6–7.3 → 2.5–4.1 at t=4/17).
Cost: `hashX` = first channel of hash3; render with either is bit-identical (max diff 0.0).

Ideas:
- 6 interstellar reddening: per-channel Beer–Lambert, REDDEN (0.5, 1.0, 1.8), applied to deeper gas, sky, stars
  (§12.2F Fresnel/HG/Beer–Lambert row).
- 7 embedded source star: HG (g = 0.55) × soft inverse-square, blue reflection nebula + star core seen through gaps (same HG
  row; Soft inverse-square row).
- Visibility at defaults (256x144, 10 frames, app view, >8/255 / >25/255): Idea 6 55.7 / 0.0 % (t=4), 69.5 / 0.0 % (t=17) —
  a broad warm tint shift, subtle; Idea 7 90.9 / 27.0 % (t=4), 97.7 / 30.5 % (t=17).

Numbers (384x224, 40 frames): diff vs HEAD (>8/255) 100 % at t=4 and 17. meanL 0.955 → 0.159, 0.953 → 0.155. meanA
0.855 → 0.389, 0.872 → 0.244. Sliders 0→1 pixels moved: x 67.2, y 99.7, z 89.1, w 99.9 %. vs quiet: bass 60.7, mids 23.9,
treble 16.6 %. NaN 0; t=600 renders clouds with dark lanes.
Timing vs HEAD (192, 30 cycles, t=4 only): min 1.01, p25 1.03 (HEAD-copy control 1.04 / 0.97).
Gates 4/4.

Open calls:
- Default look changes completely (white → muted brown/violet clouds, blue central glow). Brightness is a judgement:
  EXPOSURE / CLOUD_FLOOR / CLOUD_GAIN are the three knobs.
- Alpha now follows coverage, which changes slot chaining.
- Stars are now single per-frame streaks without persistence; STAR_GAIN sets their brightness.
