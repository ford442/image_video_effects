# BRIEFS — chunk 14 fork f1 (chromatographic-separation, neon-flashlight)

## Frame graph (both files)
- Single pass, no nextShader chain, not in multipassRegistry, nothing else reads C in this slot (grep at 51cabea).
- HEAD A = writeTexture = ACES display RGBA (alpha = HEAD composite alpha; depth passed through to writeDepthTexture, 0 = near).
- NEW: writeTexture unchanged in layout (ACES display RGBA + HEAD alpha + depth); A becomes pure STATE (nothing else reads A):
  chromatographic-separation A = (heldWet, 0, 0, -244 - 0.99*fract(t/8)) band (-245,-244];
  neon-flashlight A = (charge, 0, 0, -245 - 0.99*fract(t/8)) band (-246,-245].
- No extraBuffer use in either HEAD (no spring race possible; HEAD twice with moving pointer = 0.0 % diff for neon-flashlight).

## Idea cards
### chromatographic-separation
- C read — **drying wet band** (C domain, "drying", 6 uses): the meniscus wets a short plateau just behind the travelling
  solvent front (wider than one 10 fps step); C holds the wetness; real-time decay exp(-dt/0.7 s); only the deficit
  (held − now) darkens/cools the display after ACES (≤ 0.3 mix toward (0.80,0.86,0.94)). Moves on its own at defaults
  (the front travels at 0.116 UV/s), no colour history → a still photo cannot smear.
- Other — **coffee-ring tide mark**: solute piles up where the drying film edge recedes: a thin darker line where the
  held deficit crosses ≈0.1.
- Gate: textureLoad only where fract(solvent − uv.y) < 0.4 (where damp paper can exist).
### neon-flashlight
- C read — **glow-in-the-dark charge** (light-painting phosphor): beam-lit edges, specular catch, ribs and click fronts
  charge a phosphor coat held in C; decays exp(-dt/0.5 s); only the afterglow deficit (charge − current excitation) is added
  after ACES (gain 0.45). Still pointer → no deficit (motion/click-driven read; HEAD's own movers — ribs 0.11 rad/s, sweep
  0.04 UV/s — are too slow to show a tail; honest at defaults).
- Other — **phosphor decay hue**: fresh afterglow green (0.45,1,0.55), the dim tail drifts to blue (0.2,0.45,1).
- Formula admission: no SATURATED rows used (idea-usage: drying 6, wet-edge 12); both domain-native.
§12.1: subject = paper chromatography / a flashlight on phosphorescent-coated edges; both temporal ideas are the physical
memory of the medium (wet paper, charged phosphor), not image blur.
(Note: written alongside the first WGSL draft rather than strictly before it.)
