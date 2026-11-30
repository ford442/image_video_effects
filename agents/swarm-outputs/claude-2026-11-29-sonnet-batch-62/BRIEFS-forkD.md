# BRIEFS — fork D (gen-raptor-mini-flow, fractal-image-surf) — written before any WGSL edit

## gen-raptor-mini-flow (image input: paints agents from the photo's structure tensor; no y flip, mouse maps directly)

HEAD defects found (proof sheet `<S>/d/rh_sheet.png`):
- R1 `st -= dir * time * maxSpeed * (1 + coherency)` with a PER-PIXEL `dir`: the lattice shears without bound. Discrete
  raptors exist only near t = 0; by t = 12 moiré, by t = 300 per-pixel noise. This is the default picture.
- R2 pointer mapped at double scale: `uv` spans ±0.5·(aspect, 1) but `mouse = (m*2-1)·(aspect, 1)`; a pointer at 75 %
  hunts at the right edge.

SHADER: gen-raptor-mini-flow
IDENTITY: a lattice of glowing predator agents, oriented by the photo's structure tensor and the cursor, with green glow,
  scale rings and pursuit wakes on a dark flow-coloured ground (the photo itself is never painted).
KEEP VERBATIM: 4 params and roles (turn → radial↔flow blend; speed → travel speed; rage → glow radius + scale-ring
  frequency; flow → cursor↔eigenvector blend); 20 cells per screen height; Sobel structure tensor 3×3-smoothed for the
  background flow visualisation; eigen-axis hue; bass rage (radius, red); anisotropic body (idea 1); soft inverse-square
  wake (idea 2); ACES; A = display RGBA.
RESCUE SHAPE: an agent is anchored to its cell. Its heading comes from a coarse tensor at the CELL CENTRE (uniform inside
  one animal) and it travels along that heading and loops (fade out / fade in), never farther than the 2×2 cell block
  each pixel evaluates. Background tensor stays per pixel but is fetched as the 25 unique taps instead of 108.
ADD (3 native ideas):
  3. Lane sense toward the prey — a structure-tensor eigenvector is an AXIS with no sense (HEAD always points it +x). A
     hunter takes the sense of the lane that closes on the cursor, so blend with `toPrey` never cancels and wakes fan
     behind animals that all hunt inward along edges.
  4. Stalk-and-pounce gait — the patrol is not constant velocity: a slow crouched creep (short body) then a lunge (long
     body, long wake). Body length follows the animal's own velocity (squash and stretch), harder lunges near the prey.
  5. Eyeshine — two forward eyes (tapetum reflection) that light up when the animal faces the prey; makes heading
     readable and is only meaningful on a predator.
INTERROGATION: t1 kernel = per-cell SDF in a heading frame → velocity-dependent anisotropy. t2 real predators stalk then
  pounce; their eyes reflect toward what they watch. t3 `toMouse` and the eigen axis are computed and never compared. t6 no
  history read; none added.
FORMULA ADMISSION: none of fork D's reserved §12.2 rows fit an agent field; all three are domain-native.
FORBID: painting the photo underneath, click rings, springs, a new solver, C feedback.
A PACKING: ACES display RGBA (C never read).

## fractal-image-surf (image input)

HEAD defects found (`<S>/d/h2_sheet.png`): no broken slider or NaN in the probes. One small one: `uv = gid / res`
(texel corners) so even the "still" lake is a bilinear 2×2 blur of the photo.

SHADER: fractal-image-surf
IDENTITY: the photo surfing a Julia→Mandelbrot→Burning-Ship morph: torn escape bands, white foam on the escape lip,
  blue-white orbit-trap glow, and a calm interior lake where the photo holds still.
KEEP VERBATIM: 4 params and roles (iterations, zoom, offset x/y); the three iteration functions and bailout; morph weights;
  z displacement per layer; fbm warp and jacobian; crest lift; lake mix 0.82; spec, veins, foam, glint, grain; ACES; depth
  recipe; alpha recipe; A = display RGBA.
ADD (3 native ideas):
  6. Shoreward swell — equipotential crests in the exterior, phased by the smooth escape count the file already computes,
     march toward the set boundary; the photo bends along the true exterior normal (z / dz, derivative carried in the
     existing loops), crest faces catch light and troughs shade, and the foam surges as a crest reaches the lip.
  7. Spray prism (§12.2F Cauchy dispersion) — where a swell crest is breaking, R/G/B refract by λ-dependent amounts along
     that same normal.
  8. Ripples on the lake — level sets of the interior orbit's convergence (|z_n − z_{n−1}|, concentric about the
     attractor) drawn as faint slow rings of light; displacement-free, the photo stays still.
INTERROGATION: t1 escape-time potential → distance-estimator derivative gives the normal HEAD lacks. t2 a surf break has
  swell → breaking foam → spray. t3 smooth count n and the interior orbit's final step are computed/implicit and unused for
  motion. t6 C never read; none added.
FORMULA ADMISSION: Cauchy dispersion — lighting/optical row; this file refracts a photo through water, consumes the swell
  normal it computes, deleting it leaves the surf, alone it is not this effect. Smooth iteration count already shipped.
FORBID: springs, click fronts, IQ palette, raymarch, moving the lake's picture, new params.
A PACKING: ACES display RGBA (unchanged).
