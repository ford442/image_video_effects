# BRIEFS — fork A (written before any WGSL edit)

## gen-relay-psychedelia

SHADER: gen-relay-psychedelia
IDENTITY: a slowly warping six-fold kaleidoscope of pale psychedelic dye with liquid-light-show oil cells.
KEEP VERBATIM: relay chain order (motion → warp → symmetry → field → palette → feedback → composite); frozen utilities;
`finalComposite`; 3-level domain warp + curl octave; 6-fold fold; field/ridge/seam; both palettes; oil level set (0.52),
meniscus, lens rim; drag striations; directional trail smear; param roles x warp / y saturation / z hue / w trail echo;
held mouse pulls warp and fold origin; A = ACES display RGBA.

§12.1 interrogation
1. Deepen the kernel: the oil level set is a flat sticker — a real drop on a projector dish is a thick lens with a lit side
   and a shaded side.
2. One step further: oil pinching apart under surface tension never leaves a clean edge; it sheds rows of small round
   daughter beads along the meniscus (Plateau–Rayleigh break-up).
3. Promote an intermediate: `oil - 0.52` (signed distance proxy to the interface) is computed and only used for a line.
   It is both a band mask (for beads) and a dome height whose slope gives a normal.
6. History: C is already the echo trail; nothing new is asked of it.

ADD
  6. Satellite bead lace — round daughter droplets just outside each oil meniscus: jittered lattice on the dish (screen
     space, turning with the fold), only the bead centre sent through the warp to test the shed band; complementary oil dye,
     dark meniscus ring, one lamp pinpoint. (domain-native: surface-tension break-up; no §12.2 claim)
     Revised after review: the first lattice lived in warped space and drew jagged slivers.
  7. Drop-dome lamp optics — one extra tap of the oil field toward the lamp gives the slope of the dome: bright caustic
     crescent inside the rim on the far side, shaded crescent on the lamp side. (domain-native; no §12.2 claim)
FORBID: click ripples, springs, new palette, anything outside the relay chunks, thin-film colour (that is the oil slick).
A PACKING: ACES display RGBA (unchanged).

Rescues found on HEAD (not ideas): `time * timeScale(audio, LFO)` and `time * (1 + heat(bass))` and `sin(time*(2.2+0.6*bass))`
wind phase with absolute time; `fract(hue + drift)` flashes the frame near slider ends; held pointer mirrored vertically,
not aspect corrected, and the fold origin orbits the cursor because the spin is applied before the offset.

## iridescent-oil-slick

SHADER: iridescent-oil-slick
IDENTITY: busy marbled thin-film rainbow of oil on water, full frame.
KEEP VERBATIM: simplex flow + 5-octave thickness; hex cells, Marangoni ridges, dewetting microlenses; 8-wavelength film;
black-film finger push + rim and its A.a sentinel memory; click surfactant fronts; upstream sheen advection; hue rotation
role of Color Shift (and its slow time drift); param roles; A rgb = pre-ACES display, a = 4 + push; ACES fit.

§12.1 interrogation
1. Deepen the kernel: the film model stops at "thin = black". A real slick on water also has places with no film at all.
2. One step further: a retracting film piles its oil into a thick rim at the contact line; open water between films
   carries capillary ripples that the film itself damps (Marangoni damping — why oil calms water).
3. Promote an intermediate: `finalThickness` already marks where the film is about to rupture, and click surfactant /
   surfactant thinning already lowers it — both are thrown away after the colour lookup.
6. History: sheen advection already carries C.rgb; windows ride it unchanged.

ADD
  6. Dewetted windows with a retraction rim — holes nucleate where the broad flow field peaks (smooth, so they stay
     round), surfactant opens them; around each, the film heaps up and drains down the Newton series (ordered colour rings)
     into dim blue-grey water. (domain-native)
  7. Marangoni-damped capillary rings — only on the open water, crests parallel to the contact line, amplitude dying to 0
     at the oil; faint. (domain-native)
     Revised after review: near-black windows read as stickers, three plane-wave trains read as bars and dots.
FORBID: springs, new click effects, palette swaps, a second thickness noise.
A PACKING: unchanged.
Formula admission: neither file takes a §12.2 row (reserved rows not used).

Rescue found on HEAD: the hue-rotation matrix is passed column-wise from row formulae (transposed): grey 0.5 maps to
(0.99, 0.54, -0.03) at 90°, blue collapses at Color Shift 0.25–0.5 and the slow time drift tints the whole slick.
