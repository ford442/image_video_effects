# BRIEFS — fork f3 (opus/cload-sweep-2)

## tensor-flow-sculpting
FRAME GRAPH: single pass, image input (SRC=img). writeTexture = ACES display RGB, alpha = source alpha raised by warp
magnitude. A = raw field (lam_pos, lam_neg, |warp|, 1.0) — HEAD documented, no reader (nothing chains: grep finds only
tensor-flow-morphological listing helper functions borrowed from this file, not a pass). Depth out = input depth.
HEAD render: still photo is warped only around depth discontinuities (the two discs: dented rings), stress tint faint.
IDENTITY: depth treated as a strain tensor that warps the photo like clay; edges kept crisp by Laplacian restore.
KEEP VERBATIM: coherence-steered tensor noise; depth-edge-aware detail restoration; eigen decomposition; params roles.
ADD:
 1. Viscoplastic creep (THE READ) — clay does not spring back: when the strain field releases (flow noise, bass pulse,
    a click ripple passing), the dent creeps back over a few frames instead of snapping. A now stores the WARP FIELD the
    image was sampled with: A = (warp.x, warp.y, |warp|, 1). C = exact textureLoad at the pixel; history is accepted only
    if it is self-consistent (C.w == 1 and C.z == |C.xy| to 1e-4, |C.xy| <= 0.25) — zero C / another effect's colour
    picture fail that test. Loading follows instantly; only the part of the previous warp LARGER than now is held
    (yield), k = 0.9/frame toward the current target (bounded, converges). Still photo + still depth → target constant →
    held == target → identical to HEAD apart from the stored packing. Field-space read, never colour.
 2. Craze whitening — polymers under tensile stress craze: fine pale micro-cracks run perpendicular to the principal
    tensile direction (along vec_neg), spaced along vec_pos, broken into short dashes by noise; only where lam_pos is
    tensile and coherent. Pale lift (stress-whitening), Strain Scale drives it.
FORBID: colour trails, generic ripples, IQ palettes.
A PACKING: CHANGED field meaning (documented): (warp.x, warp.y, |warp|, validity 1). HEAD's (lam_pos, lam_neg) had no reader.
RESCUES: none found. Note uv = gid/res without +0.5 (§3b 8) — HEAD sampling, left (half-texel shift; changing it moves
every pixel).

## spec-quaternion-julia
FRAME GRAPH: single pass, generative category (samples readTexture for the background at 0.3x). writeTexture = ACES
display + dither, alpha = 1 on hits / brightness on background. A = raw HDR colour (pre-ACES), "no reader". Depth out =
input depth. No chain (grep).
IDENTITY: raymarched 4-D quaternion Julia set, the 3-D cut sliding through w, IQ orbit-trap palette, shells around it.
KEEP VERBATIM: all header ideas (slice drift, cone shadow, equipotential shells, DE AO, axis trap, neighbouring-slice ghost).
ADD:
 1. Chronophotographic slice echo (THE READ) — the 3-D body is one cut of a 4-D set sliding through w; where a lobe has
    just retreated (this pixel misses the body now but hit it last frame), the previous cut lingers as a fading echo,
    like Marey's chronophotographs of a moving figure. A keeps raw HDR colour (same space as col: no ACES compounding);
    A.a now carries a marker: −h (h = hit-ness, 1 on hits, decayed on echoes) instead of alpha, so C.a < 0 means "our
    body/echo"; zero C (a = 0) and any foreign picture (a ≥ 0) are ignored. Echo = C.rgb·0.86, h·0.86 per frame, cut at
    h < 0.05; max() with the background, never brighter than its source → bounded.
 2. Fourth-dimension contour lines — on the body surface, the DE of the slice w0 + 0.06 says how far the next cut's surface
    is: thin contour lines at equal steps of it are the w-topography (where the body will swell or recede as the slice
    slides). One extra DE per hit pixel.
FORBID: generic trails, new palettes, ripples.
A PACKING: raw HDR colour in A.rgb (as HEAD); A.a = −hit-ness marker (was alpha, no reader). writeTexture unchanged semantics.
RESCUES: none found (HEAD render healthy, NaN 0, T0=600 fine).
Formula admission: no §12 rows (both ideas domain-native).
