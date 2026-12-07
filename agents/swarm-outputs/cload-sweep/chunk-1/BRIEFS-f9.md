# BRIEFS — fork f9 (opus/cload-sweep-1)

## gen-singularity-forge-blackbody
FRAME GRAPH: single pass. A = ACES display RGB (toneMapACES(col*1.5)) + alpha (exposure + 0.45·|col| + 0.12), identical to
writeTexture. Depth = pass-through of readDepthTexture (not geometry; HEAD kept). HEAD never reads C. No nextShader / multipass
(grep: only its own JSON). Camera orbits at 0.025·Time-Dilation rad/s → consecutive frames nearly identical.
HEAD render (256², defaults, flipped): black shadow, thin white photon ring, white-hot → red disk, faint jet; t=600 + loud same. OK.
IDENTITY: blackbody-hot accretion disk around a black shadow with photon ring, lensed far-side arc and cooling jet knots.
KEEP VERBATIM: all 4 header ideas (hotspots, jet knots, lensed arc, Keplerian lanes), both rescues, march, params roles, A packing.
ADD:
 5. Synchrotron-cooling jet afterglow (THE READ) — knots in a relativistic jet are electrons that cool by synchrotron losses, the
    high-energy (blue) end first, so a passing knot leaves a reddening wake. Exact `textureLoad(dataTextureC, pixel, 0)`, display
    space, per-channel lag (0.93, 0.84, 0.70), held only inside this frame's jet column mask (beam) as `max(now, held)` → static
    jet base unchanged (held < now), zero C = no-op, foreign C confined to the jet column and decays geometrically. §12.9 I
    per-channel lag (1 row).
 6. Doppler-boosted photon ring — the ring's light comes from gas orbiting with the disk; the approaching side is beamed brighter
    (δ³, the EHT crescent). Ring brightness × (1+β·cosφ)³ with β from the orbital velocity at the ray's closest approach vs the
    line of sight; mean kept ~1. Domain-native, no §12 row.
FORBID: full-frame trails, spring/ripple overlays, IQ palettes.
A PACKING: ACES display RGBA (unchanged); C read back as display colour.
RESCUES: none found (nan 0, meanL 0.079, t=600 loud stable).
§12.1: subject = AGN jet + Kerr-ish shadow; temporal physics = synchrotron cooling; asymmetry = relativistic beaming.

## gen-radiant-quantum-crystalline-forge
FRAME GRAPH: single pass. A = ACES display RGB + semantic alpha (hit 0.4 + fresnel + fog + spark coverage), identical to
writeTexture. Depth = 1 - dO/MAX_DIST on hit (near = 1, HEAD convention kept). HEAD never reads C. No chain (grep).
Camera dollies slowly (cos(t·0.5)); strike every ~4.5 s throws a spark fan (Idea 7).
HEAD render: teal/orange crystal mass of beads over violet void; t=600 smaller pinker mass; OK, nan 0.
IDENTITY: fractal crystal mass in a void forge, hammer strikes with heat fronts and spall sparks.
KEEP VERBATIM: all 8 header ideas + R1–R5 rescues, params roles, A packing.
ADD:
 9. Cooling spall streaks (THE READ) — hot scale glows after it has flown on: last frame's picture inside the spall sphere is held
    with blackbody per-channel lag (0.90, 0.80, 0.62: blue goes first, red embers linger), only where C is incandescent-warm
    (r ≥ g ≥ b-ish) and within this blow's spall reach and envelope; `max(now, held)` in display space. Static crystal untouched
    (held < now), zero C = no-op, foreign C rejected by the warm-hue gate + geometric decay. §12.9 I per-channel lag.
10. Temper-colour bands behind the strike front — the struck surface, as the heat front passes and the metal cools, runs through the
    oxide temper chart (straw → bronze → purple → blue) in bands behind the front, on crystal hits only, fading with the blow
    envelope. Domain-native (smithing), no §12 row.
FORBID: generic trails over the whole mass, ripple rings, IQ palette.
A PACKING: ACES display RGBA (unchanged).
RESCUES: none found.
