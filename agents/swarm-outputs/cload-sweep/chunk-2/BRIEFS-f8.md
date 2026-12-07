# BRIEFS — fork f8 (opus/cload-sweep-2)

## gen-phyllotaxis-galaxy-spiral
FRAME GRAPH: single pass, generative. A = ACES display RGBA (same as writeTexture); alpha = star coverage + unresolved light +
echo/halo cover. Depth = brightest-star depth (near = 1 on stars, HEAD convention). HEAD never reads C. No chain
(`grep` shader_definitions: only own JSON; not in multipassRegistry). C = last frame's A in this slot.
HEAD render (256², defaults 0.5,0.5,0.3,0.5, 40 fr, t=4): healthy, meanL 0.043, no NaN.
IDENTITY: a golden-angle (sunflower) floret galaxy: Sersic bulge, spiral density-wave disk, dust lanes, HII knots, halo, light echoes.
KEEP VERBATIM: all 8 header ideas, floret layout, params roles (Spread/Size/Rotation/Wave), A packing, generative y-flip.
ADD:
 9. Supernova decline tail (THE READ) — a supernova rises in days and declines over months on the Ni-56 → Co-56 → Fe decay
    tail, reddening as it cools. The treble flares (Hubble "supernova candidate" florets) switch on/off with a hard step and the
    Idea-8 flashes decay fast; with the read, very hot history (white/blue-white, luma > ~0.35) is held as
    max(now, C·(0.80, 0.90, 0.96)-style per-channel lag toward red) — fetched where this disk point sat LAST frame (inverse of
    one frame of disk rotation, clamped textureLoad), so the tail co-rotates with the disk instead of smearing the frame.
    Display space (A is ACES). Gain < 1, max() never darkens, zero C adds nothing; a lead gate drops history far brighter
    than now and an alpha test drops a=1 foreign pictures beyond the galaxy (our background alpha is ~0).
 10. Stellar bar — most spiral galaxies are barred: a prolate bar of old yellow stars through the bulge, rotating at its own
    pattern speed (slower than the inner stars), with the two density-wave arms visibly hanging off its ends; Wave Density
    strengthens it, bass breathes it. Added to the unresolved starlight (Idea 1 family), so dust lanes still absorb it.
FORBID: generic trails of every star, ripple rings, IQ palette, spring.
§12.1: subject research (supernova light curves; barred spirals SB) — domain-native, no §12.2 row; §12.9 I per-channel lag is the
form of the decay (1 row). Formula admission: per-channel lag not saturated.
A PACKING: ACES display RGBA (unchanged); C read back as display colour.
RESCUES: none found (HEAD healthy; T0=600 checked).

## crystal-refraction
FRAME GRAPH: single pass, image input (interactive-mouse: stone follows the pointer). A = ACES display RGBA (HEAD writes the
same as writeTexture); alpha = transmittance/volumetric mix, girdle 0.6. Depth = pass-through of the source depth. HEAD never
reads C. crystal-mosaic.json only lists it as a related id (no chain); not in multipassRegistry.
HEAD render (256², defaults 0.5,0.4,0.5,0.5, SRC=img): healthy, meanL 0.425.
IDENTITY: a round brilliant-cut stone held over the photo under the pointer: table, kite/star/upper-girdle crown, fire, girdle.
KEEP VERBATIM: all header ideas (table, fire, spill, girdle, strike, crown, arrows, hearts, culet), params roles, A packing family.
ADD:
 9. Scintillation (THE READ) — gemology's third light-return term: sparkle that appears only when the stone, the light or the
    viewer MOVES. A holds the display colour before the glints; C (same pixel, exact textureLoad) is last frame's. A motion mask
    (§12.9 I) m = |cur − C| / (|cur| + |C| + ε) inside the crown lights pin-point glints on fixed sub-facet grain cells, so moving
    the stone over the photo (or a fire flash sweeping a facet) throws sparkle, and a still stone over a still photo throws none.
    Glints are additive in display space on writeTexture only; A stays glint-free, so they can never feed themselves.
    Zero / foreign C: reads as "everything moved" for one frame → the first-frame flash is limited by a cap and an alpha-validity
    test (C.a must be in this shader's alpha range on the stone) — measured.
 10. Pinpoint inclusions and a feather — natural stones carry tiny included crystals (pinpoints) and a fracture "feather":
    a handful of bright pin-points and one wispy, slightly reflective feather plane inside the crown, fixed to the stone
    (move with the pointer), refracted by the same facet displacement (sampled in the stone frame), dimmed by Crystal Thickness.
FORBID: ripple rings, generic trails, spring, screen-wide overlays outside the stone.
§12.1: subject research (GIA light performance: brightness/fire/scintillation; inclusion types) — domain-native; §12.9 I motion
mask (1 row).
A PACKING: A.rgb = ACES display colour before the scintillation glints (= writeTexture rgb minus glints), A.a = writeTexture alpha.
RESCUES: none found.
