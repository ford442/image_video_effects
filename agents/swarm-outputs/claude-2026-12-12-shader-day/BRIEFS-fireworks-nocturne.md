# Idea Card: gen-fireworks-nocturne (fireworks re-upgrade, 2026-12-14)

Batch: Claude, the four fireworks re-upgrades Noah asked for. Written before the WGSL edit.

```
SHADER: gen-fireworks-nocturne
IDENTITY (one sentence): a calm, cinematic long-exposure fireworks display over a velvet night,
  with jewel and gold shells at different distances and lingering embers.
KEEP VERBATIM: muzzle flash, round/droop habits, aerial perspective, colour-changing stars,
  cooling ballistic wakes, delayed ember scintillation, mouse command shell, temporal glow,
  the four saved params, ACES display.
ADD (2 native ideas):
  1. River reflection under the display: below a waterline (uv.y = -0.36) the sky is a dark
     river. It mirrors last frame's display from dataTextureC with a slow horizontal ripple,
     three vertical taps smeared with distance below the line, a grazing-angle falloff and a
     faint mist line at the shore. Shells and the mouse shell are skipped below the line.
  2. Flash-lit night haze: the existing haze fbm becomes a field the burst flashes light up.
     Each burst adds a short-lived glow over a wide disc (wider for near shells), masked by
     where the haze is thick, in a warmed version of the shell colour.
FORBID on this file: new sliders, strobe, re-rolled per-frame noise.
A PACKING: unchanged, ACES display RGBA (A equals the display, as the fireworks regression
  spec expects).
RESCUES (kept apart from the ideas):
  R1. Tempo multiplied absolute time (time * tempo / cycle), so any move of the slider jumped
      every shell's phase by t * d(tempo): hundreds of cycles at t = 600. Shells now run on a
      fixed clock (HEAD's speed at the default) and Tempo sets how many shells fly, from about
      5 to 14, nine at the default, so the launch rate per Tempo value is the same as HEAD's.
  R2. The treble glitter re-rolled its hash with time * 12 every frame, so about 1 % of all
      pixels flickered white each frame and fed the trail history, leaving a salt-like veil.
      Glitter now sits in stable cells and twinkles smoothly, so the trail only gives each
      fixed cell a brief afterglow.
```
