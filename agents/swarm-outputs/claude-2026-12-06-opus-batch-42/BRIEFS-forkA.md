# BRIEFS — fork A (opus/batch-42)

## gen-hyperdimensional-bismuth-lattice
FRAME GRAPH: single pass. A = ACES display RGB + alpha (0 void; 0.4–0.7 bath; 0.58–1 crystal; 0.92 beads), identical to writeTexture.
HEAD never reads C. Depth = 1 - t/MAX_DIST (near=1, HEAD convention kept). No nextShader / multipass (grep: only own JSON).
Camera orbits slowly (0.22·t·(0.5+1.5·speed) rad/s) → consecutive frames nearly identical, but a same-pixel history blend would smear.
IDENTITY: iridescent folded hopper bismuth crystal hanging over its molten bath.
KEEP VERBATIM: all 12 header ideas, fold map, orbit camera, params roles (Complexity/Iridescence/Twist/Speed), A packing.
ADD:
 13. Heat shimmer over the melt (THE READ) — the bath is ~270 °C molten metal; the air column above it refracts. Pixels whose
     hit point sits low over the bath (or the bath itself) re-read last frame's picture through a rising, height-faded
     screen-space wobble: `prev = textureLoad(C, coord + shimmer)`, mixed in display space with gain ≤ 0.35 × prev.a weight
     (zero-C start = no effect; slot switch decays geometrically). Bass (hotter bath, already brightens crucible) strengthens it.
 14. Seed pull-rod — a hopper crystal is pulled from the melt on a rod: a thin vertical steel rod rises from the crystal top out of
     frame, lit by the key light and orange melt-light from below; occluded by the crystal via the scene t.
FORBID: generic full-frame trails, spring cursor, ripple rings (drip rings already native), IQ palette swaps.
A PACKING: ACES display RGBA (unchanged).
RESCUES: none found on HEAD render (nan 0, meanL 0.273).

## gen-auroral-ferrofluid-monolith
FRAME GRAPH: single pass, static camera. A = ACES + pow(1/2.2) display RGB (HEAD's in-shader gamma kept, noted open call
from 11-28), alpha = max(pillar/drop coverage, aurora opacity, bg glow·4). Depth near=1. HEAD never reads C. No chain.
IDENTITY: chrome ferrofluid pillar with spikes inside a volumetric aurora sheath.
KEEP VERBATIM: all 11 header ideas, march, aurora volume, params roles.
ADD:
 12. Oxygen-red afterglow (THE READ) — the 630 nm [OI] line has a ~110 s radiative lifetime vs 0.7 s for 557.7 green, so a
     breakup band leaves a red ember where it passed. Per-channel lag: `prev = textureLoad(C, coord, 0)`, held as
     `max(col, prev.rgb * vec3(0.965, 0.80, 0.86))` only inside the aurora (weight = aurOpacity, × (1 - solid coverage)),
     display space, gain < 1 → bounded; zero C → no-op.
 13. Pulsating-aurora patches — diffuse patches in the curtains that switch on/off on their own slow quasi-periods (6–14 s,
     smooth, < 0.2 Hz: no strobe), per hashed patch cell in the volume march; mids lifts the "on" level.
FORBID: generic trails over the pillar, spring/ripple overlays.
A PACKING: ACES display RGBA (with HEAD's gamma), unchanged.
RESCUES: none found.
