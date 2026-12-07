# BRIEFS — fork f1 (opus/cload-sweep-1)

## gen-aethereal-ferrofluid-chrono-core
FRAME GRAPH: single pass, generative. A = ACES display RGB, a = coverage on hit (1 − 0.25·fresnel) / seam halo (≤0.6) on miss —
identical to writeTexture. Depth near = 1 (HEAD convention, kept). HEAD never reads C. No chain (grep: only its own JSON).
HEAD render (256², 40 fr, defaults): meanL 0.268, nan 0; spiked black sphere, cyan seams, amber strike droplet flying out left.
IDENTITY: black ferrofluid sphere spiked into Rosensweig needles, a 12-tick clock ring whose lit tick strikes and pinches off a droplet.
KEEP VERBATIM: all 10 header ideas, march, clock/hand/droplet timing, params roles (Viscosity/Spike Density/Magnetic/Bio), A packing.
ADD:
 11. Strike-ember trail (THE READ) — the pinched-off droplet carries the hour's amber heat and flies out and back once per hour; a
     hot bead moving through the frame leaves a cooling ember streak. `prev = textureLoad(dataTextureC, coord, 0)`; only amber-hued
     history (r > g > b, warm chroma gate) is held: `out = max(display, prev.rgb·(0.84, 0.70, 0.52))` (blue/green cool first →
     red-shifts as it fades). Display space (A is ACES display). gain < 1 per channel → bounded; zero C → no-op; another effect's
     picture only survives if amber and decays ×0.84/frame.
 12. Magnetic remanence — when the escapement hand snaps to the next hour the needles under the previous hour do not drop at once:
     a decaying second lobe exp(−3·hourProgress) toward the previous hand keeps them standing (viscous Néel/Brownian relaxation of
     the fluid). Stateless (from the clock), one extra dot/pow in map().
FORBID: full-frame trails over the sphere, spring cursor, ripple rings, IQ palette.
§12.1: (1) subject = magnetised fluid + clock: relaxation and hot strike are its own physics; (2) the strike already exists;
(3) the needles already respond to the hand lobe; (6) timing from the clock state, no new state. No §12.2 row (domain-native);
§12.9 I per-channel lag as the decay form (row not saturated).
A PACKING: ACES display RGBA (unchanged), C now read (amber history only).
RESCUES: none found (HEAD render clean, T0=600 checked below).

## fabric-zipper
FRAME GRAPH: single pass, image-input (interactive-mouse, no flip). A = writeTexture = ACES display RGB + material transmission
alpha (fabric 0.65–0.92, seam 0.95, metal 0.98, opening mix→~0.95+). Depth = pass-through of readDepthTexture. HEAD never reads C.
No chain. HEAD render (SRC=img, mouse 0.5,0.5): meanL 0.259; navy twill, V opening above the slider, brass chain, swinging tab.
IDENTITY: a woven cover unzipped by the pointer to reveal the image.
KEEP VERBATIM: all 8 header ideas, opening geometry, params roles (Teeth Density/Opening Spread/Weave Frequency/Jaggedness), alpha.
ADD:
 9. Crushed-nap track (THE READ) — the slider's throat presses the cloth's pile flat as it rides over the tape; flattened nap reflects
    more (lighter, cool sheen) and recovers over ~0.3 s. The lift is stored as an equal grey add in display space and decoded from C
    exactly: `lift = clamp(min3(C.rgb − cur.rgb) − ε, 0, LMAX)` (a grey add is the only thing that raises all three channels
    equally), valid only where C alpha is in the fabric range and on cloth (not teeth/slider/tab/opening). New lift =
    max(press under the slider throat now, lift·0.9). Still slider → only a thin pressed rim; moving slider → a fading pale track.
    A still photo stays sharp (history only on the cloth layer, only the lift term). zero C → no lift; foreign C → gated and ×0.9.
 10. Frayed weft whiskers — the opening is a cut through woven cloth: short loose weft ends stick out from each rolled lip into the
    gap (hashed per thread, length grows with the opening), lit like the threads, casting nothing; they sit over the revealed image.
FORBID: generic trails over the image, ripples, spring cursor.
§12.1: textile physics (pile crush/recovery, frayed cut edge) are the subject's own. No §12 row.
A PACKING: display RGBA (post-ACES + transmission alpha), unchanged; C now read (lift decode only).
RESCUES: none found.

## Revision during implementation (recorded, not silent)
- fabric-zipper Idea 9 crushed-nap track was implemented and REJECTED: the twill slides with the pointer (flapX = dx − …, dx follows
  mouse x) and the bunching folds move with the slider, so "C − current" is never an exact lift decode — first try lightened 44 % of
  the cloth; with a tint/alpha signature it was safe but the track was killed exactly where it should show. Replaced by
  **9. Shutter drag on the moving hardware (THE READ)**: where C held metal (alpha 0.98 is only written for metal) and this pixel is no
  longer metal, inside the slider+tab reach, keep 45 % of C for one frame. Ghost is written with the pixel's own alpha, so it never
  re-triggers (no build-up; foreign C shows ≤ 1 frame in the reach only). Display space.
- ferrofluid Idea 11: a copy-decay ember (C·k) was invisible (the bead is cream after ACES, so k·C < current); final form keeps the
  warm history's LUMA ×0.9 and shows it in ember amber only where brighter than now, gated to this hour's flight line (ray–segment
  distance) so a foreign warm C (SEEDC amber) cannot latch.
