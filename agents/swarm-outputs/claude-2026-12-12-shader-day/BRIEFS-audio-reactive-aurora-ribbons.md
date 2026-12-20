# Idea Card: gen-audio-reactive-aurora-ribbons (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), third round of single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-audio-reactive-aurora-ribbons
IDENTITY (one sentence): 3-7 sinusoidal aurora curtains warped by fbm, with a razor lower border, altitude emission colour and fold
  limb-brightening, trailing through a temporal history on a near-black polar sky.
KEEP VERBATIM: the three Ideas in the header (asymmetric curtain profile, altitude emission colour, fold limb-brightening), the
  exact-texel trail read, the raw-HDR A packing, ACES on writeTexture only, the four saved params and their defaults.
ADD (3 native ideas):
  4. Auroral rays: the field-aligned striations of a rayed band. Each curtain's body above its border is broken into vertical rays
     (a noise along the arc, drifting slowly, flickering at a constant rate); the border itself stays solid. Mean-preserving, so
     the curtains keep their brightness. Expressed in the altitude coordinate (-dy), so the rays follow the field line.
  5. Starlight through the veil: the sky had no stars. A sparse twinkling starfield, extinguished by curtain density (exp(-density)),
     so stars show in the dark gaps and fade behind bright curtains.
  6. Substorm surge: a click (the shader never read ripples) launches a bright westward-travelling surge, an expanding front of
     brightening (0.55 uv/s, 0.09 wide) that sweeps through every curtain, tinting the front toward the 557.7 nm green-white.
FORBID on this file: a second pass, new buffers, changing the saved params' meaning, anything that alters the default look at the
  saved defaults other than through the three ideas.
A PACKING: unchanged (raw HDR trail colour in RGB, bassEnv in A; ACES only on writeTexture).
RESCUES (kept apart from the ideas):
  R1. Ribbon Intensity was not an intensity. p1 only appears inside bass-gated amplitude and in a hue shift, so at silence its full
      range moves mean luminance 0.121 -> 0.128 (+6%) and with audio the mean luminance FALLS (0.287 -> 0.263) as it rises. Ribbon
      brightness now scales by 1 + (p1 - 0.55) * 0.9, exactly 1.0 at the saved default 0.55, so the default look is bit-identical.
CHECKED, not changed: pointer y (a pointer at screen-top 0.15 puts the luminance centroid at 0.465, 0.85 at 0.550: the curtains follow the
  pointer on screen), time x audio (mids only stretches x*freq, bass only amplitude), the pow bases (non-negative), the exact-texel trail read.
NOT TAKEN, noted for Noah: (a) the curtains are upside down in the app: ribbonField documents "uv.y is DOWN on screen", but generative
  presents row 0 at the screen bottom, so the razor border is on the TOP edge of each curtain and the red high-altitude emission and long
  fade hang below it. An orientation call, like alien-flora. The new rays and stars are expressed in the altitude coordinate / sky so
  they follow if it is flipped. (b) The pointer's x moves the curtain pattern opposite to the pointer (ruv.x = uv.x + 0.12 * m).
```
