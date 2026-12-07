# BRIEFS — chunk 2, fork f5 (cosmic-web-structure, fractal-image-surf)

## cosmic-web-structure
FRAME GRAPH: single pass, image input (structure tensor + LIC on readTexture). A = writeTexture = ACES display RGBA, alpha = web
coverage (0.25 + 0.75·max(web, knot, galaxy)). Depth = pass-through of the input depth. HEAD never reads C. No chain
(grep: only its own JSON; cosmic-web / conv-structure-tensor-flow are "Chunks From" lineage, not passes).
HEAD render (256², defaults, SRC=img): violet/teal LIC web over the test photo, white cluster knots, galaxy dots, blue infall fronts
on the walls. meanL 0.296, no NaN; T0=600 loud fine. Pre-existing: `time = config.x × Time slider` (time×slider jump) — open call, left.
IDENTITY: Voronoi dark-matter web streaked by structure-tensor LIC, knots/galaxies/redshifted voids.
KEEP VERBATIM: all 5 header ideas, LIC, tensor, params roles, A packing.
ADD:
 6. Shock-heated wake (THE READ) — each accretion front (Idea 4) is a shock: gas it passes is heated and then cools. Same-pixel
    `textureLoad(dataTextureC)`, only on the walls (onWall) and only for the front's blue history (b dominant); held =
    C·(0.95, 0.90, 0.82) per frame (blue fades first → the wake cools to a dim amber-violet) and merged with max() in display
    space, so a still pixel can never brighten (C == now → 0.9·now < now), zero C does nothing, and a lead gate drops
    history much brighter than this frame (foreign picture after a slot switch).
 7. Intracluster-medium X-ray halo — around each rich knot a smooth β-model glow 1/(1+(r/rc)²)^1 (r = F3−F1, the knot distance
    the shader already has) in soft X-ray false colour (violet-pink), weighted by the knot's matter; diffuse, unlike the sharp
    knot core. Bass inflates rc a little.
§12 rows: none (domain-native). FORBID: generic trails, spring cursor, IQ palette, ripple rings.
A PACKING: ACES display RGBA (unchanged); C read back as display colour.
RESCUES: none.

## fractal-image-surf
FRAME GRAPH: single pass, image input (photo displaced by Julia/Mandelbrot/Burning Ship escape fields). A = writeTexture =
ACES display RGBA, alpha = source coverage thickened by density/foam. Depth = input depth + relief. HEAD never reads C
(header says "nothing reads C"). No chain.
HEAD render (256², defaults): mostly calm interior lake over the photo with faint ripple rings; breaking surf/foam on the right
edge where the set boundary is. meanL 0.641, no NaN; T0=600 loud fine.
IDENTITY: the photo surfs a morphing escape-time fractal: swell crests roll in, break into foam/spray on the escape lip, lake inside.
KEEP VERBATIM: all 8 header ideas, the three iterations, the swell function, params roles, A packing.
ADD:
 9. Foam lace (THE READ) — whitewater left behind a breaking crest lingers on the water and decays as a lacy residue. Same-pixel
    `textureLoad(dataTextureC)`, only on the exterior near the lip (lip weight, not the lake), only bright, low-saturation
    (foam-white) history; held = C·0.92 (slight blue-grey tint as bubbles pop), max() in display space (static pixels never
    lift), lead gate against foreign C.
 10. Surf sets — real swell arrives in groups: an envelope travelling at the deep-water group velocity c/2 (half the crest phase
    speed) modulates the swell amplitude, so sets of bigger crests alternate with lulls. Applied to the blended wave after swell();
    mean amplitude ≈ HEAD.
§12 rows: none. FORBID: generic trails over the photo, ripple rings (lake rings exist), spring.
A PACKING: ACES display RGBA (unchanged); C read back as display colour (foam history only).
RESCUES: none found (per-frame grain hash is ±0.02 intended film grain).
