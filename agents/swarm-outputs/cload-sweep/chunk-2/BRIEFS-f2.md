# BRIEFS — fork f2 (opus/cload-sweep-2)

## hyb-chromatic-circuit
FRAME GRAPH: single pass, image input. A = ACES display RGB (identical to writeTexture), alpha = src.a + trace/packet/pad/pour/chip
coverage (≈1 on an opaque photo). Depth = source depth + packet/relief bumps. HEAD never reads C. `grep -rn hyb-chromatic-circuit
shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON: no chain.
HEAD render (256², SRC=img, defaults 0.35/0.4/0.3/0.75): healthy PCB over the photo, meanL 0.559, no NaN.
SHADER: hyb-chromatic-circuit
IDENTITY: a neon hex-lattice PCB (traces, via pads, packets, ground pour, chip caps) laid over the photo with chromatic split.
KEEP VERBATIM: all 7 header ideas, lattice/net logic, packet clock, params roles (Grid Scale / Trace Width / Chroma Spread / Effect Mix).
ADD:
 8. RC discharge tail (THE READ) — a trace is a transmission line with capacitance: after a packet passes, the line's charge bleeds
    off through the termination, so the copper behind the packet keeps a fading glow. Same-pixel exact
    `textureLoad(dataTextureC, coord, 0)`; ONLY on copper (traceMask); the held quantity is C's luma excess over this frame
    (×0.88 per frame), re-tinted in this net's circuit colour, added in display space (after ACES). Static traces: C == now → no
    excess → nothing (a still photo stays sharp, off-trace pixels never read history). Zero C → nothing. Lead gate: an excess
    above ~0.3 luma is not a packet tail (foreign picture after a slot switch) → dropped at once.
 9. Thermal-relief spokes — ground-net vias (about one pad in three) are tied into the ground pour by four short copper spokes
    across the clearance gap at 45°, as on every real board (thermal relief so the pad can be soldered). Drawn in the pour's
    copper-green with the lip highlight, only where the spoke does not run into a trace.
FORBID: generic full-frame trails over the photo, spring cursor, ripple rings, IQ palette.
A PACKING: ACES display RGBA (unchanged); C read back as the same display colour (trace pixels only).
§12.1: (1) subject = PCB / signal integrity; (2) what moves = packets → their wake on a capacitive line is the native temporal idea;
(3) what a board has that this one lacks = thermal relief spokes; (6) PCB physics not optics. Formula rows: none (domain-native).
RESCUES: none found (HEAD render healthy).

## gen-chrono-kinetic-fractal-engine
FRAME GRAPH: single pass, generative, 3-channel raymarch (one march per RGB channel). A = ACES display RGB (= writeTexture),
alpha = 0.04 + coverage + escapement glow. Depth = 1 − t/MAX_DIST (near = 1, HEAD convention). HEAD never reads C. No chain.
HEAD render (256², defaults 1/0.5/1/1, tEnd 6): iridescent clockwork shards, meanL 0.505.
DEFECT FOUND ON HEAD (not rescued, open call): at t ≈ 3.9–4.05 s the forward-flying camera passes through geometry and the
whole frame goes one flat pink (stdL 0.012, meanL 0.68) for ~0.15 s — a full-frame pop. Fixing it means changing the camera path
/ SDF; outside this sweep's scope. Renders use tEnd 6 to avoid judging that instant.
SHADER: gen-chrono-kinetic-fractal-engine
IDENTITY: an endlessly repeating 4D clockwork of toothed tori and octahedra flown through, with escapement sparks, rubies, hairsprings.
KEEP VERBATIM: all 8 header ideas, map(), 3-channel march, params roles (Complexity / Warp Strength / Iridescence / Kinetic Speed).
ADD:
 9. Pallet-strike afterglow (THE READ) — every pallet-and-tooth contact throws an amber escapement flash; hot steel at the contact
    keeps glowing a moment and cools red. Same-pixel exact `textureLoad(dataTextureC, coord, 0)`, only warm amber history
    (r > g > b, r − b > 0.15) is held, per-channel lag ×(0.90, 0.78, 0.55) (§12.9 I per-channel lag) and merged with max() after
    ACES. Lead gate: history > ~0.35 luma above now is dropped (foreign C). The flat-pink camera-inside pop is not warm, so it
    is never held.
10. Perlage on the plates — watch movements finish their plates with overlapping circular graining; the lit faces of the
    gears/octahedra get a fine perlage that modulates the diffuse term ±15 %, computed from the hit point (object-locked,
    so it moves with the metal, no screen-space overlay).
FORBID: generic trails, spring cursor, ripples, IQ palette swap (palette is HEAD's).
A PACKING: ACES display RGBA (unchanged); C read back as display colour.
§12.1: (1) subject = clockwork escapement; (2) moving parts = escapement contacts (already flash) → afterglow of struck steel;
(3) what real movements have that this lacks = perlage finish. Formula rows: §12.9 I per-channel lag (not saturated).
RESCUES: none applied (see defect above → open call).
