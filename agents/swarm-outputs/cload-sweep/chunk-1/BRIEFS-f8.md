# BRIEFS — fork f8 (opus/cload-sweep-1)

Shared trick (both files): history state lives in A.a as a NEGATIVE value (A.a = −trace − 1e-4; A.rgb = the display
colour). C.a < 0 is the validity sentinel: zero C (first frame / resize) and another effect's C (alpha ≥ 0) both
read as trace = 0, so the read cannot latch onto a foreign picture and needs no fade-in. writeTexture (what the next
slot and the present see) keeps HEAD's alpha untouched; only A's alpha changes meaning. Nothing else reads A/C.

## neural-raymarcher-gabor
FRAME GRAPH: single pass, image input (readTexture + readDepthTexture). HEAD writes writeTexture = ACES display RGB,
alpha = dominant Gabor orientation magnitude; depth = marched layer depth. HEAD never writes dataTextureA ("A unused")
and never reads C. grep: only its own JSON; not in multipassRegistry / any graph.
IDENTITY: photo zoomed through 5 neural "layers", overlaid by a V1 Gabor bank (palette by orientation) with contour
spike trains and junction somata.
KEEP VERBATIM: Ideas 1–6 (quadrature energy, divisive normalisation, phase colouring, surround suppression, spike trains,
junction somata), the 5-layer march, all four params' roles, writeTexture alpha/depth.
ADD:
 7. Axonal calcium tail (THE READ) — a spike is followed by a slow calcium transient (GCaMP-style indicator): each
    dash of Idea 5 leaves a decaying trace behind it along its contour. trace = max(spikeNow, k·prevTrace) with
    prevTrace = −C.a from `textureLoad(dataTextureC, coord, 0)` (sentinel-validated), k = 0.86, × the same contour gate
    (coherence·drive) so it can only live on conducting lines; drawn in the spike's orientation tint, dimmer and
    cooler (calcium green-cyan shift). Static photo: spikes still travel (time-driven), the photo itself is never
    mixed with history → no smear. Bounded: trace ≤ 1, gain k < 1.
 8. Integrate-and-fire somata — the junction somata of Idea 6 integrate the calcium arriving on their contours:
    4 exact C taps (±5 px) average the incoming trace; a soma flashes brighter when a spike tail reaches it.
FORBID: full-frame history blend of the photo, generic trails, spring cursor, ripple rings, new palettes.
A PACKING (new): A.rgb = ACES display RGB (same as writeTexture), A.a = −(calcium trace) − 1e-4 (sentinel).
RESCUES: none found (HEAD render clean, nan 0, T0=600 + loud audio stable).
§12.1: subject = V1/axon; the temporal behaviour of a firing neuron (calcium transient, integration at soma) is its
own physiology — domain-native, no §12 row claimed (closest: §12.9 K "envelope in history", 1 file, not saturated).

## poincare-tile
FRAME GRAPH: single pass, image input. A = writeTexture = ACES display RGBA (alpha = boundary/ink/net coverage +0.12);
outside the disk alpha 0.4. Depth = sampled depth · edgeDarken. HEAD never reads C. Not in any chain (grep clean).
IDENTITY: photo tiled through a rotating/translating Poincaré disk with sector ink, cusps, equidistant rings, the true
{p,q} polygon net and fold-parity two-colouring.
KEEP VERBATIM: Ideas 1–6, the Möbius motion, param roles, writeTexture alpha/depth.
ADD:
 7. Isometry wake of the {p,q} net (THE READ) — the tiling moves by a continuous isometry (rotation + Möbius translation);
    the net's edges leave a short cooling afterimage along the isometry's own flow lines (circles about the rotation
    centre, crowding toward the rim exactly as hyperbolic motion slows there). wake = max(netNow, k·prevWake), prevWake
    from −C.a (sentinel), k = 0.88; drawn as a faint blue-grey ink under the live net (live net wins). Only net strands
    carry history; the photo/tiles are never blended with C.
 8. Tile-generation steps (Escher "Circle Limit" diminution) — each inversion generation (the Idea 5 fold count) is one
    value step deeper and a touch cooler, so the recursion toward the rim reads as discrete generations rather than one
    smooth edgeDarken ramp. Cheap (uses `folds`, already computed).
FORBID: full-frame trails of the tiled photo, generic ripple rings (HEAD ripples are its own), IQ palette.
A PACKING (new): A.rgb = ACES display RGB, A.a = −(net wake) − 1e-4 (sentinel); writeTexture alpha unchanged.
RESCUES: none found.
§12.1: wake = motion of the symmetry group made visible; generation steps = the tiling's own recursion depth.
Domain-native; no §12 row.
