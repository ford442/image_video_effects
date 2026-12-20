# Idea Card: gen-audiovisual-mandelbulb-raymarcher (fractals round, 2026-12-14)

Batch: Claude (Sonnet 5.5), seventh round (the fractals). Card written with the edit.

```
SHADER: gen-audiovisual-mandelbulb-raymarcher
IDENTITY (one sentence): a power-morphing Mandelbulb raymarched with orbit-trap spectra, escape strata, DE shadow and AO, halo, light shafts and audio ring traps,
  orbited by the cursor, with click shock rings and an HDR trail.
KEEP VERBATIM: the seven Ideas in the header, the DE and its march, the escape-count strata and their contours, the soft shadow, AO and shaft probes, the three ring
  traps, the HDR trail chain (A = HDR, ACES on writeTexture only), the four saved params, the semantic alpha.
ADD (3 native ideas on the bulb as an object, none adds a DE call):
  5. Crevice embers: where the lobes close in (low ambient occlusion) the surface glows like cooling lava, pulsing at a constant rate along the orbit trap, swelling with bass.
  6. Pointer lantern: the pointer's own camera ray met with the bounding sphere (r = 1.5) puts a point light just off the bulb under the cursor; it lights the lobes
     (diffuse + a soft highlight) from where you point and flares while held.
  7. Strata wave: a band of light travels outward through the escape-time shells at a constant rate, in the shells' own hue steps.
FORBID: a second pass, new buffers, changing the saved params, new DE calls (the shadow, AO and shaft probes are the cost), moving the bulb or the camera rig.
A PACKING: unchanged. A = HDR scene colour after the trail blend.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The cursor bloom sat at the mirror image of the pointer (uv01.y is up on screen, the pointer y is top-down).
  2. The click shock rings sat at the mirror image of the click (ripple y is top-down).
  3. A pointer that has left the canvas parks at (-1,-1) and spun the orbit camera over the top (yaw -9.4 rad, pitch +2.4 rad); it is the centre now, with the bloom off.
  4. Depth was written near = 1 with a miss = 0; the app's depth is 0 = near, 1 = far.
CHECKED, not changed: the spring (inert by the file's own note); the time terms (constant rates; bass is a bounded push); the HDR history (no ACES compounding); the
  sliders (all four live, raw 0..1).
```
