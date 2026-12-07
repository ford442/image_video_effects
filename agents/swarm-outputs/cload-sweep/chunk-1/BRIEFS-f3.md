# BRIEFS — fork f3 (opus/cload-sweep-1)

## gen-photonic-crystal-brain
FRAME GRAPH: single pass. A = writeTexture = ACES display RGB after `applyGenerativePrimaryControls` (clamped 0..1),
alpha = 0.1 + coverage·0.6 + glowDensity·0.5. Depth = 1 - t/20 (near = 1, HEAD convention, open call from batch-42 list).
HEAD never reads C. `grep` shader_definitions / multipassRegistry: only its own JSON → no chain. C = last frame's A (display).
Camera flies forward along +z at 0.5 u/s (ro.z = -3 + 0.5·t) with a small wobble → the picture expands radially from the
centre every frame, so a same-pixel history blend would smear; any read must follow the flight.
HEAD render (256², 40 fr, defaults): meanL 0.098, rods lit in palette hues (magenta/yellow/cyan) on black, nan 0.
IDENTITY: an infinite lattice of glowing crystal neurons with travelling photon packets, Bragg colour, myelin bands.
KEEP VERBATIM: all 8 header ideas, lattice SDF, march, primary controls, params roles (Intensity/Speed/Scale/Mouse Influence).
ADD:
 9. Persistent-phosphor afterglow streaks (THE READ) — photonic-crystal glass is the classic host for long-persistence
    phosphors (SrAl2O4:Eu,Dy): light that leaves a spot keeps it glowing in the phosphor's own green-cyan line. Read
    `textureLoad(dataTextureC, prevCoord, 0)` at the flight-reprojected coordinate (prevCoord = centre + (coord - centre)·(1 -
    0.012), clamped: where this pixel's content was a frame ago as the camera flies in). Only the light that LEFT charges
    the phosphor: excitation = max(luma(prev) - luma(now), 0), gated smoothstep(0.04, 0.25) against noise; afterglow =
    phosphorGreen · excitation · 0.75, added in display space after the primary controls and clamped. A static or steady
    rod (prev ≈ now) gets nothing, so rods keep their palette colours; packets/avalanches leave green-cyan streaks.
    Loop gain luma(phosphorGreen)·0.75 ≈ 0.55 < 1 → geometric decay, bounded. Zero C → excitation 0 → no-op; a foreign C
    picture gives at most a 2–3 frame green ghost, never latches. (§12.9 I "motion mask from history" in spirit; not claimed.)
 10. Nodal regeneration flash — saltatory conduction regenerates the action potential at each node of Ranvier: when the
    packet leaps (the smoothstep part of its saltatory phase), the node gap it lands on flashes white-cyan for that leap.
    Uses the same per-rod hash/axis/phase as waveguideSpike (Idea 2/5) and the gap band of myelinBands; added after AO with
    the existing gap emission's depth falloff.
FORMULA: none from §12 (domain-native; §12.9 I "per-channel lag" not claimed). No SATURATED rows.
FORBID: full-frame trails, spring cursor, ripple rings (click shells already native), IQ palette swaps.
A PACKING: ACES display RGBA (unchanged; header updated: C now read as display colour).
RESCUES: none found (T0=600 + loud: nan 0, meanL 0.142).

## gen-crystalline-nebula-weaver-forge
FRAME GRAPH: single pass, static camera (ro = (0,0,-5)), KIFS crystal rotating at t·w·0.2. A = writeTexture = ACES display
RGB, alpha = coverage minus transmission (hit) / luma glow (background). Depth = 1 - t/20 on hits (near = 1). HEAD never
reads C. Only own JSON → no chain. C = last frame's A (display).
HEAD render: meanL 0.264, sphere of refracting crystals in a pink/blue nebula with bright core at centre, nan 0.
IDENTITY: KIFS crystal shell around a pulsing forge core inside an ionised nebula.
KEEP VERBATIM: all 8 header ideas (refraction, core, threads, Cauchy, fold sectors, step-AO, Strömgren, pressure front),
params roles, A packing.
ADD:
 9. Thermoluminescent afterglow (THE READ) — the pressure front (Idea 8) and each core beat heat and strain the crystals;
    real crystals store that energy in traps and release it as a slow violet-blue glow after the stimulus has gone
    (thermoluminescence). On crystal hits only (not core, not gas), read `textureLoad(dataTextureC, coord, 0)` (structure
    rotates only ~0.1 rad/s → same-pixel history is coherent); the light that LEFT this facet since last frame, transient =
    max(luma(prev) - luma(now), 0), is re-emitted as afterglow = tlColour · transient · 0.72, added in display space after
    ACES (clamped). Steady facets (prev ≈ now) are untouched; after each front passes and as each beat fades, facets keep a
    cooling violet glow; rotating lit facets leave short trailing embers. Loop gain luma(tlColour)·0.72 < 0.6 → bounded.
    Zero C → transient 0. Foreign C → decays within ~3 frames.
    (Replaced a first "outward light echo" plan on paper: reading history one step toward the core against the current pixel
    turns the steady radial brightness gradient into a permanent halo — not temporal.)
 10. Bok-globule dust silhouettes — cold dark globules and elephant-trunk lanes in front of the emission nebula absorb its
    glow: a 3-octave value-noise field (drifting very slowly, tied to the same slow rotation) attenuates the nebula + gas
    glow terms (not the crystals, not the core), strongest where the glow is brightest so they read as silhouettes.
FORMULA: none (domain-native: light echo and Bok globules are both nebula phenomena). No SATURATED rows.
FORBID: generic trails, spring/ripple overlays, palette swaps.
A PACKING: ACES display RGBA (unchanged; header updated: C now read).
RESCUES: none found (T0=600 + loud: nan 0, meanL 0.298).
