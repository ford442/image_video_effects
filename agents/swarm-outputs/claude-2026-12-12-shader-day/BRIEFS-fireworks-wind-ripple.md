# Idea Card: gen-fireworks-wind-ripple (fireworks re-upgrade, 2026-12-14)

Batch: Claude, the four fireworks re-upgrades Noah asked for. Written before the WGSL edit.

```
SHADER: gen-fireworks-wind-ripple
IDENTITY (one sentence): fireworks on a fast, turning wind, with comet tails and advected
  trails, where clicks set off shock-front barrages that refract the sky.
KEEP VERBATIM: altitude shear, leeward streaks, gust bands, ripple shock refraction, crosswind
  eddy roll, compression/rarefaction shock doublet, mouse shell, the four saved params,
  ACES display.
ADD (2 native ideas):
  5. Shock-lit sparks: the refraction loop already finds each click's front; its distance now
     also gives a flare mask, so the stars a front sweeps across flare white-hot for a moment
     (scaled by Ripple Sensitivity).
  6. Wind-bent fuse ribbons: each climbing shell sheds a ribbon of flickering embers. Each
     height was laid when the shell passed it and has drifted downwind since (with the
     existing altitude shear), so the column bows with the wind and fades.
FORBID on this file: new sliders, a palette change.
A PACKING: ACES display RGBA; the advected trail is screen-blended after tone mapping.
RESCUES (kept apart from the ideas):
  R1. Trails added last frame's display colour back into the HDR sum before ACES
      (col + prevHist * trailLen). ACES's toe gives that loop a bright fixed point near 0.5,
      so the trails settled into a permanent grey fog over the whole sky (meanL 0.41 at the
      default). The history is now screen-blended in display space and fades each frame,
      so it can only clear to the night sky. Trail Length keeps its direction; its span is
      0.85 x HEAD's per-frame factor, since a display-space trail no longer loses light in
      the tone curve.
  R2. sparkPosWind put each star at full radius on the first frame (v * exp(-drag t)) and then
      pulled it back. Stars now fly out and slow down, to 0.8 of |v| (about HEAD's average
      radius over a burst).
```
