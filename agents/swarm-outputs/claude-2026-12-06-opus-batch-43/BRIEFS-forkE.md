# BRIEFS — fork E

## Frame graphs (verified at 64e0ff34; `grep -rn <id> shader_definitions` hits only the own JSON — no chain/multipass)
- gen-quantum-mycelial-neural-web: A = writeTexture = ACES display RGB (clamped 0..1) + semantic alpha (hit: 0.55 + emission terms;
  miss: glow coverage 0.02..0.62). Depth = 1 - t/max_d on hit, else passthrough of readDepth. C unused at HEAD.
- gen-sentient-quantum-chrono-leviathan-moth: A = writeTexture = ACES display RGB + alpha 0.8..1.0 (scene coverage). Depth = 1 - t/20
  on hit else 0. C unused at HEAD.
- C = previous frame's A of the same slot = DISPLAY colour. All history mixing below is done after ACES, in display space, with a
  max(cur, k*prev) peak-hold, k < 1 per channel => bounded by max(cur, prev) <= 1, geometric decay, zero C => cur exactly (no
  fade-in), foreign picture after a slot switch decays by k^n and is gated (below) so it cannot latch. Alpha stays HEAD's.

## Idea cards
### neural-web
1. **GCaMP afterglow (C read)** — calcium-indicator fluorescence outlives the action potential: where a spike / flare / calcium
   front lit a fibre, the fibre keeps glowing and fades over ~0.3 s, green lingering longest (per-channel lag, §12.9 I row).
   Exact textureLoad(dataTextureC, coord). Gated to fibre hits (no background smear) and to history that is brighter than now
   (static texels: prev≈cur ⇒ no change).
2. **Saltatory conduction** — the central (myelinated) axons carry the spike node to node: the spike phase is quantised to Nodes of
   Ranvier spaced along the axon, so the glow leaps between bright node rings instead of sliding. Hyphae (unmyelinated) keep the
   continuous spike. With idea 1 each hop leaves a fading stepped trail.
§12.1: (1) subject = living neural tissue → indicator decay and myelin nodes are what a neuroscientist sees; (2) reuses spike /
axial / web fields already computed; (3) no generic trail: gated, coloured by the indicator; (6) cost = 1 textureLoad + a few ALU.
Formula rows: §12.9 I per-channel lag (1 row).

### leviathan-moth
1. **Cooling plasma embers (C read)** — shed quantum dust does not vanish: last frame's picture is re-read two texels toward the
   moth's fore (exact textureLoad at a clamped offset coord), so hot sparks stream aft (toward +z, the wake) and cool through
   the blackbody (blue decays first, then green: per-channel lag), gated to bright history over non-body texels.
2. **Thoracic pile** (replaced "compound eyes": the head faces away from the fixed camera, so eyes were invisible at defaults) —
   moths are furry: the thorax top wears fine hair-scales laid along the body axis, cream tips over the dark armour; shading only.
   (Card 1 revised after render: embers also carried over open space at own coord, so bright wing edges that moved on cool there;
   plume-only version moved ~0.5% and wing-overlay version smeared the speckle — both rejected.)
Rescue candidate: `flapAt` uses sin(time * (4 + audio*10)) — an absolute time*audioRate phase jump (checklist 6). Fix:
sin(time*4 + audio*1.5) keeps the default (audio=0) picture bit-identical.
