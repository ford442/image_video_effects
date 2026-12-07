# BRIEFS — chunk 8, fork f10

## neon-contour-interactive (band (-143,-142])
Frame graph: A held a diagnostic (isEdge, glowStrength, proximity, alpha); nothing else reads it, and the file is not in multipassRegistry or a nextShader chain. Display is ACES. Alpha is semantic emissive alpha; depth is source depth plus a lift on tubes.
- **Idea 6, de-ionization afterglow (C read):** a neon tube that dims (a failing starter cell, a passing pulse crest, a contour the cursor stops striking) keeps a brief, redder glow as the gas de-ionizes.
  - A.rgb = held display colour; A.a = -142 - 0.99·fract(t/8), a band tag plus the frame clock.
  - held = max(now, C·exp(-dt/0.12)), valid only when dt ≤ 0.5 s.
  - The deficit is tinted (0.85, 0.5, 0.32) and added after ACES.
- **Idea 7, unlit tube glass:** contours just under the strike threshold are faint cool-grey glass.
- §12.1: it is subject-native (gas discharge physics), bounded (gain < 1, exponential decay), and validity-gated.

## gen-harmonic-ferrofluid-kinetics (band (-144,-143])
Frame graph: A = ACES display RGBA, which nothing else reads; standalone. Generative mode flips y (already handled for the pointer).
- **Idea 6, viscous mound relaxation (C read):**
  - Texel (0,0) holds the mound state (strength, x, z, tag+clock).
  - The mound rises with τ 0.12 s, slumps with τ 0.6 s, and follows a dragged pointer with τ 0.2 s.
  - A fresh press starts at the pointer.
  - Every thread reads that one texel; only thread (0,0) writes it.
- **Idea 7, flux-concentrated spikes:** spikes near the mound are taller and sharper, by an exponent of +0.8 and amplitude ×1.7 at the centre.
