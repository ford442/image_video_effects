# BRIEFS — fork A (pixel-explode, pixel-sort-glitch)

Written before any WGSL edit.

## pixel-explode

SHADER: pixel-explode
IDENTITY: the photo breaks into square tiles that blast out from the pointer (and from clicks), tumbling over a navy gap with
drop shadows.
KEEP VERBATIM: grid from Scale; neighbour search radius from Detail; force from Intensity; wobble from Speed; bass radius / mids
force; click detonations; nearest-to-pointer z-order; ideas 1-5 (hashed spin, drop shadow, bevel + lift depth, throw stretch,
corner chip); treble crackle; navy gap colour; ACES; A = display RGBA (unread). Saved params untouched.

Mechanism interrogation
1. Deepen the kernel: the coverage test is a flat square that only spins in-plane. A blown tile is a thin card that also turns
   out of plane: it foreshortens, shows an unprinted back past 90 degrees, and shows its side wall edge-on.
2. Physics one step further: tiles torn out of a wall leave broken sockets that are hot right after the blast, hottest at the core.
3. Promote an intermediate: `total_strength` of the pixel's own home cell is computed inside the loop and thrown away; it is the
   socket's heat. The same strength drives the tumble angle.
6. History: C is not read; no continuity is added.

ADD
- Idea 6, card tumble: per-tile out-of-plane flip (angle from hash x lift squared), foreshortened coverage / texture / shadow,
  printed face vs blank slate back, thin side wall on the receding edge.
- Idea 7, torn-socket embers: in the gap, the pixel's own home slot glows along its torn rim, deep red to orange to pale as blast
  strength rises; flickers with Speed and treble; click sockets cool with the ripple's own decay; Intensity 0 = no heat.
Formula admission: no §12.2 row (domain-native).
FORBID: springs, shockwave rings, particles, palette overlays.
A PACKING: ACES display RGBA (unread).

Rescue found on HEAD: depth polarity. HEAD writes gap = 0 and lifted tiles = larger, but app depth is 0 = near.

## pixel-sort-glitch

SHADER: pixel-sort-glitch
IDENTITY: luminance-thresholded pixel sort along horizontal / vertical / edge direction; bright areas break into sorted streaks
on the photo.
KEEP VERBATIM: threshold with pointer-y mix and epicentre boost; three direction modes; window 1-32; Edge Influence incl. the
flowSort branch; ideas 1-3 (anchored span rank sort, FFT-banded span length, span-end R/B slip); click tear; glitch noise; ACES;
A = edgeDir.xy*0.5+0.5, edgeMag, mask (C unread). Saved params untouched.

Mechanism interrogation
1. Deepen the kernel: every line sorts the same nominal window. Real pixel-sort pieces have very uneven interval lengths: a
   few lines run far longer than their neighbours.
2. Physics one step further: "melting pixels" (the shader's own description): the bright end of a run runs on past its edge into
   the protected darks and fades.
3. Promote an intermediate: `maskSmooth` already says which pixels are protected; `across` + hash already identify a sort line.
6. History: C unread; not used.

ADD
- Idea 4, long-stride lines: hashed 3-px line bands sample their span at stride 3 (same sample count, so no extra cost), giving
  runs three times longer; bass raises how many bands do it. Anchoring and rank sort unchanged.
- Idea 5, melt drips (§12.2B Dropout bursts: hashed line x exponential tail along the scan axis): on a hashed subset of sort
  lines, protected pixels just past a bright edge (looking back along sortDir) take that bright colour with exp(-d/L); L follows
  Sort Window Size and bass.
Formula admission: Dropout bursts is family B (distortion), consumes mask + sort direction the file already has, deletion test
passes both ways (without it: HEAD sort; alone: not a pixel sort).
FORBID: springs, new click fronts, palettes, thin-film.
A PACKING: unchanged.

Rescues found on HEAD
- R1: uv = gid/res samples texel corners: with sorting off a 1-px checkerboard comes out flat grey (std 0.000). Fix: +0.5.
- R2: Angular mode at default Edge Influence 0.5: where the gradient points -x, mix((1,0),(-1,0),0.5) = 0 and normalize(0) makes
  right edges of bright shapes sample the top-left pixel (558 red pixels on a test card). Fix: fall back to (1,0).
