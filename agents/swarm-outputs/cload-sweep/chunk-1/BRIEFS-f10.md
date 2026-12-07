# BRIEFS — fork f10 (opus/cload-sweep-1)

## gen-biomechanical-hive-julia
FRAME GRAPH: single pass (grep: only its own JSON; not in multipassRegistry). A = writeTexture = ACES display RGB + semantic
alpha (0.75 wall, 0.55–0.95 core/veins, 1.0 fog). Depth = t/100 (0 = near, correct). HEAD never reads C. Camera flies +z at
2 u/s down the cell axis, yaw/pitch from the pointer.
HEAD render (192², t=1..9, T0=600): hex chitin tunnel, a magenta/blue/green Julia core floating ahead, rib bands on the walls;
t≈1 and t≈4 the camera is passing an end cap (dark frame, near-clip rescue of 11-30 keeps it non-flat). meanL ~0.11, stdL ~0.1.
IDENTITY: hex chitin hive tunnel with a living quaternion-Julia core in every cell, pulsing bioluminescence.
KEEP VERBATIM: all 5 header ideas (orbit-trap veins, step AO, core bioluminescence, peristaltic rings, membrane translucency),
march + near clip, params roles (density/pulse/biomass/morph), A packing, depth.
ADD:
 6. Luciferin afterglow (THE READ) — bioluminescence flashes rise fast and fade slowly (luciferin oxidation outlasts the
    trigger). The previous frame is fetched at the REPROJECTED texel: the hit point is projected into last frame's camera
    (camera was 2·(1/60) u behind on z, same yaw/pitch), so the tunnel walls register and do not smear; only what changed
    (the core's pulse dimming, morphing veins) leaves a glow. `textureLoad(dataTextureC, clamp(prevPix), 0)`; only HOT history
    counts (smoothstep on C luma 0.18..0.5), and it is re-tinted in the cell's own core hue (chroma from coreHue, brightness from
    C) so a foreign effect's colour in C (slot switch) can never latch; out = max(now, held), held luma = 0.95·C luma, applied only on core-surface pixels (mat 2) → bounded,
    gain < 1; display space (after ACES). Zero C → no-op.
 7. Haemolymph feed lines — glowing sap pulses run along the rib grooves of the chitin inward toward each cell's core (the
    hive feeding its organisms): a groove mask from the rib phase the map already uses × an inward-travelling pulse train in
    |local_p.z|; amber mixed with the core hue; AO- and fog-weighted. Constant rate (no time×slider).
Formula admission: none needed (domain-native; §12.9 I neighbourhood/chroma rows not claimed). No SATURATED rows.
FORBID: generic full-frame trails, spring cursor, ripple rings, IQ palette swaps.
A PACKING: ACES display RGBA (now read back as C, display space).
RESCUES: none.

## spec-cooperative-edge-linking (image-input: reads readTexture → SRC=img)
FRAME GRAPH: single pass. A = DIAGNOSTIC FIELD (gradMag, chainId/256, isEdge = kept edge, alpha), NOT colour; writeTexture is the
picture (passthrough photo + chain overlays; ACES only where hot). Depth = source depth passthrough. HEAD never reads C; nothing
else reads this A (no chain).
HEAD render (SRC=img 256², defaults): photo with the two disc contours drawn as rainbow chains; alpha 0.3 + edges.
IDENTITY: Canny-like edge detection + workgroup union-find chains drawn over the photo.
KEEP VERBATIM: all 7 header ideas, union-find, hysteresis, colour modes, params, A diagnostic packing (fields unchanged).
ADD:
 8. Event-camera contour events (THE READ) — a dynamic-vision sensor reports only CHANGES of contrast. C is last frame's
    diagnostic field: `prev = textureLoad(dataTextureC, gid, 0)` → prev.x = last gradMag, prev.z = was-edge. An ON event (kept
    edge now that was not an edge, and gradMag rose by > 0.25·threshold) flashes warm; an OFF event (was an edge, is not now, and
    gradMag fell) leaves a cool ghost where the contour just was. Motion mask by construction: a still photo produces no events
    and stays exactly HEAD. Reads fields as fields (no colour reinterpretation); A packing unchanged so no feedback loop, no
    runaway; zero/foreign C → events for ONE frame at most.
 9. Junction nodes — Idea 4 marks open ends (8-neighbour count 1); the other topological feature of a linked contour is where it
    branches: strong interior edge pixels with ≥ 3 linked neighbours (T/Y junctions, crossings) get a small node in the
    complementary chain hue (treble-pulsed like the terminals).
Formula admission: §12.9 I "motion mask from history" (not saturated); junctions domain-native.
FORBID: full-frame history blend (would smear the photo), spring, ripples.
A PACKING: diagnostic field (gradMag, chainId/256, isEdge, alpha) unchanged; C read as that field.
RESCUES: none.
