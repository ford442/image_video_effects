# BRIEFS — fork A (opus/batch-40)

## fabric-zipper
IDENTITY: a dark twill cloth with a brass zipper whose slider follows the pointer; the opening spreads above it and shows the image.
KEEP VERBATIM: all six Ideas in the header (twill, rolled lips, tooth chain, brass/steel hardware, lockstitch rows, bunching); param roles; scallop/edge math.
ADD:
  7. Swinging pull tab — the steel tab that hangs from the slider's post hole, a pendulum (constant-rate phase) whose swing AMPLITUDE is driven by bass (plasmaBuffer[0].x, clamped 0..1). Real zippers have one; the post hole is already drawn and waiting for it. Casts its own contact shadow.
  8. Backlit weave — the image glows faintly through the twill grooves (transmission ∝ 1 − twill height), strongest on the thin tape near the opening; mid (plasmaBuffer[0].y) lifts it a bounded amount. A woven cover over a lit picture really does this.
FORBID: spring cursor, ripple rings, palettes.
A PACKING: display RGBA (unchanged); C not read.
§12.1: (1) kernel = twill height field → use its groove term as a transmission mask; (2) physics: a slider with a post must carry a pull tab, which swings; (3) promoted intermediate: tw.x (twill height) → transmission; (6) no history (C not read) — n/a.
Formula admission: no §12.2 rows used (Blinn/Fresnel reused from the existing metalShade).
HEAD checklist: ACES on clamped display ✓; no audio (none claimed) ✓; alpha semantic ✓; no extraBuffer; no C read. No defect found.

## poincare-tile
IDENTITY: a Poincaré-disk Möbius-animated image tiling with sector geodesic ink, cusps and equidistant rings.
KEEP VERBATIM: Ideas 1–4, the sector/texUV mapping, Möbius motion, param roles.
ADD:
  5. True {p,q} polygon net — fold the moving point w into the fundamental triangle by repeated sector reflection + inversion in the edge circle orthogonal to the rim (centre D=cos(π/q)/√(cos²π/q−sin²π/p), radius R=sin(π/p)/√(…)); ink the circle-arc edges with a width corrected by the accumulated inversion scale (constant on-screen). Only drawn when the {p,q} is hyperbolic (denominator > 0). Bass (plasmaBuffer[0].x) thickens/brightens the net, bounded.
  6. Reflection-count tile parity — promote the fold count: tiles reached by an odd number of reflections get a cool tint, even ones warm (the two-colouring every reflection-group tiling has). Mid (plasmaBuffer[0].y) lifts the tint contrast, bounded.
FORBID: palettes beyond the existing tile tint, ripples, springs.
A PACKING: ACES display RGBA (unchanged).
§12.1: (1) kernel: angular sector "tiling" → next-better approx of the same operator is the true reflection group; (2) physics: hyperbolic geodesics are arcs orthogonal to the rim; (3) promoted intermediate: fold count / inversion scale; (6) no C read — n/a.
Formula admission: algorithmist.md complex/Möbius row (inversion) — 1 row.
HEAD checklist: rim not visible at default curvature (disk fills a square canvas) — not a defect; ripples use .z only ✓; no audio ✓; ACES on clamped ✓.
