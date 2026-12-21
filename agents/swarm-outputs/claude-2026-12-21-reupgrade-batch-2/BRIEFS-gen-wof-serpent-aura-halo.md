# Idea Card: gen-wof-serpent-aura-halo (2026-12-21, written before the WGSL edit)

HEAD render (SwiftShader, 384 px, 90 frames to t = 6, defaults, guard off, light bass): meanL 0.347, nan 0, no validation error. The black-lace dancer stands in a gold / rose / violet halo, a cyan strand and a magenta strand coil around her, silhouette backlight rim visible, porch lamp at the left. Healthy. §3b check: `atan2` seam hidden by `fract` (K = 3, integer); drift is `t * rate + bounded push`; no `pow` of negatives; distance field relaxes from exact C loads. RESCUES: none.

```
SHADER: gen-wof-serpent-aura-halo
IDENTITY (one sentence): the whole figure (near depth or dark shapes, else a porch dancer) wrapped in a distance-field halo with flame tongues, two scaled serpents braiding around it, a thin backlight rim, and a drop that tightens the coil, rears the heads and bursts a halo shell.
KEEP VERBATIM: 4 saved params and roles (Aura Size, Serpents, Threshold, Face Guard 0 = off); chamfer distance field in A (r = distance, g = body, state texels (0,0) and (1,0) with their packing and init marker); halo gold -> rose -> violet with flame tongues; two braided strands, over / under, scales, eyes; rim backlight; drop envelope (click, bass onset, 10 s build-hit-settle) and the shell; `_wof.wgsl` face guard (default off, `emis * fg`, source never tone-mapped); procedural dancer and porch fallback; ACES scheme; depth; alpha.
MECHANISM INTERROGATION:
  tactic 2 (physics one step further): an ionized trail does not vanish when the thing that made it moves on; it recombines over a second or two, white-hot first, then back to the strand's own colour. HEAD serpents leave nothing behind. A solar corona is the outermost layer of a halo and shows radial streamers that lengthen on an eruption.
  tactic 6 (history the shader owns): A holds (distance, body, 0, 0) per texel and reads C exactly; b and a are free, so a wake needs no new texture or state texel.
  tactic 7 (direction): the strands already carry an angle `phi` around the body, so a counter-rotating thread is `phi` with the opposite phase sign; `dropLastHit()` (the _wof doc's own "snakes rear toward the click") gives an aim.
ADD (4 native ideas):
  1. Counter-rotating scale filaments: two thin neon threads wrap the halo against the strands' direction, each a dashed chain of scale-lights whose radial path undulates five times per lap (integer, no seam). Scales with the Serpents slider; threads pass under the top strand.
  2. Ionized afterglow wake: each strand deposits its cover into A.b / A.a (strand A / B), decayed `exp(-dt / 1.4 s)` from exact C, and the wake renders only where the strand no longer is, white-hot while bright and relaxing to the strand colour. Heads that rear on the drop leave a visible echo.
  3. Strike arc: a click (or a held pointer while the guard is off) sends a serpent from the body centre toward that point, a tapered jagged-edged body with scale chevrons and a gold fang eye at the tip; it extends over 0.2 s and relaxes with the click envelope. Hidden under the body, so it leaves the outline.
  4. Drop corona: on the drop, radial streamers (seamless angular noise: noise on the circle cos / sin) shoot out of the halo and lengthen with the envelope, a faint hint on the build.
FORBID on this file: edge crawl along inner edges (gen-laser-snake-edge-crawl's job), new params, changing the face guard, tone-mapping the source, extraBuffer state, ghost chains / Cauchy (saturated), anything inside the guard ellipse.
A PACKING: raw state, never tone-mapped. r = distance in px (0 inside), g = body mask, **b = wake of strand A, a = wake of strand B (0..1; were 0)**. Texels (0,0) and (1,0) keep the existing four-channel state and carry no wake and no distance. writeTexture unchanged in form (source + ACES(added) - ACES(source)).
PARAMS: no new params (zoom_params.xyzw all saved). 1 and 2 scale with Serpents, 3 needs a click or a hold, 4 rides the drop envelope. Face guard exactness is re-measured, not assumed.
```
