# Idea Card: gen-hoarfrost-dla (2026-12-21, written before the WGSL edit)

HEAD render (256 px, 60 frames to t = 6, defaults, silent): meanL 0.421 stand-in / 0.546 over the synthetic photo, nan 0, no validation error. Silver bristle bands on the twig, wire and seed head; picture stays sharp. §3b check: `normalize(vec2(dx,dy))` never zero (centre skipped); nucleation `normalize(nrm + wind·0.8 + jitter)` can in principle hit zero only on an exact cancel (measure-zero); tip glint `sin(t·3 + hash)` is per-pixel, not full-frame. RESCUES: none.

```
SHADER: gen-hoarfrost-dla
IDENTITY (one sentence): short silver rime needles nucleate on the picture's edges and grow outward a pixel at a time, leaning into the wind with rare 35° spurs, furring the outlines with a bristle band while the picture stays sharp.
KEEP VERBATIM: 4 saved params and roles (Growth, Needle Length, Wind, Edge Threshold); ballistic needle extension, spur rule, shielded edge nucleation; breath melt while held; click gust of nuclei; silver facet shading, fresh brightening, tip glint; garden fallback; A packing (ice, angle, length left, freeze time).
MECHANISM INTERROGATION:
  tactic 2 (the real thing): rime leans into wind that eddies around obstacles; ice needles are hexagonal prisms that disperse light they are back-lit by (the 22° halo physics); a sharp gust or warm burst sublimates rime straight to vapour, and new rime nucleates behind it.
  tactic 3: the wind vector is already fed to nucleation; the needle angle `state.y` is already known per pixel.
  tactic 6: A.w (freeze time) is unused on clear pixels — it can carry a sublimation time there.
ADD (3 native ideas):
  1. Pointer gust steering — the hovering (not held) pointer is a local fan: within ~0.25 of it the wind bends to blow radially away from the pointer (`mix(wind, radial, falloff)`), so needles nucleating near it lean away from the cursor; moving the pointer along an edge combs the rime. Only nucleation direction changes (needles are ballistic), so existing rime keeps its lean.
  2. Prismatic ice-needle backlight scatter — needles in front of bright picture areas (local backlight from the 3×3 luma already sampled, plus the fallback moon) split light by their angle to the light direction: hue from a smooth spectral ramp over `dot(needleDir, toLight)` (prism minimum deviation), weighted by backlight brightness and needle freshness. Dark backgrounds stay silver.
  3. Click sublimation burst — a click sends an expanding ring (radius → ~0.16 in ~0.45 s) that sublimates rime frozen before the click (state cleared, A.w = sublimation time), leaving a glittering vapour mist that fades over ~1.2 s; the existing gust nuclei (stamped after the click) survive the ring and regrow the cleared patch.
FORBID on this file: springs / extraBuffer state, ripple shockwave displacement of the picture, IQ palettes, vapour-DLA fronds (that is frost-fern), new params, changing needle growth rules.
A PACKING: (ice 0|1, needle angle, length left px, freeze time on ice | sublimation time on cleared pixels | 0) — A.w meaning extended for clear pixels only.
PARAMS: no new params. 1 rides pointer hover, 2 is ambient but only where needles sit in front of bright areas, 3 rides clicks.
```
