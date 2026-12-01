# BRIEFS — fork C (opus/batch-40)

HEAD renders (384², defaults): boids meanL 0.165 @120f / 0.134 @600f — mostly green resource meadow with sparse faint
flock blobs (biomass ≈0.09). cyber meanL 0.425 — scene + circular reveal of tissue, scan beam.
Neither reads plasmaBuffer. Checklist pass on HEAD: no NaN, ACES on display only, A raw fields read back as fields (consistent),
sentinel corner handled, ripples `.w` unused, no extraBuffer use, alpha semantic. No rescues planned.

```
SHADER: boids-rgba-ecosystem
IDENTITY: two flocking species (cyan flockers, pink predators) advecting over a green resource meadow with purple toxin.
KEEP VERBATIM: 3x3 flocking/separation, semi-Lagrangian advection, eco dynamics, Ideas 1-2 (evasion/interception;
  wing-flash & wake), mouse nurture, ripple seeding, slider roles.
ADD:
  3. Murmuration agitation wave — when a predator is near (4 wider taps of s2 at r=5px) flocker density shows dark
     travelling bands perpendicular to its heading (birds banking edge-on), the classic starling "agitation wave".
     AUDIO: plasmaBuffer[0].x (bass) raises panic (bounded clamp) so the whole flock ripples on the beat; amplitude only,
     phase uses fixed rate (no time*audio).
  4. Grazed-meadow relief — the resource field is lit as a heightfield (gradient from the 3x3 taps already loaded), so
     foraging furrows / depleted trails around the flocks read as dug-in terrain.
FORBID: spring cursor, ripple rings, IQ palette, changing the sim dynamics.
A PACKING: raw (s1, s2, resourceVal, toxin) unchanged.
```
§12.1: T1 kernel — nothing better needed for 3x3 flock; T2 physics — real murmurations propagate dark agitation waves away
from a falcon (Idea 3); T3 promote intermediate — resource gradient (`resGrad` family, n[].b) thrown away for display → relief
(Idea 4); T6 history — fields are read back; relief reads existing C taps, no packing change.
Formula admission: none from §12.2 (both domain-native).

```
SHADER: cyber-organic-ecosystem
IDENTITY: a scanner beam and cursor lens reveal a living RGBA tissue ecosystem under the image, with grid rim + veins.
KEEP VERBATIM: scan geometry, reveal mask, 9-pt Laplacian, eco dynamics, Ideas 1-3, grid rim, slider roles.
ADD:
  4. Phosphor afterglow trail — the scan beam leaves a decaying reveal behind it (exponential in wrapped distance behind
     scanPos), like CRT/flying-spot scanner persistence. AUDIO: bass lengthens/brightens the afterglow (bounded).
  5. Quantised sensor readout — inside the beam + afterglow the tissue is shown as the scanner's digitised readout:
     posterised levels + every-other-row raster (gid.y parity, not fract(uv*res)). AUDIO: treble adds readout levels'
     quantisation coarseness flicker? -> no: treble only raises raster contrast (bounded).
FORBID: new palette, sim changes, generic ripples.
A PACKING: raw (s1, s2, resourceLevel, toxin) unchanged.
```
§12.1: T1 — 9-pt Laplacian already isotropic; T2 — a real flying-spot scanner has phosphor persistence (Idea 4);
T3 — `scanDist` promoted to a signed behind-beam distance; T6 — C stays fields; afterglow is stateless (formula of
scanPos), so no packing change. Formula admission: none from §12.2.
