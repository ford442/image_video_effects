# Idea Card: gen-neural-fractal (fractals round, 2026-12-14)

Batch: Claude (Sonnet 5.5), seventh round (the fractals). Card written with the edit.

```
SHADER: gen-neural-fractal
IDENTITY (one sentence): a Julia-style orbit through sigmoid / tanh / swish "layers" (the activation changes every 10 iterations), drawn as a pale pastel field with
  dendrite arbors, firing glow, inhibitory rings, Ranvier nodes, boutons and a Hebbian memory.
KEEP VERBATIM: the six Ideas in the header, the neuralLayer loop and its traps, multiTrapColor and its OkLab / blackbody mix, the dendrite / growth-cone model, the
  Hebbian C memory, the vignette and ACES, the four saved params (all raw 0..1, all live), alpha and depth.
ADD (3 native ideas; the field is pale, so they are ink and tint, not additive light, which would vanish into it):
  5. Activation-layer tint: the layer that grew a dendrite is (dendIter / 10) % 4, so the dendrite takes that activation function's hue: sigmoid warm, tanh cool,
     swish green, the sigmoid / tanh mix rose (multiplicative, up to 55 % of the dendrite weight).
  6. Golgi stain: a few neuron territories (soft discs over a 2.2-per-unit grid, 30 % picked) take up the silver stain, their dendrites and soma inked sepia-black
     against the pale field; a new few every 14 s, crossfaded; applied after the Hebbian step so the memory cannot lift the ink.
  7. Backprop sweep: a front runs from the output layer back to the input layer over the populated branch orders (0.75 to 0.05) every 9 s; pixels under it take a deep
     indigo flash, strongest on the dendrites.
FORBID: a second pass, new buffers, changing the saved params, extra iterations in the orbit loop, brightening the field.
A PACKING: unchanged. A = ACES display RGBA.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The pointer's domain pull sat at the mirror image of the pointer: the file's comment says "Mouse Y-flip: screen-top = +Y/up" but no flip was done (uv.y is up, the
     pointer y is top-down).
  2. The click's stimulus ring sat at the mirror image of the click (ripple y is top-down).
CHECKED, not changed: the "Fresnel" rim (pow(1 + n.z, 3) is centre-hot, the sign is inverted; fixing the sign moves the mean luma by about 1 % (0.719 to 0.727; switching the rim off moves it by 5 %), so it is left); Color Cycling x time
  (colorT = t * speed / 0.55 jumps the palette phase when the slider moves at a large t; a rate slider with no phase buffer to hold it); the Hebbian ACES re-feed (bounded:
  it lifts a dark pixel by about 8 %); the idle pointer at the centre (a permanent soft lens at the centre).
```
