# Idea Card: gen-fireworks-smoke-bloom (fireworks re-upgrade, 2026-12-14)

Batch: Claude, the four fireworks re-upgrades Noah asked for. Written before the WGSL edit.

```
SHADER: gen-fireworks-smoke-bloom
IDENTITY (one sentence): smoky fireworks where soft volumetric puffs gather around bursts and
  a feedback bloom haloes the brightest light.
KEEP VERBATIM: buoyancy, burst-lit smoke, vortex-ring cap, smoke extinction, entrainment
  billows, flash-facing silver lining, mouse peony, the four saved params, ACES display.
ADD (2 native ideas, both about smoke, the identity of this file):
  5. Rising-shell smoke columns: the mortar's fuse smokes on the way up, leaving a column that
     widens, sways and thins with the time since the shell passed each height. The climbing
     shell lights the fresh smoke just under it; the burst flash lights the top of the column
     in the shell colour.
  6. Smoke-scattered bloom: each pixel sums the smoke it holds this frame. Where there is
     smoke the feedback bloom reaches further (an eight-tap ring 2 to 6 px out, rotated per
     pixel against banding) with a slightly warmer cast; in clear sky it stays HEAD's tight
     five-tap glow. The blend keeps the same total gain, so the feedback loop runs no hotter.
FORBID on this file: new sliders, sharper sparks, any increase of feedback gain.
A PACKING: unchanged, ACES display RGBA.
RESCUES (kept apart from the ideas):
  R1. sparkPos put each star at o + v * exp(-drag t): every star sat at full radius on the
      first frame of a burst, then shrank back. Stars now travel out and slow down.
```
