# BRIEFS — fork D (sonnet/batch-59)

## gen-showcase-crystalline-pulse

```
SHADER: gen-showcase-crystalline-pulse
IDENTITY: a dark field of drifting voronoi crystals (5–7 facet pyramids) swept by a phonon front that
  flashes 6-spot Laue stars, with a faint diamond-lattice pulse, vignette and short temporal trails.
KEEP VERBATIM: voronoi site lattice + chaos fbm drift; per-cell facet count and pyramid shading;
  phonon wavefront sweep along k=(1,0.7); Laue glints; diamond overlay; palette; edge ring; vignette;
  chromatic offset; the 0.25 / 0.96 temporal blend; 4 params and roles (density → grid scale,
  shard → crystal size + spot radius, edge glow → ring/ridge/Laue gain, chaos → drift warp).
ADD (3):
  1. Euhedral habit — the crystal silhouette is the n-gon whose faces ARE the existing pyramid facets
     (support function r·cos(θ−θ_face)/cos(π/n)), so a crystal has straight faces and corners; the
     existing radius (shard) and growth pulse size it; the edge ring becomes the polygonal table facet
     and the same Edge Glow lights the real rim.
  2. Oscillatory growth zoning — nested face-parallel bands (tourmaline/quartz zoning) in the habit
     metric, walking outward with the existing growth phase; zone number shifts the palette slightly.
  3. Longitudinal phonon strain — the existing wavefront displaces lattice sampling along k (odd
     profile x·exp(−x²)), so crystals compress as the front passes instead of only lighting up.
FORBID: springs, ripples, new palette, new feedback system, bloom overlay.
A PACKING: ACES display RGBA history (display-referred, before the audio gain); C read exact.
```

Interrogation (§12.1):
- T1 deepen kernel: F1 voronoi distance gives only round discs; the next-better approximation of a crystal
  is its habit polygon → idea 1.
- T2 physics one step on: crystals grow in zones (composition oscillates) → idea 2; an acoustic phonon is a
  displacement wave, not a light → idea 3.
- T3 promote intermediate: `nFacets`, `sectorF` already give the facet frame (idea 1); `growth` already a phase
  (idea 2); `frontPhase` already the wave coordinate (idea 3).
- T6 history: colour history already owned; no new state.
Formula admission: no §12.2 row claimed (all three are domain-native). 

HEAD rescues (prove on HEAD): (R1) history read with a filtering sampler at the pixel CORNER → drifts half a
pixel diagonally per frame = the "pill" smears; (R2) ACES display history blended into pre-ACES colour and
tone-mapped again (×audio gain) → loop gain ≈ 1 near 0.3, grey never decays, 60 Hz picture fills solid grey;
(R3) held pointer mirrored vertically (generative present); (R4) phase = time × audio (front + diamond pulse)
teleports at late time; (R5) facet light azimuth unrelated to the facet's real sector (random per cell).

## gen-quantum-resonance-lattice

```
SHADER: gen-quantum-resonance-lattice
IDENTITY: forward flight through a cubic lattice of octahedral nodes with RGB-split rays, travelling wave
  displacement, phonon breathing, node probability glow and nodal blobs.
KEEP VERBATIM: octahedron SDF, spacing/amp/speed/chaos mappings (including their ×2.5/×3/×5 scales), wave +
  audio bob + dislocation + chaos rotation, 3-channel dispersion march (100 steps, 0.8 relaxation), camera
  path, halo bands, nodal sheets, interference, phonon crest, probability cloud, gravity well when held.
ADD (2):
  1. Face eigenstates — each triangular face carries the exact Dirichlet eigenmodes of the equilateral
     triangle (Lamé: ψ_n = Σ sin(2πn·b_i), b = |q|/|q|₁ barycentrics), a two-level superposition n,n+1
     whose |Ψ|² beats at ΔE ∝ (2n+1); quantum number from node parity; faded with distance (no aliasing).
  2. Edge persistent currents — the 12 edges are the three square loops (one q component = 0); a charge
     packet circulates each loop, direction by node parity, phase locked to the node's phonon.
FORBID: new palette, new primitive, bloom pass, springs.
A PACKING: ACES display RGBA (unchanged; C not read).
```

Interrogation:
- T1: node surfaces are flat shaded; the next level for a "quantum node" is its bound-state pattern → idea 1.
- T2: a closed conducting loop in a quantum system carries a persistent current → idea 2.
- T3: `q` (node frame) is computed in map() and thrown away; barycentrics and edge proximity come from it free.
- T6: no history used; none added.
Formula admission: no §12.2 row claimed (both domain-native; §12.2D rows not needed).

HEAD rescues: (R1) wave offset up to ±9 in a 4.25 cell with domain repetition → nodes clipped / vanish
(amp slider top half goes mostly black, flat cuts, debris) → re-wrap the node's y cell after the column wave
(same node positions, exact SDF); (R2) halo/colour anchored to the unshifted lattice site, not the node;
(R3) held gravity well mirrored vertically and not under the cursor; (R4) halo beat/split phase = time × audio.
Also: depth reuses the centre-channel march (HEAD marched a 4th time) to pay for the new work.
