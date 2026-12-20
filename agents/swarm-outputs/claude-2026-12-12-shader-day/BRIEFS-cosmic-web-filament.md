# Idea Card: gen-cosmic-web-filament (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), the four single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-cosmic-web-filament
IDENTITY (one sentence): a Zel'dovich-streamed Voronoi cosmic web in a psychedelic stellar
  palette: strands, nodes, galaxy beads, weak lensing and a CMB backdrop, with a void well
  under the pointer.
KEEP VERBATIM: the whole field pipeline (warps, lattice, strand/wall/node terms), all six
  header ideas (walls, beads, weak lensing, CMB + SZ, cluster nodes, cold-stream infall), the
  four saved params, held / click behaviour, the 2026-11-30 rescues, ACES, A = display RGBA.
ADD (2 native ideas):
  7. Void-outflow Doppler tint: matter streams out of the voids (the lattice seeds) onto the
     web, so the line-of-sight component of the flow off the two nearest seeds,
     -(r1/|r1| + r2/|r2|).z / 2, is each strand's motion toward or away from us. It is
     symmetric in seeds 1 and 2, so it is continuous across a strand (no split ribbon) and it
     changes sign along a strand at a node: blue on the approaching side, red on the receding
     side (bipolar infall). Read from the loop voronoiNodes3D already runs, so it is free.
     Graded after ACES, luma-preserving, on the strand mask; the infall knots take it too.
  8. Sub-void tendrils: structure is hierarchical, so the big voids hold a finer, fainter web.
     A second lattice at 2.35x the density, drawn only where the main web is absent, faint
     blue, breathing slowly. One extra lattice pass.
FORBID on this file: a new palette, a new motif, anything that lifts the dark of the voids
  beyond a faint lace, springs, extra ripple overlays.
A PACKING: unchanged, ACES display RGBA (the Doppler grade is part of the display colour).
RESCUES: none needed. Checked on HEAD: seams (spiralWarp arms = 3, closed), NaN (guards in
  place), pointer y (already 1 - y), time (T0 = 600 renders clean, no NaN), dead inputs
  (all four sliders live).
CONVENTION: +z is "into the screen", the way the slice advances, so + flow is receding (warm).
NOT TAKEN: uv01 = id / res has no + 0.5 (half-texel offset; harmless for a generator).
```
