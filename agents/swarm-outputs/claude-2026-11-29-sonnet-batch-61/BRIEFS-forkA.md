# BRIEFS — fork A (sonnet/batch-61): radial-rgb, anamorphic-flare

Written before any WGSL edit.

## radial-rgb

SHADER: radial-rgb
IDENTITY (one sentence): the source photo seen through an uncorrected radial lens — barrel/pincushion, RGB split, smeared off-axis highlights and a heavy vignette.
KEEP VERBATIM: Brown k1/k2/k3 model; R/B k1 split; Cauchy lateral colour; anamorphic Y stretch; tangential astigmatism 3-tap; spectral tint; coma tails; audio pulse/sparkle/mids; depth composite; both vignettes + cat's-eye + edge mask; semantic alpha; held-pointer decentred axis; 4 params and roles.
INTERROGATION:
- tactic 1 (deepen the kernel): the kernel is a per-channel image-point map. It magnifies each wavelength differently but focuses all three on the same plane — a real uncorrected element does not.
- tactic 2 (physics one step further): the glass that splits colour also reflects: a back-element reflection throws a second image of bright sources, point-mirrored through the optical axis.
- tactic 3 (promote an intermediate): `baseColor` (sharp G-position sample) is the sharp reference a defocus delta can be measured against; `center` (the held, decentred axis) is the mirror point of a ghost.
- tactic 6 (history): C is not read; none added.
ADD (2):
  3. Longitudinal (axial) colour fringing — R and B come to focus off the sensor plane: add (small-disc mean − sharp) to R and B only. Field-independent, so it shows at the frame centre where lateral colour vanishes: magenta halo outside bright edges, green just inside. Radius and amount ride Dispersion. Domain-native (not a §12.2 row).
  4. Back-element ghost — §12.2F "Lens-flare ghosts": uv_g = c + (c − uv)·s, highlight-thresholded, coating-tinted, mirrored about the SAME (possibly decentred) axis, so dragging the lens moves the ghost opposite the pointer. Strength rides Dispersion.
FORMULA ADMISSION (idea 4): family = lighting/optical lens; consumes the existing axis and readTexture; deleting it leaves exactly this lens; the ghost alone is not this effect → additive.
FORBID: springs, ripples, new params, any change to the k-coefficients or vignette constants.
A PACKING: ACES display RGBA (unchanged; C not read).
RESCUE candidate: uv = gid/res (no +0.5) bilinear-averages 2x2 texels even at identity.

## anamorphic-flare

SHADER: anamorphic-flare
IDENTITY (one sentence): a cinematic horizontal blue anamorphic flare — streak, oval ghosts, glare, rays and starburst — hung on the pointer over the photo.
KEEP VERBATIM: pointer light position; threshold gate on the pointer luma; streak + blue-line ghost; per-channel extent; 2:1 oval ghosts; power-law glare; ray web; starburst; halo; audio gain; ACES on base+flare; alpha; 4 params and roles.
INTERROGATION:
- tactic 2: a cylinder element does not flare only under the cursor — EVERY bright source in frame drags a horizontal streak. That is the signature of the format.
- tactic 5 (device artifact): cylinder-element striae (fine parallel hairlines in the streak from the ground surface), lens dirt, mumps. Striae are the one that lives inside the existing streak.
- tactic 3: `lightSrc`/`highlightGate` read one pixel; the streak's per-channel extent `ext` and tint can be reused for scene sources.
- tactic 6: C not read; none added.
ADD (2):
  4. Scene-highlight streaks — horizontal gather of the photo's own highlights, same blue tint and red-short/blue-long extent as the pointer streak, length from Flare Width, amount from Intensity, source threshold from the Threshold slider (floor high enough that only real highlights qualify). Domain-native.
  5. Cylinder-element striae — the pointer streak splits into a bright core plus fainter parallel hairlines whose strength drifts slowly along x. Mean energy kept close to HEAD. Domain-native.
FORBID: springs, ripples, new params, IQ palette, extra ghost sets, changing the ray web.
A PACKING: ACES display RGBA (unchanged; C not read).
RESCUE candidate: uv = gid/res (no +0.5) softens the photo passthrough by a half texel.

## Amendment (after the cost gate; card above is as first written)

anamorphic-flare ADD 4 "scene-highlight streaks" was built and DROPPED: a horizontal gather needs 10-20
samples per pixel, 1.7x (10 taps, with visible dashes/grain) to 2.2x (20 taps) HEAD against a 1.3x cap.
Replaced by:
  4. Front-element dirt lit by the flare — static defocused oval motes (tall anamorphic bokeh shape) that
     light only where the veil around the source and the streak line reach them; ALU only.
     §12.1 tactic 5 (device artifact: dirt on the front element); consumes the existing light distance,
     streak length, intensity and threshold gate. Domain-native, no §12.2 row.
Idea 5 (striae) unchanged.
