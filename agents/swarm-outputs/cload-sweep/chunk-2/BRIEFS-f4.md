# BRIEFS — fork f4 (opus/cload-sweep-2)

## crystal-illuminator (interactive-mouse, image input)
FRAME GRAPH: single pass. A = ACES display RGB (= writeTexture), a = transmission alpha clamped [0.2, 1.0] (1.0 only on a
flashing facet). HEAD never reads C. Depth = pass-through of the input depth. No chain (grep: own JSON only).
HEAD render (256², defaults, SRC=img): healthy faceted-gem picture, meanL 0.395, no NaN. Facet sites drift slowly (sin(t·0.5)).
IDENTITY: a Voronoi gemstone surface over the photo, lit by the pointer lamp, refracting/dispersing the image.
KEEP VERBATIM: all 8 header ideas, params roles (size / IOR quartz→diamond / lamp power / purity), alpha = transmission.
ADD:
 9. Phosphorescence after the lamp (THE READ) — diamonds (and many quartz/fluorite stones) phosphoresce: after strong light is
    removed the stone keeps glowing faintly blue for a while. Exact `textureLoad(dataTextureC, coord)`; luma that C held above
    this frame (×0.93/frame) re-emits as a blue glow (deficit form: cannot change a static pixel, cannot darken), stronger
    toward diamond. Shows where the lamp has just left (pointer moves), where a bass hit dimmed the pool, and where drifting
    glints moved. Validity: C counts only if C.a is an alpha this shader writes (0.15 < a < 0.995): zero C (a=0) and an opaque
    foreign picture (a=1) are rejected outright; residual capped (no runaway). Display space (A is ACES display).
10. Birefringent doubling — quartz and sapphire are doubly refracting: the transmitted photo splits into an ordinary and an
    extraordinary image along each facet's optic axis (one hashed axis per cell); diamond is cubic → no doubling, so the IOR
    slider fades it out toward diamond. One extra texture tap.
FORBID: generic trails over the photo, spring/ripple overlays, IQ palettes.
FORMULA: none from §12 tables (domain-native gemmology). Per-channel/held-glow is §12.9 I in spirit (not counted).
A PACKING: ACES display RGBA (unchanged); C read back as display colour + its alpha as validity.
RESCUES: none (HEAD render healthy).

## gen-sentient-holographic-neuro-lace-matrix (generative)
FRAME GRAPH: single pass. A = ACES display RGB, a = max(fogged lace coverage, node glow, step glow) — on a lace hit a = 1 − fog
< 1. HEAD never reads C. Depth = t/MAX_DIST (0 = near, app convention). No chain.
HEAD render: healthy teal gyroid channel, gold bead strands faint, meanL 0.223. Camera dollies along z at 0.5·GrowthSpeed u/s.
IDENTITY: flight down a teal holographic gyroid lace with conduction beads, scan line, held-pointer neuron bloom.
KEEP VERBATIM: all 11 header ideas, march, param roles.
ADD:
 12. Hebbian potentiation trace (THE READ) — "cells that fire together wire together": strands a conduction bead has just
     crossed stay potentiated for a moment, glowing gold after the bead has hopped on. Exact textureLoad of C at the hit point
     reprojected into last frame's camera (dolly only, 60 fps step assumed), clamped. Only bead light counts (its red channel:
     the teal lace carries almost no red), re-emitted as bead gold (deficit form, ×0.9/frame). Validity: C.a must be a lace
     coverage this shader writes on hits (0.02 < a < 0.995; foreign opaque a = 1 and zero C rejected). Display space.
 13. Rainbow-hologram highlights — in a Benton rainbow hologram the reconstructed colour depends on the eye's vertical angle:
     the lace's specular glints are split into a spectral colour by vertical view direction + surface tilt (wavelength → RGB
     by three Gaussian bumps, not a cosine palette). Rides the Specular slider.
FORBID: generic trails, spring, ripple rings, IQ palette.
FORMULA: none (domain-native). A PACKING: unchanged. RESCUES: none.

## Revision after implementation
- **crystal-illuminator:** the history is lamp excitation in A.a as -7-E (window -9.1..-6.99). It is no longer colour with an alpha gate; see NOTES-f4.md.
- **neuro-lace:** the history is bead excitation in A.a as -12-E (window -14.1..-11.99). It is no longer red-channel keyed. A luma-ratio disocclusion gate was added.
