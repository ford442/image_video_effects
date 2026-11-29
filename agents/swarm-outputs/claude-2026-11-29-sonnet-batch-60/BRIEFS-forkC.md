# BRIEFS — fork C (crystal-mosaic, tesseract-fold). Written before any WGSL edit.

HEAD copies / probes: `<scratch>/headsrc/`, `<scratch>/c/`. Renders use `agents/mr_forkc.mjs` (copy of mr_wide with
the synthetic depth inverted to the app's 0 = near).

## HEAD check (measured before editing; 384x224, t=4)
- crystal-mosaic sliders min→max, % px > 2/255: 96.8 / 38.6 / 33.9 / 35.3. All alive. No NaN, no seam found in the sweep.
  No rescue. Seen, left alone: tile rotation is done in uv space, so on wide frames it skews slightly (HEAD look).
- tesseract-fold sliders: 100 / 99.9 / 100 / 98.7. All alive.
- **tesseract R1 (proved):** noise octave count steps with distance from the pointer (`lod = i32(5 − 2·d0/scale)`),
  each step shifts the drift's DC → hard stair-stepped seams (Projection Scale 0, or pointer in a corner).
  HEAD vs lod-pinned: 0.0 % px at defaults, 32 % px > 8/255 at (0.5,0,0.2,0.8), pointer (0.2,0.6).
- **tesseract R2 (proved):** the early-exit (Edge Glow < .02 && Face Opacity < .02) writes the raw photo beyond
  d0 > 2.6·scale: a hard circle with alpha jumping ~0 → 1 (`th_exit.png`, params .5,0,0,0, pointer .05,.1).
- Not defects after test: kaleido with non-integer segment count (nearest-integer fold is even, continuous);
  jagged colour borders in the rosette (folded image content; unchanged by making the palette periodic).

---

## SHADER: crystal-mosaic
IDENTITY: the photo cut into a grid of hand-set glass tesserae with lead came, facet creases, chamfered edges and a
cursor lamp.
KEEP VERBATIM: grid + u=v crease; lead came; chamfer refraction/dispersion; chamfer-face lamp; per-tile rotation and
tint jitter; caustics/Fresnel/rim/SSS/sparkle/depth shift; ACES; alpha; four param roles; A = ACES display RGBA.
MECHANISM INTERROGATION
- t1 (deepen the kernel): the tile is a flat square on a flat bed. A real tessera is (a) nipped to shape and
  (b) pressed into mortar at its own slope.
- t2 (physics one step further): unevenly bedded glass reflects a lamp tile by tile — whole pieces flash as the light
  moves (the Byzantine setting trick, used with gold-leaf smalti).
- t3 (promote an intermediate): `tileCell` hash, `triCenter` and the cursor lamp vector exist; the whole face never
  uses them (only the chamfers see the lamp).
- t6 (history): C unread; stays unread.
ADD (2):
  6. **Tilted setting bed + gold-leaf smalti** — each tessera gets a fixed out-of-plane tilt; the existing cursor lamp
     shades the whole face by that tilt and flashes the pieces whose tilt meets the half-vector. A hashed share of
     pieces is gold-leaf glass (warm tint, warm flash). Strength rides Mouse Influence / lamp reach; treble lifts flash.
  7. **Andamento: contour-nipped tesserae** — the luminance gradient across each tile (4 taps at the tile centre) turns
     that tessera's cut outline (up to ~20°) to run along the contour; the nipped-off corners show dark mortar.
     Flat areas keep the square HEAD cut exactly.
FORMULA ADMISSION: no §12.2 row claimed (both domain-native mosaic craft). Consumes image taps, tile hash and the
existing lamp; no state, no param. Deletion test: remove both → HEAD mosaic; keep only them → not recognisable.
FORBID: springs, click fronts, new palette, Voronoi re-cut, colour flattening that erases the photo.
A PACKING: ACES display RGBA (unchanged, C unread).

## SHADER: tesseract-fold
IDENTITY: the photo folded into a rotating, iridescent stained-glass kaleidoscope with lead cames, breathing in 4-D.
KEEP VERBATIM: XW/YW rotation + divide; organic drift; kaleido; 3-step abs fold; crease-trap came + bevel;
fold-count thickness; grid lead, inner wave, diffraction, neon glow; click shells; held shear; vignette; four param
roles; A = display RGBA (post-ACES, gamma), no history.
MECHANISM INTERROGATION
- t1: the 4-D lift shows one sheet. A tesseract's tell is the second cell seen inside/behind the first.
- t2: leaded glass: where two cames cross there is a soldered joint.
- t3: `wB` and `pTilt` give the far cell's projection for free (divide with the opposite sign); the fold loop passes
  through the crease intersections but only records distance to a single crease.
- t6: C unread; stays unread.
ADD (2):
  4. **Far cell through the glass** — the same point projected with the opposite w (and the smaller inner-cell scale)
     runs through the same kaleidoscope and the same three folds; its creases appear as a thin, dimmer lattice behind
     the near panes, attenuated by the near fold-count thickness and hidden behind near cames.
  5. **Soldered came joints** — second trap in the existing loop (distance to the crease intersection) draws a domed
     metal bead with a small highlight where cames cross; size rides Edge Glow Width, treble lifts the glint.
FORMULA ADMISSION: no new §12.2 row (the orbit-trap row is already in this file from HEAD; joints extend that trap).
Deletion test passes both ways.
RESCUE: R1 continuous octave fade (fractional LOD, faded octave replaced by its mean) — identical where d0/scale ≤ 1,
i.e. the default view. R2 remove the early-exit.
FORBID: new springs/ripples, a separate wireframe hypercube overlay, scanlines.
A PACKING: unchanged.
