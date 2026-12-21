# NOTES — 2026-12-21 re-upgrade batch 3

Render proof: `scripts/shader-minirender.mjs`, 256 px, 12 frames, t = 2.0 and `T0=600`, JSON
default params. For each file the default frame (silence, button up, no click) was dumped with
`RAW=` on HEAD and on the edit and compared with `cmp`: **byte-identical** in every case
(laser rim: both the procedural fallback and `SRC=img`). No param was appended — all four
`zoom_params` slots were already in use in all three files.

## gen-solar-prominence-loops
- Kept verbatim: disk, corona, limb glow, spicules, arch Bezier, rise/fall clock, Snap drop,
  collapse envelope, apex knot, state texel (0,0).
- Ideas in the diff:
  1. Two-ribbon flare — `ribbonDrive`, `limbAng`, and the `// Two-ribbon flare` block inside the arch loop.
  2. Magnetic pole — `lean` on `apex` / `apexHot` inside the arch loop; `// Field fan` block after it.
  3. Click X-point — `// Click X-point` loop (last three clicks, flipped to storage space).
- Seen: bass 0.7 lights speckled ribbons at the arch feet; held pointer at (0.35, 0.3) leans the
  arches and draws the fan upper-left; a click at (0.65, 0.3) draws the X and ring upper-right.
- Packing unchanged. HEAD default meanL 0.18 → 0.18.

## gen-silhouette-laser-rim
- Kept verbatim: source probe, porch fallback, Sobel taps, rim + spill, beams, charge / fire,
  face guard (default off), held pointer parks the ellipse, state texel (0,0).
- Ideas in the diff:
  1. Rim chase — `chasePulse`, `// Rim chase` block (mids / treble level, bass phase offset).
  2. Key light — `// Key light` block (Sobel gradient facing the held pointer, streak).
  3. Spark ring — `// Spark ring` loop (last four clicks, fixed-cell sparks).
- All three are added inside the `* guard` sum, so the face ellipse still kills them. With Face
  Radius > 0 the held pointer also parks the ellipse on itself, so the key light is hidden
  there by design (the face stays still).
- The fallback scene has few edges, so the chase and sparks are sparse there; on a picture they
  follow every edge.
- Packing unchanged. HEAD default meanL 0.127 (fallback) / 0.522 (img) → same.

## gen-oil-slick-lake-dancers
- Kept verbatim: dancers, sky, hills, lake projection, swell, stone rings, coverage and
  thickness fields, held swirl, reflection, tilt light, glints.
- Ideas in the diff:
  1. Audio film phase — `thinFilm(..., phase)` with `1.3 * mids`; treble term on `thick`.
  2. Pointer wake — `lakePoint`, `pointerWake`, the state block at the top of `main`, added to
     the `rings` term at all three finite-difference taps.
  3. Sheen wave — `sheenWave`, used in `cover`, `thick` and `glow`.
- **Packing changed:** HEAD wrote display RGBA to A and never read C. Texel (0,0) of A now holds
  pointer state (x + 2 sentinel, y, lake-plane velocity). All other texels are display RGBA as
  before. Velocity decays 8 % a frame after release, and is ignored until the sentinel is seen.
- `thinFilm` gained a `phase` argument; `phase = 0` gives the same bits as before.
- HEAD default meanL 0.156 → 0.156.

## Not done
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: marked stale by `upgrades:record`, refreshed on a GPU machine.
