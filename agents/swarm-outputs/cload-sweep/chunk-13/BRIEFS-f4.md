# BRIEFS — chunk 13, fork f4 (thermal-vision, sim-volumetric-fake)

## Frame graph
- thermal-vision: single pass. A = ACES display RGBA (same as writeTexture), read by nothing. alpha = heat/iso coverage mix
  (base.a*0.4 + heat*0.4 + iso*0.2 + bass*0.05, ≥0.1); depth = input depth + heat*0.04. No chain (grep: only tag mentions in
  thermal-vision-blackbody / predator-camouflage `features`; not in multipassRegistry; no nextShader).
- sim-volumetric-fake: single pass. A = ACES display RGBA, read by nothing. alpha = (0.55 + |rays|*0.8 + treble*0.1)*src.a;
  depth passthrough. No chain.
- New A (both): pure STATE — (held scalar, 0, 0, tag+clock). writeTexture colour/alpha/depth semantics unchanged.

## thermal-vision — band (-231,-230], tag a = -230 - 0.99*fract(t/8)
Idea Card 3 — "bolometer thermal lag" (C read, §12.9 I native persistence)
- Subject: an uncooled microbolometer pixel is a tiny thermal mass; its temperature follows the scene with a first-order
  time constant, so moving hot objects leave a fading warm smear and newly exposed cool regions read warm for a moment.
- Form: per-texel `textureLoad(dataTextureC, pixel, 0)`; A.r = displayed heat scalar (0..1 bounded STATE, not colour).
  heatShown = heat + (prevHeat - heat) * exp(-dt/0.12 s) * 0.85, valid only in band and 0 < dt <= 0.5 s, else heat.
  heatShown drives the palette, isotherms and hotspot (same path as HEAD's heat) — a bounded state lag before the palette,
  not colour history (cf. film-cross-process dye lag).
- Still photo: heat static → heatShown == heat (only the slow sensor-noise drift is lagged): no smear.
Idea Card 4 — "spot-meter reticle"
- FLIR cameras overlay a centre-spot crosshair; here it follows the pointer. Thin cross + open box, ~11 px, ink chosen
  black/white against the local heat. Default picture: small (expect < 1% px).
§12.1: read is conditional — shows on moving content / bass changes, ~0 on a still photo at defaults.

## sim-volumetric-fake — band (-232,-231], tag a = -231 - 0.99*fract(t/8)
Idea Card 5 — "mote glint persistence" (C read)
- Subject: HEAD's dust motes re-roll every frame (hash includes time*noiseSpeed after the floor), so they strobe as
  white noise. Real motes tumbling through a shaft glint and fade. Hold the mote light per texel:
  held = max(now, prev * exp(-dt/0.15 s)) (tag + dt <= 0.5 s validity), draw only (held - now) * 0.35 in warm sun colour,
  added after ACES on writeTexture only. Shows at defaults (motes always re-roll).
§12.1: emissive layer only (motes), never the photo → a still photo cannot smear.
Formula admission: no SATURATED family used (no fresnel / beer-lambert additions; HEAD's Beer-Lambert untouched).
